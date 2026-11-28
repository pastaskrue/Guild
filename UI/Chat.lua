local _, ns = ...
local UI = ns.UI

-- The Chat tab: guild or officer chat with times, day lines and a "new since your last login" line,
-- an input line, and everyone online next to it. Messages come from the guild's chat streams
-- (C_Club), which keep the history from before you logged in.

local HISTORY_SIZE = 200
local ONLINE_SORTS = {
  { key = "level", text = "By level", descending = true },
  { key = "name", text = "By name" },
  { key = "zone", text = "By zone" },
}

local page
local channel = Enum.ClubStreamType.Guild
local loadedStream -- the stream currently shown
local onlineSort = ONLINE_SORTS[1]
local previousLogout -- when the last session ended, for the "new since" line

local function getStream()
  local guild = ns.Roster.Get()
  if not guild then
    return
  end
  for _, stream in ipairs(C_Club.GetStreams(guild.id) or {}) do
    if stream.streamType == channel then
      return guild.id, stream.streamId
    end
  end
end

local function channelColor()
  local info = ChatTypeInfo[channel == Enum.ClubStreamType.Officer and "OFFICER" or "GUILD"]
  return CreateColor(info.r, info.g, info.b)
end

local function channelName()
  return channel == Enum.ClubStreamType.Officer and "Officer" or "Guild"
end

-- Message lines

local function dayLabel(seconds)
  local today = date("*t")
  local day = date("*t", seconds)
  if day.year == today.year and day.yday == today.yday then
    return "Today"
  elseif day.year == today.year and day.yday == today.yday - 1 then
    return "Yesterday"
  end
  return date("%A, %d %B", seconds)
end

local function addLine(text, color)
  page.messages:AddMessage(text, color.r, color.g, color.b)
end

local function addMessage(message)
  local seconds = message.messageId.epoch / 1000000
  local day = date("%Y%j", seconds)
  if day ~= page.lastDay then
    page.lastDay = day
    addLine(("—— %s ——"):format(dayLabel(seconds)), UI.GOLD)
  end
  if page.newDivider and previousLogout and seconds > previousLogout then
    page.newDivider = false
    addLine("—— New since your last login ——", UI.ORANGE)
  end

  local author = message.author or {}
  local name = author.name or "?"
  local classInfo = author.classID and C_CreatureInfo.GetClassInfo(author.classID)
  local coloredName = classInfo and UI.ColorText(name, UI.ClassColor(classInfo.classFile)) or name
  local content = message.destroyed and UI.ColorText("(message removed)", UI.GRAY) or message.content or ""
  local line = ("%s %s: %s"):format(date("%H:%M", seconds), GetPlayerLink(name, ("[%s]"):format(coloredName)), content)
  addLine(line, channelColor())
end

local function showHistory()
  local clubID, streamID = getStream()
  page.messages:Clear()
  page.lastDay, page.newDivider = nil, true
  loadedStream = streamID
  if not clubID then
    addLine("The guild chat isn't available yet.", UI.GRAY)
    return
  end

  local ranges = C_Club.GetMessageRanges(clubID, streamID)
  local newest = ranges and ranges[#ranges] and ranges[#ranges].newestMessageId
  if not newest then
    C_Club.RequestMoreMessagesBefore(clubID, streamID, nil, HISTORY_SIZE)
    addLine("Loading chat ...", UI.GRAY)
    return
  end
  for _, message in ipairs(C_Club.GetMessagesBefore(clubID, streamID, newest, HISTORY_SIZE) or {}) do
    addMessage(message)
  end
  C_Club.AdvanceStreamViewMarker(clubID, streamID)
end

local function send(box)
  local text = box:GetText():match("^%s*(.-)%s*$")
  local clubID, streamID = getStream()
  if text == "" or not clubID then
    return
  end
  if not C_Club.IsSubscribedToStream(clubID, streamID) or not pcall(C_Club.SendMessage, clubID, streamID, text) then
    UIErrorsFrame:AddMessage(ERR_GUILD_PERMISSIONS, UI.RED:GetRGBA())
    return
  end
  box:SetText("")
end

-- Online list

local function onlineRows()
  local guild = ns.Roster.Get()
  local rows = {}
  for _, member in pairs(guild and guild.members or {}) do
    if member.online then
      rows[#rows + 1] = member
    end
  end
  return rows, guild
end

local function refresh()
  local clubID, streamID = getStream()
  if clubID and streamID ~= loadedStream then
    showHistory()
  end
  local rows, guild = onlineRows()
  page.onlineCount:SetText(guild and ("%d / %d online"):format(#rows, guild.size) or "")
  page.online:SetRows(rows)
end

local function showChannelName()
  page.channel:SetText(channelName())
  page.inputLabel:SetText(UI.ColorText(channelName() .. ":", channelColor()))
  page.input:SetTextInsets(page.inputLabel:GetStringWidth() + 8, 4, 0, 0)
end

local function setChannel(streamType)
  channel = streamType
  showChannelName()
  showHistory()
end

local function invite()
  StaticPopupDialogs.GUILD_ADDON_INVITE = StaticPopupDialogs.GUILD_ADDON_INVITE
    or {
      text = "Invite a player to the guild:",
      button1 = ACCEPT,
      button2 = CANCEL,
      hasEditBox = true,
      maxLetters = 48,
      timeout = 0,
      whileDead = true,
      hideOnEscape = true,
      OnAccept = function(self)
        C_GuildInfo.Invite((self.editBox or self.EditBox):GetText())
      end,
      EditBoxOnEnterPressed = function(box)
        C_GuildInfo.Invite(box:GetText())
        box:GetParent():Hide()
      end,
    }
  StaticPopup_Show("GUILD_ADDON_INVITE")
end

local function createChat(panel)
  local messages = CreateFrame("ScrollingMessageFrame", nil, panel)
  messages:SetPoint("TOPLEFT", 10, -8)
  messages:SetPoint("BOTTOMRIGHT", -28, 38)
  messages:SetFontObject(ChatFontNormal)
  messages:SetJustifyH("LEFT")
  messages:SetFading(false)
  messages:SetMaxLines(1000)
  messages:SetHyperlinksEnabled(true)
  messages:SetScript("OnHyperlinkClick", function(_, link, text, button)
    SetItemRef(link, text, button)
  end)
  messages:EnableMouseWheel(true)
  messages:SetScript("OnMouseWheel", function(self, delta)
    if delta > 0 then
      self:ScrollUp()
    else
      self:ScrollDown()
    end
  end)
  local scrollBar = CreateFrame("EventFrame", nil, panel, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", messages, "TOPRIGHT", 8, 0)
  scrollBar:SetPoint("BOTTOMLEFT", messages, "BOTTOMRIGHT", 8, 0)
  ScrollUtil.InitScrollingMessageFrameWithScrollBar(messages, scrollBar)
  page.messages = messages

  local input = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
  input:SetPoint("BOTTOMLEFT", 14, 8)
  input:SetPoint("BOTTOMRIGHT", -10, 8)
  input:SetHeight(24)
  input:SetAutoFocus(false)
  input:SetFontObject(ChatFontNormal)
  input:SetScript("OnEnterPressed", send)
  input:SetScript("OnEscapePressed", input.ClearFocus)
  page.inputLabel = UI.Text(input, "ChatFontNormal")
  page.inputLabel:SetPoint("LEFT", 2, 0)
  page.input = input
end

local function createOnline(panel)
  page.online = UI.Table(panel, {
    hideHeader = true,
    sortKey = onlineSort.key,
    descending = onlineSort.descending,
    columns = {
      { key = "level", width = 34, color = function()
        return UI.GRAY
      end },
      { key = "name", color = function(row)
        return UI.ClassColor(row.class)
      end },
      { key = "zone", width = 150, align = "RIGHT", color = function()
        return UI.GRAY
      end },
    },
    onClick = function(row, button)
      if button == "RightButton" then
        UI.ShowMemberMenu(page, row)
      elseif UI.ShowCharacter then
        UI.ShowCharacter(row.guid)
      end
    end,
  })
  page.online.frame:SetPoint("TOPLEFT", 6, -6)
  page.online.frame:SetPoint("BOTTOMRIGHT", -4, 6)
end

local function create(frame)
  page = frame

  page.channel = UI.Dropdown(page, 140, function(_, root)
    root:CreateRadio("Guild", function()
      return channel == Enum.ClubStreamType.Guild
    end, setChannel, Enum.ClubStreamType.Guild)
    if C_GuildInfo.IsGuildOfficer() then
      root:CreateRadio("Officer", function()
        return channel == Enum.ClubStreamType.Officer
      end, setChannel, Enum.ClubStreamType.Officer)
    end
  end)
  page.channel:SetPoint("TOPLEFT", UI.TOOLBAR_LEFT + 8, -4)

  local inviteButton = UI.Button(page, "Invite member", 130, invite)
  inviteButton:SetPoint("TOPRIGHT", -6, -4)
  inviteButton:SetEnabled(CanGuildInvite())
  local sort = UI.Dropdown(page, 120, function(_, root)
    for _, option in ipairs(ONLINE_SORTS) do
      root:CreateRadio(option.text, function()
        return onlineSort == option
      end, function()
        onlineSort = option
        page.sort:SetText(option.text)
        page.online.sortKey, page.online.descending = option.key, option.descending
        page.online:Refresh()
      end)
    end
  end)
  sort:SetPoint("RIGHT", inviteButton, "LEFT", -8, 0)
  sort:SetText(onlineSort.text)
  page.sort = sort
  page.onlineCount = UI.Text(page, "GameFontNormal")
  page.onlineCount:SetPoint("RIGHT", sort, "LEFT", -10, 0)

  local onlinePanel = UI.Panel(page)
  onlinePanel:SetPoint("TOPRIGHT", 0, UI.CONTENT_TOP)
  onlinePanel:SetPoint("BOTTOMRIGHT")
  onlinePanel:SetWidth(380)
  local chatPanel = UI.Panel(page)
  chatPanel:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  chatPanel:SetPoint("BOTTOMRIGHT", onlinePanel, "BOTTOMLEFT", -8, 0)

  createChat(chatPanel)
  createOnline(onlinePanel)
  showChannelName()

  -- Follow the stream live while the page is open.
  local function onShow()
    local clubID, streamID = getStream()
    if clubID then
      C_Club.FocusStream(clubID, streamID)
    end
    showHistory()
  end
  page:SetScript("OnShow", onShow)
  page:SetScript("OnHide", function()
    local clubID, streamID = getStream()
    if clubID then
      C_Club.UnfocusStream(clubID, streamID)
    end
    page.input:ClearFocus()
  end)
  page:RegisterEvent("CLUB_MESSAGE_ADDED")
  page:RegisterEvent("CLUB_MESSAGE_HISTORY_RECEIVED")
  page:SetScript("OnEvent", function(_, event, clubID, streamID, messageID)
    local currentClub, currentStream = getStream()
    if clubID ~= currentClub or streamID ~= currentStream or not page:IsVisible() then
      return
    end
    if event == "CLUB_MESSAGE_ADDED" then
      addMessage(C_Club.GetMessageInfo(clubID, streamID, messageID))
      C_Club.AdvanceStreamViewMarker(clubID, streamID)
    else
      showHistory()
    end
  end)
  onShow()
end

-- Remember when this session ends; the next one marks newer messages.
ns.RegisterEvent("PLAYER_LOGOUT", function()
  local guild = ns.Roster.Get()
  if guild then
    ns.Store.GetGuild(guild.id).lastLogout = GetServerTime()
  end
end)
ns.On("RosterChanged", function()
  local guild = ns.Roster.Get()
  if guild and previousLogout == nil then
    previousLogout = ns.Store.GetGuild(guild.id).lastLogout or false
  end
end)

UI.RegisterTab({ key = "chat", title = "Chat", create = create, refresh = refresh })
