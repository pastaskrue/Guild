-- Small UI toolkit shared with Raidy and KeepOrSell (same author): dark boxes with a gold border,
-- Morpheus headings, Blizzard atlases with a plain fallback, a pooled scroll list, a lightweight
-- dropdown menu and bottom tabs. Guild additions at the end: bars, segmented control, resize grip.
local _, ns = ...

local W = {}
ns.Widgets = W

W.LOGO = "Interface\\Icons\\INV_Shirt_GuildTabard_01"
-- Morpheus has no Cyrillic glyphs; the client's quest title font is Morpheus in western clients and the
-- matching Cyrillic face in ruRU, so take it from there.
W.HEADER_FONT = (QuestTitleFont and QuestTitleFont.GetFont and QuestTitleFont:GetFont()) or "Fonts\\MORPHEUS.TTF"
W.GOLD = { 0.79, 0.64, 0.29 }
W.PARCHMENT = { 0.95, 0.89, 0.71 }
W.ICON_YES = "Interface\\RaidFrame\\ReadyCheck-Ready"
W.ICON_NO = "Interface\\RaidFrame\\ReadyCheck-NotReady"
W.ICON_WAIT = "Interface\\RaidFrame\\ReadyCheck-Waiting"

local BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8x8",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  edgeSize = 12,
  insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- Dark box with a gold-tinted border, like the panels of the quest log
function W.Box(parent, shade, border)
  local box = ns.CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  shade, border = shade or 0.08, border or 0.7
  if box.SetBackdrop then
    box:SetBackdrop(BACKDROP)
    box:SetBackdropColor(shade, shade * 0.85, shade * 0.6, 0.95)
    box:SetBackdropBorderColor(W.GOLD[1] * border, W.GOLD[2] * border, W.GOLD[3] * border)
  end
  -- (EllesmereUI's flat panel instead, painted before anything is drawn into the box: it fades the
  -- textures the box holds when it is painted)
  return ns.Skin.Apply("Panel", box)
end

-- The look of Guild's floating panels (the activity score panel, the item tooltips): an opaque dark
-- ground, a full gold border, soft shadow rings around it, above everything and kept on the screen.
-- frame: a W.Box, or with opts.tooltip a GameTooltip whose own NineSlice/backdrop is hidden for a ground
-- of Guild's beneath its lines (frame.Ground; a W.Box is its own). frame.Shadow holds the rings.
local FLOAT_GROUND = { 0.035, 0.03, 0.022 }
local FLOAT_SHADOW = { 0.55, 0.35, 0.2, 0.1 }

local function HideBlizzardBackdrop(frame)
  local nine = rawget(frame, "NineSlice")
  if type(nine) == "table" and nine.SetAlpha then nine:SetAlpha(0) end
  if frame.SetBackdrop then pcall(frame.SetBackdrop, frame, nil) end
end

function W.FloatingPanel(frame, opts)
  local ground = frame
  if opts and opts.tooltip then
    HideBlizzardBackdrop(frame)
    -- the game sets its tooltip style again when one is shown: hidden again each time
    frame:HookScript("OnShow", HideBlizzardBackdrop)
    ground = ns.CreateFrame("Frame", nil, frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    ground:SetAllPoints(frame)
    local level = frame:GetFrameLevel()
    ground:SetFrameLevel(math.max(0, (type(level) == "number" and level or 1) - 1))
    if ground.SetBackdrop then ground:SetBackdrop(BACKDROP) end
  end
  frame.Ground = ground
  ground:SetBackdropColor(FLOAT_GROUND[1], FLOAT_GROUND[2], FLOAT_GROUND[3], 1)
  ground:SetBackdropBorderColor(W.GOLD[1], W.GOLD[2], W.GOLD[3], 1)
  frame.Shadow = {}
  for i, alpha in ipairs(FLOAT_SHADOW) do
    local shadow = ground:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetColorTexture(0, 0, 0, alpha)
    shadow:SetPoint("TOPLEFT", -i * 2 + 1, i * 2 - 1)
    shadow:SetPoint("BOTTOMRIGHT", i * 2 + 1, -i * 2 - 3)
    frame.Shadow[i] = shadow
  end
  frame:SetFrameStrata("TOOLTIP")
  frame:SetClampedToScreen(true)
  return frame
end

function W.SetAtlasOr(texture, atlas, r, g, b)
  if C_Texture and C_Texture.GetAtlasExists and C_Texture.GetAtlasExists(atlas) then
    texture:SetAtlas(atlas)
  else
    texture:SetColorTexture(r, g, b, 0.8)
  end
end

-- Whether a texture file ships with the client; unknown (no GetFileIDFromPath) counts as yes
function W.TextureExists(path)
  local lookup = rawget(_G, "GetFileIDFromPath")
  if not lookup then return true end
  local ok, id = pcall(lookup, path)
  return ok and id ~= nil
end

-- Small square button with an icon (header menu): looks like a panel button, tooltip on hover
function W.IconButton(parent, texture, size, onClick, title, tip)
  local button = ns.CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(size or 28, size or 28)
  button:SetText("")
  button.Icon = button:CreateTexture(nil, "OVERLAY")
  button.Icon:SetSize((size or 28) - 10, (size or 28) - 10)
  button.Icon:SetPoint("CENTER")
  button.Icon:SetTexture(texture)
  button.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  button:SetScript("OnClick", onClick)
  if title then W.Tooltip(button, title, tip) end
  return ns.Skin.Apply("IconButton", button)
end

-- Heading in the quest book font with an ornamental divider below
function W.Heading(parent, text, size, width)
  local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  label:SetFont(W.HEADER_FONT, size or 16, "")
  label:SetTextColor(unpack(W.PARCHMENT))
  label:SetText(text)
  local divider = parent:CreateTexture(nil, "ARTWORK")
  W.SetAtlasOr(divider, "Campaign-QuestLog-LoreDivider", unpack(W.GOLD))
  divider:SetSize(width or 300, (size or 16) > 16 and 10 or 6)
  divider:SetPoint("TOP", label, "BOTTOM", 0, -2)
  label.Divider = divider
  return label
end

function W.Text(parent, template, text)
  local label = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlight")
  label:SetJustifyH("LEFT")
  if text then label:SetText(text) end
  return label
end

-- Sets full on a one-line label, or short where the label has no room for full
function W.Shorten(label, full, short)
  label:SetText(full)
  if label.IsTruncated and label:IsTruncated() then label:SetText(short) end
end

-- Width in px of the widest of texts in a font (a font object or its global name), at least min,
-- plus pad. Measured on one hidden font string; 0 for texts the client can't measure.
local measure
function W.FitWidth(font, texts, min, pad)
  if not measure then
    measure = UIParent:CreateFontString(nil, "ARTWORK")
    measure:Hide()
  end
  local object = type(font) == "string" and rawget(_G, font) or font
  if object then measure:SetFontObject(object) end
  local width = 0
  for _, text in ipairs(texts) do
    measure:SetText(text)
    width = math.max(width, measure:GetStringWidth() or 0)
  end
  return math.max(min or 0, math.ceil(width) + (pad or 0))
end

-- opts: {small = true (small font, for buttons in list rows), fit = {texts}: the button is as wide as
-- the longest of them from the start, so it keeps its width when its text changes between them,
-- pad = room in px around the text (default 24, small 20)}
function W.Button(parent, text, onClick, width, opts)
  opts = opts or {}
  local button = ns.CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  local pad = opts.pad or (opts.small and 20 or 24)
  if opts.small then
    for setter, font in pairs({
      SetNormalFontObject = "GameFontNormalSmall", SetHighlightFontObject = "GameFontHighlightSmall",
      SetDisabledFontObject = "GameFontDisableSmall",
    }) do
      local object = rawget(_G, font)
      if object and button[setter] then button[setter](button, object) end
    end
  end
  local base = width or 120
  if opts.fit then base = W.FitWidth(opts.small and "GameFontNormalSmall" or "GameFontNormal", opts.fit, base, pad) end
  button:SetSize(base, 22)
  -- the given width is a minimum: longer texts (also set later) widen the button instead of overflowing,
  -- up to opts.maxWidth, beyond which the text is cut off with "..."
  local function Fit()
    local label = button:GetFontString()
    if not label then return end
    if opts.maxWidth then label:SetWidth(0) end -- measure the full text
    local textWidth = label:GetStringWidth()
    if not textWidth then return end
    local fitted = math.max(base, math.ceil(textWidth) + pad)
    if opts.maxWidth and fitted > opts.maxWidth then
      fitted = opts.maxWidth
      label:SetWordWrap(false)
      label:SetWidth(fitted - pad)
    end
    button:SetWidth(fitted)
  end
  if hooksecurefunc then hooksecurefunc(button, "SetText", Fit) end
  button:SetText(text)
  button:SetScript("OnClick", onClick)
  return ns.Skin.Apply("Button", button)
end

function W.Tooltip(frame, title, text)
  frame:SetScript("OnEnter", function(self)
    if self.sideTab then -- side tabs: beside the tab
      GameTooltip:SetOwner(self, "ANCHOR_NONE")
      GameTooltip:SetPoint("LEFT", self, "RIGHT", 6, 0)
    else
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    end
    GameTooltip:SetText(type(title) == "function" and title() or title)
    local body = type(text) == "function" and text() or text
    if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Hover area over a cut-off list cell: shows the full text, plus an optional explanation from
-- hint() (returns nil for none). Without a hint it only shows when the text doesn't fit.
function W.CellHint(cell, title, hint)
  local area = ns.CreateFrame("Frame", nil, cell:GetParent())
  area:SetAllPoints(cell)
  area:EnableMouse(true)
  area:SetScript("OnEnter", function(self)
    if not cell:IsShown() then return end
    local text = cell:GetText()
    local extra = hint and hint()
    local truncated = cell.IsTruncated and cell:IsTruncated()
    if not text or text == "" or not (truncated or extra) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    if extra then GameTooltip:AddLine(extra, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
  end)
  area:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return area
end

-- Hover area for a list row's icon + item name: only there the item tooltip shows (the rest of the
-- row stays free for buttons and their own tooltips). The tooltip uses row.itemId.
function W.ItemArea(row, width)
  local area = ns.CreateFrame("Frame", nil, row)
  area:SetPoint("TOPLEFT", 0, 0)
  area:SetPoint("BOTTOMLEFT", 0, 0)
  area:SetWidth(width)
  area:EnableMouse(true)
  area:SetScript("OnEnter", function(self)
    if not row.itemId then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. row.itemId)
    GameTooltip:Show()
  end)
  area:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return area
end

-- Item icon with a thin border; returns the icon texture
function W.Icon(parent, size)
  local border = parent:CreateTexture(nil, "BORDER")
  border:SetSize(size + 2, size + 2)
  border:SetColorTexture(unpack(W.GOLD))
  local icon = parent:CreateTexture(nil, "ARTWORK")
  icon:SetSize(size, size)
  icon:SetPoint("CENTER", border)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  icon.Border = border
  return icon
end

function W.ClassColor(class)
  if type(class) ~= "string" then return 1, 1, 1 end
  local colors = rawget(_G, "RAID_CLASS_COLORS")
  local color = colors and colors[class:upper()]
  if color then return color.r, color.g, color.b end
  return 1, 1, 1
end

function W.EditBox(parent, width, numeric)
  local box = ns.CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetSize(width or 120, 20)
  box:SetAutoFocus(false)
  if numeric then box:SetNumeric(true) end
  box:SetScript("OnEscapePressed", box.ClearFocus)
  box:SetScript("OnEnterPressed", box.ClearFocus)
  return ns.Skin.Apply("EditBox", box)
end

-- Page scaffold --------------------------------------------------------------------------------------
-- Every view (tab or page) is built on the same two parts, so nothing moves when switching between
-- them: a toolbar row right of the portrait and the body below it with the same four edges everywhere.
-- (A status line under the body was tried and dropped: most views had nothing to say there, and it
-- cost every one of them a row. Hints and counts stand in the toolbar.)
W.BAR_X = 54      -- the toolbar starts here, clear of the portrait
W.BAR_H = 24
W.GAP = 8         -- between boxes
W.SIDE = 270      -- width of a sidebar box, the same in every view
W.SEARCH_W = 220

-- page.Bar, page.Body; page:Left(control) / page:Right(control) chain controls into the toolbar from
-- its left and right end; page:Fill(text) spans a text over the room between the two.
function W.Page(panel)
  local page = {}
  rawset(panel, "GuildyPage", page) -- (the controller goes along its toolbar, UI/Main.lua)
  page.Bar = ns.CreateFrame("Frame", nil, panel)
  page.Bar:SetPoint("TOPLEFT", W.BAR_X, -2)
  page.Bar:SetPoint("TOPRIGHT", 0, -2)
  page.Bar:SetHeight(W.BAR_H)
  page.Body = ns.CreateFrame("Frame", nil, panel)
  page.Body:SetPoint("TOPLEFT", 0, -(W.BAR_H + 6))
  page.Body:SetPoint("BOTTOMRIGHT", 0, 0)
  -- a one-line text (a hint, a count) between the controls chained from the left and from the right
  function page:Fill(text)
    if self.left then text:SetPoint("LEFT", self.left, "RIGHT", 12, 0) else text:SetPoint("LEFT", self.Bar, "LEFT", 2, 0) end
    if self.right then text:SetPoint("RIGHT", self.right, "LEFT", -12, 0) else text:SetPoint("RIGHT", self.Bar, "RIGHT", -2, 0) end
    text:SetWordWrap(false)
    return text
  end
  function page:Left(control, gap)
    if self.left then
      control:SetPoint("LEFT", self.left, "RIGHT", gap or 6, 0)
    else
      control:SetPoint("LEFT", self.Bar, "LEFT", gap or 0, 0)
    end
    self.left = control
    return control
  end
  function page:Right(control, gap)
    if self.right then
      control:SetPoint("RIGHT", self.right, "LEFT", -(gap or 6), 0)
    else
      control:SetPoint("RIGHT", self.Bar, "RIGHT", -(gap or 0), 0)
    end
    self.right = control
    return control
  end
  return page
end

-- Scroll list ----------------------------------------------------------------------------------------
-- createRow(row) builds a row once, updateRow(row, item, index) fills it.
-- Only the rows in view (and two beyond each edge) are built and filled: scroll.rows[i] is the row of
-- item i and exists once it was in view. A guild of 500 members otherwise meant 7800 widgets when the
-- member list opened and every row filled again on each roster update (tests/bench.lua).

function W.ScrollList(parent, rowHeight, createRow, updateRow)
  local scroll = ns.CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  local content = ns.CreateFrame("Frame", nil, scroll)
  scroll:SetScrollChild(content)
  content:SetSize(1, 1)
  scroll.rows = {}
  scroll.items = {}
  scroll.rowHeight = rowHeight
  local OVER = 2
  local round = 0 -- counts SetItems calls: a row filled in this round is not filled again while scrolling
  -- the bar (arrows, thumb) only while there is something to scroll: empty or short lists looked broken
  local BAR_ROOM = 22 -- the bar and its gap, right of the list
  local barShown
  -- Where the list sits in its parent, the right edge as it is without the bar: a list placed this way
  -- keeps room for the bar only while the bar shows (anchored by hand it always keeps the room)
  function scroll:Place(left, top, right, bottom)
    self.place = { left, top, right, bottom }
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", left, top)
    self:SetPoint("BOTTOMRIGHT", right - (barShown and BAR_ROOM or 0), bottom)
  end
  local function UpdateBar()
    local bar = scroll.ScrollBar
    if type(bar) ~= "table" or not bar.SetShown then return end
    local range = scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange() or 0
    local shown = (range or 0) > 0.5
    bar:SetShown(shown)
    if shown ~= barShown then
      barShown = shown
      local place = scroll.place
      if place then scroll:Place(place[1], place[2], place[3], place[4]) end
    end
  end
  scroll.UpdateBar = UpdateBar
  -- with EllesmereUI's look the slim bar in its colors (its own scroll bar skin is for another template)
  if ns.Skin.Active() then W.SlimScrollBar(scroll, 8) end
  -- Builds and fills the rows in view that this round has not filled yet
  local function FillVisible()
    local items = scroll.items
    local height = scroll:GetHeight()
    -- no height yet (first frame of a panel): as many rows as any screen shows
    if type(height) ~= "number" or height < rowHeight then height = 1200 end
    local offset = scroll.GetVerticalScroll and scroll:GetVerticalScroll() or 0
    if type(offset) ~= "number" then offset = 0 end
    local first = math.max(1, math.floor(offset / rowHeight) + 1 - OVER)
    local last = math.min(#items, math.ceil((offset + height) / rowHeight) + OVER)
    for i = first, last do
      local row = scroll.rows[i]
      if not row then
        row = ns.CreateFrame("Frame", nil, content)
        row:SetHeight(rowHeight)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
        row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        if i % 2 == 0 then
          local stripe = row:CreateTexture(nil, "BACKGROUND")
          stripe:SetAllPoints()
          stripe:SetColorTexture(1, 1, 1, 0.03)
        end
        createRow(row)
        -- controller: a row as wide as the list is found from its left end, where its name is (from
        -- its middle, a small button inside a row was nearer)
        if ns.Pad.Active() then ns.Pad.MeasureLeft(row) end
        scroll.rows[i] = row
      end
      if row.filledIn ~= round then
        row.filledIn = round
        row:Show()
        updateRow(row, items[i], i)
      end
    end
  end

  scroll:SetScript("OnSizeChanged", function(_, width)
    content:SetWidth(math.max(1, width or 1))
    UpdateBar()
    FillVisible()
  end)
  if scroll.HookScript then
    scroll:HookScript("OnScrollRangeChanged", function()
      UpdateBar()
      FillVisible()
    end)
    scroll:HookScript("OnVerticalScroll", FillVisible)
  end

  function scroll:SetItems(items)
    local width = self:GetWidth() or 0
    if width > 1 then content:SetWidth(width) end
    self.items = items
    round = round + 1
    -- rows past the end go; rows out of view keep what they showed until they come into view
    for i, row in pairs(self.rows) do
      if i > #items then row:Hide() end
    end
    content:SetHeight(math.max(1, #items * rowHeight))
    FillVisible()
    UpdateBar()
  end
  UpdateBar()

  return scroll
end

-- Restyle a UIPanelScrollFrameTemplate's bar as a slim gold track without arrows (the chat timeline
-- look; white like EllesmereUI's bars with its look). Gives the bar the given right inset inside the
-- scroll frame's parent; skips what a client's template lacks. Called again it only places the bar.
local SLIM_EUI = { track = { 1, 1, 1, 0.08 }, thumb = { 1, 1, 1, 0.3 }, width = 4 }
local SLIM_GOLD = { track = { W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.35 }, thumb = { W.GOLD[1], W.GOLD[2], W.GOLD[3], 1 }, width = 6 }
function W.SlimScrollBar(scroll, right)
  local bar = scroll.ScrollBar
  if type(bar) ~= "table" then return end
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", (right or 6), 0)
  bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", (right or 6), 0)
  if rawget(bar, "guildySlim") then return end
  rawset(bar, "guildySlim", true)
  local look = ns.Skin.Active() and SLIM_EUI or SLIM_GOLD
  for _, key in ipairs({ "ScrollUpButton", "ScrollDownButton" }) do
    local button = bar[key]
    if type(button) == "table" then
      button:Hide()
      button:SetAlpha(0)
      if button.EnableMouse then button:EnableMouse(false) end
    end
  end
  for _, region in ipairs({ bar:GetRegions() }) do
    if region.GetObjectType and region:GetObjectType() == "Texture" and region ~= (bar.GetThumbTexture and bar:GetThumbTexture()) then
      region:SetAlpha(0) -- template track art
    end
  end
  bar:SetWidth(8)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("TOP", 0, 0)
  track:SetPoint("BOTTOM", 0, 0)
  track:SetWidth(2)
  track:SetColorTexture(look.track[1], look.track[2], look.track[3], look.track[4])
  local thumb = bar.GetThumbTexture and bar:GetThumbTexture()
  if thumb then
    thumb:SetColorTexture(look.thumb[1], look.thumb[2], look.thumb[3], look.thumb[4])
    thumb:SetSize(look.width, 24)
  end
end

-- Dropdown menu ---------------------------------------------------------------------------------------
-- One shared menu; a full-screen catcher behind it closes it on any click outside.

local menu, catcher
local MENU_ROW = 18

local function CloseMenu()
  if menu then menu:Hide() end
  if catcher then catcher:Hide() end
end
W.CloseMenu = CloseMenu

function W.IsMenuOpen()
  if menu and menu:IsShown() then return true end
  local manager = Menu and ns.Try(Menu.GetManager)
  return manager and ns.Try(manager.IsAnyMenuOpen, manager) == true or false
end

local function BuildMenu()
  catcher = ns.CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN")
  catcher:RegisterForClicks("AnyUp")
  catcher:SetScript("OnClick", CloseMenu)
  catcher:Hide()
  menu = W.Box(UIParent, 0.06, 0.9)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetClampedToScreen(true)
  menu:EnableMouse(true)
  menu.buttons = {}
  menu:Hide()
  -- Escape closes the menu (and only the menu: the game stops at the first special frame it hides);
  -- however it closes, the catcher goes with it, or it would swallow every click on the screen
  menu:SetScript("OnHide", function() if catcher then catcher:Hide() end end)
  _G.GuildyMenu = menu
  if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "GuildyMenu") end
end

-- items: {{text, onClick, checked, disabled, isTitle, color = {r, g, b}, crossed, onRightClick}}
-- crossed: a red cross in place of the check (a value the filter leaves out). onRightClick: runs on a
-- right-click and keeps the menu open; rebuild() then gives the menu's new items.
-- In controller mode the items open as one of the game's own menus instead (ns.Pad.GameMenus): Guild's
-- menu lies outside the guild window, where the controller's cursor never got. There a right-click does
-- not exist, and items with a Blizzard action (secure overlay) show greyed.
local function Colored(text, color)
  if not color then return text end
  return ("|cff%02x%02x%02x%s|r"):format(math.floor(color[1] * 255), math.floor(color[2] * 255), math.floor(color[3] * 255), text)
end

local function OpenGameMenu(anchor, items)
  local opened = ns.Try(_G.MenuUtil.CreateContextMenu, anchor, function(_, root)
    for _, item in ipairs(items) do
      local text = item.text or ""
      if item.isTitle then
        root:CreateTitle(text)
      else
        local mark = (item.crossed and W.ICON_NO) or (item.checked and W.ICON_YES) or nil
        if mark then text = "|T" .. mark .. ":14|t " .. text end
        local color = (item.disabled or item.crossed) and { 0.5, 0.5, 0.5 } or item.color
        local entry = root:CreateButton(Colored(text, color), function()
          if item.onClick then item.onClick() end
        end)
        if entry and entry.SetEnabled and (item.disabled or item.action) then entry:SetEnabled(false) end
      end
    end
  end)
  if not opened then return false end
  -- a context menu opens at the mouse, which stays wherever it was: under the button instead
  if opened.ClearAllPoints and opened.SetPoint then
    ns.Try(opened.ClearAllPoints, opened)
    ns.Try(opened.SetPoint, opened, "TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  end
  return true
end

function W.OpenMenu(anchor, items, width, rebuild)
  if ns.Pad.GameMenus() and OpenGameMenu(anchor, items) then return end
  if not menu then BuildMenu() end
  width = width or 220
  for i, item in ipairs(items) do
    local button = menu.buttons[i]
    if not button then
      button = ns.CreateFrame("Button", nil, menu)
      button:SetHeight(MENU_ROW)
      button:SetPoint("TOPLEFT", 6, -6 - (i - 1) * MENU_ROW)
      button:SetPoint("RIGHT", -6, 0)
      button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      button.Check = button:CreateTexture(nil, "ARTWORK")
      button.Check:SetSize(14, 14)
      button.Check:SetPoint("LEFT", 2, 0)
      button.Check:SetTexture(W.ICON_YES)
      button.Label = W.Text(button, "GameFontHighlightSmall")
      button.Label:SetPoint("LEFT", 20, 0)
      button.Label:SetPoint("RIGHT", -4, 0)
      -- items with an action (Blizzard guild buttons) get the secure overlay while hovered (UI/Commands.lua)
      button:HookScript("OnEnter", function(self)
        if self.action and self:IsEnabled() and ns.UI and ns.UI.ShowOverlay then ns.UI.ShowOverlay(self, self.action()) end
      end)
      menu.buttons[i] = button
    end
    button.Label:SetText(item.text)
    if item.isTitle then
      button.Label:SetTextColor(1, 0.82, 0)
    elseif item.disabled then
      button.Label:SetTextColor(0.5, 0.5, 0.5)
    elseif item.color then
      button.Label:SetTextColor(unpack(item.color))
    else
      button.Label:SetTextColor(1, 1, 1)
    end
    button.Check:SetTexture(item.crossed and W.ICON_NO or W.ICON_YES)
    button.Check:SetShown(item.checked == true or item.crossed == true)
    if item.crossed then button.Label:SetTextColor(0.5, 0.5, 0.5) end
    button:SetEnabled(not item.disabled and not item.isTitle)
    button.action = item.action
    button:SetScript("OnClick", function(_, mouse)
      if mouse == "RightButton" then
        if item.onRightClick then
          item.onRightClick()
          if rebuild and menu:IsShown() then W.OpenMenu(anchor, rebuild(), width, rebuild) end
        end
        return
      end
      if item.action then
        ns.Print(ns.L.NOT_IN_COMBAT) -- only reachable when the overlay could not be shown
        return
      end
      CloseMenu()
      if item.onClick then item.onClick() end
    end)
    button:Show()
  end
  for i = #items + 1, #menu.buttons do menu.buttons[i]:Hide() end
  menu:SetSize(width, #items * MENU_ROW + 12)
  -- Match the scale of the window that opened the menu.
  local own, base = anchor.GetEffectiveScale and anchor:GetEffectiveScale(), UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
  if menu.SetScale and type(own) == "number" and type(base) == "number" and own > 0 and base > 0 then menu:SetScale(own / base) end
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  catcher:Show()
  menu:Show()
end

-- Button with a small arrow on the right that marks it as opening something (a menu, a flyout)
local MENU_ARROW = "Interface\\Buttons\\Arrow-Down-Up"
function W.DropButton(parent, text, onClick, width, maxWidth)
  local arrow = W.TextureExists(MENU_ARROW)
  -- small font like every other toolbar control
  local button = W.Button(parent, text, onClick, width, { small = true, pad = arrow and 34 or nil, maxWidth = maxWidth })
  if arrow then
    local icon = button:CreateTexture(nil, "OVERLAY")
    icon:SetSize(12, 12)
    icon:SetPoint("RIGHT", -8, -2)
    icon:SetTexture(MENU_ARROW)
    local label = button:GetFontString()
    if label then
      label:ClearAllPoints()
      label:SetPoint("CENTER", -6, 0)
    end
  end
  return button
end

-- Button that opens a menu built on click
function W.MenuButton(parent, text, buildItems, width, maxWidth)
  local button
  button = W.DropButton(parent, text, function()
    if menu and menu:IsShown() then CloseMenu() return end
    W.OpenMenu(button, buildItems(), math.max(width or 120, 180), buildItems)
  end, width, maxWidth)
  return button
end

-- Bottom tabs ------------------------------------------------------------------------------------------

function W.Tab(frame, index, text, onClick)
  local name = frame:GetName() .. "Tab" .. index
  local ok, tab = pcall(ns.CreateFrame, "Button", name, frame, "PanelTabButtonTemplate")
  if not ok then tab = ns.CreateFrame("Button", name, frame, "UIPanelButtonTemplate") end
  tab:SetID(index)
  tab:SetText(text)
  tab:SetScript("OnClick", onClick)
  if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) else tab:SetSize(110, 24) end
  return ns.Skin.Apply("Tab", tab)
end


-- Guild additions ------------------------------------------------------------------------------------

-- Horizontal bar row: label (left), bar, count (right). row:SetData(label, value, max, r, g, b)
function W.BarRow(parent, labelWidth)
  local row = ns.CreateFrame("Button", nil, parent)
  row:SetHeight(16)
  row.Label = W.Text(row, "GameFontHighlightSmall")
  row.Label:SetPoint("LEFT", 0, 0)
  row.Label:SetWidth(labelWidth or 90)
  row.Label:SetWordWrap(false)
  row.Count = W.Text(row, "GameFontNormalSmall")
  row.Count:SetPoint("RIGHT", 0, 0)
  row.Count:SetWidth(28)
  row.Count:SetJustifyH("RIGHT")
  row.Track = row:CreateTexture(nil, "BACKGROUND")
  row.Track:SetPoint("LEFT", row.Label, "RIGHT", 6, 0)
  row.Track:SetPoint("RIGHT", row.Count, "LEFT", -6, 0)
  row.Track:SetHeight(10)
  row.Track:SetColorTexture(0.13, 0.11, 0.08, 1)
  row.Fill = row:CreateTexture(nil, "ARTWORK")
  row.Fill:SetPoint("LEFT", row.Track, "LEFT", 0, 0)
  row.Fill:SetHeight(10)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  function row:SetData(label, value, max, r, g, b)
    self.Label:SetText(label)
    self.Label:SetTextColor(r or 1, g or 1, b or 1)
    self.Count:SetText(value)
    local width = math.max(1, (self.Track:GetWidth() or 100))
    self.Fill:SetWidth(math.max(1, width * ((max and max > 0) and value / max or 0)))
    self.Fill:SetColorTexture(r or 1, g or 0.82, b or 0, 0.85)
    self.fraction = (max and max > 0) and value / max or 0
  end
  row:SetScript("OnSizeChanged", function(self)
    local width = math.max(1, (self.Track:GetWidth() or 100))
    self.Fill:SetWidth(math.max(1, width * (self.fraction or 0)))
  end)
  return row
end

-- Row of toggle buttons; only one is active. options = { {value, text} }; onSelect(value)
-- Each button follows the one before it, so a button that widens for a longer text (group:SetLabel)
-- pushes the rest along; the group's width follows.
function W.Segmented(parent, options, onSelect)
  local group = ns.CreateFrame("Frame", nil, parent)
  group.buttons = {}
  local function Measure()
    local x = 0
    for _, button in ipairs(group.buttons) do x = x + button:GetWidth() + 2 end
    group:SetSize(math.max(1, x), 22)
  end
  for i, option in ipairs(options) do
    local button = W.Button(group, option.text, function()
      group:SetValue(option.value)
      onSelect(option.value)
    end, 70, { small = true })
    if i == 1 then
      button:SetPoint("LEFT", 0, 0)
    else
      button:SetPoint("LEFT", group.buttons[i - 1], "RIGHT", 2, 0)
    end
    button.value = option.value
    group.buttons[i] = button
  end
  Measure()
  function group:SetLabel(value, text)
    for _, button in ipairs(self.buttons) do
      if button.value == value then button:SetText(text) end
    end
    Measure()
  end
  function group:SetValue(value)
    for _, button in ipairs(self.buttons) do
      local on = button.value == value
      button:SetEnabled(not on)
      local label = button:GetFontString()
      if label then label:SetTextColor(on and 1 or 1, on and 1 or 0.82, on and 1 or 0) end
    end
  end
  return group
end

-- Horizontal slider without a Blizzard template, in the game's own slider art: the framed groove, the
-- gold knob, and a gold fill from the left end up to the knob.
-- onChange(value) while it is dragged, onDone(value) when the mouse lets go; slider:Set(value) moves it
-- without calling either. Values are multiples of step.
function W.Slider(parent, width, low, high, step, onChange, onDone)
  local slider = ns.CreateFrame("Slider", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  slider:SetSize(width, 17)
  slider:SetOrientation("HORIZONTAL")
  slider:SetMinMaxValues(low, high)
  slider:SetValueStep(step)
  if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
  slider:EnableMouse(true)
  if slider.SetBackdrop then
    slider:SetBackdrop({
      bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
      tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
  end
  slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  local thumb = slider.GetThumbTexture and slider:GetThumbTexture()
  if thumb and thumb.SetSize then thumb:SetSize(32, 32) end
  if thumb and thumb.GetObjectType then
    local fill = slider:CreateTexture(nil, "BORDER")
    fill:SetPoint("LEFT", slider, "LEFT", 5, 0)
    fill:SetPoint("RIGHT", thumb, "CENTER", 0, 0)
    fill:SetHeight(5)
    fill:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.75)
  end
  local function Snap(value)
    if type(value) ~= "number" then return nil end
    return math.max(low, math.min(high, math.floor(value / step + 0.5) * step))
  end
  function slider:Set(value)
    self.setting = true
    self.value = Snap(value)
    self:SetValue(self.value or low)
    self.setting = nil
  end
  slider:SetScript("OnValueChanged", function(self, value)
    if self.setting then return end
    value = Snap(value)
    if not value or value == self.value then return end
    self.value = value
    if onChange then onChange(value) end
  end)
  slider:SetScript("OnMouseUp", function(self)
    if onDone and self.value then onDone(self.value) end
  end)
  return slider
end

-- Grip in the bottom-right corner that resizes frame (SetResizable is set by the caller)
function W.ResizeGrip(frame, onDone)
  local grip = ns.Pad.MouseOnly(ns.CreateFrame("Button", nil, frame)) -- (sizes by dragging only)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -4, 4)
  grip:SetFrameLevel(frame:GetFrameLevel() + 20)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  -- sizing by hand instead of StartSizing: the client's sizing jumps (a centered anchor grows to both
  -- sides, clamping to the screen shoves the window) and overshoots up to the maximum size. Here the
  -- window keeps its top left corner and the bottom right corner follows the cursor exactly.
  local function Bounds()
    local minW, minH, maxW, maxH = 0, 0, math.huge, math.huge
    if frame.GetResizeBounds then
      minW, minH, maxW, maxH = frame:GetResizeBounds()
    else
      if frame.GetMinResize then minW, minH = frame:GetMinResize() end
      if frame.GetMaxResize then maxW, maxH = frame:GetMaxResize() end
    end
    if not maxW or maxW <= 0 then maxW = math.huge end
    if not maxH or maxH <= 0 then maxH = math.huge end
    -- never larger than the screen (the side tabs need some room on the right). The screen, not the
    -- parent: Guild's window is a child of Blizzard's much smaller guild window (UI/Main.lua)
    -- Convert the screen dimensions to the frame's own units.
    local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
    local own, base = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local unit = (type(own) == "number" and type(base) == "number" and own > 0 and base > 0) and own / base or 1
    if screenW and screenW > 0 then maxW = math.min(maxW or math.huge, (screenW - 80) / unit) end
    if screenH and screenH > 0 then maxH = math.min(maxH or math.huge, (screenH - 20) / unit) end
    return minW or 0, minH or 0, math.max(minW or 0, maxW), math.max(minH or 0, maxH)
  end
  local function Stop()
    grip:SetScript("OnUpdate", nil)
    if grip.sizing then
      grip.sizing = nil
      if onDone then onDone(frame:GetWidth(), frame:GetHeight()) end
    end
  end
  grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" then return end
    local left, top = frame:GetLeft(), frame:GetTop()
    if not (left and top) then return end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    local scale = frame:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    grip.sizing = { x = cx / scale, y = cy / scale, w = frame:GetWidth(), h = frame:GetHeight() }
    grip:SetScript("OnUpdate", function()
      local start = grip.sizing
      if not start then return end
      if not IsMouseButtonDown("LeftButton") then return Stop() end
      local x, y = GetCursorPosition()
      local minW, minH, maxW, maxH = Bounds()
      local w = math.min(maxW, math.max(minW, start.w + x / scale - start.x))
      local h = math.min(maxH, math.max(minH, start.h + start.y - y / scale))
      if math.abs(w - frame:GetWidth()) >= 0.5 or math.abs(h - frame:GetHeight()) >= 0.5 then frame:SetSize(w, h) end
    end)
  end)
  grip:SetScript("OnMouseUp", Stop)
  grip:SetScript("OnHide", Stop)
  return grip
end

-- Small profession icon with tooltip; icon:SetSkill(skillLine, text)
function W.ProfIcon(parent, size)
  local holder = ns.CreateFrame("Frame", nil, parent)
  holder:SetSize(size, size)
  holder.Icon = holder:CreateTexture(nil, "ARTWORK")
  holder.Icon:SetAllPoints()
  holder.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  return holder
end

-- "r, g, b" of a class file for text
function W.ClassHex(classFile)
  local r, g, b = W.ClassColor(classFile)
  return string.format("ff%02x%02x%02x", r * 255, g * 255, b * 255)
end

-- Class-colored name, as other addons format it (Core/API.lua)
function W.ClassName(name, classFile)
  return "|c" .. W.ClassHex(classFile) .. (ns.DisplayName(name) or "?") .. "|r"
end
-- Multiline input (guild info editor)
function W.InputArea(parent)
  local scroll = ns.CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  local box = ns.CreateFrame("EditBox", nil, scroll)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetFontObject("ChatFontNormal")
  box:SetMaxLetters(0)
  box:SetWidth(400)
  box:SetScript("OnEscapePressed", box.ClearFocus)
  scroll:SetScrollChild(box)
  -- clicks on the empty area below the text should still focus the box
  scroll:EnableMouse(true)
  scroll:SetScript("OnMouseDown", function() box:SetFocus() end)
  scroll.EditBox = box
  return scroll
end

-- Skill bar on the whole 0-300 scale (the professions tab and the character page): thin ticks at the
-- trainer caps (75, 150, 225), the current cap shaded, the fill bright gold when the member is at the
-- cap of their rank. bar:SetBarWidth(w) resizes it.
W.SKILL_SCALE = 300
function W.SkillBar(parent, width)
  local bar = ns.CreateFrame("Frame", nil, parent)
  bar:SetSize(width, 6)
  bar.Track = bar:CreateTexture(nil, "BACKGROUND")
  bar.Track:SetAllPoints()
  bar.Track:SetColorTexture(0, 0, 0, 0.75)
  bar.Cap = bar:CreateTexture(nil, "BORDER")
  bar.Cap:SetPoint("TOPLEFT")
  bar.Cap:SetPoint("BOTTOMLEFT")
  bar.Cap:SetColorTexture(1, 1, 1, 0.07)
  bar.Fill = bar:CreateTexture(nil, "ARTWORK")
  bar.Fill:SetPoint("TOPLEFT")
  bar.Fill:SetPoint("BOTTOMLEFT")
  bar.Ticks = {}
  for i = 1, 3 do
    local tick = bar:CreateTexture(nil, "OVERLAY")
    tick:SetSize(1, 10)
    tick:SetColorTexture(1, 1, 1, 0.14)
    bar.Ticks[i] = tick
  end
  function bar:SetBarWidth(w)
    self.width = math.max(1, w)
    self:SetWidth(self.width)
    for i, tick in ipairs(self.Ticks) do
      tick:ClearAllPoints()
      tick:SetPoint("LEFT", self.width * i / 4, 0)
    end
    if self.rank then self:SetSkill(self.rank, self.max) end
  end
  function bar:SetSkill(rank, max)
    self.rank, self.max = rank, max
    local w = self.width
    local scale = math.max(W.SKILL_SCALE, max or 0)
    self.Cap:SetShown(max ~= nil)
    if max then self.Cap:SetWidth(math.max(1, w * math.min(max, scale) / scale)) end
    self.Fill:SetWidth(math.max(1, w * math.min(rank, scale) / scale))
    if max and rank >= max then
      self.Fill:SetColorTexture(1, 0.85, 0.3, 1)
    else
      self.Fill:SetColorTexture(0.75, 0.56, 0.15, 1)
    end
  end
  bar:SetBarWidth(width)
  return bar
end
