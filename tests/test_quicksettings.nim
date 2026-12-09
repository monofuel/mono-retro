import
  pixie,
  retro/[gamelibrary, libraryview, menuthemes, pattern, systeminfo]

let
  ui = newLibraryUi()
  index = LibraryIndex()
  paths = libraryPaths("/nonexistent-games", "/nonexistent-config")
doAssert ShowQuickSettings in SettingsActions
doAssert ShowQuickSettings in SignalSettingsActions
for theme in MenuTheme:
  for available in [false, true]:
    for enabled in [false, true]:
      let state = LibraryViewState(page: QuickSettingsPage, theme: theme,
        lidAvailable: available, sleepWhileCharging: enabled)
      doAssert state.selectedTarget().action == (if available: ToggleSleepCharging else: ShowSettings)
      for (width, height) in [(320, 240), (640, 480), (1024, 768)]:
        let layout = state.pageLayout(index, width, height)
        for item in layout.targets:
          let area = item.area
          doAssert area.x >= 0 and area.y >= 0
          doAssert area.x + area.width <= width and area.y + area.height <= height
          doAssert layout.hitTarget(vec2((area.x + area.width div 2).float32,
            (area.y + area.height div 2).float32)).action == item.action
        for details in [false, true]:
          let image = ui.renderLibrary(paths, index, state, PowerStatus(), width, height, details, @[])
          doAssert image.width == width and image.height == height
let state = LibraryViewState(page: QuickSettingsPage, theme: SignalTheme,
  lidAvailable: true, sleepWhileCharging: false)
let
  top = ui.renderLibrary(paths, index, state, PowerStatus(), 640, 480, true, @[])
  bottom = ui.renderLibrary(paths, index, state, PowerStatus(), 640, 480, false, @[])
  combined = newImage(640, 960)
combined.draw(top)
combined.draw(bottom, translate(vec2(0, 480)))
combined.writeFile("/tmp/anbernic-lid-settings-20261209/quick-settings-preview.png")
for theme in MenuTheme:
  var menu = LibraryViewState(page: SettingsPage, theme: theme)
  for step in 0 ..< 3: menu.moveSelection(index, 320, 240, 1, true)
  doAssert menu.selectedTarget().action == ShowQuickSettings
  var visible = false
  for item in menu.pageLayout(index, 320, 240).targets:
    if item.action == ShowQuickSettings: visible = true
  doAssert visible
