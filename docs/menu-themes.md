# Menu themes

Open **Menu → Appearance** to try another style. Use the D-pad, arrows or
shoulder buttons to browse previews; touch or click a style name to select it.
**A / Enter / Apply** saves your choice. **B / Escape / Cancel** leaves the
current style unchanged.

![Library, Showcase, Pocket and Workbench with a synthetic game library](images/menu-themes.png)

| Style | Home screen | On two screens |
| --- | --- | --- |
| Library | Cover grid with filters. | Game details above, touch library below. |
| Showcase | Selected-game artwork and a strip of neighboring covers. | Artwork and details above, browsing below. |
| Pocket | Bright cards, cartridge icons and selectable filter tabs. | Details above, touch cards and tabs below. |
| Workbench | Large buttons for Hardware Test, System Info, Games and sync tools. | Device status above, tools below. |
| Signal | Animated text library with an overflowing system strip. | Status/artwork above, text-only touch navigation below. |

The preview uses your current library. It cannot launch anything or change a
save. Applying a style keeps the selected game, filter, favourites and any
running sync operation. Workbench opens its dashboard; its Games button returns
to the same library. Every style includes the Menu and Appearance options.

Library is the default until you apply another style. The choice lives in
`$XDG_CONFIG_HOME/mono-retro/menu.json`, or `~/.config/mono-retro/menu.json` when
that variable is unset, under the user running the launcher. It stays on the
OS card when the games card moves between devices. This file is separate from
library configuration and RomM credentials.

For a temporary comparison on a desktop or handheld:

```sh
build/mono-retro --library:/path/to/games --config:/path/to/library.json --theme:showcase
```

The override does not rewrite preferences. Choosing Apply still saves the
previewed style. The standalone diagnostic launcher without `--library` retains
its original interface and command-line overrides.

## Developing a style

Themes are compiled Nim code using the existing Windy, Pixie and Paddy stack.
Their layout supplies the geometry used for drawing, pointer targets and
controller navigation. Shared application actions own game launching, RomM,
saves, hardware handoff and power confirmations; a style changes their
presentation rather than reimplementing those operations.

Artwork is cached with bounded dimensions and entry count. Selection uses a
short transition; an idle menu does not animate continuously. The RG SP uses
the same rendering path as the other themes without needing GPU-only effects.

`tests/test_libraryview.nim` produces single-screen, paired-screen and gallery
previews in `build/` using synthetic covers. It checks layouts and input targets
at small desktop and handheld sizes. The isolated X11 integration test also
switches styles, exercises Apply/cancel and launches a fixture player after each
switch. No game or audio is required for these tests.

Further ideas, including motion, richer artwork and additional customization,
remain in [the styling brainstorm](menu-styling.md).

## Signal

Signal gives the DS Plus a dedicated information screen above a text-only
library. It uses a dark blue palette, thin rules and licensed DejaVu Sans Mono.
The selected title grows into focus; categories and game rows slide with faded,
clipped neighbours. Both ends of the circular system strip show adjacent tabs.
Touch geometry follows the moving content, and reversing direction retargets
motion immediately. Animation stops once selection settles.

Use Up/Down for titles, Left/Right or L/R for systems, A to open and X for details.
The strip contains Recent, Apps, available systems (DS, GBA and so on), and
Settings. Settings opens Wi-Fi, Bluetooth, Appearance, System Info, sync, tools
and the existing reboot/shutdown confirmations. Touch a title to select it and the
bottom-left Open action to launch; swipe vertically to browse or horizontally
to change systems. All existing themes remain selectable through Appearance.
On one screen Signal shows the text library, with game artwork/details on X.
While browsing, larger artwork and a vertically centered title/system block
share the top hero. A two-line blurb ends with an ellipsis when shortened;
X / Info shows the longer synopsis within the available screen space.

The centered list fits eight full rows at DS Plus resolution, with overflow
fading at either edge. Categories loop through the nearest repeated position,
including across Settings/Recent, rather than sliding back across every tab.
Larger A/X badges share their rectangles with the touch actions. Ordinary
"Ready" text is omitted; errors remain visible.

The larger information screen includes a dedicated RomM sync indicator,
Wi-Fi/Bluetooth icons, battery level/charge flow and local time. Sync state
comes from actual worker results, with separate unlinked, waiting, syncing,
synced, offline, error and save-conflict states. The count is locally indexed
RomM titles, excluding application cards and virtual launch variants. Unknown
states remain unknown; the theme does not invent a sync result or release year.
Artwork comes from the existing local/RomM cache; no game art is bundled.
System/network information is cached between animation frames.
