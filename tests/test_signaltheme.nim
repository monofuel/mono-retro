import
  std/[os, strutils, tempfiles, unicode],
  pixie,
  retro/[gamelibrary, libraryview, menuthemes, signaltheme, systeminfo]

proc main() =
  ## Exercise interruption, idle settling, moving touch geometry and artwork separation.
  var motion: SignalMotion
  doAssert motion.advance(0, 0, 0)
  doAssert not motion.advance(0, 0, 0.016)
  doAssert motion.advance(7, 3, 0.016)
  doAssert motion.row > 0 and motion.row < 7
  let before = motion.row
  doAssert motion.advance(1, 1, 0.016)
  doAssert abs(motion.row - before) < 1
  for frame in 0 ..< 100: discard motion.advance(1, 1, 0.016)
  doAssert motion.row == 1 and motion.tab == 1
  doAssert not motion.advance(1, 1, 0.016)
  var circular: SignalMotion
  discard circular.advance(0, 5, 0, 6)
  discard circular.advance(0, 0, 0.016, 6)
  doAssert circular.tab > 5 and circular.tab < 6
  for frame in 0 ..< 100: discard circular.advance(0, 0, 0.016, 6)
  doAssert circular.tab == 6
  doAssert not circular.advance(0, 0, 0.016, 6)
  discard circular.advance(0, 5, 0.016, 6)
  doAssert circular.tab < 6 and circular.tab > 5
  doAssert circularTarget(0, 5, 6) == -1
  let
    root = createTempDir("mono-retro-signal-test-", "")
    paths = libraryPaths(root, root / "library.json")
    ui = newLibraryUi()
    power = PowerStatus(selected: "battery", batteries: @[
      BatteryReading(name: "battery", percent: 82, status: "Discharging")])
  defer: removeDir(root)
  createDir(root / "artwork")
  var index: LibraryIndex
  for number in 0 ..< 14:
    index.games.add LibraryGame(hash: $number, title: "Station " & $number,
      platform: "snes", core: "fixture", summary: "An original synthetic preview.")
  let categories = LibraryIndex(games: @[
    LibraryGame(hash: "ds", platform: "nds", lastPlayed: 1),
    LibraryGame(hash: "gba", platform: "gba"),
    LibraryGame(hash: "app", platform: "app")])
  doAssert categories.filters(SignalTheme) == @["Recent", "Apps", "DS", "GBA", "Settings"]
  doAssert categories.visibleGames(1, SignalTheme)[0].hash == "app"
  doAssert categories.visibleGames(2, SignalTheme)[0].hash == "ds"
  doAssert categories.visibleGames(4, SignalTheme).len == 0
  doAssert categories.filters()[0] == "All"
  doAssert signalRows(1024, 768, 30, 14).len >= 8
  let blurb = signalLines("An original synthetic description with enough words to extend beyond two lines.", 200, 20, 2)
  doAssert blurb.len == 2 and blurb[^1].endsWith("…")
  for line in signalLines("café café café café café café café", 100, 20, 2):
    doAssert line.validateUtf8() == -1
  for dimensions in [(320, 240), (640, 480), (1024, 768)]:
    let tray = signalTrayGeometry(dimensions[0], dimensions[1])
    doAssert tray.romm.x + tray.romm.width < tray.wifi.x
    doAssert tray.wifi.x + tray.wifi.width < tray.bluetooth.x
    doAssert tray.bluetooth.x + tray.bluetooth.width < tray.battery.x
    doAssert tray.battery.x + tray.battery.width <= dimensions[0]
  for dimensions in [(320, 240), (640, 480), (1024, 768)]:
    for position in [0'f32, 0.6'f32, 5.5'f32, 13'f32]:
      var state = LibraryViewState(theme: SignalTheme, page: GamesPage,
        selected: min(13, position.int), filter: 2, transition: 1, clock: "22:15",
        signal: SignalMotion(initialized: true, row: position, tab: 1.5))
      let layout = state.pageLayout(index, dimensions[0], dimensions[1])
      for row in signalRows(dimensions[0], dimensions[1], index.games.len, position):
        let item = layout.hitTarget(vec2((row.area.x + row.area.width div 2).float32,
          (row.area.y + row.area.height div 2).float32))
        doAssert item.action == SelectGame and item.index == row.index
        doAssert row.area.y >= signalGeometry(dimensions[0], dimensions[1]).list.y
      for item in layout.targets:
        doAssert item.area.x >= 0 and item.area.y >= 0
        doAssert item.area.x + item.area.width <= dimensions[0]
        doAssert item.area.y + item.area.height <= dimensions[1]
      discard ui.renderLibrary(paths, index, state, power, dimensions[0], dimensions[1], false, @[])
      discard ui.renderLibrary(paths, index, state, power, dimensions[0], dimensions[1], true, @[])
  let
    red = newImage(160, 210)
    blue = newImage(160, 210)
    state = LibraryViewState(theme: SignalTheme, page: GamesPage, selected: 5, filter: 2,
      transition: 1, clock: "22:15", romm: RommSynced, rommCount: 14)
  red.fill(rgba(220, 65, 45, 255))
  blue.fill(rgba(30, 130, 210, 255))
  red.writeFile(root / "artwork/preview.png")
  index.games[5].cover = "artwork/preview.png"
  index.games[5].summary = "An original synthetic preview of a small handcrafted world. " &
    "Explore its streets, meet its residents and find your own route."
  let
    bottomBefore = ui.renderLibrary(paths, index, state, power, 1024, 768, false, @[])
    topBefore = ui.renderLibrary(paths, index, state, power, 1024, 768, true, @[])
  blue.writeFile(root / "artwork/preview.png")
  ui.clearCovers()
  let
    bottomAfter = ui.renderLibrary(paths, index, state, power, 1024, 768, false, @[])
    topAfter = ui.renderLibrary(paths, index, state, power, 1024, 768, true, @[])
  doAssert bottomBefore.data == bottomAfter.data
  doAssert topBefore.data != topAfter.data
  var info = state
  info.page = GamePage
  let infoBefore = ui.renderLibrary(paths, index, info, power, 1024, 768, true, @[])
  index.games[5].summary.add " A further description is available in the full Info view."
  doAssert ui.renderLibrary(paths, index, state, power, 1024, 768, true, @[]).data == topAfter.data
  doAssert ui.renderLibrary(paths, index, info, power, 1024, 768, true, @[]).data != infoBefore.data
  var ready = state
  ready.message = "Ready"
  doAssert ui.renderLibrary(paths, index, ready, power, 1024, 768, false, @[]).data == bottomAfter.data
  doAssert ui.renderLibrary(paths, index, ready, power, 1024, 768, true, @[]).data == topAfter.data
  ready.romm = RommSyncing
  doAssert ui.renderLibrary(paths, index, ready, power, 1024, 768, true, @[]).data != topAfter.data
  let actions = signalActions(1024, 768)
  doAssert state.pageLayout(index, 1024, 768).hitTarget(vec2(
    (actions[1].x + actions[1].width div 2).float32, (actions[1].y + 26).float32)).action == ShowGameInfo
  var settings = LibraryViewState(theme: SignalTheme, page: SettingsPage, setting: 1)
  doAssert settings.selectedTarget().action == ShowBluetooth
  createDir("build")
  let pair = newImage(1024, 1544)
  pair.draw(topAfter)
  pair.draw(bottomAfter, translate(vec2(0, 776)))
  pair.writeFile("build/signal-dual-preview.png")

main()
