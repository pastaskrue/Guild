-- Members tab: search, filters (class, rank, online only, without note) and sortable columns;
-- level and profession only come as drill-downs from the overview.
-- Twinks hang under their main (or fold into it, Core/Family.lua).
-- A click on a member opens the character page (UI/CharacterPage.lua), a right click the member menu.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local ROW = 18
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local COLUMNS = {
  { key = "level", width = 34, desc = true },
  { key = "name", width = 175 },
  { key = "rank", width = 100 },
  { key = "ilvl", width = 44, desc = true },
  { key = "score", width = 40, desc = true }, -- the activity score of the player (Core/Activity.lua)
  { key = "zone", width = 120 },
  { key = "lastOnline", width = 70 },
  { key = "note", width = 210 },
  { key = "officerNote", width = 200 }, -- only for those who may read officer notes
}
local UNSORTED = { note = true, officerNote = true }
local DOT = "|T" .. ns.TEXTURES .. "Dot:8:8:0:0:32:32:0:32:0:32:%d:%d:%d|t "

local ONLINE_COLOR = { 0.3, 0.9, 0.3 }

local function ClassLabel(classFile)
  local male = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
  return male and male[classFile] or classFile
end

local function ClassIcon(classFile)
  local coords = rawget(_G, "CLASS_ICON_TCOORDS")
  local c = classFile and coords and coords[classFile]
  if not c then return "" end
  return ("|TInterface\\TargetingFrame\\UI-Classes-Circles:14:14:0:0:256:256:%d:%d:%d:%d|t "):format(
    c[1] * 256, c[2] * 256, c[3] * 256, c[4] * 256)
end

-- How the list tells online from offline (settings.memberStyle, Guild's options):
--   "sections" = online above offline, each under its own header (default)
--   "grey"     = one list, offline names lose their class color
--   "dot"      = one list, a green or grey dot before the name
UI.MEMBER_STYLES = { "sections", "grey", "dot" }
function UI.MemberStyle()
  local style = ns.Settings().memberStyle
  for _, known in ipairs(UI.MEMBER_STYLES) do
    if style == known then return style end
  end
  return "sections"
end

-- A member's name cell in a style: text (class icon, name) and the cell's alpha. Shared with the
-- preview in Guild's options.
function UI.MemberNameText(name, classFile, online, style)
  local text
  if style == "grey" and not online then
    text = ClassIcon(classFile) .. "|cff8a8a8a" .. name .. "|r"
  else
    text = ClassIcon(classFile) .. W.ClassName(name, classFile)
  end
  if style == "dot" then
    text = (online and DOT:format(76, 230, 76) or DOT:format(110, 110, 110)) .. text
  end
  return text, online and 1 or (style == "grey" and 0.75 or 0.5)
end

-- average item level of a member from the statistics (tenths), nil when unknown
local function ItemLevel(guild, m)
  local record = guild and guild.members[m.key]
  local values = record and type(record.stats) == "table" and record.stats.v
  return values and values[ns.Stats.GEAR.ILVL] or nil
end

-- Whether the member has an end boss kill in the raid with that key (Stats.DUNGEONS)
local function HasRaidKill(guild, m, raidKey)
  local record = guild and guild.members[m.key]
  local values = record and type(record.stats) == "table" and record.stats.v
  if type(values) ~= "table" then return false end
  for _, dungeon in ipairs(ns.Stats.DUNGEONS) do
    if dungeon.key == raidKey then
      for _, id in ipairs(dungeon.stats) do
        if (values[id] or 0) > 0 then return true end
      end
    end
  end
  return false
end

local function RaidTitle(raidKey)
  for _, dungeon in ipairs(ns.Stats.DUNGEONS) do
    if dungeon.key == raidKey then return UI.DungeonTitle(dungeon) end
  end
  return raidKey
end

local function Build(panel)
  local L = ns.L
  local view = { filter = {}, query = "", sort = "level", desc = true }

  -- toolbar ------------------------------------------------------------------------------------
  local page = W.Page(panel)
  local main, bar = page.Body, page.Bar

  local search = page:Left(W.EditBox(bar, W.SEARCH_W), 6) -- 6: the edit box art starts left of its frame
  search.Hint = W.Text(search, "GameFontDisableSmall", L.SEARCH_MEMBERS)
  search.Hint:SetPoint("LEFT", 2, 0)
  search:SetScript("OnTextChanged", function(self)
    view.query = self:GetText() or ""
    self.Hint:SetShown(view.query == "")
    view:Refresh()
  end)
  search:SetScript("OnEnterPressed", search.ClearFocus)

  -- left-click: only this value; right-click: hide it (several at once), everyone else stays.
  -- "All" clears both.
  local function All(key, notKey)
    return { text = L.ALL, checked = view.filter[key] == nil and not next(view.filter[notKey] or {}),
      onClick = function() view.filter[notKey] = nil; view:SetFilterValue(key, nil) end }
  end
  local function Value(key, notKey, value, text, color)
    local hidden = view.filter[notKey] and view.filter[notKey][value]
    return { text = text, color = color, checked = view.filter[key] == value, crossed = hidden and true or nil,
      onClick = function()
        if view.filter[notKey] then view.filter[notKey][value] = nil end
        view:SetFilterValue(key, value)
      end,
      onRightClick = function() view:ToggleHidden(key, notKey, value) end }
  end
  local HINT = { text = L.FILTER_HIDE_HINT, disabled = true }

  view.ClassButton = W.MenuButton(bar, L.FILTER_CLASS, function()
    local items = { All("classFile", "notClass") }
    for _, classFile in ipairs(CLASSES) do
      local r, g, b = W.ClassColor(classFile)
      items[#items + 1] = Value("classFile", "notClass", classFile, ClassLabel(classFile), { r, g, b })
    end
    items[#items + 1] = HINT
    return items
  end, 90, 150)
  page:Left(view.ClassButton, 8)

  -- the guild's ranks that have members, the guild master's first
  view.RankButton = W.MenuButton(bar, L.FILTER_RANK, function()
    local items = { All("rankIndex", "notRank") }
    for _, rank in ipairs(view.ranks or {}) do
      items[#items + 1] = Value("rankIndex", "notRank", rank.index, rank.name)
    end
    items[#items + 1] = HINT
    return items
  end, 90, 170)
  page:Left(view.RankButton)

  for _, button in ipairs({ view.ClassButton, view.RankButton }) do
    button:SetScript("OnEnter", function(self)
      if not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(self.tip)
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end

  local function Check(label, anchor, onClick)
    local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate"))
    check:SetSize(24, 24)
    check:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
    check:SetScript("OnClick", onClick)
    check.Label = W.Text(bar, "GameFontHighlightSmall", label)
    check.Label:SetPoint("LEFT", check, "RIGHT", 0, 0)
    return check
  end
  local onlineCheck = Check(L.ONLINE_ONLY, view.RankButton, function(self) view:SetFilterValue("onlineOnly", self:GetChecked() or nil) end)
  view.OnlineCheck = onlineCheck
  -- members whose public note is empty: who still needs one
  view.NoNoteCheck = Check(L.NO_NOTE, onlineCheck.Label, function(self) view.noNote = self:GetChecked() or nil; view:Refresh() end)
  -- the same for the officer note, only for those who may read it
  view.NoOfficerNoteCheck = Check(L.NO_OFFICER_NOTE, view.NoNoteCheck.Label, function(self)
    view.noOfficerNote = self:GetChecked() or nil
    view:Refresh()
  end)
  view.FoldCheck = Check(L.FOLD_TWINKS, view.NoOfficerNoteCheck.Label, function(self) view.fold = self:GetChecked() or nil; view:Refresh() end)

  -- Manage: pick members (click, Shift+click for a range) and promote, demote or remove them, one
  -- secure click each (UI.RunBatch). Only for those who may do one of the three.
  view.picked = {}
  view.ManageButton = W.Button(bar, L.MANAGE, function() view:SetManaging(not view.managing) end, 80, { small = true })
  W.Tooltip(view.ManageButton, L.MANAGE, L.MANAGE_TIP)
  view.ManageBar = ns.CreateFrame("Frame", nil, bar)
  view.ManageBar:SetPoint("LEFT", view.RankButton, "RIGHT", 10, 0)
  view.ManageBar:SetSize(10, 24)
  view.ManageBar:Hide()
  local pickAll = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, view.ManageBar, "UICheckButtonTemplate"))
  pickAll:SetSize(24, 24)
  pickAll:SetPoint("LEFT", 0, 0)
  pickAll:SetScript("OnClick", function(self) view:PickAll(self:GetChecked()) end)
  pickAll.Label = W.Text(view.ManageBar, "GameFontHighlightSmall", L.PICK_ALL)
  pickAll.Label:SetPoint("LEFT", pickAll, "RIGHT", 0, 0)
  view.PickAllCheck = pickAll
  view.PickedText = W.Text(view.ManageBar, "GameFontNormalSmall")
  view.PickedText:SetPoint("LEFT", pickAll.Label, "RIGHT", 12, 0)
  view.BatchButtons = {}
  local anchor = view.PickedText
  for _, kind in ipairs({ "promote", "demote", "remove" }) do
    local button = W.Button(view.ManageBar, L["BATCH_" .. kind:upper()], function() view:StartBatch(kind) end, 80, { small = true })
    button:SetPoint("LEFT", anchor, "RIGHT", anchor == view.PickedText and 12 or 4, 0)
    view.BatchButtons[kind] = button
    anchor = button
  end
  view.Reset = W.Button(bar, L.RESET, function()
    view.filter, view.noNote, view.noOfficerNote = {}, nil, nil
    search:SetText("")
    onlineCheck:SetChecked(false)
    view.NoNoteCheck:SetChecked(false)
    view.NoOfficerNoteCheck:SetChecked(false)
    view:Refresh()
  end, 70, { small = true })
  page:Right(view.ManageButton)
  page:Right(view.Reset)

  -- header -------------------------------------------------------------------------------------
  -- the list box fills the body like every view's boxes; the column header is its first row
  local listBox = W.Box(main)
  listBox:SetAllPoints()
  local header = ns.CreateFrame("Frame", nil, listBox)
  header:SetPoint("TOPLEFT", 0, -4)
  header:SetPoint("RIGHT", listBox, "RIGHT", 0, 0)
  header:SetHeight(20)
  local headerLine = header:CreateTexture(nil, "ARTWORK")
  headerLine:SetPoint("BOTTOMLEFT", 6, -1)
  headerLine:SetPoint("BOTTOMRIGHT", -6, -1)
  headerLine:SetHeight(1)
  headerLine:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.3)
  view.Headers = {}
  for _, column in ipairs(COLUMNS) do
    local button = ns.CreateFrame("Button", nil, header)
    button:SetHeight(20)
    button.Text = W.Text(button, "GameFontNormalSmall", L["COL_" .. column.key:upper()])
    button.Text:SetPoint("LEFT", 0, 0)
    button.Text:SetPoint("RIGHT", 0, 0)
    button.Text:SetJustifyH("LEFT")
    button.Text:SetWordWrap(false)
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    if not UNSORTED[column.key] then
      button:SetScript("OnClick", function()
        if view.sort == column.key then view.desc = not view.desc else view.sort, view.desc = column.key, column.desc or false end
        view:Refresh()
      end)
    end
    view.Headers[column.key] = button
  end

  -- The last visible column fills the remaining width. The officer note requires permission.
  local function PlaceCells(row)
    for _, column in ipairs(view.columns) do
      local cell = row.Cells[column.key]
      cell:ClearAllPoints()
      cell:SetPoint("LEFT", column.x - 4, 0)
      if column.last then
        cell:SetPoint("RIGHT", row, "RIGHT", -4, 0)
      else
        cell:SetWidth(column.width)
      end
    end
  end

  local function LayoutColumns()
    if view.columns and view.columnsOfficer == view.viewOfficer then return end
    view.columnsOfficer = view.viewOfficer
    view.columns = {}
    local x, buttons = 8, {}
    for _, column in ipairs(COLUMNS) do
      local button = view.Headers[column.key]
      local shown = column.key ~= "officerNote" or view.viewOfficer
      button:ClearAllPoints()
      button:SetShown(shown)
      if shown then
        local last = column.key == (view.viewOfficer and "officerNote" or "note")
        view.columns[#view.columns + 1] = { key = column.key, x = x, width = column.width, last = last }
        button:SetPoint("LEFT", x, 0)
        if last then
          button:SetPoint("RIGHT", header, "RIGHT", -26, 0)
        else
          button:SetWidth(column.width)
        end
        x = x + column.width + 6
        buttons[#buttons + 1] = button
      end
    end
    for _, row in pairs(view.List.rows) do PlaceCells(row) end
    if ns.Pad.Active() then ns.Pad.Row(buttons) end
  end

  function view:OnHide()
    if self.managing then
      self.managing, self.picked, self.pickFrom = false, {}, nil
      self.ManageButton:SetText(L.MANAGE)
    end
  end

  view.List = W.ScrollList(listBox, ROW, function(row)
    row:EnableMouse(true)
    row.Cells = {}
    for _, column in ipairs(COLUMNS) do
      local cell = W.Text(row, "GameFontHighlightSmall")
      cell:SetWordWrap(false)
      row.Cells[column.key] = cell
    end
    PlaceCells(row)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    row.Highlight = highlight
    -- section header ("Online · 5"): label on the left, a hairline to the right edge
    row.Section = W.Text(row, "GameFontNormalSmall")
    row.Section:SetPoint("LEFT", 4, 0)
    row.SectionLine = row:CreateTexture(nil, "ARTWORK")
    row.SectionLine:SetHeight(1)
    row.SectionLine:SetPoint("LEFT", row.Section, "RIGHT", 8, 0)
    row.SectionLine:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.SectionLine:SetColorTexture(1, 1, 1, 0.12)
    -- the pick box of the "Manage" mode, over the level; only a picture: the row takes the click
    row.Pick = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate"))
    row.Pick:SetSize(18, 18)
    row.Pick:SetPoint("LEFT", 6, 0)
    row.Pick:EnableMouse(false)
    row.Pick:Hide()
    row:SetScript("OnMouseUp", function(self, button)
      if not self.member then return end
      if view.managing and button ~= "RightButton" then
        view:TogglePick(self.member.key, IsShiftKeyDown())
      elseif button == "RightButton" then
        UI.MemberMenu(self.member, self)
      else
        UI.MemberClick(self.member)
      end
    end)
    row:SetScript("OnEnter", function(self) if self.member then UI.MemberTooltip(self, self.member) end end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- the score cell: the shared score panel (UI/ScorePanel.lua) instead of the row tooltip; a click
    -- there does what one on the row does
    local hit = ns.CreateFrame("Frame", nil, row)
    hit:SetAllPoints(row.Cells.score)
    hit:EnableMouse(true)
    hit:Hide()
    hit:SetScript("OnEnter", function()
      GameTooltip:Hide()
      if row.member then UI.ScorePanel.Show(hit, row.member.key, "right") end
    end)
    hit:SetScript("OnLeave", function() UI.ScorePanel.Hide() end)
    hit:SetScript("OnMouseUp", function(_, button) row:GetScript("OnMouseUp")(row, button) end)
    row.ScoreHit = hit
  end, function(row, item)
    local m = item.m
    row.member = m
    local c = row.Cells
    local isHeader = item.header ~= nil
    row.Section:SetShown(isHeader)
    row.SectionLine:SetShown(isHeader)
    row.Highlight:SetAlpha(isHeader and 0 or 1)
    for key, cell in pairs(c) do
      cell:SetShown(not isHeader and (key ~= "officerNote" or view.viewOfficer))
    end
    row.Pick:SetShown(view.managing and not isHeader or false)
    if isHeader then
      row.Section:SetText(item.header)
      if item.online then row.Section:SetTextColor(unpack(ONLINE_COLOR)) else row.Section:SetTextColor(0.6, 0.6, 0.6) end
      row.ScoreHit:Hide()
      return
    end
    local dim = not m.online
    row.Pick:SetChecked(view.picked[m.key] == true)
    c.level:SetText(view.managing and "" or m.level)
    -- twinks under their main are indented; a folded main shows how many hang on it
    local name, nameAlpha = UI.MemberNameText(m.name, m.classFile, m.online, view.style)
    if item.child then name = "      " .. name .. "  |cff8f8268" .. L.TWINK .. "|r" end
    if item.more then name = name .. "  |cff8f8268+" .. item.more .. "|r" end
    c.name:SetText(name)
    c.zone:SetText(m.zone or "")
    c.rank:SetText(m.rank or "")
    c.ilvl:SetText(m.ilvl and (string.format("%.1f", m.ilvl / 10):gsub("%.", L.DECIMAL_MARK)) or "")
    -- the score belongs to the player: on the main (or a character without family), not on its twinks
    local score = m.score and not (m.mainKey and m.mainKey ~= m.key)
    c.score:SetText(score and tostring(m.score) or "")
    row.ScoreHit:SetShown(score or false)
    c.lastOnline:SetText(ns.Roster.LastOnlineText(m))
    c.note:SetText((m.note and m.note ~= "") and m.note or ("|cffff9a5a" .. L.NO_NOTE_CELL .. "|r"))
    c.officerNote:SetText(not view.viewOfficer and ""
      or (m.officerNote and m.officerNote ~= "") and m.officerNote or ("|cffff9a5a" .. L.NO_NOTE_CELL .. "|r"))
    for key, cell in pairs(c) do
      if key ~= "name" and key ~= "note" and key ~= "officerNote" then
        if dim then cell:SetTextColor(0.6, 0.6, 0.6) else cell:SetTextColor(1, 1, 1) end
      end
    end
    for _, cell in ipairs({ c.note, c.officerNote }) do
      if dim then cell:SetTextColor(0.6, 0.6, 0.6) else cell:SetTextColor(1, 1, 1) end
    end
    if m.online then c.lastOnline:SetTextColor(unpack(ONLINE_COLOR)) end
    c.name:SetAlpha(nameAlpha)
  end)
  view.List:SetPoint("TOPLEFT", 4, -28)
  view.List:SetPoint("BOTTOMRIGHT", -26, 4)

  -- how many of the members the filters leave: in the toolbar, left of the reset button
  view.Summary = page:Right(W.Text(bar, "GameFontDisableSmall"), 10)
  view.Summary:SetJustifyH("RIGHT")
  view.Summary:SetWordWrap(false)

  -- The filter labels change width with their counts. Keep the summary clear of the last one.
  function view:FitSummary()
    if not self.summary then return end
    self.Summary:SetShown(not self.managing)
    if self.managing then return end
    local last = (self.FoldCheck.Label:IsShown() and self.FoldCheck.Label)
      or (self.viewOfficer and self.NoOfficerNoteCheck.Label) or self.NoNoteCheck.Label
    local right, lastRight = self.Summary:GetRight(), last:GetRight()
    local room = right and lastRight and right - lastRight - 8 or math.huge
    self.Summary:SetText(self.summary)
    if (self.Summary:GetStringWidth() or 0) > room then self.Summary:SetText(self.shortSummary) end
    self.Summary:SetShown((self.Summary:GetStringWidth() or 0) <= room)
  end
  bar:HookScript("OnSizeChanged", function() view:FitSummary() end)

  -- behaviour ----------------------------------------------------------------------------------
  function view:SetFilterValue(key, value)
    self.filter[key] = value
    if key == "bracket" then self.filter.level = nil end -- the level menu replaces a single level from the overview
    self:Refresh()
  end

  -- hides a value or shows it again; hiding the one value the filter shows clears that filter
  function view:ToggleHidden(key, notKey, value)
    local hidden = self.filter[notKey] or {}
    hidden[value] = not hidden[value] or nil
    self.filter[notKey] = next(hidden) and hidden or nil
    if hidden[value] and self.filter[key] == value then self.filter[key] = nil end
    self:Refresh()
  end

  function view:SetFilter(filter)
    self.filter = filter or {}
    if self.filter.scoreBucket then self.sort, self.desc = "score", true end -- the most active first
    self.OnlineCheck:SetChecked(self.filter.onlineOnly and true or false)
    self:Refresh()
  end

  -- a set filter shows only its value (the full text is in the tooltip), so the toolbar fits
  local function Label(button, base, value)
    button:SetText(value or base)
    button.tip = value and L.LABEL_VALUE:format(base, value) or nil
  end

  -- "not Alt, Twink": the hidden values in the menu's order, nil when none
  local function Hidden(list, hidden, keyAndText)
    if not hidden or not next(hidden) then return nil end
    local names = {}
    for _, entry in ipairs(list or {}) do
      local key, text = keyAndText(entry)
      if hidden[key] then names[#names + 1] = text end
    end
    if #names == 0 then return nil end
    return L.FILTER_NOT:format(table.concat(names, ", "))
  end

  -- "Manage" ----------------------------------------------------------------------------------------
  function view:SetManaging(on)
    self.managing = on and true or false
    self.picked, self.pickFrom = {}, nil
    self.ManageButton:SetText(self.managing and L.MANAGE_DONE or L.MANAGE)
    self:Refresh()
  end

  -- click: this member in or out; Shift+click: everyone shown between the last click and this one in
  function view:TogglePick(key, range)
    local order = UI.memberOrder or {}
    local from, to
    if range and self.pickFrom then
      for i, k in ipairs(order) do
        if k == self.pickFrom then from = i end
        if k == key then to = i end
      end
    end
    if from and to then
      if from > to then from, to = to, from end
      for i = from, to do self.picked[order[i]] = true end
    else
      self.picked[key] = not self.picked[key] or nil
    end
    self.pickFrom = key
    self:Refresh()
  end

  function view:PickAll(on)
    self.picked = {}
    if on then
      for _, key in ipairs(UI.memberOrder or {}) do self.picked[key] = true end
    end
    self:Refresh()
  end

  -- the picks in the list's order, picks the filters hide now after them; only members still in the guild
  function view:PickedKeys()
    local keys, seen = {}, {}
    for _, key in ipairs(UI.memberOrder or {}) do
      if self.picked[key] and ns.Roster.Find(key) then keys[#keys + 1] = key; seen[key] = true end
    end
    local rest = {}
    for key in pairs(self.picked) do
      if not seen[key] and ns.Roster.Find(key) then rest[#rest + 1] = key end
    end
    table.sort(rest)
    for _, key in ipairs(rest) do keys[#keys + 1] = key end
    return keys
  end

  -- removing asks once with the names; rank changes start right away (each step is its own click anyway)
  function view:StartBatch(kind)
    local keys = self:PickedKeys()
    if #keys == 0 then return end
    local function Run()
      UI.RunBatch(kind, keys, function()
        if view.managing then view:SetManaging(false) elseif panel:IsVisible() then view:Refresh() end
      end)
    end
    if kind ~= "remove" then return Run() end
    local names = {}
    for i = 1, math.min(#keys, 10) do
      local m = ns.Roster.Find(keys[i])
      names[#names + 1] = W.ClassName(m.name, m.classFile)
    end
    local list = table.concat(names, ", ")
    if #keys > 10 then list = list .. " " .. L.BATCH_MORE:format(#keys - 10) end
    UI.Confirm(L.BATCH_REMOVE_CONFIRM:format(#keys, list), { run = Run }, L.REMOVE_BUTTON, true)
  end

  function view:RefreshManage(can)
    local allowed = can.promote or can.demote or can.remove
    if not allowed and self.managing then
      self.managing, self.picked = false, {}
      self.ManageButton:SetText(L.MANAGE)
    end
    self.ManageButton:SetShown(allowed or false)
    self.ManageBar:SetShown(self.managing or false)
    if not self.managing then return end
    local count = #self:PickedKeys()
    self.PickedText:SetText(L.PICKED_N:format(count))
    local shown = UI.memberOrder or {}
    local all = #shown > 0
    for _, key in ipairs(shown) do all = all and self.picked[key] == true end
    self.PickAllCheck:SetChecked(all)
    for kind, button in pairs(self.BatchButtons) do button:SetEnabled(count > 0 and can[kind] and true or false) end
  end

  local function ShowCheck(check, shown)
    check:SetShown(shown)
    check.Label:SetShown(shown)
  end

  function view:Refresh()
    -- officer note column and filter only for those who may read officer notes
    self.viewOfficer = ns.Roster.Can().viewOfficer and true or false
    LayoutColumns()
    -- twinks under their main, or every character on its own (settings.memberTwinks, the options)
    self.flat = ns.Settings().memberTwinks == false
    local filters = not self.managing
    ShowCheck(self.OnlineCheck, filters)
    ShowCheck(self.NoNoteCheck, filters)
    ShowCheck(self.NoOfficerNoteCheck, filters and self.viewOfficer)
    ShowCheck(self.FoldCheck, filters and not self.flat)
    if not self.viewOfficer then self.noOfficerNote = nil; self.NoOfficerNoteCheck:SetChecked(false) end
    self.FoldCheck:ClearAllPoints()
    self.FoldCheck:SetPoint("LEFT", self.viewOfficer and self.NoOfficerNoteCheck.Label or self.NoNoteCheck.Label, "RIGHT", 6, 0)
    local members = ns.Roster.Members()
    local guild, db = ns.GuildData(), ns.DB()
    local mains = ns.Family.Mains(members, guild and guild.families, db and db.ownChars)
    local rankNames, noNote, noOfficerNote = {}, 0, 0
    for _, m in ipairs(members) do
      m.ilvl = ItemLevel(guild, m)
      m.mainKey = mains[m.key]
      m.score = ns.GameActivity.ScoreOf(m.key)
      m.scoreBucket = ns.Activity.Bucket(m.score)
      m.raidKill = self.filter.raidKill and HasRaidKill(guild, m, self.filter.raidKill) or nil
      if type(m.rankIndex) == "number" and not rankNames[m.rankIndex] then rankNames[m.rankIndex] = m.rank or "" end
      if not m.note or m.note == "" then noNote = noNote + 1 end
      if not m.officerNote or m.officerNote == "" then noOfficerNote = noOfficerNote + 1 end
    end
    self.ranks = {}
    for index, name in pairs(rankNames) do self.ranks[#self.ranks + 1] = { index = index, name = name } end
    table.sort(self.ranks, function(a, b) return a.index < b.index end)
    -- a rank nobody holds any more is no filter
    if self.filter.rankIndex and not rankNames[self.filter.rankIndex] then self.filter.rankIndex = nil end
    if self.filter.notRank then
      for index in pairs(self.filter.notRank) do
        if not rankNames[index] then self.filter.notRank[index] = nil end
      end
      if not next(self.filter.notRank) then self.filter.notRank = nil end
    end

    local list = ns.Search.Members(members, self.filter, self.query, ns.TradeSkill.ProfsOf)
    local kept = {}
    for _, m in ipairs(list) do
      if (not self.noNote or not m.note or m.note == "")
        and (not self.noOfficerNote or not m.officerNote or m.officerNote == "") then
        kept[#kept + 1] = m
      end
    end
    ns.Search.SortMembers(kept, self.sort, self.desc)

    -- twinks right under their main (when the main is shown), or folded into it; flat while
    -- looking for members without a note
    -- Two sections, online above offline, each under its own header and sorted on its own. A twink
    -- only hangs under its main while both are in the same section; otherwise it stands alone.
    local items = {}
    local function Section(part, label)
      if #part == 0 then return end
      if label then items[#items + 1] = { header = label:format(#part), online = part[1].online } end
      if self.noNote or self.noOfficerNote or self.flat then
        for _, m in ipairs(part) do items[#items + 1] = { m = m } end
        return
      end
      local shown, twinksOf = {}, {}
      for _, m in ipairs(part) do shown[m.key] = true end
      for _, m in ipairs(part) do
        if m.mainKey and m.mainKey ~= m.key and shown[m.mainKey] then
          twinksOf[m.mainKey] = twinksOf[m.mainKey] or {}
          table.insert(twinksOf[m.mainKey], m)
        end
      end
      for _, m in ipairs(part) do
        local isTwinkUnderMain = m.mainKey and m.mainKey ~= m.key and shown[m.mainKey]
        if not isTwinkUnderMain then
          local twinks = twinksOf[m.key]
          items[#items + 1] = { m = m, more = self.fold and twinks and #twinks or nil }
          if twinks and not self.fold then
            for _, twink in ipairs(twinks) do items[#items + 1] = { m = twink, child = true } end
          end
        end
      end
    end
    local online, offline = {}, {}
    for _, m in ipairs(kept) do
      if m.online then online[#online + 1] = m else offline[#offline + 1] = m end
    end
    self.style = UI.MemberStyle()
    if self.style == "sections" then
      Section(online, L.SECTION_ONLINE)
      Section(offline, L.OFFLINE_N)
    else
      Section(kept) -- one list in the chosen sort order
    end
    self.List:SetItems(items)
    -- the character page browses in this order (UI/CharacterPage.lua)
    local order = {}
    for _, item in ipairs(items) do
      if item.m then order[#order + 1] = item.m.key end
    end
    UI.memberOrder = order
    -- level and profession have no menu here; a drill-down from the overview names them in the summary
    local summary = L.SHOWN_COUNT:format(#kept, #members)
    local level = (self.filter.level and tostring(self.filter.level))
      or (self.filter.bracket and ns.Census.BracketLabel(self.filter.bracket))
    if level then summary = L.FILTER_LEVEL .. " " .. level .. ns.L.SEP .. summary end
    if self.filter.skillLine then summary = ns.TradeSkill.Name(self.filter.skillLine) .. ns.L.SEP .. summary end
    if self.filter.scoreBucket then summary = L["SCORE_" .. self.filter.scoreBucket] .. ns.L.SEP .. summary end
    if self.filter.ilvl then summary = L.ILVL .. " " .. self.filter.ilvl .. ns.L.SEP .. summary end
    if self.filter.raidKill then summary = RaidTitle(self.filter.raidKill) .. ns.L.SEP .. summary end
    self.summary, self.shortSummary = summary, #kept .. " / " .. #members
    self:RefreshManage(ns.Roster.Can())
    self.NoNoteCheck.Label:SetText(L.NO_NOTE .. " |cffffd100" .. noNote .. "|r")
    self.NoOfficerNoteCheck.Label:SetText(L.NO_OFFICER_NOTE .. " |cffffd100" .. noOfficerNote .. "|r")
    Label(self.RankButton, L.FILTER_RANK, (self.filter.rankIndex and rankNames[self.filter.rankIndex])
      or Hidden(self.ranks, self.filter.notRank, function(rank) return rank.index, rank.name end))
    Label(self.ClassButton, L.FILTER_CLASS, (self.filter.classFile and ClassLabel(self.filter.classFile))
      or Hidden(CLASSES, self.filter.notClass, function(classFile) return classFile, ClassLabel(classFile) end))
    self:FitSummary()
    for key, button in pairs(self.Headers) do
      local text = L["COL_" .. key:upper()]
      if key == self.sort then text = text .. (self.desc and " v" or " ^") end
      button.Text:SetText(text)
    end
  end

  return view
end

-- "today", "3 d ago" for a timestamp
function UI.Age(ts)
  if type(ts) ~= "number" then return "?" end
  local days = math.floor((ns.Now() - ts) / 86400)
  if days <= 0 then return ns.L.TODAY end
  return ns.L.DAYS_AGO:format(days)
end

UI.RegisterTab("members", 2, "TAB_MEMBERS", Build)
