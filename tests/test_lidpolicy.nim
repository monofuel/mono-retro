import
  std/[os, tempfiles],
  retro/lidpolicy

let
  sp = lidBoard("rg-sp")
  ds = lidBoard("rg-ds-plus")
  root = createTempDir("mono-retro-lid-fixture-", "")

sp.validateBoard("anbernic,rg-sp\0allwinner,sun50i-h700\0", "freeze mem disk", "[s2idle]")
ds.validateBoard("anbernic,rg-ds-plus\0rockchip,rk3568\0", "freeze mem", "s2idle [deep]")
for values in [("anbernic,rg-spoof", "freeze mem", "[s2idle]"),
    ("anbernic,rg-sp", "mem", "[s2idle]")]:
  var rejected = false
  try: sp.validateBoard(values[0], values[1], values[2])
  except IOError: rejected = true
  doAssert rejected
var rejected = false
try: ds.validateBoard("anbernic,rg-ds-plus", "freeze mem", "[s2idle] deep")
except IOError: rejected = true
doAssert rejected
try:
  for event in ["event1", "event8"]: createDir(root / event / "device")
  writeFile(root / "event1/device/name", "other-controller\n")
  writeFile(root / "event8/device/name", sp.inputName & "\n")
  doAssert sp.lidInput(root, "/fixture") == "/fixture/event8"
  writeFile(root / "event1/device/name", sp.inputName)
  rejected = false
  try: discard sp.lidInput(root)
  except IOError: rejected = true
  doAssert rejected
  removeDir(root / "event8")
  removeDir(root / "event1")
  rejected = false
  try: discard sp.lidInput(root)
  except IOError: rejected = true
  doAssert rejected
finally:
  removeDir(root)

var policy: LidPolicy
policy.observe(false, 0)
doAssert policy.waitMs(0) == -1
policy.observe(true, 100)
doAssert policy.waitMs(100) == LidDebounceMs
doAssert not policy.takeSuspend(100 + LidDebounceMs - 1)
policy.observe(false, 200)
doAssert not policy.takeSuspend(2000)
policy.observe(true, 2100)
policy.observe(true, 2200)
doAssert policy.takeSuspend(2100 + LidDebounceMs)
doAssert policy.waitMs(3000) == -1
# A spurious wake, power-button wake or failed suspend must not become a loop.
policy.observe(true, 10_000)
doAssert not policy.takeSuspend(20_000)
policy.observe(false, 21_000)
policy.observe(true, 22_000)
doAssert policy.takeSuspend(22_000 + LidDebounceMs)
# Booting with a closed lid produces one stable request, not repeated attempts.
var initiallyClosed: LidPolicy
initiallyClosed.observe(true, 0)
doAssert initiallyClosed.takeSuspend(LidDebounceMs)
doAssert not initiallyClosed.takeSuspend(2 * LidDebounceMs)
