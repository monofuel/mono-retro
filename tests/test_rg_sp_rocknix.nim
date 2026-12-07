import
  std/[os, tempfiles],
  paddy,
  retro/[anbernic, display, gamepad, settings]

let
  profile = parseSettings(@["--device:rg-sp-rocknix"])
  root = createTempDir("rg-sp-drm-fixture-", "")
doAssert identifyDevice("anbernic,rg-sp\0allwinner,sun50i-h700", @["H700 Gamepad"], "", 0) == rgSpRocknixDevice
doAssert identifyDevice("allwinner,sun50i-h700", @["H700 Gamepad"], "", 0) == genericDevice
doAssert parseSettings(@[], rgSpDevice).display == "fbdev"
doAssert profile.display == "drm" and profile.outputs == @["DSI-1"]
doAssert profile.batterySupply == "battery" and profile.toneKey == 315
doAssert profile.audioDevice == "mono_retro_rg_sp_rocknix"
doAssert profile.volumeCard == "Codec" and profile.volumeControls == @["DAC"]
doAssert not profile.volumeInverted
doAssert profile.bindings[^2].device == "gpio-keys-volume"
var pad = Gamepad(name: "H700 Gamepad", buttons: 1'u64 shl GamepadX.int,
  pressed: 1'u64 shl GamepadX.int, released: 1'u64 shl GamepadY.int)
let mapped = pad.mapAnbernic()
doAssert mapped.buttons == 1'u64 shl GamepadY.int
doAssert mapped.pressed == mapped.buttons
doAssert mapped.released == 1'u64 shl GamepadX.int
doAssert physicalButton(pad.name, "A") == GamepadB
doAssert physicalButton(pad.name, "X") == GamepadY
try:
  for name in ["card0-HDMI-A-1", "card1-DSI-1"]: createDir(root / name)
  writeFile(root / "card0-HDMI-A-1/status", "disconnected\n")
  writeFile(root / "card1-DSI-1/status", "connected\n")
  doAssert profile.resolveDrmDevice(root, "/fixture/dri") == "/fixture/dri/card1"
  createDir(root / "card2-DSI-1")
  writeFile(root / "card2-DSI-1/status", "connected\n")
  var ambiguous = false
  try: discard profile.resolveDrmDevice(root, "/fixture/dri")
  except IOError: ambiguous = true
  doAssert ambiguous
  removeDir(root / "card2-DSI-1")
  writeFile(root / "card1-DSI-1/status", "disconnected\n")
  var rejected = false
  try: discard profile.resolveDrmDevice(root, "/fixture/dri")
  except IOError: rejected = true
  doAssert rejected
finally:
  removeDir(root)
