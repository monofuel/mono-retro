import
  std/[algorithm, json, os, posix, strutils],
  ./playersave

type
  LidSettings* = object
    sleepWhileCharging*: bool
  LidBacklights* = object
    saved: seq[tuple[path, value: string]]

const
  LidSettingsPath* = "/var/lib/mono-retro/lid.json"
  LidHelperPath* = "/usr/local/sbin/mono-retro-lid"

proc loadLidSettings*(path = LidSettingsPath): LidSettings =
  ## Preserve real suspend while charging until the user chooses otherwise.
  result.sleepWhileCharging = true
  if not fileExists(path): return
  if getFileSize(path) > 4096:
    raise newException(ValueError, "Lid settings are too large")
  let node = parseFile(path)
  if node.kind != JObject or not node.hasKey("sleepWhileCharging") or
      node["sleepWhileCharging"].kind != JBool:
    raise newException(ValueError, "Invalid lid settings")
  result.sleepWhileCharging = node["sleepWhileCharging"].getBool()

proc saveLidSettings*(settings: LidSettings, path = LidSettingsPath) =
  ## Atomically persist only this device's lid preference outside the games card.
  createDir(path.parentDir)
  writeSave(path, $(%*{"sleepWhileCharging": settings.sleepWhileCharging}) & "\n")
  setFilePermissions(path, {fpUserRead, fpUserWrite, fpGroupRead, fpOthersRead})

proc chargerConnected*(root = "/sys/class/power_supply"): bool =
  ## Read external supplies, independently of battery percentage or charge flow.
  for path in walkDirs(root / "*"):
    let kind = path / "type"
    if fileExists(kind) and readFile(kind).strip() notin ["Battery", "UPS"] and
        fileExists(path / "online") and readFile(path / "online").strip() == "1":
      return true

proc writeLidPower*(path, value: string) =
  ## Surface sysfs write failures directly instead of relying on buffered close.
  let fd = posix.open(path.cstring, O_WRONLY or O_CLOEXEC)
  if fd < 0: raiseOSError(osLastError(), "Opening " & path)
  defer:
    if posix.close(fd) < 0: raiseOSError(osLastError(), "Closing " & path)
  let count = posix.write(fd, value.cstring, value.len)
  if count < 0: raiseOSError(osLastError(), "Writing " & path)
  if count != value.len: raise newException(IOError, "Incomplete write to " & path)

proc blankLid*(lights: var LidBacklights, closed: bool,
    root = "/sys/class/backlight") =
  ## Blank every panel without replacing brightness, then restore its prior state.
  if closed:
    if lights.saved.len == 0:
      var paths: seq[string]
      for path in walkDirs(root / "*"):
        if fileExists(path / "bl_power"): paths.add path / "bl_power"
      paths.sort()
      for path in paths: lights.saved.add (path, readFile(path).strip())
    for item in lights.saved:
      if readFile(item.path).strip() != "4": writeLidPower(item.path, "4")
  else:
    for item in lights.saved: writeLidPower(item.path, item.value)
    lights.saved.setLen(0)
