import
  std/[json, monotimes, os, parseopt, posix, strutils],
  retro/lidpolicy

type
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
  Help = "Usage: mono-retro-lid --device:rg-sp|rg-ds-plus [--status]\n"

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
  let fd = posix.open(path.cstring, O_WRONLY or O_CLOEXEC)
  if fd < 0: raiseOSError(osLastError(), "Opening " & path)
  defer:
    if posix.close(fd) < 0: raiseOSError(osLastError(), "Closing " & path)
  let count = posix.write(fd, value.cstring, value.len)
  if count < 0: raiseOSError(osLastError(), "Writing " & path)
  if count != value.len:
    raise newException(IOError, "Incomplete write to " & path)

proc suspend(board: LidBoard, fd: cint) =
  ## Use the kernel's wakeup-count handshake to avoid sleeping over a lid-open event.
  let asynchronous = readFile(PowerDirectory / "pm_async").strip()
  if asynchronous notin ["0", "1"]:
    raise newException(IOError, "Unexpected pm_async state")
  # The DS Plus froze during parallel resume; serial callbacks passed its RTC trial.
  if asynchronous != "0": writePowerFile(PowerDirectory / "pm_async", "0")
  defer:
    if asynchronous != "0": writePowerFile(PowerDirectory / "pm_async", asynchronous)
  posix.sync()
  let count = readFile(PowerDirectory / "wakeup_count").strip()
  if terminating != 0 or not readLid(fd): return
  writePowerFile(PowerDirectory / "wakeup_count", count)
  if terminating != 0 or not readLid(fd): return
  stdout.writeLine("Lid closed: suspending (" & board.sleepMode & ")")
  stdout.flushFile()
  writePowerFile(PowerDirectory / "state", board.suspendState)
  stdout.writeLine("System resumed")
  stdout.flushFile()

proc runLid*(arguments = commandLineParams()) =
  ## Monitor the board's lid without owning displays, games, audio or network services.
  var
    device = ""
    status = false
  for kind, key, value in getopt(arguments):
    case kind
    of cmdLongOption:
      case key
      of "device": device = value
      of "status": status = true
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
      "sleepMode": board.sleepMode, "wakeupEnabled": true})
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
  var policy: LidPolicy
  while terminating == 0:
    drain(fd)
    let nowMs = getMonoTime().ticks div 1_000_000
    policy.observe(readLid(fd), nowMs)
    if policy.takeSuspend(nowMs):
      try:
        board.suspend(fd)
      except IOError, OSError:
        let message = getCurrentExceptionMsg()
        stderr.writeLine("Suspend failed: " & message & "; reopen lid before retrying")
      continue
    var descriptor = TPollfd(fd: fd, events: POLLIN)
    let ready = poll(addr descriptor, Tnfds(1), cint(policy.waitMs(nowMs)))
    if ready < 0:
      if errno == EINTR: continue
      raiseOSError(osLastError(), "Waiting for lid event")
    if (descriptor.revents and (POLLHUP or POLLERR or POLLNVAL)) != 0:
      raise newException(IOError, "Lid input became unavailable")

when isMainModule:
  runLid()
