-- Guild's options: a window of its own beside Guild's, so a change shows in
-- Guild at once; opened by the cog left of the close button. Its tabs are named like Guild's own and
-- each holds what can be changed on that tab (chat, members, professions, bank); "General" holds
-- what belongs to none of them (member tooltip, resetting everything, Blizzard's own window); "FAQ"
-- answers what players ask again and again.
-- Everything here is the player's own and lives in settings; the guild's settings stay on the info tab.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local WIDTH, HEIGHT = 560, 620
local PREVIEW_ROW = 18 -- the member list's row height
-- who the previews show
-- (level, name, class, online, days offline)
local SAMPLE = {
  { 37, "Ran Fred", "DRUID", true },
  { 34, "Naughty One", "WARRIOR", true },
  { 42, "Syd Syd", "SHAMAN", false, 1 },
  { 35, "Maerith Withersong", "PRIEST", false, 3 },
}
local CARD_W = math.floor((WIDTH - 26 - 12) / 3) -- three style cards across the window

local options

-- The views that show what the options change, when they are built
local function RefreshTab(key)
  local view = UI.TabView(key)
  if not view then return end
  if view.Refresh then ns.SafeCall(view.Refresh, view) end
end

-- false for an unticked box, nil for a ticked one: settings only store what differs from the default
local function Off(check)
  if check:GetChecked() then return nil end
  return false
end

local function Check(parent, label, onClick)
  local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate"))
  check:SetSize(24, 24)
  check:SetScript("OnClick", onClick)
  check.Label = W.Text(parent, "GameFontHighlightSmall", label)
  check.Label:SetPoint("LEFT", check, "RIGHT", 2, 0)
  return check
end

local function Percent(scale)
  return math.floor(scale * 100 + 0.5) .. "%"
end

-- the options are as large as the window they belong to
function UI.OptionsScaleChanged()
  if options and options.SetScale then options:SetScale(UI.Scale()) end
end

-- general ----------------------------------------------------------------------------------------------
local function BuildGeneral(panel)
  local L = ns.L
  local about = W.Box(panel)
  about:SetPoint("TOPLEFT", 0, 0)
  about:SetPoint("TOPRIGHT", 0, 0)
  about:SetHeight(64)
  local icon = W.Icon(about, 40)
  icon.Border:SetPoint("LEFT", 12, 0)
  icon:SetTexture(W.LOGO)
  local name = W.Text(about, "GameFontNormalLarge", ns.NAME)
  name:SetPoint("TOPLEFT", icon.Border, "TOPRIGHT", 12, -4)
  local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or rawget(_G, "GetAddOnMetadata")
  local author = getMeta and getMeta(ns.ADDON, "Author")
  if not author or author == "" then author = "Conoar" end
  local version = ns.Version()
  local details = version == "dev" and L.OPTIONS_AUTHOR:format(author) or L.OPTIONS_ABOUT:format(version, author)
  local info = W.Text(about, "GameFontHighlightSmall", details)
  info:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)

  -- where a member's tooltip stands
  local tooltipLabel = W.Text(panel, "GameFontHighlightSmall", L.OPTIONS_TOOLTIP)
  tooltipLabel:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 8, -22)
  panel.Tooltip = W.MenuButton(panel, "", function()
    local items = {}
    for _, mode in ipairs(UI.TOOLTIP_ANCHORS) do
      items[#items + 1] = { text = L["OPTIONS_TOOLTIP_" .. mode:upper()], checked = UI.TooltipAnchor() == mode,
        onClick = function()
          ns.Settings().tooltipAnchor = mode
          panel:Refresh()
        end }
    end
    return items
  end, 190, 240)
  panel.Tooltip:SetPoint("LEFT", tooltipLabel, "RIGHT", 10, 0)

  -- Window and text scale.
  local scaleLabel = W.Text(panel, "GameFontHighlightSmall", L.OPTIONS_SCALE)
  scaleLabel:SetPoint("TOPLEFT", tooltipLabel, "BOTTOMLEFT", 0, -24)
  -- a slider up to the largest size that fits the screen. The size changes when the mouse lets go:
  -- this window grows with Guild's, and a slider that moves under the mouse cannot be dragged
  panel.ScaleValue = W.Text(panel, "GameFontNormalSmall")
  local largest = math.floor(UI.MaxScale() / UI.SCALE_STEP + 0.001) * UI.SCALE_STEP -- a whole step that still fits
  panel.Scale = W.Slider(panel, 190, UI.SCALE_MIN, math.max(1, math.min(UI.SCALE_MAX, largest)), UI.SCALE_STEP,
    function(value) panel.ScaleValue:SetText(Percent(value)) end,
    function(value)
      UI.SetScale(value)
      panel:Refresh()
    end)
  panel.Scale:SetPoint("LEFT", panel.Tooltip, "LEFT", 0, 0)
  panel.Scale:SetPoint("TOP", scaleLabel, "TOP", 0, 3)
  panel.ScaleValue:SetPoint("LEFT", panel.Scale, "RIGHT", 12, 0)
  local scaleTip = ns.CreateFrame("Frame", nil, panel)
  scaleTip:SetAllPoints(scaleLabel)
  scaleTip:EnableMouse(true)
  W.Tooltip(scaleTip, L.OPTIONS_SCALE, L.OPTIONS_SCALE_TIP)

  -- a guild member reaches the top level (Game/Ding.lua): the banner
  panel.Ding = Check(panel, L.OPTIONS_DING, function(self) ns.Settings().ding60 = Off(self) end)
  panel.Ding:SetPoint("TOPLEFT", scaleLabel, "BOTTOMLEFT", -4, -18)

  -- someone from the guild's blacklist shows up (Game/Blacklist.lua): chat line and sound
  panel.BlacklistAlert = Check(panel, L.OPTIONS_BLACKLIST_ALERT, function(self) ns.Settings().blacklistAlert = Off(self) end)
  panel.BlacklistAlert:SetPoint("TOPLEFT", panel.Ding, "BOTTOMLEFT", 0, -4)

  -- guild events (Game/Events.lua): the reminder 30 minutes before, and taking part in posting it
  panel.EventRemind = Check(panel, L.OPTIONS_EVENT_REMIND, function(self) ns.Settings().eventRemind = Off(self) end)
  panel.EventRemind:SetPoint("TOPLEFT", panel.BlacklistAlert, "BOTTOMLEFT", 0, -4)
  panel.EventPost = Check(panel, L.OPTIONS_EVENT_POST, function(self) ns.Settings().eventPost = Off(self) end)
  panel.EventPost:SetPoint("TOPLEFT", panel.EventRemind, "BOTTOMLEFT", 0, -4)

  local blizzard = W.Button(panel, L.OPEN_BLIZZARD, function()
    options:Hide()
    UI.ShowBlizzard()
  end, 170, { small = true })
  blizzard:SetPoint("TOPLEFT", panel.EventPost, "BOTTOMLEFT", 4, -22)

  -- Restore display and bank settings, including the level-up banner.
  local reset = W.Button(panel, L.OPTIONS_RESET_ALL, function()
    local settings = ns.Settings()
    settings.memberStyle, settings.memberTwinks, settings.chatProfs, settings.tooltipAnchor = nil, nil, nil, nil
    settings.ding60, settings.ding60Post = nil, nil
    settings.bankOpen = nil
    for _, key in ipairs({ "days", "share", "prices", "contents", "page" }) do
      UI.SetBankSetting(key, nil)
    end
    UI.SetScale(nil)
    RefreshTab("bank")
    if options.Panels.bank then options.Panels.bank:Refresh() end
    panel:Refresh()
    RefreshTab("members")
    RefreshTab("chat")
  end, 170, { small = true })
  reset:SetPoint("LEFT", blizzard, "RIGHT", 8, 0)
  W.Tooltip(reset, L.OPTIONS_RESET_ALL, L.OPTIONS_RESET_ALL_TIP)
  panel.ResetAll = reset

  function panel:Refresh()
    self.Tooltip:SetText(L["OPTIONS_TOOLTIP_" .. UI.TooltipAnchor():upper()])
    self.Scale:Set(UI.Scale())
    self.ScaleValue:SetText(Percent(UI.Scale()))
    self.Ding:SetChecked(ns.Settings().ding60 ~= false)
    self.BlacklistAlert:SetChecked(ns.Settings().blacklistAlert ~= false)
    self.EventRemind:SetChecked(ns.Settings().eventRemind ~= false)
    self.EventPost:SetChecked(ns.Settings().eventPost ~= false)
  end
end

-- members: online style ----------------------------------------------------------------------------------
-- One card per style: its name, a line on what it does, and four sample rows drawn the way the list
-- draws them. The chosen card has the gold border and the check mark.
local function BuildStyle(panel)
  local L = ns.L
  panel.Cards = {}
  for i, style in ipairs(UI.MEMBER_STYLES) do
    local sections = style == "sections"
    -- three cards side by side: name and a line on what the style does, the preview under it
    local card = W.Box(panel, 0.08, 0.5)
    card:SetSize(CARD_W, 212)
    card:SetPoint("TOPLEFT", (i - 1) * (CARD_W + 6), 0)
    card.style = style
    card.Mark = card:CreateTexture(nil, "ARTWORK")
    card.Mark:SetSize(18, 18)
    card.Mark:SetPoint("TOPLEFT", 10, -10)
    card.Mark:SetTexture(W.ICON_YES)
    card.Title = W.Text(card, "GameFontNormal", L["OPTIONS_STYLE_" .. style:upper()])
    card.Title:SetPoint("TOPLEFT", 34, -12)
    card.Text = W.Text(card, "GameFontHighlightSmall", L["OPTIONS_STYLE_" .. style:upper() .. "_TEXT"])
    card.Text:SetPoint("TOPLEFT", card.Title, "BOTTOMLEFT", 0, -6)
    card.Text:ClearAllPoints()
    card.Text:SetPoint("TOPLEFT", 10, -34)
    card.Text:SetWidth(CARD_W - 20)
    card.Text:SetSpacing(3)

    -- the preview: a dark inner box with the sample rows
    local preview = W.Box(card, 0.04, 0.35)
    preview:SetPoint("TOPLEFT", 8, -86)
    preview:SetPoint("BOTTOMRIGHT", -8, 8)
    -- rows built like the list's own: same height, font, stripes, colors and section headers
    local index = 0
    local function Row()
      index = index + 1
      local row = ns.CreateFrame("Frame", nil, preview)
      row:SetHeight(PREVIEW_ROW)
      row:SetPoint("TOPLEFT", 4, -5 - (index - 1) * PREVIEW_ROW)
      row:SetPoint("RIGHT", -4, 0)
      if index % 2 == 0 then
        local stripe = row:CreateTexture(nil, "BACKGROUND")
        stripe:SetAllPoints()
        stripe:SetColorTexture(1, 1, 1, 0.03)
      end
      return row
    end
    local function Header(text, online)
      local row = Row()
      local label = W.Text(row, "GameFontNormalSmall", text)
      label:SetPoint("LEFT", 4, 0)
      if online then label:SetTextColor(0.3, 0.9, 0.3) else label:SetTextColor(0.6, 0.6, 0.6) end
      local line = row:CreateTexture(nil, "ARTWORK")
      line:SetHeight(1)
      line:SetPoint("LEFT", label, "RIGHT", 8, 0)
      line:SetPoint("RIGHT", row, "RIGHT", -4, 0)
      line:SetColorTexture(1, 1, 1, 0.12)
    end
    local shownOffline = false
    if sections then Header(L.SECTION_ONLINE:format(2), true) end
    for _, sample in ipairs(SAMPLE) do
      local level, who, classFile, online, days = sample[1], sample[2], sample[3], sample[4], sample[5]
      if sections and not online and not shownOffline then
        shownOffline = true
        Header(L.OFFLINE_N:format(2), false)
      end
      local row = Row()
      local grey = online and 1 or 0.6
      local levelText = W.Text(row, "GameFontHighlightSmall", tostring(level))
      levelText:SetPoint("LEFT", 2, 0)
      levelText:SetWidth(18)
      levelText:SetTextColor(grey, grey, grey)
      local text, alpha = UI.MemberNameText(ns.Anon.Name(who), classFile, online, style)
      local when = W.Text(row, "GameFontHighlightSmall", ns.Roster.LastOnlineText({ online = online, daysOffline = days }))
      when:SetPoint("RIGHT", -2, 0)
      when:SetJustifyH("RIGHT")
      local nameText = W.Text(row, "GameFontHighlightSmall", text)
      nameText:SetPoint("LEFT", 22, 0)
      nameText:SetPoint("RIGHT", when, "LEFT", -4, 0) -- the time is as long as its language makes it
      nameText:SetJustifyH("LEFT")
      nameText:SetWordWrap(false)
      nameText:SetAlpha(alpha)
      if online then when:SetTextColor(0.3, 0.9, 0.3) else when:SetTextColor(0.6, 0.6, 0.6) end
    end

    card:EnableMouse(true)
    local hover = card:CreateTexture(nil, "HIGHLIGHT")
    hover:SetPoint("TOPLEFT", 3, -3)
    hover:SetPoint("BOTTOMRIGHT", -3, 3)
    hover:SetColorTexture(1, 0.82, 0, 0.06)
    card:SetScript("OnMouseUp", function(self)
      ns.Settings().memberStyle = self.style
      panel:Refresh()
      RefreshTab("members")
    end)
    panel.Cards[i] = card
  end

  function panel:Refresh()
    local chosen = UI.MemberStyle()
    for _, card in ipairs(self.Cards) do
      local on = card.style == chosen
      card.Mark:SetShown(on)
      if card.SetBackdropBorderColor then
        local shade = on and 1 or 0.5
        card:SetBackdropBorderColor(W.GOLD[1] * shade, W.GOLD[2] * shade, W.GOLD[3] * shade)
      end
    end
  end
end

-- members: twinks ----------------------------------------------------------------------------------------
local function BuildTwinks(panel)
  local L = ns.L
  panel.Twinks = Check(panel, L.OPTIONS_TWINKS, function(self)
    ns.Settings().memberTwinks = Off(self)
    RefreshTab("members")
  end)
  panel.Twinks:SetPoint("TOPLEFT", 6, 0)
  local twinksTip = W.Text(panel, "GameFontDisableSmall", L.OPTIONS_TWINKS_TIP)
  twinksTip:SetPoint("TOPLEFT", panel.Twinks, "BOTTOMLEFT", 26, -2)
  twinksTip:SetPoint("RIGHT", -12, 0)
  function panel:Refresh()
    self.Twinks:SetChecked(ns.Settings().memberTwinks ~= false)
  end
end

-- members: players on this account -----------------------------------------------------------------------
-- Two people sharing one WoW account: Guild took all its characters for one player's twinks and told
-- the guild so. Here each character of the account in the guild gets its player (1, 2 or 3, stored in
-- GuildyDB.ownChars, Core/Family.lua); a change regroups at once and sends the new family records,
-- which replace the merged ones in the guild (Sync.OwnPlayersChanged).
local PLAYER_ROW = 24

local function OwnMembers()
  local db = ns.DB()
  local list = {}
  for _, m in ipairs(ns.Roster.Members()) do
    if db and db.ownChars and db.ownChars[m.key] then list[#list + 1] = m end
  end
  table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
  return list
end

local function BuildPlayers(panel)
  local L = ns.L
  local head = W.Text(panel, "GameFontNormal", L.OPTIONS_PLAYERS_HEAD)
  head:SetPoint("TOPLEFT", 4, 0)
  local tip = W.Text(panel, "GameFontDisableSmall", L.OPTIONS_PLAYERS_TIP)
  tip:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 2, -6)
  tip:SetPoint("RIGHT", -12, 0)
  tip:SetJustifyH("LEFT")
  panel.Empty = W.Text(panel, "GameFontDisableSmall", L.OPTIONS_PLAYERS_NONE)
  panel.Empty:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 0, -12)
  local choices = {}
  for n = 1, ns.Family.MAX_PLAYERS do choices[n] = { value = n, text = L.OPTIONS_PLAYER:format(n) } end
  panel.List = W.ScrollList(panel, PLAYER_ROW, function(row)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 6, 0)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Player = W.Segmented(row, choices, function(value)
      local db = ns.DB()
      if not (db and db.ownChars and row.key and db.ownChars[row.key]) then return end
      db.ownChars[row.key] = value > 1 and value or true
      ns.SafeCall(ns.Sync.OwnPlayersChanged)
      RefreshTab("members")
    end)
    -- a character copied in with someone else's WTF folder: taken out of the account
    row.NotMine = W.Button(row, L.OPTIONS_NOT_MINE, function()
      local key, name, classFile = row.key, row.name, row.classFile
      if not key then return end
      UI.Confirm(L.OPTIONS_NOT_MINE_CONFIRM:format(W.ClassName(ns.Anon.Name(name), classFile)), { run = function()
        ns.SafeCall(ns.Sync.Disown, key)
        panel:Refresh()
        RefreshTab("members")
      end }, L.OPTIONS_NOT_MINE, true)
    end, 80, { small = true })
    W.Tooltip(row.NotMine, L.OPTIONS_NOT_MINE, L.OPTIONS_NOT_MINE_TIP)
    row.NotMine:SetPoint("RIGHT", -4, 0)
    row.Player:SetPoint("RIGHT", row.NotMine, "LEFT", -6, 0)
    row.Name:SetPoint("RIGHT", row.Player, "LEFT", -8, 0)
  end, function(row, m)
    row.key, row.name, row.classFile = m.key, m.name, m.classFile
    row.Name:SetText(W.ClassName(ns.Anon.Name(m.name), m.classFile))
    row.Player:SetValue(ns.Family.Player(ns.DB().ownChars, m.key) or 1)
    -- the character played now is of this account for sure, and logging in would add it back
    row.NotMine:SetEnabled(m.key ~= ns.Names.Key(ns.PlayerName()))
  end)
  panel.List:Place(0, -66, -4, 0) -- under a tip of up to three lines

  function panel:Refresh()
    local list = OwnMembers()
    -- one character alone has nobody to be told apart from
    if #list < 2 then list = {} end
    self.Empty:SetShown(#list == 0)
    self.List:SetItems(list)
  end
end

-- members ------------------------------------------------------------------------------------------------
-- Everything about the member list on one page: twinks, under them how it tells online from offline
-- (cards with a preview), under those the players on this account
local function BuildMembers(panel)
  local L = ns.L
  local twinks = ns.CreateFrame("Frame", nil, panel)
  twinks:SetPoint("TOPLEFT", 0, 0)
  twinks:SetPoint("RIGHT", 0, 0)
  twinks:SetHeight(54)
  BuildTwinks(twinks)
  local head = W.Text(panel, "GameFontNormal", L.OPTIONS_STYLE_HEAD)
  head:SetPoint("TOPLEFT", twinks, "BOTTOMLEFT", 4, -4)
  local style = ns.CreateFrame("Frame", nil, panel)
  style:SetPoint("TOPLEFT", head, "BOTTOMLEFT", -4, -8)
  style:SetPoint("RIGHT", 0, 0)
  style:SetHeight(212)
  BuildStyle(style)
  local players = ns.CreateFrame("Frame", nil, panel)
  players:SetPoint("TOPLEFT", style, "BOTTOMLEFT", 0, -16)
  players:SetPoint("BOTTOMRIGHT", 0, 0)
  BuildPlayers(players)
  panel.Parts = { twinks, style, players }
  panel.Cards = style.Cards
  panel.Twinks = twinks.Twinks
  panel.Players = players

  function panel:Refresh()
    for _, part in pairs(self.Parts) do part:Refresh() end
  end
end

-- chat ---------------------------------------------------------------------------------------------------
local function BuildChat(panel)
  local L = ns.L
  local head = W.Text(panel, "GameFontNormal", L.OPTIONS_CHAT_HEAD)
  head:SetPoint("TOPLEFT", 4, -2)
  panel.ChatProfs = Check(panel, L.OPTIONS_CHAT_PROFS, function(self)
    ns.Settings().chatProfs = self:GetChecked() and true or nil -- opt-in: nil is off
    RefreshTab("chat")
  end)
  panel.ChatProfs:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 2, -8)
  local tip = W.Text(panel, "GameFontDisableSmall", L.OPTIONS_CHAT_PROFS_TIP)
  tip:SetPoint("TOPLEFT", panel.ChatProfs, "BOTTOMLEFT", 26, -2)
  tip:SetPoint("RIGHT", -12, 0)

  function panel:Refresh()
    self.ChatProfs:SetChecked(ns.Settings().chatProfs == true)
  end
end

-- bank ---------------------------------------------------------------------------------------------------
-- Opening the bank, chart movement thresholds, and auction house prices.
local function BuildBank(panel)
  local L = ns.L
  panel.Open = Check(panel, L.OPTIONS_BANK_OPEN, function(self)
    ns.Settings().bankOpen = Off(self)
  end)
  panel.Open:SetPoint("TOPLEFT", 6, 0)
  local openTip = W.Text(panel, "GameFontDisableSmall", L.OPTIONS_BANK_OPEN_TIP)
  openTip:SetPoint("TOPLEFT", panel.Open, "BOTTOMLEFT", 26, -2)
  openTip:SetPoint("RIGHT", -12, 0)

  local marksHead = W.Text(panel, "GameFontNormal", L.OPTIONS_BANK_MARKS_HEAD)
  marksHead:SetPoint("TOPLEFT", openTip, "BOTTOMLEFT", -28, -20)
  local shareLabel = W.Text(panel, "GameFontHighlightSmall", L.OPTIONS_BANK_SHARE)
  shareLabel:SetPoint("TOPLEFT", marksHead, "BOTTOMLEFT", 4, -12)
  local shares = {}
  for i, share in ipairs(UI.BANK_SHARES) do shares[i] = { value = share, text = math.floor(share * 100 + 0.5) .. "%" } end
  panel.Share = W.Segmented(panel, shares, function(value)
    UI.SetBankSetting("share", value ~= 0.25 and value or nil)
    RefreshTab("bank")
  end)
  panel.Share:SetPoint("LEFT", shareLabel, "RIGHT", 12, 0)
  local marksTip = W.Text(panel, "GameFontDisableSmall", L.OPTIONS_BANK_MARKS_TIP)
  marksTip:SetPoint("TOPLEFT", shareLabel, "BOTTOMLEFT", 0, -14)
  marksTip:SetPoint("RIGHT", -12, 0)

  -- the auction house value from a price addon (Game/Prices.lua), off unless chosen
  local pricesHead = W.Text(panel, "GameFontNormal", L.OPTIONS_BANK_PRICES)
  pricesHead:SetPoint("TOPLEFT", marksTip, "BOTTOMLEFT", -4, -20)
  local sources = { { value = "off", text = L.OPTIONS_BANK_PRICES_OFF } }
  for _, key in ipairs(ns.Prices.ORDER) do sources[#sources + 1] = { value = key, text = ns.Prices.Name(key) } end
  panel.Prices = W.Segmented(panel, sources, function(value)
    UI.SetBankSetting("prices", value ~= "off" and value or nil)
    panel:Refresh()
    RefreshTab("bank")
  end)
  panel.Prices:SetPoint("TOPLEFT", pricesHead, "BOTTOMLEFT", 4, -10)
  panel.PricesTip = W.Text(panel, "GameFontDisableSmall", L.OPTIONS_BANK_PRICES_TIP)
  panel.PricesTip:SetPoint("TOPLEFT", panel.Prices, "BOTTOMLEFT", 0, -10)
  panel.PricesTip:SetPoint("RIGHT", -12, 0)

  function panel:Refresh()
    self.Open:SetChecked(ns.Settings().bankOpen ~= false)
    self.Share:SetValue(UI.BankSetting("share") or 0.25)
    -- with no source at all the tip says what it needs
    local active = UI.BankPrices()
    self.Prices:SetValue(active or "off")
    -- a source that is not installed is not offered (a disabled button looks like the chosen one)
    local x = 0
    for _, button in ipairs(self.Prices.buttons) do
      local shown = button.value == "off" or ns.Prices.SOURCES[button.value].available()
      button:SetShown(shown)
      if shown then
        button:ClearAllPoints()
        button:SetPoint("LEFT", self.Prices, "LEFT", x, 0)
        x = x + button:GetWidth() + 2
      end
    end
    local any = #ns.Prices.Available() > 0
    self.PricesTip:SetText(any and L.OPTIONS_BANK_PRICES_TIP or (L.OPTIONS_BANK_PRICES_TIP .. " " .. L.OPTIONS_BANK_PRICES_NONE))
  end
end

-- professions --------------------------------------------------------------------------------------------
local function BuildProfessions(panel)
  local L = ns.L
  local head = W.Text(panel, "GameFontNormal", L.OPTIONS_SHARE_HEAD)
  head:SetPoint("TOPLEFT", 4, -2)
  panel.Share = Check(panel, L.SHARE, function(self) ns.Settings().share = self:GetChecked() and true or false end)
  panel.Share:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 2, -8)
  local tip = W.Text(panel, "GameFontDisableSmall", L.SHARE_TIP)
  tip:SetPoint("TOPLEFT", panel.Share, "BOTTOMLEFT", 26, -2)
  tip:SetPoint("RIGHT", -12, 0)

  -- which cooldown crafts Guild shows (member tooltip, professions tab): every known one, ticked = shown
  local cdHead = W.Text(panel, "GameFontNormal", L.OPTIONS_CD_HEAD)
  cdHead:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", -28, -20)
  local cdTip = W.Text(panel, "GameFontDisableSmall", L.OPTIONS_CD_TIP)
  cdTip:SetPoint("TOPLEFT", cdHead, "BOTTOMLEFT", 0, -4)
  cdTip:SetPoint("RIGHT", -12, 0)
  panel.CooldownChecks = {}
  local COLUMN = math.floor((WIDTH - 40) / 2)

  local function Crafts()
    local watched = ns.Cooldowns.Watched(ns.DB() and ns.DB().cooldownSpells)
    local list = {}
    for spell, skillLine in pairs(watched) do
      local name = ns.TradeSkill.RecipeName(spell) or ("#" .. spell)
      list[#list + 1] = { spell = spell, skillLine = skillLine, name = name }
    end
    table.sort(list, function(a, b)
      if a.skillLine ~= b.skillLine then return a.skillLine < b.skillLine end
      return a.name < b.name
    end)
    return list
  end

  function panel:Refresh()
    self.Share:SetChecked(ns.Settings().share and true or false)
    local crafts = Crafts()
    local rows = math.ceil(#crafts / 2)
    for i, craft in ipairs(crafts) do
      local check = self.CooldownChecks[i]
      if not check then
        check = Check(self, "", function(box)
          local settings = ns.Settings()
          local hidden = type(settings.hiddenCooldowns) == "table" and settings.hiddenCooldowns or {}
          hidden[box.spell] = (not box:GetChecked()) or nil
          settings.hiddenCooldowns = next(hidden) and hidden or nil
          RefreshTab("professions")
        end)
        self.CooldownChecks[i] = check
      end
      local column, row = math.floor((i - 1) / rows), (i - 1) % rows
      check:ClearAllPoints()
      check:SetPoint("TOPLEFT", cdTip, "BOTTOMLEFT", column * COLUMN - 2, -6 - row * 22)
      check.Label:SetWidth(COLUMN - 30)
      check.Label:SetWordWrap(false)
      check.spell = craft.spell
      check.Label:SetText(craft.name)
      check:SetChecked(not UI.CooldownHidden(craft.spell))
      check:Show()
      check.Label:Show()
    end
    for i = #crafts + 1, #self.CooldownChecks do
      self.CooldownChecks[i]:Hide()
      self.CooldownChecks[i].Label:Hide()
    end
  end
end

-- faq ----------------------------------------------------------------------------------------------------
-- Questions that come up again and again, each with its answer, in a scrolling list
local FAQ = { "ALTS_WRONG", "ALTS_HOW", "EMPTY", "SHARE" }
local FAQ_W = WIDTH - 26 - 30 -- the text's width: the window's inner width less the scroll bar

local function BuildFaq(panel)
  local L = ns.L
  local scroll = ns.CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 0, 0)
  scroll:SetPoint("BOTTOMRIGHT", -24, 0)
  local content = ns.CreateFrame("Frame", nil, scroll)
  content:SetSize(FAQ_W, 1)
  scroll:SetScrollChild(content)
  panel.Scroll = scroll
  panel.Entries = {}
  for i, key in ipairs(FAQ) do
    local entry = {}
    entry.Question = W.Text(content, "GameFontNormal", L["FAQ_" .. key .. "_Q"])
    entry.Question:SetWidth(FAQ_W - 8)
    entry.Question:SetJustifyH("LEFT")
    entry.Answer = W.Text(content, "GameFontHighlightSmall", L["FAQ_" .. key .. "_A"])
    entry.Answer:SetWidth(FAQ_W - 16)
    entry.Answer:SetJustifyH("LEFT")
    entry.Answer:SetSpacing(3)
    if i == 1 then
      entry.Question:SetPoint("TOPLEFT", 4, -2)
    else
      entry.Question:SetPoint("TOPLEFT", panel.Entries[i - 1].Answer, "BOTTOMLEFT", -8, -18)
    end
    entry.Answer:SetPoint("TOPLEFT", entry.Question, "BOTTOMLEFT", 8, -6)
    panel.Entries[i] = entry
  end

  -- the list is as tall as its texts, so the scroll bar reaches the last answer
  function panel:Refresh()
    local height = 4
    for _, entry in ipairs(self.Entries) do
      height = height + (entry.Question:GetStringHeight() or 14) + 6 + (entry.Answer:GetStringHeight() or 14) + 18
    end
    content:SetHeight(math.max(1, height))
  end
end

-- window -------------------------------------------------------------------------------------------------
local function Build()
  local L = ns.L
  local host = UI.frame
  -- A window of its own under UIParent, not a child of Guild's: as a child its border and title bar
  -- were drawn at levels that mixed with Guild's own (found in game 2026-11-10). One strata above
  -- Guild's, so it lies over the window and its side tabs wherever the player drags it. It closes with
  -- Guild (UI.HideOptions from the window's OnHide).
  options = ns.CreateFrame("Frame", "GuildyOptions", UIParent, "ButtonFrameTemplate")
  options:Hide()
  ns.Pad.Popup(options) -- outside the guild window: handed to the controller when shown (UI/Gamepad.lua)
  ns.Skin.Apply("Window", options)
  options:SetSize(WIDTH, HEIGHT)
  if options.SetScale then options:SetScale(UI.Scale()) end
  options:SetFrameStrata("DIALOG")
  if options.SetToplevel then options:SetToplevel(true) end
  options:EnableMouse(true)
  options:SetMovable(true)
  options:SetClampedToScreen(true)
  options:RegisterForDrag("LeftButton")
  options:SetScript("OnDragStart", options.StartMoving)
  options:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self.moved = true -- stays where the player put it for the session
  end)
  -- beside Guild: right of its side tabs, else left of it, else over its right part
  function options:Place()
    if self.moved then return end
    -- Guild's edges in UIParent's coordinates (its host may have a scale of its own)
    local own = host.GetEffectiveScale and host:GetEffectiveScale()
    local base = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    local scale = (type(own) == "number" and type(base) == "number" and base > 0) and own / base or 1
    local left, right = host:GetLeft(), host:GetRight()
    if left and right then left, right = left * scale, right * scale end
    local screen = UIParent.GetWidth and UIParent:GetWidth()
    self:ClearAllPoints()
    if not (left and right and screen) or screen - right >= WIDTH + 70 then
      self:SetPoint("TOPLEFT", host, "TOPRIGHT", 66, 0)
    elseif left >= WIDTH + 8 then
      self:SetPoint("TOPRIGHT", host, "TOPLEFT", -8, 0)
    else
      self:SetPoint("TOPRIGHT", host, "TOPRIGHT", -40, -70)
    end
  end
  local hidePortrait = rawget(_G, "ButtonFrameTemplate_HidePortrait")
  if hidePortrait then
    pcall(hidePortrait, options)
  else
    local portrait = options.PortraitContainer or options.portrait
    if type(portrait) == "table" and portrait.Hide then portrait:Hide() end
  end
  if rawget(_G, "ButtonFrameTemplate_HideButtonBar") then ButtonFrameTemplate_HideButtonBar(options) end
  if options.Inset then options.Inset:Hide() end
  if options.SetTitle then options:SetTitle(L.OPTIONS_TITLE) elseif options.TitleText then options.TitleText:SetText(L.OPTIONS_TITLE) end
  local close = options.CloseButton or rawget(_G, "GuildyOptionsCloseButton")
  ns.Skin.Apply("CloseButton", close)
  if type(close) == "table" and close.SetScript then close:SetScript("OnClick", function() options:Hide() end) end

  local body = ns.CreateFrame("Frame", nil, options)
  body:SetPoint("TOPLEFT", 14, -62)
  body:SetPoint("BOTTOMRIGHT", -12, 12)
  options.Panels = {}
  local tabs = {}
  for i, def in ipairs({
    -- "General", then Guild's own tabs in their order (those that have something to change)
    { "general", L.OPTIONS_GENERAL, BuildGeneral }, { "chat", L.TAB_CHAT, BuildChat },
    { "members", L.TAB_MEMBERS, BuildMembers },
    { "professions", L.TAB_PROFESSIONS, BuildProfessions }, { "bank", L.TAB_BANK, BuildBank },
    { "faq", L.OPTIONS_FAQ, BuildFaq }, -- last: questions that come up again and again
  }) do
    local panel = ns.CreateFrame("Frame", nil, body)
    panel:SetAllPoints()
    panel:Hide()
    def[3](panel)
    options.Panels[def[1]] = panel
    tabs[i] = { value = def[1], text = def[2] }
  end
  -- tabs under the title bar, the client's own top tabs (the selected one raised and gold); toggle
  -- buttons where the client lacks the template
  local select, deselect = rawget(_G, "PanelTemplates_SelectTab"), rawget(_G, "PanelTemplates_DeselectTab")
  local resize = rawget(_G, "PanelTemplates_TabResize")
  options.TopTabs = {}
  for i, def in ipairs(tabs) do
    local ok, tab = pcall(ns.CreateFrame, "Button", "GuildyOptionsTab" .. i, options, "PanelTopTabButtonTemplate")
    if not (ok and tab and select and deselect) then
      if ok and tab then tab:Hide() end
      options.TopTabs = nil
      break
    end
    tab:SetID(i)
    tab:SetText(def.text)
    tab.value = def.value
    tab:SetScript("OnClick", function(self) options:Select(self.value) end)
    if resize then pcall(resize, tab, 15, nil, 70) end
    if i == 1 then
      tab:SetPoint("BOTTOMLEFT", options, "TOPLEFT", 12, -54)
    else
      tab:SetPoint("BOTTOMLEFT", options.TopTabs[i - 1], "BOTTOMRIGHT", 4, 0)
    end
    options.TopTabs[i] = tab
  end
  if not options.TopTabs then
    options.Toggles = W.Segmented(options, tabs, function(value) options:Select(value) end)
    options.Toggles:SetPoint("TOPLEFT", 14, -32)
  end

  function options:Select(key)
    self.selected = key
    local toggles = rawget(self, "Toggles")
    if toggles then toggles:SetValue(key) end
    for _, tab in ipairs(rawget(self, "TopTabs") or {}) do
      pcall(tab.value == key and select or deselect, tab)
    end
    for name, panel in pairs(self.Panels) do
      panel:SetShown(name == key)
      if name == key then panel:Refresh() end
    end
  end
  options:HookScript("OnShow", function(self)
    self:Place()
    self:Select(self.selected or "general")
  end)
end

-- Opens the options, on a given page ("general", "members", "bank") or the one shown last
function UI.ShowOptions(key)
  if not UI.frame then return end
  if not options then Build() end
  if key and options.Panels[key] then options.selected = key end
  options:Show()
  options:Select(options.selected or "general")
end

function UI.HideOptions()
  if options then options:Hide() end
end

function UI.ToggleOptions()
  if options and options:IsShown() then options:Hide() else UI.ShowOptions() end
end

-- The options window once it was built (tests)
function UI.Options()
  return options
end
