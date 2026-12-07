# RG SP with the source-built kernel

The `rg-sp-rocknix` device profile is separate from the accepted vendor-kernel
`rg-sp` profile. Detection requires both `anbernic,rg-sp` and the H700 Gamepad
input device, so another H700 board is not identified merely by its SoC.

It uses one DRM/KMS display and the modern `battery` supply. On the tested
kernel, the connector is named `DSI-1` despite the panel's parallel RGB/DPI
pixel connection. The KMS card
is selected from the configured connected output, independently of GPU probe
order. Ambiguous or absent outputs produce an error; explicit device paths
used by other profiles retain their behaviour. This needs libdrm, not an X11
server or Wayland compositor.

Button codes come from the pinned ROCKNIX RG SP device tree. Hardware Test
retains raw codes. The app-side Paddy adapter normalizes H700's X/Y assignment
for the Nintendo button legends, without changing Paddy or applying filtering.
The profile uses the `Codec` ALSA card and its `DAC` volume control, with
`gpio-keys-volume` providing the volume buttons. Monorig supplies a separate
`mono_retro_rg_sp_rocknix` PCM that temporarily enables the DAC, line-out and
speaker switches while leaving DAC volume adjustable. Point the board's
`/etc/mono-retro/alsoft.conf` at that PCM before running audio applications;
retain its vendor configuration in the rollback backup. The fixed line-out
level is 24/31, matching the prior vendor route's baseline. Headless fixtures
cover profile selection; physical mappings, display orientation and audio
still require qualification on the device.

Use `--device:rg-sp-rocknix` for an explicit selection. The launcher, tester and
player need `fbdev,drm` backends if the same binaries must support the preserved
vendor-kernel rollback. See the
[boot integration procedure](../../monobake/docs/rg-sp-rocknix-activation.md).
