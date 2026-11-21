local _, Guild = ...

local View = {}
Guild.View = View

local COLUMNS = {
  { key = "rank", label = "Rank", left = 4, width = 38 },
  { key = "name", label = "Guildmate" },
  { key = "kills", label = "Honorable kills", right = -370, width = 106 },
  { key = "worldKills", label = "World HK", right = -264, width = 82 },
  { key = "deaths", label = "Deaths", right = -182, width = 88 },
  { key = "ratio", label = "HK/Death", right = -94, width = 90 },
}

local guild, tab, panel, nativeTabs
local coveredMode
local coveredFrames = {}
local sortKey, ascending = "kills", false

local function placeColumn(cell, parent, column)
  if column.left then
    cell:SetPoint("LEFT", parent, "LEFT", column.left, 0)
  elseif column.right then
    cell:SetPoint("LEFT", parent, "RIGHT", column.right, 0)
  else
    cell:SetPoint("LEFT", parent, "LEFT", 66, 0)
    cell:SetPoint("RIGHT", parent, "RIGHT", -378, 0)
  end

  if column.width then
    cell:SetWidth(column.width)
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
  row.shade = row:CreateTexture(nil, "BACKGROUND")
  row.shade:SetAllPoints()

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", 46, 0)
  row.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")

  row.cells = {}
  for _, column in ipairs(COLUMNS) do
    local cell = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    placeColumn(cell, row, column)
    cell:SetJustifyH(column.key == "name" and "LEFT" or "CENTER")
    cell:SetWordWrap(false)
    row.cells[column.key] = cell
  end
end

local function renderRow(row, entry)
  if not row.cells then
    initializeRow(row)
  end

  if entry.own then
    row.shade:SetColorTexture(0.83, 0.70, 0.36, 0.15)
  else
    row.shade:SetColorTexture(1, 1, 1, entry.rank % 2 == 0 and 0.07 or 0)
  end

  local coords = CLASS_ICON_TCOORDS[entry.class]
  row.icon:SetShown(coords ~= nil)
  if coords then
    row.icon:SetTexCoord(unpack(coords))
  end

  local color = RAID_CLASS_COLORS[entry.class] or HIGHLIGHT_FONT_COLOR
  local brightness = entry.online and 1 or 0.72
  row.cells.name:SetTextColor(color.r * brightness, color.g * brightness, color.b * brightness)

  for _, column in ipairs(COLUMNS) do
    row.cells[column.key]:SetText(formatValue(column.key, entry[column.key]))
  end
end

function View.Refresh()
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
  panel.list:SetDataProvider(data, ScrollBoxConstants.RetainScrollPosition)
  panel.empty:SetShown(#entries == 0)

  for _, column in ipairs(COLUMNS) do
    local suffix = sortKey == column.key and (ascending and " +" or " -") or ""
    panel.headers[column.key]:SetText(column.label .. suffix)
  end
end

local function createHeader(parent)
  local header = CreateFrame("Frame", nil, parent)
  header:SetPoint("TOPLEFT", 8, -20)
  header:SetPoint("TOPRIGHT", -24, -20)
  header:SetHeight(18)

  parent.headers = {}
  for _, column in ipairs(COLUMNS) do
    local key = column.key
    local button = CreateFrame("Button", nil, header)
    placeColumn(button, header, column)
    button:SetHeight(18)

    local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetAllPoints()
    label:SetJustifyH(key == "name" and "LEFT" or "CENTER")
    parent.headers[key] = label

    if key ~= "rank" then
      button:SetScript("OnClick", function()
        if sortKey == key then
          ascending = not ascending
        else
          sortKey, ascending = key, key == "name"
        end
        View.Refresh()
      end)
    end
  end

  return header
end

local function createPanel()
  local frame = CreateFrame("Frame", nil, guild)
  frame:SetPoint("TOPLEFT", guild.CommunitiesList, "TOPRIGHT", 24, -5)
  frame:SetPoint("BOTTOMRIGHT", guild, "BOTTOMRIGHT", -5, 29)
  frame:SetFrameLevel(guild:GetFrameLevel() + 100)
  frame:EnableMouse(true)
  frame:Hide()

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 12, 0)
  title:SetText("Leaderboard")

  local header = createHeader(frame)
  local list = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -3)
  list:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -24, 3)

  local scrollbar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  scrollbar:SetPoint("TOPLEFT", list, "TOPRIGHT", 4, -3)
  scrollbar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 4, 2)
  scrollbar:SetHideIfUnscrollable(true)

  local layout = CreateScrollBoxListLinearView()
  layout:SetElementExtent(22)
  layout:SetElementInitializer("Frame", renderRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(list, scrollbar, layout)

  frame.list = list
  frame.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  frame.empty:SetPoint("CENTER", list)
  frame.empty:SetText("Waiting for guild PvP scores.")
  return frame
end

local function close(restoreTab)
  if not coveredMode then
    return
  end

  panel:Hide()
  tab:SetChecked(false)
  for frame, alpha in pairs(coveredFrames) do
    frame:SetAlpha(alpha)
  end
  coveredFrames, coveredMode = {}, nil

  if restoreTab and guild:IsShown() then
    guild:UpdateCommunitiesTabs()
  end
end

local function updateTab()
  local visible = IsInGuild() and guild:IsGuildSelected() and guild.RosterTab:IsShown()
  if not visible or guild:GetDisplayMode() ~= coveredMode then
    close()
  end

  tab:SetShown(visible)
  tab:SetChecked(coveredMode ~= nil)
  if not visible then
    return
  end

  local anchor = guild.RosterTab
  for _, nativeTab in ipairs(nativeTabs) do
    if nativeTab:IsShown() then
      anchor = nativeTab
    end
    if coveredMode then
      nativeTab:SetChecked(false)
    end
  end

  tab:ClearAllPoints()
  tab:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -20)
end

local function cover(frame)
  if not frame or coveredFrames[frame] ~= nil then
    return
  end
  coveredFrames[frame] = frame:GetAlpha()
  frame:SetAlpha(0)
end

local function open()
  if not coveredMode then
    coveredMode = guild:GetDisplayMode()
    if not coveredMode then
      return
    end

    panel = panel or createPanel()
    guild:CloseActiveDialogs()
    guild.ChatEditBox:ClearFocus()

    for _, field in ipairs(coveredMode) do
      if field ~= "CommunitiesList" then
        cover(guild[field])
      end
    end
    cover(guild.PostingExpirationText)
    cover(guild.AddToChatButton)
    cover(guild.GuildMemberDetailFrame)
    panel:Show()
  end

  updateTab()
  View.Refresh()
end

function View.Attach()
  if tab or not CommunitiesFrame then
    return
  end

  guild = CommunitiesFrame
  nativeTabs = {
    guild.ChatTab,
    guild.RosterTab,
    guild.GuildBenefitsTab,
    guild.GuildInfoTab,
    guild.GuildPreferredPlaySettingsTab,
  }

  tab = CreateFrame("CheckButton", nil, guild, "CommunitiesFrameTabTemplate")
  tab.Icon:SetTexture("Interface\\Icons\\Achievement_PVP_A_04")
  tab:SetScript("OnClick", function()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    open()
  end)
  tab:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Leaderboard", NORMAL_FONT_COLOR:GetRGB())
    GameTooltip:Show()
  end)

  local function hideTooltip(self)
    if GameTooltip:IsOwned(self) then
      GameTooltip:Hide()
    end
  end
  tab:SetScript("OnLeave", hideTooltip)
  tab:SetScript("OnHide", hideTooltip)

  for _, nativeTab in ipairs(nativeTabs) do
    nativeTab:HookScript("OnClick", function()
      close(true)
    end)
  end
  hooksecurefunc(guild, "UpdateCommunitiesTabs", updateTab)
  hooksecurefunc(guild, "OnClubSelected", function()
    close(true)
  end)
  guild:HookScript("OnShow", updateTab)
  guild:HookScript("OnHide", function()
    close()
  end)
  updateTab()
end
