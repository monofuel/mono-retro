# RG SP with the source-built kernel

The `rg-sp-rocknix` device profile is separate from the accepted vendor-kernel
`rg-sp` profile. Detection requires both `anbernic,rg-sp` and the H700 Gamepad
input device, so another H700 board is not identified merely by its SoC.

It uses one DRM/KMS DPI display and the modern `battery` supply. The KMS card
is selected from the configured connected output, independently of GPU probe
order. Ambiguous or absent outputs produce an error; explicit device paths
used by other profiles retain their behaviour. This needs libdrm, not an X11
server or Wayland compositor.

Button codes come from the pinned ROCKNIX RG SP device tree. Hardware Test
retains raw codes. The app-side Paddy adapter normalizes H700's X/Y assignment
for the Nintendo button legends, without changing Paddy or applying filtering.
The firmware/profile branch is covered by headless fixtures; physical mappings,
display orientation and audio still require qualification on the device.

Use `--device:rg-sp-rocknix` for an explicit selection. The launcher, tester and
player need `fbdev,drm` backends if the same binaries must support the preserved
vendor-kernel rollback. See the
[boot integration procedure](../../monobake/docs/rg-sp-rocknix-activation.md).
