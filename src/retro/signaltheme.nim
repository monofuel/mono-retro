import
  std/[math, strutils, unicode, wordwrap],
  chroma, pixie,
  ./[launcherui, pattern, systeminfo]

type
  SignalMotion* = object
    row*, tab*: float32
    initialized*: bool
  SignalRow* = object
    index*, top*: int
    area*: UiRect
    focus*: float32
  SignalTab* = object
    index*, slot*: int
    area*: UiRect
  SignalGeometry* = object
    tabs*, list*, footer*: UiRect
    step*, anchor*: float32
  SignalUi* = ref object
    font: Font
    details: Image
    detailsCover: Image
    detailsKey: string
  RommTrayState* = enum
    RommUnlinked, RommWaiting, RommSyncing, RommSynced, RommFailed, RommOffline, RommAttention
  SignalTray* = object
    romm*: RommTrayState
    count*: int
    wifi*, bluetooth*: int
    clock*: string
  SignalTrayGeometry* = object
    romm*, wifi*, bluetooth*, battery*, clock*: UiRect
    height*: int
    size*: float32

const
  SignalBackground* = 0x091c2b'u32
  SignalSurface = 0x102839'u32
  SignalInk = 0xeaf4ff'u32
  SignalMuted = 0x93b2cc'u32
  SignalAccent = 0xa6d3fa'u32
  SignalLine = 0x395973'u32
  SignalFont = staticRead("../../assets/DejaVuSansMono.ttf")
  MotionRate = 18'f32
  MotionEpsilon = 0.002'f32

proc newSignalUi*(): SignalUi =
  ## Keep the licensed monospace font independent of other themes.
  SignalUi(font: newFont(parseTtf(SignalFont)))

proc circularTarget*(position: float32, tab, count: int): float32 =
  ## Continue across the nearest copy of a circular tab instead of scrolling back.
  if count <= 0: return tab.float32
  tab.float32 + round((position - tab.float32) / count.float32) * count.float32

proc advance*(motion: var SignalMotion, row, tab: int, seconds: float32, tabs = 0): bool =
  ## Retarget immediately and stop drawing when both offsets have settled.
  if not motion.initialized:
    motion = SignalMotion(row: row.float32, tab: tab.float32, initialized: true)
    return true
  let
    blend = 1 - exp(-MotionRate * clamp(seconds, 0'f32, 0.1'f32))
    previous = motion
    target = circularTarget(motion.tab, tab, tabs)
  motion.row += (row.float32 - motion.row) * blend
  motion.tab += (target - motion.tab) * blend
  if abs(motion.row - row.float32) < MotionEpsilon: motion.row = row.float32
  if abs(motion.tab - target) < MotionEpsilon: motion.tab = target
  motion != previous

proc signalGeometry*(width, height: int): SignalGeometry =
  ## Scale the composition for 4:3 handhelds and smaller desktop windows.
  let
    margin = max(12, width div 8)
    tabHeight = clamp(height div 8, 44, 88)
    footerHeight = 76
  result.tabs = UiRect(x: 0, y: 0, width: width, height: tabHeight)
  result.list = UiRect(x: margin, y: tabHeight + 18, width: width - margin * 2,
    height: max(1, height - tabHeight - footerHeight - 32))
  result.footer = UiRect(x: max(12, width div 24), y: height - footerHeight,
    width: width - max(12, width div 24) * 2, height: footerHeight)
  result.step = clamp(result.list.height.float32 / 8, 28'f32, 64'f32)
  result.anchor = result.list.y.float32 + (result.list.height.float32 - result.step) / 2

proc signalScroll*(geometry: SignalGeometry, count: int, position: float32): float32 =
  ## Fill the list at either end and keep the selected row central while scrolling.
  let visible = max(1, int(geometry.list.height.float32 / geometry.step))
  clamp(position - (visible - 1).float32 / 2, 0'f32, max(0, count - visible).float32)

proc signalActions*(width, height: int): array[2, UiRect] =
  ## Keep large controller hints and their touch actions in identical rectangles.
  let margin = max(12, width div 24)
  let half = (width - margin * 2 - 20) div 2
  [UiRect(x: margin, y: height - 68, width: half, height: 52),
    UiRect(x: margin + half + 20, y: height - 68, width: half, height: 52)]

proc signalRows*(width, height, count: int, position: float32): seq[SignalRow] =
  ## Return only visible, clipped rows for both painting and touch targets.
  let
    geometry = signalGeometry(width, height)
    scroll = geometry.signalScroll(count, position)
    visible = max(1, int(geometry.list.height.float32 / geometry.step))
  for index in max(0, int(floor(scroll))) ..< min(count, int(ceil(scroll)) + visible + 1):
    let
      top = geometry.list.y + int((index.float32 - scroll) * geometry.step)
      bottom = min(top + geometry.step.int, geometry.list.y + geometry.list.height)
      clippedTop = max(top, geometry.list.y)
    if bottom > clippedTop:
      result.add SignalRow(index: index, top: top, focus: max(0'f32, 1 - abs(index.float32 - position)),
        area: UiRect(x: geometry.list.x, y: clippedTop,
          width: geometry.list.width, height: bottom - clippedTop))

proc tabRect*(width, height, index: int, position: float32): UiRect =
  ## Keep overflowing categories visible at the edges of the touch strip.
  let
    geometry = signalGeometry(width, height)
    step = clamp(width.float32 / 3.7'f32, 105'f32, 235'f32)
    left = int((width.float32 - step) / 2 + (index.float32 - position) * step)
    right = min(width, left + step.int)
  UiRect(x: max(0, left), y: 0, width: max(0, right - max(0, left)), height: geometry.tabs.height)

proc signalTabs*(width, height, count: int, position: float32): seq[SignalTab] =
  ## Repeat the circular category strip so both edges expose neighbouring systems.
  if count == 0: return
  for slot in int(floor(position)) - 3 .. int(ceil(position)) + 5:
    let area = tabRect(width, height, slot, position)
    if area.width > 12:
      result.add SignalTab(index: ((slot mod count) + count) mod count, slot: slot, area: area)

proc ink(value: uint32, alpha = 1'f32): chroma.Color =
  ## Convert the shared RGB notation to a Pixie text colour.
  color(float32(value shr 16 and 255) / 255, float32(value shr 8 and 255) / 255,
    float32(value and 255) / 255, alpha)

proc label(ui: SignalUi, image: Image, text: string, x, y: int, size: float32,
    tint = SignalInk, alpha = 1'f32) =
  ## Draw one shaped label using the theme's monospace typeface.
  ui.font.size = size
  ui.font.paint.color = ink(tint, alpha)
  image.fillText(ui.font.typeset(text), translate(vec2(x.float32, y.float32)))

proc clippedText(text: string, width: int, size: float32): string =
  ## Truncate at Unicode boundaries before a label reaches the screen edge.
  let
    runes = text.toRunes()
    count = max(1, int(width.float32 / (size * 0.61'f32)))
  if runes.len <= count: text else: $runes[0 ..< max(0, count - 1)] & "…"

proc signalLines*(text: string, width: int, size: float32, limit: int): seq[string] =
  ## Bound hero copy by visible lines without splitting UTF-8 characters.
  if text.len == 0 or limit <= 0: return
  let
    columns = max(1, int(width.float32 / (size * 0.61'f32)))
    lines = unicode.splitWhitespace(text).join(" ").wrapWords(columns, splitLongWords = false).splitLines()
  for line in lines:
    if result.len == limit: break
    result.add line.clippedText(width, size)
  if lines.len > result.len:
    result[^1] = result[^1].clippedText(max(1, width - int(size * 0.61'f32)), size) & "…"

proc fadeEdges(image: Image, area: UiRect, horizontal: bool, pixels: int,
    first = true, last = true) =
  ## Fade content into the background at a real clipped scroll boundary.
  let background = ink(SignalBackground).rgba()
  for y in area.y ..< min(image.height, area.y + area.height):
    for x in area.x ..< min(image.width, area.x + area.width):
      let
        startDistance = if horizontal: x - area.x else: y - area.y
        endDistance = if horizontal: area.x + area.width - x - 1 else: area.y + area.height - y - 1
        edge = min(if first: startDistance else: pixels, if last: endDistance else: pixels)
        blend = clamp(edge.float32 / pixels.float32, 0'f32, 1'f32)
      if blend < 1:
        let pixel = image[x, y]
        image[x, y] = rgbx(uint8(background.r.float32 + (pixel.r.float32 - background.r.float32) * blend),
          uint8(background.g.float32 + (pixel.g.float32 - background.g.float32) * blend),
          uint8(background.b.float32 + (pixel.b.float32 - background.b.float32) * blend), 255)

proc drawSignalMenu*(ui: SignalUi, image: Image, titles, tabs: seq[string],
    selected, filter: int, motion: SignalMotion, message: string, error: bool,
    settings = false) =
  ## Keep artwork on the information display and navigation on the touch display.
  let
    width = image.width
    height = image.height
    geometry = signalGeometry(width, height)
    position = if motion.initialized: motion.row else: selected.float32
    tabPosition = if motion.initialized: motion.tab else: filter.float32
    size = clamp(width.float32 / 36, 15'f32, 28'f32)
    step = clamp(width.float32 / 3.7'f32, 105'f32, 235'f32)
  image.fill(SignalBackground)
  for entry in signalTabs(width, height, tabs.len, tabPosition):
    let
      x = int((width.float32 - step) / 2 + (entry.slot.float32 - tabPosition) * step)
      focus = max(0'f32, 1 - abs(entry.slot.float32 - tabPosition))
      tab = tabs[entry.index]
      textSize = size + focus * 3
      title = tab.clippedText(step.int - 22, textSize)
      textX = x + int((step - title.toRunes.len.float32 * textSize * 0.61'f32) / 2)
    ui.label(image, title, textX, geometry.tabs.height div 2 - textSize.int div 2,
      textSize, if entry.index == filter: SignalInk else: SignalMuted)
    image.rect(x + step.int - 14, geometry.tabs.height div 2 - 10, 1, 24, SignalLine)
  image.fadeEdges(geometry.tabs, true, max(20, width div 16))
  image.rect(0, geometry.tabs.height - 2, width, 1, SignalLine)
  image.rect(int((width.float32 - step) / 2) + 12, geometry.tabs.height - 4, int(step) - 24, 3, SignalAccent)
  let content = newCanvas(geometry.list.width, geometry.list.height)
  content.fill(SignalBackground)
  for row in signalRows(width, height, titles.len, position):
    let
      textSize = size + row.focus * size * 0.42'f32
      y = row.top + int((geometry.step - textSize) / 2) - geometry.list.y
      x = max(25, width div 20)
    ui.label(content, titles[row.index].clippedText(geometry.list.width - x, textSize),
      x, y, textSize, if row.index == selected: SignalInk else: SignalMuted)
    if row.index == selected:
      ui.label(content, ">", 0, y, textSize, SignalAccent)
  let
    scroll = geometry.signalScroll(titles.len, position)
    visible = max(1, int(geometry.list.height.float32 / geometry.step))
  content.fadeEdges(UiRect(width: content.width, height: content.height), false,
    max(12, geometry.step.int div 3), scroll > 0, scroll + visible.float32 < titles.len.float32)
  image.draw(content, translate(vec2(geometry.list.x.float32, geometry.list.y.float32)))
  let
    footerSize = clamp(width.float32 / 35, 16'f32, 28'f32)
    badge = clamp(width div 21, 30, 46)
    actions = signalActions(width, height)
  for index, area in actions:
    let
      key = if index == 0: "A" elif settings: "B" else: "X"
      title = if index == 0: "Open" elif settings: "Back" else: "Info"
      x = area.x + max(0, (area.width - badge - 16 - int(title.len.float32 * footerSize * 0.61'f32)) div 2)
      y = area.y + (area.height - badge) div 2
    image.rect(x, y, badge, 2, SignalAccent)
    image.rect(x, y + badge - 2, badge, 2, SignalAccent)
    image.rect(x, y, 2, badge, SignalAccent)
    image.rect(x + badge - 2, y, 2, badge, SignalAccent)
    ui.label(image, key, x + (badge - int(footerSize * 0.61'f32)) div 2,
      y + (badge - footerSize.int) div 2, footerSize)
    ui.label(image, title, x + badge + 16, area.y + (area.height - footerSize.int) div 2, footerSize)
  if error and message.len > 0:
    ui.label(image, message.clippedText(geometry.footer.width, footerSize), geometry.footer.x,
      height - 17, 14, 0xffb19b'u32)
  if titles.len == 0:
    ui.label(image, "No games in this view", geometry.list.x, geometry.anchor.int, size, SignalMuted)

proc signalTrayGeometry*(width, height: int): SignalTrayGeometry =
  ## Allocate non-overlapping status groups before drawing any text or icons.
  let
    margin = max(12, width div 32)
    gap = clamp(width div 64, 8, 16)
    icon = clamp(width div 32, 18, 32)
    size = clamp(width.float32 / 40, 12'f32, 26'f32)
  result.height = clamp(height div 10, 42, 76)
  result.size = size
  var right = width - margin
  if width >= 500:
    let clockWidth = int(size * 0.61'f32 * 5) + 4
    result.clock = UiRect(x: right - clockWidth, width: clockWidth, height: result.height)
    right = result.clock.x - gap
  let batteryWidth = icon * 3 div 2 + int(size * 0.61'f32 * 5) + 12
  result.battery = UiRect(x: right - batteryWidth, width: batteryWidth, height: result.height)
  right = result.battery.x - gap
  result.bluetooth = UiRect(x: right - icon, width: icon, height: result.height)
  right = result.bluetooth.x - gap
  result.wifi = UiRect(x: right - icon, width: icon, height: result.height)
  let left = margin + (if width >= 900: int(size * 0.61'f32 * 10) + 28 else: 0)
  result.romm = UiRect(x: left, width: max(1, result.wifi.x - gap - left), height: result.height)

proc stroke(image: Image, points: openArray[Vec2], tint: uint32, thickness = 2.5'f32) =
  ## Draw original status glyphs without introducing an icon-font dependency.
  let path = newPath()
  path.moveTo(points[0])
  for point in points.toOpenArray(1, points.high): path.lineTo(point)
  image.strokePath(path, ink(tint), strokeWidth = thickness)

proc drawSignalTray(ui: SignalUi, image: Image, tray: SignalTray, power: PowerStatus) =
  ## Keep RomM state independent of generic messages and show real radio/power state.
  let
    layout = signalTrayGeometry(image.width, image.height)
    size = layout.size
    textY = (layout.height - size.int) div 2
    centerY = layout.height.float32 / 2
    wifi = layout.wifi
    bt = layout.bluetooth
    battery = layout.battery
    icon = wifi.width.float32
    radioTint = if tray.wifi > 0: SignalAccent else: SignalMuted
    bluetoothTint = if tray.bluetooth > 0: SignalAccent else: SignalMuted
    flow = power.batteryFlow()
    draining = power.external and flow == DischargingFlow
    powerTint = if draining: 0xffb078'u32 else: SignalAccent
    reading = power.selectedBattery()
    percent = if power.batteries.len == 0 or reading.percent < 0: "--" else: $reading.percent & "%"
    powerText = percent & (if draining: "↓" elif power.external and flow == ChargingFlow: "↑" else: "")
    rommText = case tray.romm
      of RommUnlinked: "RomM unlinked"
      of RommWaiting: "RomM waiting"
      of RommSyncing: "RomM syncing"
      of RommSynced: "RomM synced"
      of RommFailed: "RomM sync error"
      of RommOffline: "RomM offline"
      of RommAttention: "RomM attention"
    syncTint = if tray.romm in {RommFailed, RommOffline, RommAttention}: 0xffb078'u32 else: SignalAccent
  image.rect(0, 0, image.width, layout.height, SignalSurface)
  image.rect(0, layout.height - 1, image.width, 1, SignalLine)
  if image.width >= 900:
    ui.label(image, "mono-retro", max(12, image.width div 32), textY, size)
    image.rect(layout.romm.x - 16, layout.height div 4, 1, layout.height div 2, SignalLine)
  ui.label(image, "↻", layout.romm.x, textY - 4, size + 8, syncTint)
  let
    syncX = layout.romm.x + size.int + 14
    syncText = rommText & (if image.width >= 900 and tray.romm == RommSynced: " (" & $tray.count & ")" else: "")
  ui.label(image, syncText.clippedText(layout.romm.width - (syncX - layout.romm.x), size),
    syncX, textY, size, syncTint)
  let wifiPath = newPath()
  for radius in [icon * 0.47'f32, icon * 0.31'f32, icon * 0.15'f32]:
    let
      cx = wifi.x.float32 + icon / 2
      cy = centerY + icon * 0.35'f32 - radius
    wifiPath.moveTo(cx - radius, cy)
    wifiPath.bezierCurveTo(cx - radius / 2, cy - radius, cx + radius / 2, cy - radius, cx + radius, cy)
  image.strokePath(wifiPath, ink(radioTint), strokeWidth = 2.5)
  image.rect(wifi.x + wifi.width div 2 - 2, (centerY + icon * 0.35'f32).int, 4, 4, radioTint)
  let
    cx = bt.x.float32 + icon / 2
    top = centerY - icon / 2
    bottom = centerY + icon / 2
  image.stroke([vec2(cx, top), vec2(cx, bottom), vec2(cx + icon * 0.38'f32, centerY + icon * 0.22'f32),
    vec2(cx - icon * 0.33'f32, centerY - icon * 0.24'f32)], bluetoothTint)
  image.stroke([vec2(cx - icon * 0.33'f32, centerY + icon * 0.24'f32),
    vec2(cx + icon * 0.38'f32, centerY - icon * 0.22'f32), vec2(cx, top)], bluetoothTint)
  let
    batteryWidth = icon.int * 3 div 2
    batteryHeight = max(13, icon.int * 2 div 3)
    batteryY = (layout.height - batteryHeight) div 2
  image.rect(battery.x, batteryY, batteryWidth, 2, powerTint)
  image.rect(battery.x, batteryY + batteryHeight - 2, batteryWidth, 2, powerTint)
  image.rect(battery.x, batteryY, 2, batteryHeight, powerTint)
  image.rect(battery.x + batteryWidth - 2, batteryY, 2, batteryHeight, powerTint)
  image.rect(battery.x + batteryWidth, batteryY + batteryHeight div 3, 3, batteryHeight div 3, powerTint)
  if power.batteries.len > 0 and reading.percent >= 0:
    image.rect(battery.x + 4, batteryY + 4, (batteryWidth - 8) * reading.percent div 100,
      max(1, batteryHeight - 8), powerTint)
  if power.external and flow == ChargingFlow:
    ui.label(image, "ϟ", battery.x + batteryWidth div 3, batteryY - size.int div 4,
      size, SignalBackground)
  ui.label(image, powerText, battery.x + batteryWidth + 10, textY, size, powerTint)
  if layout.clock.width > 0: ui.label(image, tray.clock, layout.clock.x, textY, size)

proc drawSignalDetails*(ui: SignalUi, image: Image, title, platform, summary,
    status: string, cover: Image, power: PowerStatus, tray: SignalTray, expanded = false) =
  ## Present honest system status and one selected game without stretching artwork.
  let key = [title, platform, summary, status, $tray.romm, $tray.count,
    $tray.wifi, $tray.bluetooth, tray.clock,
    power.batteryText(), power.chargeText(), $power.external,
    $image.width, $image.height, $expanded].join("\0")
  if ui.details != nil and ui.detailsKey == key and ui.detailsCover == cover:
    image.draw(ui.details)
    return
  let
    width = image.width
    height = image.height
    margin = max(16, width div 32)
    size = clamp(width.float32 / 34, 16'f32, 30'f32)
    barHeight = signalTrayGeometry(width, height).height
    bodyTop = barHeight + margin
    bodyHeight = max(1, height - bodyTop - margin - (if status.len > 0: size.int + 16 else: 0))
    artWidth = width * 42 div 100
    artHeight = bodyHeight
    left = margin + artWidth + margin * 2
    available = width - left - margin
    titleSize = clamp(width.float32 / 17, 24'f32, 60'f32)
    titleLines = signalLines(title, available, titleSize, 2)
    titleHeight = titleLines.len * (titleSize.int + 8)
    availableLines = max(0, (bodyHeight - titleHeight - size.int - 34) div (size.int + 10))
    synopsisLimit = if expanded: availableLines else: min(2, availableLines)
    synopsis = signalLines(summary, available, size, synopsisLimit)
    textHeight = titleHeight + size.int + 34 + synopsis.len * (size.int + 10)
    textTop = bodyTop + max(0, (bodyHeight - textHeight) div 2)
  image.fill(SignalBackground)
  ui.drawSignalTray(image, tray, power)
  if cover != nil:
    let scale = min(artWidth.float32 / cover.width.float32, artHeight.float32 / cover.height.float32)
    image.draw(cover, translate(vec2(margin.float32 + (artWidth.float32 - cover.width.float32 * scale) / 2,
      bodyTop.float32 + (artHeight.float32 - cover.height.float32 * scale) / 2)) * scale(vec2(scale)))
  else:
    image.rect(margin, bodyTop, artWidth, artHeight, SignalSurface)
    ui.label(image, "[ " & platform.clippedText(artWidth - 24, size) & " ]", margin + 12,
      bodyTop + artHeight div 2, size, SignalAccent)
  image.rect(left - margin, bodyTop, 1, artHeight, SignalLine)
  var y = textTop
  for line in titleLines:
    ui.label(image, line, left, y, titleSize)
    y += titleSize.int + 8
  ui.label(image, platform.clippedText(available, size + 2), left, y + 6, size + 2, SignalAccent)
  y += size.int + 34
  for line in synopsis:
    ui.label(image, line, left, y, size, SignalMuted)
    y += size.int + 10
  if status.len > 0:
    ui.label(image, status.clippedText(width - margin * 2, size), margin,
      height - margin - size.int, size, 0xffb078'u32)
  # Moving the lower list does not reshape text or rescale the top artwork.
  ui.detailsKey = key
  ui.detailsCover = cover
  ui.details = image.copy()
