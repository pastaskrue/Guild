local _, ns = ...

-- Building blocks shared by every page, all made from Blizzard's own art.
local UI = {}
ns.UI = UI

UI.GOLD = NORMAL_FONT_COLOR
UI.WHITE = HIGHLIGHT_FONT_COLOR
UI.GRAY = DISABLED_FONT_COLOR
UI.GREEN = CreateColor(0.38, 0.85, 0.36)
UI.RED = CreateColor(0.93, 0.34, 0.27)
UI.ORANGE = CreateColor(0.96, 0.55, 0.25)
UI.ROW_HEIGHT = 20

function UI.ClassColor(class)
  return RAID_CLASS_COLORS[class] or UI.WHITE
end

function UI.ColorText(text, color)
  return color:WrapTextInColorCode(text)
end

-- "now", "5 min. ago", "3 hrs ago", "yesterday", "4 days ago" for a server time.
function UI.FormatAgo(time)
  if not time then
    return ""
  end
  local seconds = math.max(0, GetServerTime() - time)
  if seconds < 120 then
    return "now"
  elseif seconds < 3600 then
    return ("%d min. ago"):format(seconds / 60)
  elseif seconds < 86400 then
    return ("%d hrs ago"):format(seconds / 3600)
  elseif seconds < 172800 then
    return "yesterday"
  elseif seconds < 31536000 then
    return ("%d days ago"):format(seconds / 86400)
  end
  return ("%d years ago"):format(seconds / 31536000)
end

function UI.FormatNumber(value)
  return value and BreakUpLargeNumbers(value) or "-"
end

function UI.Text(parent, font, text)
  local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  label:SetJustifyH("LEFT")
  label:SetWordWrap(false)
  if text then
    label:SetText(text)
  end
  return label
end

-- A dark panel with the thin inset border.
function UI.Panel(parent)
  local panel = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
  return panel
end

-- A gold title with an optional gray note after it, at the top left of a panel.
function UI.Heading(parent, title, note)
  local heading = UI.Text(parent, "GameFontNormalLarge", title)
  heading:SetPoint("TOPLEFT", 10, -8)
  heading.note = UI.Text(parent, "GameFontDisableSmall", note)
  heading.note:SetPoint("LEFT", heading, "RIGHT", 10, -1)
  return heading
end

-- The red panel button.
function UI.Button(parent, text, width, onClick)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width or 120, 22)
  button:SetText(text)
  if onClick then
    button:SetScript("OnClick", onClick)
  end
  return button
end

-- A red button with a down arrow that opens a menu. generator(owner, root) fills it (MenuUtil).
function UI.Dropdown(parent, width, generator)
  local button = UI.Button(parent, "", width)
  local arrow = button:CreateTexture(nil, "OVERLAY")
  arrow:SetAtlas("minimal-scrollbar-arrow-bottom")
  arrow:SetSize(9, 6)
  arrow:SetPoint("RIGHT", -8, 0)
  button:GetFontString():SetPoint("CENTER", -6, 0)
  button:SetScript("OnClick", function(self)
    MenuUtil.CreateContextMenu(self, generator)
  end)
  return button
end

-- Buttons of which one is selected (the gray, pressed one), like sub-tabs or a period choice.
-- items = { { key, text, width } }; onSelect(key).
function UI.Choice(parent, items, onSelect)
  local choice = { buttons = {} }
  local previous
  for _, item in ipairs(items) do
    local button = UI.Button(parent, item.text, item.width or 90, function()
      choice:Select(item.key)
      onSelect(item.key)
    end)
    button:SetDisabledFontObject(GameFontHighlight)
    if previous then
      button:SetPoint("LEFT", previous, "RIGHT", 6, 0)
    end
    choice.buttons[item.key] = button
    previous = button
  end
  choice.first = choice.buttons[items[1].key]

  function choice:Select(key)
    self.selected = key
    for buttonKey, button in pairs(self.buttons) do
      button:SetEnabled(buttonKey ~= key)
    end
  end
  return choice
end

function UI.CheckButton(parent, text, onClick)
  local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  check:SetSize(24, 24)
  check.label = UI.Text(check, "GameFontHighlight", text)
  check.label:SetPoint("LEFT", check, "RIGHT", 2, 1)
  check.count = UI.Text(check, "GameFontNormal")
  check.count:SetPoint("LEFT", check.label, "RIGHT", 4, 0)
  check:SetHitRectInsets(0, -check.label:GetStringWidth() - 30, 0, 0)
  check:SetScript("OnClick", onClick)
  return check
end

function UI.SearchBox(parent, placeholder, onChange)
  local box = CreateFrame("EditBox", nil, parent, "SearchBoxTemplate")
  box:SetHeight(22)
  box:SetAutoFocus(false)
  box.Instructions:SetText(placeholder)
  box:HookScript("OnTextChanged", onChange)
  box:HookScript("OnEnterPressed", box.ClearFocus)
  return box
end

-- The trimmed, lowercase text of a search box.
function UI.Query(box)
  return box:GetText():match("^%s*(.-)%s*$"):lower()
end

-- A box with a big gold number and a label under it.
function UI.StatTile(parent)
  local tile = UI.Panel(parent)
  tile.value = UI.Text(tile, "GameFontNormalHuge")
  tile.value:SetPoint("CENTER", 0, 8)
  tile.label = UI.Text(tile, "GameFontHighlight")
  tile.label:SetPoint("TOP", tile.value, "BOTTOM", 0, -4)
  tile.detail = UI.Text(tile, "GameFontHighlightSmall")
  tile.detail:SetPoint("TOP", tile.label, "BOTTOM", 0, -2)
  function tile:Set(value, label, detail)
    self.value:SetText(type(value) == "number" and BreakUpLargeNumbers(value) or value or "-")
    self.label:SetText(label)
    self.detail:SetText(detail or "")
  end
  return tile
end

-- A record holder: icon, gold title, the holder's name and what they hold.
function UI.RecordCard(parent)
  local card = UI.Panel(parent)
  card.icon = card:CreateTexture(nil, "ARTWORK")
  card.icon:SetSize(38, 38)
  card.icon:SetPoint("LEFT", 10, 0)
  card.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  card.title = UI.Text(card, "GameFontNormalLarge")
  card.title:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, 1)
  card.title:SetPoint("RIGHT", -8, 0)
  card.holder = UI.Text(card, "GameFontHighlight")
  card.holder:SetPoint("LEFT", card.icon, "RIGHT", 10, -1)
  card.holder:SetPoint("RIGHT", -8, 0)
  card.detail = UI.Text(card, "GameFontDisable")
  card.detail:SetPoint("BOTTOMLEFT", card.icon, "BOTTOMRIGHT", 10, -1)
  card.detail:SetPoint("RIGHT", -8, 0)
  -- holder = { name, class } or nil for "nobody yet".
  function card:Set(icon, title, holder, detail)
    self.icon:SetTexture(icon)
    self.title:SetText(title)
    self.holder:SetText(holder and UI.ColorText(holder.name, UI.ClassColor(holder.class)) or "Nobody yet")
    self.detail:SetText(detail or "")
  end
  return card
end

-- Places frames side by side across a parent's width with a gap.
function UI.LayoutRow(frames, parent, top, height, gap)
  gap = gap or 8
  local function layout()
    local width = (parent:GetWidth() - gap * (#frames - 1)) / #frames
    for index, frame in ipairs(frames) do
      frame:ClearAllPoints()
      frame:SetPoint("TOPLEFT", parent, "TOPLEFT", (index - 1) * (width + gap), top)
      frame:SetSize(width, height)
    end
  end
  parent:HookScript("OnSizeChanged", layout)
  layout()
end

-- A thin bar on a dark track, filled to a share of its width.
function UI.Bar(parent, height)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetHeight(height or 8)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(0, 0, 0, 0.5)
  bar.fill = bar:CreateTexture(nil, "ARTWORK")
  bar.fill:SetPoint("TOPLEFT")
  bar.fill:SetPoint("BOTTOMLEFT")
  bar.fill:SetColorTexture(1, 1, 1)
  bar.share = 0

  local function layout(self)
    self.fill:SetShown(self.share > 0)
    self.fill:SetWidth(math.max(1, self:GetWidth() * self.share))
  end
  function bar:Set(share, color)
    self.share = math.max(0, math.min(1, share or 0))
    self.fill:SetVertexColor((color or UI.GOLD):GetRGB())
    layout(self)
  end
  -- The width is only known once the bar is laid out.
  bar:SetScript("OnSizeChanged", layout)
  return bar
end

-- Turns a cell icon into a small colored square (group or online markers).
function UI.SetSquare(texture, color)
  texture:SetTexCoord(0, 1, 0, 1)
  texture:SetColorTexture(color:GetRGB())
  texture:SetSize(8, 8)
  texture:Show()
end

function UI.SetClassIcon(texture, class)
  local coords = CLASS_ICON_TCOORDS[class]
  texture:SetShown(coords ~= nil)
  if coords then
    texture:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    texture:SetTexCoord(unpack(coords))
  end
end
