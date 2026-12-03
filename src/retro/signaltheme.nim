import
  std/[math, strutils, unicode, wordwrap],
  chroma, pixie,
  ./[launcherui, pattern, systeminfo]

type
  SignalMotion* = object
    row*, tab*: float32
    initialized*: bool
  SignalRow* = object
    index*: int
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

proc advance*(motion: var SignalMotion, row, tab: int, seconds: float32): bool =
  ## Retarget immediately and stop drawing when both offsets have settled.
  if not motion.initialized:
    motion = SignalMotion(row: row.float32, tab: tab.float32, initialized: true)
    return true
  let
    blend = 1 - exp(-MotionRate * clamp(seconds, 0'f32, 0.1'f32))
    previous = motion
  motion.row += (row.float32 - motion.row) * blend
  motion.tab += (tab.float32 - motion.tab) * blend
  if abs(motion.row - row.float32) < MotionEpsilon: motion.row = row.float32
  if abs(motion.tab - tab.float32) < MotionEpsilon: motion.tab = tab.float32
  motion != previous

proc signalGeometry*(width, height: int): SignalGeometry =
  ## Scale the composition for 4:3 handhelds and smaller desktop windows.
  let
    margin = max(12, width div 24)
    tabHeight = clamp(height div 8, 44, 88)
    footerHeight = 64
  result.tabs = UiRect(x: 0, y: 0, width: width, height: tabHeight)
  result.list = UiRect(x: margin, y: tabHeight + 18, width: width - margin * 2,
    height: max(1, height - tabHeight - footerHeight - 32))
  result.footer = UiRect(x: margin, y: height - footerHeight,
    width: width - margin * 2, height: footerHeight)
  result.step = clamp(result.list.height.float32 / 6, 32'f32, 88'f32)
  result.anchor = result.list.y.float32 + result.step * 2

proc signalRows*(width, height, count: int, position: float32): seq[SignalRow] =
  ## Return only visible, clipped rows for both painting and touch targets.
  let geometry = signalGeometry(width, height)
  for index in max(0, int(floor(position)) - 3) ..< min(count, int(ceil(position)) + 7):
    let
      top = int(geometry.anchor + (index.float32 - position) * geometry.step)
      bottom = min(top + geometry.step.int, geometry.list.y + geometry.list.height)
      clippedTop = max(top, geometry.list.y)
    if bottom > clippedTop:
      result.add SignalRow(index: index, focus: max(0'f32, 1 - abs(index.float32 - position)),
        area: UiRect(x: geometry.list.x, y: clippedTop,
          width: geometry.list.width, height: bottom - clippedTop))

proc tabRect*(width, height, index: int, position: float32): UiRect =
  ## Keep overflowing categories visible at the edges of the touch strip.
  let
    geometry = signalGeometry(width, height)
    step = clamp(width.float32 / 3.7'f32, 105'f32, 235'f32)
    left = int(width.float32 * 0.32'f32 + (index.float32 - position) * step)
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

proc fadeEdges(image: Image, area: UiRect, horizontal: bool, pixels: int) =
  ## Fade content into the background at a real clipped scroll boundary.
  let background = ink(SignalBackground).rgba()
  for y in area.y ..< min(image.height, area.y + area.height):
    for x in area.x ..< min(image.width, area.x + area.width):
      let
        edge = if horizontal: min(x - area.x, area.x + area.width - x - 1)
          else: min(y - area.y, area.y + area.height - y - 1)
        blend = clamp(edge.float32 / pixels.float32, 0'f32, 1'f32)
      if blend < 1:
        let pixel = image[x, y]
        image[x, y] = rgbx(uint8(background.r.float32 + (pixel.r.float32 - background.r.float32) * blend),
          uint8(background.g.float32 + (pixel.g.float32 - background.g.float32) * blend),
          uint8(background.b.float32 + (pixel.b.float32 - background.b.float32) * blend), 255)

proc drawSignalMenu*(ui: SignalUi, image: Image, titles, tabs: seq[string],
    selected, filter: int, motion: SignalMotion, message: string, error: bool) =
  ## Keep artwork on the information display and navigation on the touch display.
  let
    width = image.width
    height = image.height
    geometry = signalGeometry(width, height)
    position = if motion.initialized: motion.row else: selected.float32
    tabPosition = if motion.initialized: motion.tab else: filter.float32
    size = clamp(width.float32 / 31, 15'f32, 32'f32)
    step = clamp(width.float32 / 3.7'f32, 105'f32, 235'f32)
  image.fill(SignalBackground)
  for entry in signalTabs(width, height, tabs.len, tabPosition):
    let
      x = int(width.float32 * 0.32'f32 + (entry.slot.float32 - tabPosition) * step)
      focus = max(0'f32, 1 - abs(entry.slot.float32 - tabPosition))
      tab = tabs[entry.index]
    let title = case tab
      of "All": "library"
      of "Recent": "recent"
      of "Favourites": "favourites"
      of "APP": "apps"
      else: tab
    ui.label(image, title.clippedText(step.int - 22, size), x, geometry.tabs.height div 2 - size.int div 2,
      size + focus * 3, if entry.index == filter: SignalInk else: SignalMuted)
    image.rect(x + step.int - 14, geometry.tabs.height div 2 - 10, 1, 24, SignalLine)
  image.fadeEdges(geometry.tabs, true, max(20, width div 16))
  image.rect(0, geometry.tabs.height - 2, width, 1, SignalLine)
  image.rect(int(width.float32 * 0.32'f32), geometry.tabs.height - 4, int(step) - 24, 3, SignalAccent)
  let content = newCanvas(geometry.list.width, geometry.list.height)
  content.fill(SignalBackground)
  for row in signalRows(width, height, titles.len, position):
    let
      textSize = size + row.focus * size * 0.42'f32
      y = int(geometry.anchor + (row.index.float32 - position) * geometry.step +
        (geometry.step - textSize) / 2) - geometry.list.y
      x = max(25, width div 16)
    ui.label(content, titles[row.index].clippedText(geometry.list.width - x, textSize),
      x, y, textSize, if row.index == selected: SignalInk else: SignalMuted)
    if row.index == selected:
      ui.label(content, ">", 0, y, textSize, SignalAccent)
  content.fadeEdges(UiRect(width: content.width, height: content.height), false,
    max(16, geometry.step.int div 2))
  image.draw(content, translate(vec2(geometry.list.x.float32, geometry.list.y.float32)))
  let footerSize = clamp(width.float32 / 55, 11'f32, 18'f32)
  ui.label(image, "A open   X info", geometry.footer.x,
    geometry.footer.y + 5, footerSize, SignalAccent)
  ui.label(image, "Start menu", width div 2 + 16, geometry.footer.y + 5, footerSize, SignalAccent)
  if message.len > 0:
    ui.label(image, message.clippedText(geometry.footer.width, footerSize), geometry.footer.x,
      geometry.footer.y + footerSize.int + 10, footerSize,
      if error: 0xffb19b'u32 else: SignalMuted)
  else:
    ui.label(image, "L/R systems  ·  " & $titles.len & " entries", geometry.footer.x,
      geometry.footer.y + footerSize.int + 10, footerSize, SignalMuted)
  if titles.len == 0:
    ui.label(image, "No games in this view", geometry.list.x, geometry.anchor.int, size, SignalMuted)

proc drawSignalDetails*(ui: SignalUi, image: Image, title, platform, summary,
    status, network, bluetooth, clock: string, cover: Image, power: PowerStatus) =
  ## Present honest system status and one selected game without stretching artwork.
  let key = [title, platform, summary, status, network, bluetooth, clock,
    power.batteryText(), power.chargeText(), $power.external,
    $image.width, $image.height].join("\000")
  if ui.details != nil and ui.detailsKey == key and ui.detailsCover == cover:
    image.draw(ui.details)
    return
  let
    width = image.width
    height = image.height
    margin = max(16, width div 24)
    size = clamp(width.float32 / 52, 12'f32, 20'f32)
    barHeight = max(42, height div 13)
    reading = power.selectedBattery()
    battery = if power.batteries.len == 0: "PWR --"
      elif reading.percent < 0: "BAT --" else: $reading.percent & "%"
    right = if width < 600: network & " | " & battery & " | " & clock
      else: network & " | " & bluetooth & " | " & battery & " | " & clock
    rightWidth = int(right.toRunes.len.float32 * size * 0.61'f32)
    bodyTop = barHeight + max(30, height div 12)
    artWidth = width * 3 div 10
    artHeight = min(height div 2, artWidth * 4 div 3)
    left = margin + artWidth + margin * 2
    available = width - left - margin
    titleSize = clamp(width.float32 / 23, 21'f32, 44'f32)
  image.fill(SignalBackground)
  image.rect(0, 0, width, barHeight, SignalSurface)
  if width >= 600: ui.label(image, "mono-retro", margin, (barHeight - size.int) div 2, size)
  ui.label(image, right, max(margin, width - rightWidth - margin), (barHeight - size.int) div 2, size, SignalAccent)
  image.rect(0, barHeight - 1, width, 1, SignalLine)
  image.rect(margin, bodyTop, artWidth, artHeight, SignalSurface)
  if cover != nil:
    let scale = min(artWidth.float32 / cover.width.float32, artHeight.float32 / cover.height.float32)
    image.draw(cover, translate(vec2(margin.float32 + (artWidth.float32 - cover.width.float32 * scale) / 2,
      bodyTop.float32 + (artHeight.float32 - cover.height.float32 * scale) / 2)) * scale(vec2(scale)))
  else:
    ui.label(image, "[ " & platform.clippedText(artWidth - 24, size) & " ]", margin + 12,
      bodyTop + artHeight div 2, size, SignalAccent)
  image.rect(left - margin, bodyTop, 1, artHeight, SignalLine)
  var y = bodyTop
  for line in title.wrapWords(max(8, int(available.float32 / (titleSize * 0.61'f32)))).splitLines():
    if y > bodyTop + artHeight div 2: break
    ui.label(image, line, left, y, titleSize)
    y += titleSize.int + 8
  ui.label(image, platform, left, y + 6, size + 2, SignalAccent)
  y += 52
  for line in summary.wrapWords(max(8, int(available.float32 / (size * 0.61'f32)))).splitLines():
    if y > bodyTop + artHeight - 24: break
    ui.label(image, line, left, y, size, SignalMuted)
    y += size.int + 9
  let foot = height - max(100, height div 5)
  image.rect(margin, foot, width - margin * 2, 1, SignalLine)
  ui.label(image, status.clippedText(width - margin * 2, size), margin, foot + 18, size, SignalMuted)
  ui.label(image, power.chargeText().clippedText(width - margin * 2, size), margin,
    foot + 50, size, if power.external and power.batteryFlow() == DischargingFlow: 0xffbb88'u32 else: SignalAccent)
  # Moving the lower list does not reshape text or rescale the top artwork.
  ui.detailsKey = key
  ui.detailsCover = cover
  ui.details = image.copy()
