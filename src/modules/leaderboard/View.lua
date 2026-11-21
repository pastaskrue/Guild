local _, Guild = ...

local View = {}
Guild.View = View

local COLUMNS = {
  { key = "rank", label = "Rank", left = 0, width = 44 },
  { key = "name", label = "Guildmate", left = 44, right = -392 },
  { key = "kills", label = "Honorable kills", right = -392, width = 120 },
  { key = "worldKills", label = "World HK", right = -272, width = 90 },
  { key = "deaths", label = "Deaths", right = -182, width = 90 },
  { key = "ratio", label = "HK/Death", right = -92, width = 92 },
}

local COLUMN_HEIGHT = 24
local SCROLLBAR_GUTTER = 22
local panel
local sortKey, ascending = "kills", false

local function placeColumn(cell, parent, column, leftPadding, rightPadding)
  local edge = column.left and "LEFT" or "RIGHT"
  cell:SetPoint("LEFT", parent, edge, (column.left or column.right) + (leftPadding or 0), 0)

  if column.width then
    cell:SetWidth(column.width - (leftPadding or 0) - (rightPadding or 0))
  else
    cell:SetPoint("RIGHT", parent, "RIGHT", column.right - (rightPadding or 0), 0)
  end
end

local function compare(a, b)
  local first, second = a[sortKey], b[sortKey]
  if sortKey == "name" then
    first, second = first:lower(), second:lower()
  end

  if first ~= second then
    if first == nil then
      return false
    end
    if second == nil then
      return true
    end
    if ascending then
      return first < second
    end
    return first > second
  end

  if a.name ~= b.name then
    return a.name < b.name
  end
  return a.guid < b.guid
end

local function formatValue(key, value)
  if value == nil then
    return "—"
  end
  if key == "name" then
    return value
  end
  if key == "ratio" then
    return ("%.2f"):format(value)
  end
  return BreakUpLargeNumbers(value)
end

local function initializeRow(row)
  local background = row:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetTexture("Interface\\GuildFrame\\GuildFrame")
  background:SetTexCoord(0.36230469, 0.38183594, 0.95898438, 0.99804688)

  row.ownHighlight = row:CreateTexture(nil, "BACKGROUND", nil, 1)
  row.ownHighlight:SetAllPoints()
  row.ownHighlight:SetColorTexture(0.83, 0.70, 0.36, 0.15)

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", 46, 0)
  row.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")

  row.cells = {}
  for _, column in ipairs(COLUMNS) do
    local cell = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local isName = column.key == "name"
    placeColumn(cell, row, column, isName and 24 or 8, 6)
    cell:SetJustifyH("LEFT")
    cell:SetWordWrap(false)
    row.cells[column.key] = cell
  end
end

local function renderRow(row, entry)
  if not row.cells then
    initializeRow(row)
  end

  row.ownHighlight:SetShown(entry.own == true)

  local coords = CLASS_ICON_TCOORDS[entry.class]
  row.icon:SetShown(coords ~= nil)
  if coords then
    row.icon:SetTexCoord(unpack(coords))
  end

  local textColor = entry.online and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR
  local nameColor = entry.online and RAID_CLASS_COLORS[entry.class] or textColor
  for _, column in ipairs(COLUMNS) do
    local cell = row.cells[column.key]
    local color = column.key == "name" and nameColor or textColor
    cell:SetTextColor(color.r, color.g, color.b)
    cell:SetText(formatValue(column.key, entry[column.key]))
  end
end

function View.Refresh(resetScroll)
  if not panel or not panel:IsVisible() then
    return
  end

  local entries = Guild.Score.GetRows()
  table.sort(entries, compare)

  for rank, entry in ipairs(entries) do
    entry.rank = rank
  end

  local data = CreateDataProvider()
  data:InsertTable(entries)
  panel.list:SetDataProvider(data, not resetScroll)
  panel.empty:SetShown(#entries == 0)

  for _, column in ipairs(COLUMNS) do
    local button = panel.headers[column.key]
    local active = sortKey == column.key
    button:SetNormalFontObject(active and GameFontNormalSmall or GameFontHighlightSmall)
    if active then
      button.sortArrow:SetAtlas(ascending and "minimal-scrollbar-arrow-top" or "minimal-scrollbar-arrow-bottom")
    end
    button.sortArrow:SetShown(active)
  end
end

local function createHeader(parent)
  local header = CreateFrame("Frame", nil, parent, "ColumnDisplayTemplate")
  header:SetPoint("BOTTOMLEFT", parent.list, "TOPLEFT")
  header:SetPoint("BOTTOMRIGHT", parent.list, "TOPRIGHT", SCROLLBAR_GUTTER, 0)

  local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 8, -14)
  title:SetText("Leaderboard")

  local columns = CreateFrame("Frame", nil, header)
  columns:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 1)
  columns:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -SCROLLBAR_GUTTER, 1)
  columns:SetHeight(COLUMN_HEIGHT)

  parent.headers = {}

  for index, column in ipairs(COLUMNS) do
    local key = column.key
    local button = CreateFrame("Button", nil, columns, "ColumnDisplayButtonNoScriptsTemplate")
    placeColumn(button, columns, column, 0, index < #COLUMNS and -2 or 0)
    button:SetText(column.label)

    local label = button:GetFontString()
    if label then
      label:ClearAllPoints()
      label:SetPoint("LEFT", button, "LEFT", key == "name" and 24 or 8, 0)
      label:SetPoint("RIGHT", button, "RIGHT", key == "rank" and -5 or -19, 0)
      label:SetJustifyH("LEFT")
      label:SetWordWrap(false)
    end

    local arrow = button:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(10, 7)
    arrow:SetPoint("RIGHT", -7, 0)
    arrow:Hide()
    button.sortArrow = arrow
    parent.headers[key] = button

    if key == "rank" then
      button:EnableMouse(false)
    else
      button:SetScript("OnClick", function()
        if sortKey == key then
          ascending = not ascending
        else
          sortKey, ascending = key, key == "name"
        end
        View.Refresh(true)
      end)
    end
  end
end

local function createPanel(parent)
  local frame = Guild.Tabs.CreatePage(parent, 29)

  local list = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  list:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -55)
  list:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 1 - SCROLLBAR_GUTTER, -1)
  frame.list = list

  local inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
  inset:SetPoint("TOPLEFT", list, "TOPLEFT", -3, 3)
  inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 1, -3)
  inset.Bg:Hide()
  createHeader(frame)

  local scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", list, "TOPRIGHT", 4, -3)
  scrollBar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 4, 2)

  local gutter = frame:CreateTexture(nil, "BACKGROUND")
  gutter:SetPoint("TOPLEFT", list, "TOPRIGHT", 0, -1)
  gutter:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -2, 2)
  gutter:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble")
  gutter:SetHorizTile(true)
  gutter:SetVertTile(true)
  gutter:SetVertexColor(0.52, 0.52, 0.52)

  local layout = CreateScrollBoxListLinearView()
  layout:SetElementExtent(20)
  layout:SetElementInitializer("Frame", renderRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(list, scrollBar, layout)

  frame.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  frame.empty:SetPoint("CENTER", list)
  frame.empty:SetText("Waiting for guild PvP scores.")
  return frame
end

Guild.Tabs.Register({
  title = "Leaderboard",
  icon = 5929738,
  create = function(parent)
    panel = createPanel(parent)
    return panel
  end,
  onOpen = View.Refresh,
})
