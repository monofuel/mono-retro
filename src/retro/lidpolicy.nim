import
  std/[algorithm, os, strutils]

type
  LidBoard* = object
    device*, inputName*, suspendState*, sleepMode*: string
  LidPolicy* = object
    initialized, closed, armed, pending, eligible: bool
    deadlineMs: int64
    fastWakes, busyRetries: int

const
  LidDebounceMs* = 750'i64
  LidResumeDelayMs* = 2000'i64
  LidFastWakeLimit* = 3
  LidBusyRetryLimit* = 4
  LidBusyRetryMs* = 3000'i64
  LidCooldownMs* = 120_000'i64
  DsBootGuardMs* = 65_000'i64

proc lidBoard*(device: string): LidBoard =
  ## Keep suspend policy specific to the supported source-kernel boards.
  case device
  of "rg-sp":
    LidBoard(device: device, inputName: "gpio-keys-lid",
      suspendState: "freeze", sleepMode: "s2idle")
  of "rg-ds-plus":
    LidBoard(device: device, inputName: "gpio-keys-hall",
      suspendState: "mem", sleepMode: "deep")
  else: raise newException(ValueError, "Unsupported lid device: " & device)

proc validateBoard*(board: LidBoard, compatible, states, modes: string) =
  ## Reject the wrong board or an unavailable suspend mode before touching power.
  if "anbernic," & board.device notin compatible.split('\0'):
    raise newException(IOError, "Lid profile does not match the device tree")
  if board.suspendState notin states.splitWhitespace():
    raise newException(IOError, "Kernel does not support " & board.suspendState)
  if board.suspendState == "mem" and "[" & board.sleepMode & "]" notin modes.splitWhitespace():
    raise newException(IOError, "Expected selected sleep mode: " & board.sleepMode)

proc lidInput*(board: LidBoard, sysfs = "/sys/class/input", devices = "/dev/input"): string =
  ## Find the exact lid sensor independently of input event numbering.
  var matches: seq[string]
  for path in walkFiles(sysfs / "event*/device/name"):
    if readFile(path).strip() == board.inputName:
      matches.add devices / path.parentDir.parentDir.extractFilename()
  matches.sort()
  if matches.len != 1:
    raise newException(IOError, "Expected one " & board.inputName & "; found " & $matches.len)
  matches[0]

proc suspendReady*(board: LidBoard, uptimeMs: int64): bool =
  ## Early DS Plus firmware fallback blocks suspend entry for up to a minute.
  board.device != "rg-ds-plus" or uptimeMs >= DsBootGuardMs

proc coolDown*(policy: var LidPolicy, nowMs: int64) =
  ## Keep transient failures recoverable without a tight suspend loop.
  if policy.eligible and policy.closed:
    policy.pending = true
    policy.armed = true
    policy.deadlineMs = nowMs + LidCooldownMs

proc observe*(policy: var LidPolicy, closed: bool, nowMs: int64,
    charging = false, sleepWhileCharging = true, ready = true) =
  ## Debounce closure and changes to whether charging permits real suspend.
  let eligible = closed and ready and (not charging or sleepWhileCharging)
  if not policy.initialized:
    policy.armed = true
  if not closed:
    policy.armed = true
    policy.pending = false
    policy.fastWakes = 0
    policy.busyRetries = 0
  elif eligible != policy.eligible:
    policy.armed = true
    policy.pending = false
    policy.fastWakes = 0
    policy.busyRetries = 0
  if eligible and policy.armed and not policy.pending:
    policy.pending = true
    policy.deadlineMs = nowMs + LidDebounceMs
  if not eligible: policy.pending = false
  policy.closed = closed
  policy.eligible = eligible
  policy.initialized = true

proc resumed*(policy: var LidPolicy, closed: bool, nowMs, sleptMs: int64) =
  ## Resleep after an unwanted wake, but stop a rapid wake storm until reopening.
  policy.busyRetries = 0
  policy.fastWakes = if sleptMs < LidResumeDelayMs: policy.fastWakes + 1 else: 0
  if not closed:
    policy.observe(false, nowMs)
  elif policy.fastWakes < LidFastWakeLimit:
    policy.armed = true
    policy.pending = policy.eligible
    policy.deadlineMs = nowMs + LidResumeDelayMs

proc wakeStorm*(policy: LidPolicy): bool =
  ## Report a bounded retry stop separately from an ordinary successful resume.
  policy.fastWakes >= LidFastWakeLimit

proc retryBusy*(policy: var LidPolicy, nowMs: int64): bool =
  ## Allow transient wake-pending failures to settle, with bounded exponential waits.
  if not policy.eligible or policy.busyRetries >= LidBusyRetryLimit: return false
  policy.deadlineMs = nowMs + (LidBusyRetryMs shl policy.busyRetries)
  inc policy.busyRetries
  policy.armed = true
  policy.pending = true
  true

proc waitMs*(policy: LidPolicy, nowMs: int64): int =
  ## Block indefinitely while idle, or until the pending closure is stable.
  if not policy.pending: -1
  else: int(max(0'i64, policy.deadlineMs - nowMs))

proc takeSuspend*(policy: var LidPolicy, nowMs: int64): bool =
  ## Consume one close request without a wake-while-closed suspend loop.
  if not policy.pending or not policy.closed or nowMs < policy.deadlineMs:
    return false
  policy.pending = false
  policy.armed = false
  true
