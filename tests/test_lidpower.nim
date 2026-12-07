import
  std/[os, tempfiles],
  lidpower

let
  directory = createTempDir("lid-power-write-", "")
  path = directory / "state"
try:
  writeFile(path, "000000")
  writePowerFile(path, "freeze")
  doAssert readFile(path) == "freeze"
  var rejected = false
  try: writePowerFile(directory / "absent", "mem")
  except OSError: rejected = true
  doAssert rejected
  rejected = false
  try: writePowerFile("/dev/full", "mem")
  except OSError: rejected = true
  doAssert rejected
  doAssert not fileExists(directory / "absent")
finally:
  removeDir(directory)
