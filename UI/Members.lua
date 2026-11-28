local _, ns = ...
local UI = ns.UI

-- The Members tab: the whole roster with search, filters and sortable columns, grouped Online /
-- Offline. Right-click a member for whisper, invite, rank and note actions.

local GROUP_COLORS = {
  CreateColor(1, 0.82, 0.2),
  CreateColor(0.93, 0.34, 0.27),
  CreateColor(0.38, 0.73, 1),
  CreateColor(0.55, 0.85, 0.36),
  CreateColor(0.78, 0.5, 1),
  CreateColor(1, 0.55, 0.25),
}
local NOT_A_GROUP = { main = true, alt = true, twink = true }

local filters = { classes = {}, groups = {} }
local page

-- Groups come from officer notes like "Main, Core raid": a comma-separated part that at least two
-- members share (and that isn't Main / Alt / Twink) is a group.
local function findGroups(guild)
  local counts = {}
  for _, member in pairs(guild.members) do
    for part in (member.officerNote or ""):gmatch("[^,;/]+") do
      part = part:match("^%s*(.-)%s*$")
      if part ~= "" and not NOT_A_GROUP[part:lower()] then
        counts[part] = (counts[part] or 0) + 1
      end
    end
  end
  local groups = {}
  for name, count in pairs(counts) do
    if count >= 2 then
      groups[#groups + 1] = name
    end
  end
  table.sort(groups)
  local colors = {}
  for index, name in ipairs(groups) do
    colors[name] = GROUP_COLORS[(index - 1) % #GROUP_COLORS + 1]
  end
  return groups, colors
end

local function memberGroup(member, colors)
  for part in (member.officerNote or ""):gmatch("[^,;/]+") do
    part = part:match("^%s*(.-)%s*$")
    if colors[part] then
      return part
    end
  end
end

-- The member menu

local function showNotePopup(member, public)
  StaticPopupDialogs.GUILD_ADDON_NOTE = StaticPopupDialogs.GUILD_ADDON_NOTE
    or {
      text = "%s",
      button1 = ACCEPT,
      button2 = CANCEL,
      hasEditBox = true,
      maxLetters = 31,
      timeout = 0,
      whileDead = true,
      hideOnEscape = true,
      OnShow = function(self, data)
        local box = self.editBox or self.EditBox
        box:SetText(data.note or "")
        box:HighlightText()
      end,
      OnAccept = function(self, data)
        local box = self.editBox or self.EditBox
        C_GuildInfo.SetNote(data.guid, box:GetText(), data.public)
      end,
      EditBoxOnEnterPressed = function(box)
        local popup = box:GetParent()
        C_GuildInfo.SetNote(popup.data.guid, box:GetText(), popup.data.public)
        popup:Hide()
      end,
    }
  local title = (public and "Note for %s" or "Officer note for %s"):format(member.name)
  local note = public and member.note or member.officerNote
  StaticPopup_Show("GUILD_ADDON_NOTE", title, nil, { guid = member.guid, note = note, public = public })
end

local function confirmRemove(member)
  StaticPopupDialogs.GUILD_ADDON_REMOVE = StaticPopupDialogs.GUILD_ADDON_REMOVE
    or {
      text = "Remove %s from the guild?",
      button1 = YES,
      button2 = NO,
      timeout = 0,
      whileDead = true,
      hideOnEscape = true,
      showAlert = true,
      OnAccept = function(_, data)
        C_GuildInfo.RemoveFromGuild(data.guid)
      end,
    }
  StaticPopup_Show("GUILD_ADDON_REMOVE", member.name, nil, { guid = member.guid })
end

-- The right-click menu for a member, used by every page that lists members.
function UI.ShowMemberMenu(owner, member)
  local guild = ns.Roster.Get()
  if not guild then
    return
  end
  local own = guild.members[guild.player]
  local isSelf = member.guid == guild.player
  local outranked = own and member.rankIndex and own.rankIndex and member.rankIndex > own.rankIndex

  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(UI.ColorText(member.name, UI.ClassColor(member.class)))
    if not isSelf then
      root:CreateButton("Whisper", function()
        ChatFrameUtil.SendTell(member.fullName)
      end)
      root:CreateButton("Invite to group", function()
        C_PartyInfo.InviteUnit(member.fullName)
      end)
    end
    if CanEditPublicNote() then
      root:CreateButton("Edit note", function()
        showNotePopup(member, true)
      end)
    end
    if C_GuildInfo.CanEditOfficerNote() then
      root:CreateButton("Edit officer note", function()
        showNotePopup(member, false)
      end)
    end
    if not isSelf and outranked then
      if CanGuildPromote() and member.rankIndex > own.rankIndex + 1 then
        root:CreateButton("Promote", function()
          C_GuildInfo.Promote(member.fullName)
        end)
      end
      if CanGuildDemote() then
        root:CreateButton("Demote", function()
          C_GuildInfo.Demote(member.fullName)
        end)
      end
      if CanGuildRemove() then
        root:CreateButton(UI.ColorText("Remove from guild", UI.RED), function()
          confirmRemove(member)
        end)
      end
    end
  end)
end

-- The table

local function lastOnlineText(row)
  if row.online then
    return UI.ColorText("online", UI.GREEN)
  end
  return UI.FormatAgo(row.lastOnline)
end

local function noteColumn(key, title, width)
  return {
    key = key,
    title = title,
    width = width,
    text = function(row)
      return row[key] ~= "" and row[key] or "no note"
    end,
    color = function(row)
      return row[key] ~= "" and UI.WHITE or UI.ORANGE
    end,
  }
end

local function createColumns(showOfficerNotes)
  local columns = {
    { key = "level", title = "Lvl", width = 44 },
    {
      key = "name",
      title = "Name",
      width = 190,
      render = function(cell, row)
        UI.SetClassIcon(cell:Icon(), row.class)
        cell.text:SetText(row.name)
        cell.text:SetTextColor(UI.ClassColor(row.class):GetRGB())
      end,
    },
    { key = "rank", title = "Rank", width = 120, sort = function(row)
      return row.rankIndex
    end },
    {
      key = "group",
      title = "Group",
      width = 130,
      render = function(cell, row)
        if row.groupColor then
          UI.SetSquare(cell:Icon(), row.groupColor)
        end
        cell.text:SetText(row.group or "–")
        cell.text:SetTextColor((row.groupColor and UI.WHITE or UI.GRAY):GetRGB())
      end,
    },
    { key = "itemLevel", title = "iLvl", width = 56, text = function(row)
      return row.itemLevel and ("%.1f"):format(row.itemLevel) or "–"
    end },
    { key = "zone", title = "Zone", width = 170 },
    {
      key = "lastOnline",
      title = "Last seen",
      width = 100,
      text = lastOnlineText,
      sort = function(row)
        return row.online and math.huge or row.lastOnline
      end,
    },
    {
      key = "addon",
      title = "Addon",
      width = 60,
      align = "CENTER",
      text = function(row)
        return row.addon and "|A:common-icon-checkmark:14:14|a" or ""
      end,
      sort = function(row)
        return row.addon and 1 or 0
      end,
    },
    noteColumn("note", "Note"),
  }
  if showOfficerNotes then
    columns[#columns + 1] = noteColumn("officerNote", "Officer note", 200)
  end
  return columns
end

local function matchesSearch(member, query)
  if query == "" then
    return true
  end
  for _, text in ipairs({ member.name, member.zone, member.note, member.officerNote, member.rank }) do
    if text and text:lower():find(query, 1, true) then
      return true
    end
  end
  return false
end

local function buildRows(guild)
  local query = UI.Query(page.search)
  local groups, colors = findGroups(guild)
  page.groups = groups
  local rows, noNote, noOfficerNote = {}, 0, 0

  for guid, member in pairs(guild.members) do
    local group = memberGroup(member, colors)
    local hiddenAlt = page.collapseAlts:GetChecked() and ns.Roster.FindMain(guild, member)
    local visible = matchesSearch(member, query)
      and (not page.onlineOnly:GetChecked() or member.online)
      and (not next(filters.classes) or filters.classes[member.class])
      and (not next(filters.groups) or filters.groups[group or ""])
      and (not page.withoutNote:GetChecked() or (member.note or "") == "")
      and (not page.withoutOfficerNote:GetChecked() or (member.officerNote or "") == "")
      and not hiddenAlt
    if (member.note or "") == "" then
      noNote = noNote + 1
    end
    if (member.officerNote or "") == "" then
      noOfficerNote = noOfficerNote + 1
    end
    if visible then
      local gear = ns.Sync.Get("gear", guid)
      rows[#rows + 1] = setmetatable({
        group = group,
        groupColor = group and colors[group],
        itemLevel = gear and gear.data.average,
        addon = ns.Sync.IsAddonUser(guid),
        note = member.note or "",
        officerNote = member.officerNote or "",
      }, { __index = member })
    end
  end
  return rows, noNote, noOfficerNote
end

local function refresh()
  local guild = ns.Roster.Get()
  if not guild then
    page.table:SetRows({})
    page.shown:SetText("Not in a guild")
    return
  end
  local rows, noNote, noOfficerNote = buildRows(guild)
  page.withoutNote.count:SetText(noNote)
  page.withoutOfficerNote.count:SetText(noOfficerNote)
  page.shown:SetText(("%d of %d shown"):format(#rows, guild.size))
  page.table:SetRows(rows)
end

local function filterMenu(owner, getOptions, selection)
  MenuUtil.CreateContextMenu(owner, function(_, root)
    for _, option in ipairs(getOptions()) do
      root:CreateCheckbox(option.text, function()
        return selection[option.key]
      end, function()
        selection[option.key] = not selection[option.key] or nil
        refresh()
      end)
    end
  end)
end

local function classOptions()
  local options = {}
  for index = 1, GetNumClasses() do
    local name, file = GetClassInfo(index)
    if name then
      options[#options + 1] = { key = file, text = UI.ColorText(name, UI.ClassColor(file)) }
    end
  end
  return options
end

local function groupOptions()
  local options = { { key = "", text = "No group" } }
  for _, name in ipairs(page.groups or {}) do
    options[#options + 1] = { key = name, text = name }
  end
  return options
end

local function reset()
  page.search:SetText("")
  for _, check in ipairs({ page.onlineOnly, page.withoutNote, page.withoutOfficerNote, page.collapseAlts }) do
    check:SetChecked(false)
  end
  wipe(filters.classes)
  wipe(filters.groups)
  refresh()
end

local function create(frame)
  page = frame

  page.search = UI.SearchBox(page, "Search name, zone, note ...", refresh)
  page.search:SetPoint("TOPLEFT", UI.TOOLBAR_LEFT + 8, -4)
  page.search:SetWidth(240)

  local class = UI.Button(page, "Class", 100)
  class:SetPoint("LEFT", page.search, "RIGHT", 10, 0)
  class:SetScript("OnClick", function(self)
    filterMenu(self, classOptions, filters.classes)
  end)
  local group = UI.Button(page, "Group", 100)
  group:SetPoint("LEFT", class, "RIGHT", 6, 0)
  group:SetScript("OnClick", function(self)
    filterMenu(self, groupOptions, filters.groups)
  end)

  page.onlineOnly = UI.CheckButton(page, "Online only", refresh)
  page.onlineOnly:SetPoint("LEFT", group, "RIGHT", 10, 0)
  page.withoutNote = UI.CheckButton(page, "No note", refresh)
  page.withoutNote:SetPoint("LEFT", page.onlineOnly.label, "RIGHT", 12, -1)
  page.withoutOfficerNote = UI.CheckButton(page, "No officer note", refresh)
  page.withoutOfficerNote:SetPoint("LEFT", page.withoutNote.count, "RIGHT", 12, -1)
  page.collapseAlts = UI.CheckButton(page, "Collapse alts", refresh)
  page.collapseAlts:SetPoint("LEFT", page.withoutOfficerNote.count, "RIGHT", 12, -1)

  local resetButton = UI.Button(page, "Reset", 100, reset)
  resetButton:SetPoint("TOPRIGHT", -6, -4)
  page.shown = UI.Text(page, "GameFontDisable")
  page.shown:SetPoint("RIGHT", resetButton, "LEFT", -10, 0)

  local panel = UI.Panel(page)
  panel:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  panel:SetPoint("BOTTOMRIGHT")
  page.table = UI.Table(panel, {
    columns = createColumns(C_GuildInfo.CanViewOfficerNote()),
    sortKey = "level",
    descending = true,
    section = function(row)
      return row.online and "Online" or "Offline"
    end,
    sections = { "Online", "Offline" },
    onClick = function(row, button)
      if button == "RightButton" then
        UI.ShowMemberMenu(page, row)
      elseif UI.ShowCharacter then
        UI.ShowCharacter(row.guid)
      end
    end,
  })
  page.table.frame:SetPoint("TOPLEFT", 6, -6)
  page.table.frame:SetPoint("BOTTOMRIGHT", -6, 6)
end

UI.RegisterTab({ key = "members", title = "Members", create = create, refresh = refresh })
