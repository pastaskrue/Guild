-- Compact roster and activity panels for Overview's General page.
local _, ns = ...
local UI, W = ns.UI, ns.Widgets
local C = ns.Census

local function Box(parent, title)
  local box = W.Box(parent)
  local heading = W.Text(box, "GameFontNormal", title)
  heading:SetPoint("TOPLEFT", 10, -8)
  return box
end

local function RosterLevels(parent)
  local L = ns.L
  local box = Box(parent, L.LEVELS)
  box.Online = W.Text(box, "GameFontHighlightSmall")
  box.Online:SetPoint("TOPRIGHT", -10, -8)
  box.Average = W.Text(box, "GameFontDisableSmall")
  box.Average:SetPoint("TOPLEFT", 10, -26)
  box.Bars = {}
  for i = 1, C.BRACKETS do
    local column = ns.CreateFrame("Button", nil, box)
    column:SetScript("OnClick", function() UI.FilterMembers({ bracket = i }) end)
    column.Fill = column:CreateTexture(nil, "ARTWORK")
    column.Fill:SetPoint("BOTTOMLEFT", 4, 0)
    column.Fill:SetPoint("BOTTOMRIGHT", -4, 0)
    column.Fill:SetColorTexture(0.79, 0.64, 0.23, 0.65)
    column.Fill:SetHeight(1)
    column.Count = W.Text(column, "GameFontHighlightSmall")
    column.Count:SetPoint("BOTTOM", column.Fill, "TOP", 0, 3)
    column.Label = W.Text(column, "GameFontDisableSmall", C.BracketLabel(i))
    column.Label:SetPoint("TOP", column, "BOTTOM", 0, -3)
    box.Bars[i] = column
  end
  function box:Fill(census)
    self.Online:SetText(L.ONLINE_COUNT:format(census.online, census.total))
    self.Average:SetText(L.STAT_AVG_LEVEL:format(census.avgLevel))
    local max = math.max(1, unpack(census.brackets))
    local width = math.max(1, (self:GetWidth() - 20) / #self.Bars)
    local barHeight = math.max(1, self:GetHeight() - 86)
    for i, column in ipairs(self.Bars) do
      local count = census.brackets[i]
      column:ClearAllPoints()
      column:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 10 + (i - 1) * width, 24)
      column:SetSize(width, barHeight + 17)
      column.Fill:SetHeight(math.max(1, count / max * barHeight))
      column.Fill:SetShown(count > 0)
      column.Count:SetText(count)
    end
  end
  return box
end

local function LastOnline(parent)
  local L = ns.L
  local box = Box(parent, L.ACTIVITY)
  box.Pulse = W.Text(box, "GameFontDisableSmall")
  box.Pulse:SetPoint("TOPRIGHT", -10, -9)
  box.Rows = {}
  for bucket = 1, #C.ACTIVITY do
    local row = W.BarRow(box, 98)
    row:SetScript("OnClick", function() UI.FilterMembers({ activity = bucket }) end)
    box.Rows[bucket] = row
  end
  function box:Fill(counts, pulse)
    self.Pulse:SetText(L.LABEL_VALUE:format(L.SCORE_PULSE, pulse or "–"))
    local step = math.min(23, math.max(17, (self:GetHeight() - 30) / #self.Rows))
    local max = math.max(1, unpack(counts))
    for i, row in ipairs(self.Rows) do
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -28 - (i - 1) * step)
      row:SetPoint("RIGHT", self, "RIGHT", -10, 0)
      local green = 1 - (i - 1) / (#self.Rows - 1)
      row:SetData(L["ACTIVITY_" .. i], counts[i], max, 1 - green * 0.6, 0.35 + green * 0.5, 0.25)
      row.Label:SetTextColor(1, 1, 1)
      row.Fill:SetShown(counts[i] > 0)
    end
  end
  return box
end

local MONTH_LABELS = {
  raidBosses = "MONTH_RAID", dungeonBosses = "MONTH_BOSSES", [932] = "MONTH_DUNGEONS",
  [98] = "MONTH_QUESTS", [588] = "MONTH_HONOR", days = "MONTH_DAYS",
}

local function ThisMonth(parent)
  local box = Box(parent, ns.L.MONTH)
  box.Rows = {}
  for i, id in ipairs(ns.Activity.MONTH_ROWS) do
    local label = W.Text(box, "GameFontHighlightSmall", ns.L[MONTH_LABELS[id]])
    local value = W.Text(box, "GameFontNormalSmall")
    box.Rows[i] = { label = label, value = value }
  end
  function box:Fill(month)
    local step = math.min(20, math.max(15, (self:GetHeight() - 27) / #self.Rows))
    for i, row in ipairs(self.Rows) do
      row.label:ClearAllPoints()
      row.label:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -26 - (i - 1) * step)
      row.value:ClearAllPoints()
      row.value:SetPoint("RIGHT", self, "RIGHT", -10, 0)
      row.value:SetPoint("TOP", row.label, "TOP", 0, 0)
      local data = month[i]
      local value = data and data.value
      row.value:SetText(value and (data.id == "days"
        and string.format("%.1f", value):gsub("%.", ns.L.DECIMAL_MARK) or UI.Number(value)) or "–")
    end
  end
  return box
end

function UI.AddOverviewCensus(board)
  local levels, online, month = RosterLevels(board.Content), LastOnline(board.Content), ThisMonth(board.Content)
  board:Add("levels", levels)
  board:Add("online", online)
  board:Add("month", month)

  return function()
    local census = C.Compute(ns.Roster.Members(), false)
    local activity = ns.GameActivity.Get()
    levels:Fill(census)
    online:Fill(census.activity, activity.summary.pulse)
    month:Fill(activity.month)
  end
end
