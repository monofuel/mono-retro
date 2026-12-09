.PHONY: check test test-audio build arm64
check:
	nim check src/librarycli.nim
	nim check tests/test_gamelibrary.nim
	nim check tests/test_rommclient.nim
	nim check tests/test_libraryview.nim
	nim check src/lidpower.nim
	nim check tests/test_lidpolicy.nim
	nim check tests/test_lidpower.nim
	nim check tests/test_lidsettings.nim
	nim check tests/test_quicksettings.nim
	nim check tests/test_signaltheme.nim
	nim check tests/test_power_sources.nim
	nim check tests/test_desktop_power.nim
	nim check tests/test_power_cli.nim
	nim check tests/test_display_repaint.nim
	nim check tests/test_touchkeyboard.nim
	nim check tests/test_wifi.nim
	nim check src/wificli.nim
	nim check src/bluetoothcli.nim
	nim check tests/test_bluetooth.nim
	nim check tests/test_bluetooth_worker.nim
	nim check tests/test_bluetooth_view.nim
	nim check tests/test_playerinput.nim
	nim check tests/test_audioroute.nim
	nim check tests/test_playeraudio_route.nim
	nim check examples/touchkeyboard_demo.nim
	nim check src/retro/systemvolume.nim
	nim check src/retro/playerslots.nim
	nim check tests/test_pausemenu.nim
	nim check tools/benchmark_core.nim
	nim check tests/test_benchmark_core.nim
	nim check tests/test_shipping_profile.nim
	nim check src/hwtest.nim
	nim check src/launcher.nim
	nim check src/player.nim
	nim check src/ra_auth.nim
	nim check tests/test_hardware.nim
	nim check tests/test_gamepad.nim
	nim check tests/test_audio_stream.nim
	nim check tests/test_launcher.nim
	nim check tests/test_player.nim
	nim check tests/test_playercore.nim
	nim check tests/test_playeraudio.nim
	nim check tests/test_playermicrophone.nim
	nim check tests/test_hardwareaudio.nim
	nim check tests/test_playerds.nim
	nim check tests/test_playerstate.nim
	nim check tests/test_playerworker.nim
	nim check tests/test_playercapture.nim
	nim check tests/test_captureworker.nim
	nim check tests/test_playergpu.nim
	nim check tests/test_playerpixels.nim
	nim check tests/test_playerxbgr.nim
	nim check tools/prepare_lost_in_blue.nim
test:
	mkdir -p build
	nim r -o:build/test-gamelibrary tests/test_gamelibrary.nim
	nim r -o:build/test-rommclient tests/test_rommclient.nim
	nim r -o:build/test-libraryview tests/test_libraryview.nim
	nim r -o:build/test-lidpolicy tests/test_lidpolicy.nim
	nim r -o:build/test-lidpower tests/test_lidpower.nim
	nim r -o:build/test-lidsettings tests/test_lidsettings.nim
	nim r -o:build/test-quicksettings tests/test_quicksettings.nim
	nim r -o:build/test-signaltheme tests/test_signaltheme.nim
	nim r -o:build/test-touchkeyboard tests/test_touchkeyboard.nim
	nim r -o:build/test-wifi tests/test_wifi.nim
	nim r -o:build/test-bluetooth tests/test_bluetooth.nim
	nim r -o:build/test-bluetooth-worker tests/test_bluetooth_worker.nim
	nim r -o:build/test-bluetooth-view tests/test_bluetooth_view.nim
	nim r -o:build/test-playerinput tests/test_playerinput.nim
	nim r -o:build/test-audioroute tests/test_audioroute.nim
	nim r -o:build/test-shipping-profile tests/test_shipping_profile.nim
	nim r tests/test_hardware.nim
	nim r tests/test_gamepad.nim
	nim r tests/test_launcher.nim
	nim r -o:build/test-power-sources tests/test_power_sources.nim
	nim r -o:build/test-desktop-power tests/test_desktop_power.nim
	nim r -o:build/test-player tests/test_player.nim
	nim r -o:build/test-systemvolume tests/test_systemvolume.nim
	nim r -o:build/test-playerslots tests/test_playerslots.nim
	nim r -o:build/test-pausemenu tests/test_pausemenu.nim
test-audio:
	mkdir -p build
	nim r tests/test_audio_stream.nim
	ALSOFT_DRIVERS=null nim r -o:build/test-hardwareaudio tests/test_hardwareaudio.nim
	ALSOFT_DRIVERS=null nim r -o:build/test-playeraudio-route tests/test_playeraudio_route.nim
build:
	mkdir -p build
	nim c -o:build/hwtest src/hwtest.nim
arm64:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=fbdev,drm nim c -o:build/hwtest-arm64 src/hwtest.nim

.PHONY: desktop rg-sp rg-ds-plus handhelds combined combined-arm64
desktop:
	mkdir -p build
	MONO_RETRO_BACKENDS=x11 nim c -o:build/hwtest-desktop src/hwtest.nim
rg-sp:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=fbdev nim c -o:build/hwtest-rg-sp src/hwtest.nim
rg-ds-plus:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=drm nim c -o:build/hwtest-rg-ds-plus src/hwtest.nim
handhelds:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=fbdev,drm nim c -o:build/hwtest-handhelds src/hwtest.nim
combined:
	mkdir -p build
	MONO_RETRO_BACKENDS=x11,fbdev,drm nim c -o:build/hwtest-combined src/hwtest.nim
combined-arm64:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=x11,fbdev,drm nim c -o:build/hwtest-combined-arm64 src/hwtest.nim

.PHONY: launcher-desktop launcher-handhelds library-desktop library-handhelds test-library-x11
library-desktop:
	mkdir -p build
	nim c -o:build/mono-retro-library src/librarycli.nim
library-handhelds:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 nim c -o:build/mono-retro-library-arm64 src/librarycli.nim
launcher-desktop: desktop library-desktop
	nim c -o:build/mono-retro-wifi src/wificli.nim
	nim c -o:build/mono-retro-bluetooth src/bluetoothcli.nim
	MONO_RETRO_BACKENDS=x11 nim c -o:build/mono-retro src/launcher.nim
	cp build/hwtest-desktop build/mono-retro-hwtest
launcher-handhelds: handhelds library-handhelds
	MONO_RETRO_TARGET=arm64 nim c -o:build/mono-retro-wifi-arm64 src/wificli.nim
	MONO_RETRO_TARGET=arm64 nim c -o:build/mono-retro-bluetooth-arm64 src/bluetoothcli.nim
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=fbdev,drm nim c -o:build/mono-retro-arm64 src/launcher.nim
	cp build/hwtest-handhelds build/mono-retro-hwtest-arm64

.PHONY: test-launcher-x11
test-launcher-x11: launcher-desktop
	nim r tests/integration_launcher_x11.nim

.PHONY: test-power-cli
test-power-cli: launcher-desktop
	nim r -o:build/test-power-cli tests/test_power_cli.nim build/mono-retro

.PHONY: test-display-repaint
test-display-repaint:
	mkdir -p build
	nim r -o:build/test-display-repaint tests/test_display_repaint.nim

test-library-x11: launcher-desktop
	nim r tests/integration_library_x11.nim

.PHONY: test-bluetooth-bus test-bluetooth-x11
test-bluetooth-bus:
	mkdir -p build
	nim r -o:build/test-bluetooth-bus tests/test_bluetooth_bus.nim
test-bluetooth-x11: launcher-desktop
	nim r -o:build/integration-bluetooth-x11 tests/integration_bluetooth_x11.nim

.PHONY: player-desktop player-rg-sp player-rg-ds-plus player-fixtures test-player test-player-x11
player-desktop:
	mkdir -p build
	MONO_RETRO_BACKENDS=x11 nim c -o:build/mono-retro-player src/player.nim
player-rg-sp:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=fbdev nim c -o:build/mono-retro-player-rg-sp src/player.nim
player-rg-ds-plus:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=drm nim c -o:build/mono-retro-player-rg-ds-plus src/player.nim

.PHONY: benchmark-core benchmark-core-arm64 player-timings-rg-ds-plus player-walking-rg-ds-plus
benchmark-core:
	mkdir -p build
	nim c -o:build/benchmark-core tools/benchmark_core.nim
benchmark-core-arm64:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 nim c -o:build/benchmark-core-arm64 tools/benchmark_core.nim
player-timings-rg-ds-plus:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=drm nim c -d:playerTimings -o:build/player-timings-rg-ds-plus src/player.nim
player-walking-rg-ds-plus:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 MONO_RETRO_BACKENDS=drm nim c -d:playerTimings -d:playerWalkBenchmark -o:build/player-walking-rg-ds-plus src/player.nim

player-fixtures:
	mkdir -p build
	$(CC) -std=c11 -Wall -Wextra -Werror -shared -fPIC tests/fixtures/player_core.c -o build/player-fixture.so
	$(CC) -std=c11 -Wall -Wextra -Werror -shared -fPIC -DFULLPATH tests/fixtures/player_core.c -o build/player-fullpath.so
	$(CC) -std=c11 -Wall -Wextra -Werror -shared -fPIC -DOMIT_RUN tests/fixtures/player_core.c -o build/player-missing.so
	$(CC) -std=c11 -Wall -Wextra -Werror -shared -fPIC -DRA_FIXTURE tests/fixtures/player_core.c -o build/player-ra-fixture.so
test-player: player-fixtures prepare-lost-in-blue-tool benchmark-core
	nim r -o:build/test-benchmark-core tests/test_benchmark_core.nim
	nim r -o:build/test-playerslotworker tests/test_playerslotworker.nim
	nim r -o:build/test-player tests/test_player.nim
	nim r -o:build/test-playercore tests/test_playercore.nim
	ALSOFT_DRIVERS=null nim r -o:build/test-playeraudio tests/test_playeraudio.nim
	nim r -o:build/test-playermicrophone tests/test_playermicrophone.nim
	nim r -o:build/test-playerds tests/test_playerds.nim
	nim r -o:build/test-earthbound-viewport tests/test_earthbound_viewport.nim
	nim r -o:build/test-playerstate tests/test_playerstate.nim
	nim r -o:build/test-playerworker tests/test_playerworker.nim
	nim r -o:build/test-playercapture tests/test_playercapture.nim
	nim r -o:build/test-captureworker tests/test_captureworker.nim
	nim r -o:build/test-playergpu tests/test_playergpu.nim
	nim r -o:build/test-playerpixels tests/test_playerpixels.nim
	nim r -o:build/test-playerxbgr tests/test_playerxbgr.nim
	$(MAKE) test-achievements
	nim r -o:build/test-prepare-lost-in-blue tests/test_prepare_lost_in_blue.nim
test-player-x11: player-desktop player-fixtures
	nim r -o:build/integration-player-x11 tests/integration_player_x11.nim

.PHONY: ra-cli ra-cli-arm64 test-achievements
ra-cli:
	mkdir -p build
	nim c -o:build/mono-retro-ra src/ra_auth.nim
ra-cli-arm64:
	mkdir -p build
	MONO_RETRO_TARGET=arm64 nim c -o:build/mono-retro-ra-arm64 src/ra_auth.nim
test-achievements: player-fixtures
	nim r -o:build/test-ra-config tests/test_ra_config.nim
	nim r -d:raTesting -o:build/test-ra-client tests/test_ra_client.nim
	nim r -d:raTesting -o:build/test-ra-worker tests/test_ra_worker.nim
	nim r -o:build/test-playeroverlay tests/test_playeroverlay.nim

DS_LAYOUT ?= combined
LOST_IN_BLUE_SOURCE ?= $(HOME)/Documents/Arcade/cartridge-dumps/DS/Lost in Blue
LOST_IN_BLUE_WORK = build/player-test/melonds-lost-in-blue
MELONDS_CORE = build/cores/melondsds-package/lib/retroarch/cores/melondsds_libretro.so
MELONDSDS_REV = 33c48260402865ef77667487528efd5ca7ce1233
MELONDSDS_SOURCE = build/sources/melondsds-1.2.0
MELONDSDS_ARM64 = build/cores/melondsds-arm64
CORE_JOBS ?= 8

.PHONY: core-melondsds-rg-ds-plus
core-melondsds-rg-ds-plus:
	mkdir -p build/sources
	test -d $(MELONDSDS_SOURCE)/.git || git clone --no-checkout https://github.com/JesseTG/melonds-ds.git $(MELONDSDS_SOURCE)
	git -C $(MELONDSDS_SOURCE) checkout --detach $(MELONDSDS_REV)
	git -C $(MELONDSDS_SOURCE) diff --exit-code HEAD --
	NIX_DONT_SET_RPATH=1 NIX_DONT_SET_RPATH_aarch64_unknown_linux_gnu=1 cmake \
	  -C $(CURDIR)/tools/melondsds-revisions.cmake \
	  -S $(MELONDSDS_SOURCE) -B $(MELONDSDS_ARM64) \
	  -DCMAKE_TOOLCHAIN_FILE=$(CURDIR)/tools/melondsds-arm64.cmake \
	  -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
	  -DFETCHCONTENT_UPDATES_DISCONNECTED=ON \
	  -DENABLE_OPENGL=OFF -DENABLE_JIT=ON -DENABLE_THREADED_RENDERER=ON \
	  -DENABLE_LTO_RELEASE=OFF -DBUILD_TESTING=OFF
	NIX_DONT_SET_RPATH=1 NIX_DONT_SET_RPATH_aarch64_unknown_linux_gnu=1 cmake \
	  --build $(MELONDSDS_ARM64) --target melondsds_libretro --parallel $(CORE_JOBS)
	@set -e; for source in $(MELONDSDS_SOURCE) $(MELONDSDS_ARM64)/_deps/*-src; do \
	  printf '%s ' "$$(basename "$$source")"; git -C "$$source" rev-parse HEAD; \
	done > $(MELONDSDS_ARM64)/SOURCES.txt

.PHONY: core-melondsds prepare-lost-in-blue-tool setup-lost-in-blue play-lost-in-blue
core-melondsds:
	mkdir -p build/cores
	nix-build '<nixpkgs>' -A libretro.melondsds --out-link build/cores/melondsds-package
prepare-lost-in-blue-tool:
	mkdir -p build
	nim c -o:build/prepare-lost-in-blue tools/prepare_lost_in_blue.nim
setup-lost-in-blue: core-melondsds prepare-lost-in-blue-tool
	build/prepare-lost-in-blue "$(LOST_IN_BLUE_SOURCE)" $(LOST_IN_BLUE_WORK)
play-lost-in-blue: player-desktop setup-lost-in-blue
	build/mono-retro-player --core:$(MELONDS_CORE) \
	  --rom:$(LOST_IN_BLUE_WORK)/LOST_IN_BLUE_ASKEA4_00.nds \
	  --save-dir:$(LOST_IN_BLUE_WORK)/saves --ds-layout:$(DS_LAYOUT)
