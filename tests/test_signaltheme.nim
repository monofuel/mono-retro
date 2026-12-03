import
  std/[os, tempfiles],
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
  for dimensions in [(320, 240), (640, 480), (1024, 768)]:
    for position in [0'f32, 0.6'f32, 5.5'f32, 13'f32]:
      var state = LibraryViewState(theme: SignalTheme, page: GamesPage,
        selected: min(13, position.int), transition: 1, clock: "22:15",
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
    state = LibraryViewState(theme: SignalTheme, page: GamesPage, selected: 5,
      transition: 1, clock: "22:15")
  red.fill(rgba(220, 65, 45, 255))
  blue.fill(rgba(30, 130, 210, 255))
  red.writeFile(root / "artwork/preview.png")
  index.games[5].cover = "artwork/preview.png"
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
  createDir("build")
  let pair = newImage(1024, 1544)
  pair.draw(topAfter)
  pair.draw(bottomAfter, translate(vec2(0, 776)))
  pair.writeFile("build/signal-dual-preview.png")

main()
