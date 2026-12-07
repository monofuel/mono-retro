# Lid-close suspend

`mono-retro-lid` is a small Linux service independent of the menu, player and
graphics backend. It listens to the real `SW_LID` switch without grabbing any
input devices. Closing for 750 ms requests kernel suspend; opening the lid
wakes through the board's GPIO wake source. Games and their memory remain in
RAM. This is not a save-state or a shutdown, and does not unmount the games card.

| Device | Sensor | Kernel request | Sleep mode |
| --- | --- | --- | --- |
| RG SP, source kernel | `gpio-keys-lid` | `freeze` | Suspend-to-idle |
| RG DS Plus, source kernel | `gpio-keys-hall` | `mem` | Deep suspend |

The service checks the exact board compatible string, advertised sleep modes,
selected deep mode on DS Plus, sensor identity/capability and enabled wake
source before starting. It does not enable itself on PCs or vendor-kernel
profiles. The H700 does not advertise deep suspend in our current boot chain;
its lighter mode still freezes applications and suspends devices.

Current switch state is read with `EVIOCGSW`, including after dropped input
events and resume. Fast close/open cancels the pending action. The kernel
`wakeup_count` handshake prevents a lid-open event racing suspend entry.
After resume or a failed request, an open lid must be observed before another
closure can request sleep, preventing repeated suspend loops. A file lock
prevents two daemon instances. Errors are logged rather than reported as
successful sleep. Idle operation blocks on input, without periodic polling.

Device PM callbacks run serially during the request (`pm_async=0`), then the
previous value is restored. The first DS Plus deep-sleep trial with parallel
callbacks returned a frozen menu; the serial-callback RTC trial completed.
The RG SP kernel already defaults to serial callbacks. The DS Plus DTB also
needs the overlay's hall-debounce wake fix when using source-built TF-A; mode
advertisement alone does not prove working lid wake.

No launcher restart, game termination, synthetic input, audio playback, Wi-Fi
reconfiguration, governor change or bootloader modification is involved.
The kernel drivers own screen, audio and radio suspend/resume. Charging and
wake sources retain the existing configuration. A power-button or other
enabled wake source can also wake the unit; closing the lid again after
opening rearms normal sleep.

## Build and install

Use the project's Nimby dependencies and shipped compiler settings:

```sh
nim c -o:build/mono-retro-lid src/lidpower.nim
nim r tests/test_lidpolicy.nim
nim r tests/test_lidpower.nim
```

For the ARM cross build, use the same compiler/sysroot and
`MONO_RETRO_TARGET=arm64` settings as the other handheld binaries. The helper
itself imports only Nim's standard library and `retro/lidpolicy`.

Install at `/usr/local/sbin/mono-retro-lid`. Monorig's
`tools/handheld_lid.nim rg-sp|rg-ds-plus` generates only this feature's OpenRC
service/configuration. It preserves existing launcher and application files.

Read-only inspection:

```sh
sudo /usr/local/sbin/mono-retro-lid --device:rg-sp --status
sudo rc-service mono-retro-lid status
sudo tail /var/log/mono-retro-lid.log
```

Use `--device:rg-ds-plus` on that board. The log should show suspend entry and
return, backed by the kernel's `PM: suspend entry` / `PM: suspend exit` records.
Status is read-only; it does not suspend the system.

Disable with `rc-service mono-retro-lid stop` and
`rc-update del mono-retro-lid default`. No kernel or card restoration is needed.
Initial device checks use a short RTC recovery alarm with no game/audio
automation. Physical close/open, both displays, game/controller continuity,
speaker and Bluetooth recovery require actual device qualification. Sleep
current and long-duration battery drain are separate measurements.
