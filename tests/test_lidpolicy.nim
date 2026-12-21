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

# A successful wake while closed is distinct from a failed suspend.
var resumedClosed: LidPolicy
resumedClosed.observe(true, 0)
doAssert resumedClosed.takeSuspend(LidDebounceMs)
resumedClosed.resumed(true, 1000, 60_000)
resumedClosed.observe(true, 1001)
doAssert not resumedClosed.takeSuspend(1000 + LidResumeDelayMs - 1)
doAssert resumedClosed.takeSuspend(1000 + LidResumeDelayMs)
# Failed requests stay blocked until opening, as before.
resumedClosed.observe(true, 20_000)
doAssert not resumedClosed.takeSuspend(30_000)

# Charging without sleep still allows unplugging to sleep without a lid event.
var charging: LidPolicy
charging.observe(true, 0, charging = true, sleepWhileCharging = false)
doAssert not charging.takeSuspend(10_000)
charging.observe(true, 11_000, charging = false, sleepWhileCharging = false)
doAssert charging.takeSuspend(11_000 + LidDebounceMs)
charging.resumed(true, 12_000, 60_000)
charging.observe(true, 12_001, charging = true, sleepWhileCharging = false)
doAssert not charging.takeSuspend(20_000)
charging.observe(true, 21_000, charging = true, sleepWhileCharging = true)
doAssert charging.takeSuspend(21_000 + LidDebounceMs)

# A persistent wake source must not create an unbounded rapid retry loop.
var storm: LidPolicy
storm.observe(true, 0)
var now = LidDebounceMs
for attempt in 0 ..< LidFastWakeLimit:
  doAssert storm.takeSuspend(now)
  storm.resumed(true, now, 100)
  now += LidResumeDelayMs
  storm.observe(true, now)
doAssert storm.wakeStorm()
doAssert not storm.takeSuspend(now + 60_000)
storm.observe(false, now + 60_001)
storm.observe(true, now + 60_002)
doAssert storm.takeSuspend(now + 60_002 + LidDebounceMs)

# The kernel can reject a resuspend while resume-related wake events settle.
var busy: LidPolicy
busy.observe(true, 0)
var retryAt = LidDebounceMs
doAssert busy.takeSuspend(retryAt)
for attempt in 0 ..< LidBusyRetryLimit:
  doAssert busy.retryBusy(retryAt)
  let delay = LidBusyRetryMs shl attempt
  doAssert busy.waitMs(retryAt) == delay
  busy.observe(true, retryAt + delay - 1)
  doAssert not busy.takeSuspend(retryAt + delay - 1)
  retryAt += delay
  doAssert busy.takeSuspend(retryAt)
doAssert not busy.retryBusy(retryAt)
busy.observe(true, retryAt + 60_000)
doAssert not busy.takeSuspend(retryAt + 60_000)
busy.observe(false, retryAt + 60_001)
busy.observe(true, retryAt + 60_002)
doAssert busy.takeSuspend(retryAt + 60_002 + LidDebounceMs)
doAssert busy.retryBusy(retryAt + 60_003 + LidDebounceMs)
# Turning charging sleep off cancels an already scheduled busy retry.
busy.observe(true, retryAt + 60_004 + LidDebounceMs, charging = true, sleepWhileCharging = false)
doAssert not busy.takeSuspend(retryAt + 90_000)
doAssert not busy.retryBusy(retryAt + 90_000)

# Opening during firmware fallback restores the screen without a stale suspend.
var boot: LidPolicy
doAssert sp.suspendReady(15000)
doAssert not ds.suspendReady(15000)
boot.observe(true, 15000, ready = ds.suspendReady(15000))
doAssert not boot.takeSuspend(62000)
boot.observe(false, 62000, ready = ds.suspendReady(62000))
boot.observe(false, DsBootGuardMs, ready = ds.suspendReady(DsBootGuardMs))
doAssert not boot.takeSuspend(70000)
boot.observe(true, 71000, ready = ds.suspendReady(71000))
doAssert boot.takeSuspend(71000 + LidDebounceMs)

# Retain the slow retry rate after exhaustion, and cancel it on open or opt-out.
var recovery: LidPolicy
recovery.observe(true, 0)
var at = LidDebounceMs
for i in 0 ..< LidFastWakeLimit:
  doAssert recovery.takeSuspend(at)
  recovery.resumed(true, at, 50)
  at += LidResumeDelayMs
doAssert recovery.wakeStorm()
for i in 0 .. 1:
  recovery.coolDown(at)
  recovery.observe(true, at + 1000)
  doAssert not recovery.takeSuspend(at + LidCooldownMs - 1)
  at += LidCooldownMs
  doAssert recovery.takeSuspend(at)
  recovery.resumed(true, at, 50)
  doAssert recovery.wakeStorm()
recovery.coolDown(at)
recovery.observe(true, at + 1, charging = true, sleepWhileCharging = false)
doAssert not recovery.takeSuspend(at + LidCooldownMs)
recovery.observe(true, at + LidCooldownMs + 1)
doAssert recovery.takeSuspend(at + LidCooldownMs + 1 + LidDebounceMs)
recovery.coolDown(at + LidCooldownMs + 1000)
recovery.observe(false, at + LidCooldownMs + 2000)
doAssert recovery.waitMs(at + LidCooldownMs + 2000) == -1
