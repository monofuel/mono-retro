import
  std/[os, tempfiles],
  retro/lidsettings

let
  directory = createTempDir("mono-retro-lid-settings-", "")
  preferences = directory / "settings/lid.json"
  supplies = directory / "supplies"
  backlights = directory / "backlights"
try:
  doAssert loadLidSettings(preferences).sleepWhileCharging
  saveLidSettings(LidSettings(sleepWhileCharging: false), preferences)
  doAssert not loadLidSettings(preferences).sleepWhileCharging
  doAssert fpOthersRead in getFilePermissions(preferences)
  saveLidSettings(LidSettings(sleepWhileCharging: true), preferences)
  doAssert loadLidSettings(preferences).sleepWhileCharging
  writeFile(preferences, "{\"sleepWhileCharging\":\"false\"}")
  var rejected = false
  try: discard loadLidSettings(preferences)
  except ValueError: rejected = true
  doAssert rejected
  for (name, kind) in [("battery", "Battery"), ("ups", "UPS"), ("usb", "USB")]:
    createDir(supplies / name)
    writeFile(supplies / name / "type", kind)
    writeFile(supplies / name / "online", if kind == "USB": "0" else: "1")
  doAssert not chargerConnected(supplies)
  writeFile(supplies / "usb/online", "1")
  doAssert chargerConnected(supplies)
  for (name, value) in [("panel0", "0"), ("panel1", "1")]:
    createDir(backlights / name)
    writeFile(backlights / name / "bl_power", value)
    writeFile(backlights / name / "brightness", "833")
  var lights: LidBacklights
  lights.blankLid(true, backlights)
  doAssert readFile(backlights / "panel0/bl_power") == "4"
  doAssert readFile(backlights / "panel1/bl_power") == "4"
  # A resume driver can restore power; closed-lid enforcement blanks it again.
  writeFile(backlights / "panel1/bl_power", "0")
  lights.blankLid(true, backlights)
  doAssert readFile(backlights / "panel1/bl_power") == "4"
  lights.blankLid(false, backlights)
  doAssert readFile(backlights / "panel0/bl_power") == "0"
  doAssert readFile(backlights / "panel1/bl_power") == "1"
  for name in ["panel0", "panel1"]:
    doAssert readFile(backlights / name / "brightness") == "833"
finally:
  removeDir(directory)
