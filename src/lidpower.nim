import
  std/[json, monotimes, os, parseopt, posix, strutils, times],
  retro/[lidpolicy, lidsettings]

type
  WakePendingError = object of IOError
  LidEvent {.importc: "struct input_event", header: "<linux/input.h>", bycopy.} = object
    time: Timeval
    kind {.importc: "type".}: uint16
    code: uint16
    value: int32

const
  EventSwitch = 5.cint
  LidSwitch = 0
  LockExclusive = 2.cint
  LockNonblocking = 4.cint
  PowerDirectory = "/sys/power"
  ClosedPollMs = 1000
  ClockBoottime = ClockId(7)
  Help = "Usage: mono-retro-lid --device:rg-sp|rg-ds-plus [--status|--sleep-while-charging:on|off]\n"

var terminating {.volatile.}: cint

proc deviceIoctl(fd: cint, request: culong, argument: pointer): cint {.importc: "ioctl", header: "<sys/ioctl.h>".}
proc getBits(kind, length: cint): culong {.importc: "EVIOCGBIT", header: "<linux/input.h>".}
proc getSwitches(length: cint): culong {.importc: "EVIOCGSW", header: "<linux/input.h>".}
proc fileLock(fd, operation: cint): cint {.importc: "flock", header: "<sys/file.h>".}

proc onTerminate(signal: cint) {.noconv.} =
  ## Interrupt the blocking input wait without grabbing or synthesizing controls.
  terminating = 1

proc readLid(fd: cint): bool =
  ## Read current switch state, including after dropped events or system resume.
  var switches: array[8, byte]
  if deviceIoctl(fd, getSwitches(cint(switches.len)), addr switches[0]) < 0:
    raiseOSError(osLastError(), "Reading lid switch")
  (switches[LidSwitch div 8] and byte(1 shl (LidSwitch mod 8))) != 0

proc drain(fd: cint) =
  ## Discard queued sensor events; EVIOCGSW is the authoritative current state.
  var events: array[32, LidEvent]
  while true:
    let count = posix.read(fd, addr events[0], sizeof(events))
    if count < 0:
      if errno == EINTR: continue
      if errno in [EAGAIN, EWOULDBLOCK]: return
      raiseOSError(osLastError(), "Reading lid events")
    if count == 0: raise newException(IOError, "Lid input disconnected")
    if count mod sizeof(LidEvent) != 0:
      raise newException(IOError, "Incomplete lid input event")

proc writePowerFile*(path, value: string) =
  ## Report sysfs write errors directly, without hiding them in buffered fclose.
  writeLidPower(path, value)

proc bootMs(): int64 =
  ## Include suspended time when identifying immediate repeated wakes.
  var value: Timespec
  if clock_gettime(ClockBoottime, value) != 0: raiseOSError(osLastError())
  int64(value.tv_sec) * 1000 + int64(value.tv_nsec) div 1_000_000

proc logPower(event: string) =
  ## Record charge and elapsed time even before the handheld synchronizes its clock.
  let path = "/sys/class/power_supply/battery/capacity"
  var capacity = "unknown"
  try:
    if fileExists(path): capacity = readFile(path).strip()
  except IOError, OSError:
    stderr.writeLine("Battery telemetry unavailable: ", getCurrentExceptionMsg())
  stdout.writeLine(event, " uptimeMs=", bootMs(), " chargePct=", capacity)
  stdout.flushFile()

proc suspend(board: LidBoard, fd: cint): bool =
  ## Use the kernel's wakeup-count handshake to avoid sleeping over a lid-open event.
  let asynchronous = readFile(PowerDirectory / "pm_async").strip()
  if asynchronous notin ["0", "1"]:
    raise newException(IOError, "Unexpected pm_async state")
  # The DS Plus froze during parallel resume; serial callbacks passed its RTC trial.
  if asynchronous != "0": writePowerFile(PowerDirectory / "pm_async", "0")
  defer:
    if asynchronous != "0": writePowerFile(PowerDirectory / "pm_async", asynchronous)
  logPower("Preparing suspend")
  posix.sync()
  let count = readFile(PowerDirectory / "wakeup_count").strip()
  if terminating != 0 or not readLid(fd): return false
  try:
    writePowerFile(PowerDirectory / "wakeup_count", count)
  except OSError as error:
    if error.errorCode in [EINVAL, EBUSY, EAGAIN]:
      raise newException(WakePendingError, "Wake activity changed during suspend preparation")
    raise
  if terminating != 0 or not readLid(fd): return false
  stdout.writeLine("Lid closed: suspending (" & board.sleepMode & ")")
  stdout.flushFile()
  try:
    writePowerFile(PowerDirectory / "state", board.suspendState)
  except OSError as error:
    if error.errorCode in [EBUSY, EAGAIN]:
      raise newException(WakePendingError, "Kernel reported pending wake activity")
    raise
  stdout.writeLine("System resumed")
  stdout.flushFile()
  true

proc runLid*(arguments = commandLineParams()) =
  ## Monitor the board's lid without owning displays, games, audio or network services.
  var
    device = ""
    status = false
    chargingSetting = ""
  for kind, key, value in getopt(arguments):
    case kind
    of cmdLongOption:
      case key
      of "device": device = value
      of "status": status = true
      of "sleep-while-charging":
        if value notin ["on", "off"]:
          raise newException(ValueError, "Expected on or off")
        chargingSetting = value
      of "help":
        stdout.write Help
        return
      else: raise newException(ValueError, "Unknown lid option: " & key)
    of cmdEnd: discard
    else: raise newException(ValueError, Help)
  let
    board = lidBoard(device)
    wakeup = "/sys/devices/platform" / board.inputName / "power/wakeup"
  board.validateBoard(readFile("/proc/device-tree/compatible"),
    readFile(PowerDirectory / "state"), readFile(PowerDirectory / "mem_sleep"))
  if readFile(wakeup).strip() != "enabled":
    raise newException(IOError, "Lid wake source is disabled: " & wakeup)
  if chargingSetting.len > 0:
    if status: raise newException(ValueError, "Status cannot change settings")
    if geteuid() != 0: raise newException(IOError, "Changing lid settings requires root")
    saveLidSettings(LidSettings(sleepWhileCharging: chargingSetting == "on"))
    echo "Sleep while charging: ", chargingSetting
    return
  let
    path = board.lidInput()
    fd = posix.open(path.cstring, O_RDONLY or O_NONBLOCK or O_CLOEXEC)
  if fd < 0: raiseOSError(osLastError(), "Opening lid input")
  defer:
    if posix.close(fd) < 0: raiseOSError(osLastError(), "Closing lid input")
  var bits: array[8, byte]
  if deviceIoctl(fd, getBits(EventSwitch, cint(bits.len)), addr bits[0]) < 0:
    raiseOSError(osLastError(), "Reading lid capabilities")
  if (bits[0] and 1) == 0:
    raise newException(IOError, "Input does not advertise SW_LID")
  if status:
    echo $(%*{"device": device, "input": path, "lidClosed": readLid(fd),
      "sleepMode": board.sleepMode, "wakeupEnabled": true,
      "charging": chargerConnected(), "sleepWhileCharging": loadLidSettings().sleepWhileCharging})
    return
  let lockFd = posix.open("/run/mono-retro-lid.lock", O_WRONLY or O_CREAT or O_CLOEXEC,
    Mode(0o600))
  if lockFd < 0: raiseOSError(osLastError(), "Opening lid service lock")
  defer:
    if posix.close(lockFd) < 0: raiseOSError(osLastError(), "Closing lid service lock")
  # LOCK_EX | LOCK_NB ensures a single suspend policy owner per device.
  if fileLock(lockFd, LockExclusive or LockNonblocking) < 0:
    raiseOSError(osLastError(), "Another lid service owns suspend policy")
  signal(SIGTERM, onTerminate)
  signal(SIGINT, onTerminate)
  stdout.writeLine("Watching " & board.inputName & " (" & board.sleepMode & ")")
  stdout.flushFile()
  var
    policy: LidPolicy
    lights: LidBacklights
  defer: lights.blankLid(false)
  while terminating == 0:
    drain(fd)
    let
      nowMs = getMonoTime().ticks div 1_000_000
      closed = readLid(fd)
    lights.blankLid(closed)
    policy.observe(closed, nowMs, chargerConnected(), loadLidSettings().sleepWhileCharging,
      ready = board.suspendReady(bootMs()))
    if policy.takeSuspend(nowMs):
      try:
        let
          before = bootMs()
          beforeAwake = getMonoTime()
        if board.suspend(fd):
          let
            stillClosed = readLid(fd)
            now = getMonoTime()
            sleptMs = max(0'i64, bootMs() - before - (now - beforeAwake).inMilliseconds)
          lights.blankLid(stillClosed)
          logPower("Resume sleptMs=" & $sleptMs & " lidClosed=" & $stillClosed)
          policy.resumed(stillClosed, now.ticks div 1_000_000, sleptMs)
          if policy.wakeStorm():
            if board.device == "rg-ds-plus":
              policy.coolDown(now.ticks div 1_000_000)
              stderr.writeLine("Repeated immediate wakes, retrying after cooldown")
            else:
              stderr.writeLine("Repeated immediate wakes, waiting for lid or policy change")
      except WakePendingError as error:
        let now = getMonoTime().ticks div 1_000_000
        if policy.retryBusy(now):
          stderr.writeLine(error.msg & "; retrying in " & $policy.waitMs(now) & " ms with screens off")
        elif board.device == "rg-ds-plus":
          policy.coolDown(now)
          stderr.writeLine(error.msg & ", retrying after cooldown")
        else:
          stderr.writeLine(error.msg & "; retry limit reached, keeping screens off until lid reopens")
      except IOError, OSError:
        let message = getCurrentExceptionMsg()
        stderr.writeLine("Suspend failed: " & message & "; reopen lid before retrying")
      continue
    var descriptor = TPollfd(fd: fd, events: POLLIN)
    let
      pendingWait = policy.waitMs(nowMs)
      wait = if closed and (pendingWait < 0 or pendingWait > ClosedPollMs): ClosedPollMs else: pendingWait
      ready = poll(addr descriptor, Tnfds(1), cint(wait))
    if ready < 0:
      if errno == EINTR: continue
      raiseOSError(osLastError(), "Waiting for lid event")
    if (descriptor.revents and (POLLHUP or POLLERR or POLLNVAL)) != 0:
      raise newException(IOError, "Lid input became unavailable")

when isMainModule:
  runLid()
