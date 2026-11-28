local addonName, ns = ...
local UI = ns.UI

-- The Guild window: a portrait frame with the guild tabard, title, settings menu, resize grip,
-- bottom tabs and the page area. It remembers its size, position and last tab.
--
-- A page registers as
--   { key, title, create = function(page) end, refresh = function(page) end, hidden }
-- create builds the page's frames once; refresh redraws it while it's visible. A hidden page has no
-- bottom tab and isn't remembered as the last tab (the character page). Pages keep their
-- top row free left of x = UI.TOOLBAR_LEFT for the portrait, and lay their content out below
-- y = UI.CONTENT_TOP.

local MIN_WIDTH, MIN_HEIGHT = 960, 560
local DEFAULT_WIDTH, DEFAULT_HEIGHT = 1120, 640
UI.TOOLBAR_LEFT = 58
UI.CONTENT_TOP = -34

local tabs = {}
local window, activeTab, previousTab
local refreshQueued = false

function UI.RegisterTab(tab)
  tabs[#tabs + 1] = tab
end

local function findTab(key)
  for _, tab in ipairs(tabs) do
    if tab.key == key then
      return tab
    end
  end
end

-- Redraw the visible page once per frame, however many changes arrive.
function UI.RequestRefresh()
  if refreshQueued or not window or not window:IsShown() then
    return
  end
  refreshQueued = true
  C_Timer.After(0, function()
    refreshQueued = false
    if window:IsShown() and activeTab and activeTab.page and activeTab.refresh then
      activeTab.refresh(activeTab.page)
    end
  end)
end

for _, name in ipairs({ "RosterChanged", "DataChanged", "ProfessionsChanged", "GuildInfoChanged", "RanksChanged" }) do
  ns.On(name, UI.RequestRefresh)
end

local function updateTitle()
  local guild = ns.Roster.Get()
  window:SetTitle(guild and guild.name and ("%s · Guild"):format(guild.name) or "Guild")
  window.tabard:SetShown(guild ~= nil and not (activeTab and activeTab.hidden))
  if guild then
    SetLargeGuildTabardTextures("player", window.tabard.emblem, window.tabard.background, window.tabard.border)
  end
end

function UI.ShowTab(key)
  local tab = findTab(key) or tabs[1]
  if activeTab and activeTab ~= tab and activeTab.page then
    activeTab.page:Hide()
  end
  if activeTab and not activeTab.hidden and tab.hidden then
    previousTab = activeTab
  end

  activeTab = tab
  if not tab.hidden then
    ns.settings.tab = tab.key
    PanelTemplates_SetTab(window, tab.buttonIndex)
    window.tabard:SetShown(ns.Roster.Get() ~= nil)
  end
  if not tab.page then
    tab.page = CreateFrame("Frame", nil, window)
    tab.page:SetPoint("TOPLEFT", 8, -26)
    tab.page:SetPoint("BOTTOMRIGHT", -6, 8)
    tab.create(tab.page)
  end
  tab.page:Show()
  UI.RequestRefresh()
end

-- Back from a hidden page to the tab it was opened from.
function UI.GoBack()
  UI.ShowTab(previousTab and previousTab.key or ns.settings.tab)
end

-- The class emblem in the portrait instead of the guild tabard, for the character page.
function UI.SetPortraitClass(class)
  local portrait = window.PortraitContainer.portrait
  portrait:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
  portrait:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class] or { 0, 1, 0, 1 }))
  window.tabard:Hide()
end

-- The guild tabard in the portrait circle, layered the way Blizzard's guild window does it.
local function createTabard()
  local tabard = CreateFrame("Frame", nil, window)
  tabard:SetAllPoints()
  tabard:SetFrameLevel(window:GetFrameLevel() + 300)
  tabard.background = tabard:CreateTexture(nil, "BACKGROUND", nil, 1)
  tabard.background:SetTexture("Interface\\GuildFrame\\GuildFrame")
  tabard.background:SetTexCoord(0.63183594, 0.69238281, 0.61914063, 0.74023438)
  tabard.background:SetSize(60, 60)
  tabard.background:SetPoint("TOPLEFT", -5, 8)
  tabard.emblem = tabard:CreateTexture(nil, "BACKGROUND", nil, 2)
  tabard.emblem:SetSize(56, 64)
  tabard.emblem:SetPoint("CENTER", tabard, "TOPLEFT", 25, -23)
  tabard.border = tabard:CreateTexture(nil, "BACKGROUND", nil, 3)
  tabard.border:SetTexture("Interface\\GuildFrame\\GuildFrame")
  tabard.border:SetTexCoord(0.63183594, 0.69238281, 0.74414063, 0.86523438)
  tabard.border:SetSize(60, 59)
  tabard.border:SetPoint("TOPLEFT", -5, 7)
  return tabard
end

local function savePosition()
  local point, _, relativePoint, x, y = window:GetPoint()
  ns.settings.position = { point, relativePoint, x, y }
  ns.settings.width, ns.settings.height = window:GetSize()
end

local function createResizeGrip()
  local grip = CreateFrame("Button", nil, window)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function()
    window:StartSizing("BOTTOMRIGHT")
  end)
  grip:SetScript("OnMouseUp", function()
    window:StopMovingOrSizing()
    savePosition()
  end)
end

local function openSettingsMenu(button)
  MenuUtil.CreateContextMenu(button, function(_, root)
    root:CreateTitle("Guild")
    root:CreateCheckbox("Open with J and the guild button", function()
      return ns.settings.openWithJ
    end, function()
      ns.settings.openWithJ = not ns.settings.openWithJ
    end)
    root:CreateButton("Open Blizzard's guild window", UI.OpenBlizzardWindow)
  end)
end

local function createWindow()
  window = CreateFrame("Frame", "GuildAddonWindow", UIParent, "PortraitFrameTemplate")
  window:SetToplevel(true)
  window:SetMovable(true)
  window:SetResizable(true)
  window:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT)
  window:SetClampedToScreen(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", function()
    window:StopMovingOrSizing()
    savePosition()
  end)
  window:SetSize(ns.settings.width or DEFAULT_WIDTH, ns.settings.height or DEFAULT_HEIGHT)
  local position = ns.settings.position
  if position then
    window:SetPoint(position[1], UIParent, position[2], position[3], position[4])
  else
    window:SetPoint("CENTER")
  end
  window:Hide()
  -- Escape closes it like Blizzard's panels.
  table.insert(UISpecialFrames, window:GetName())

  window.tabard = createTabard()
  window.version = UI.Text(window, "GameFontDisableSmall", ("%s %s"):format(addonName, ns.version or ""))
  window.version:SetPoint("TOPLEFT", 62, -5)

  local settings = CreateFrame("Button", nil, window)
  settings:SetSize(20, 20)
  settings:SetPoint("RIGHT", window.CloseButton, "LEFT", -2, 0)
  settings:SetNormalTexture("Interface\\Worldmap\\Gear_64Grey")
  settings:SetHighlightTexture("Interface\\Worldmap\\Gear_64Grey", "ADD")
  settings:SetScript("OnClick", openSettingsMenu)

  createResizeGrip()

  window.Tabs = {}
  for _, tab in ipairs(tabs) do
    if not tab.hidden then
      local index = #window.Tabs + 1
      local button = CreateFrame("Button", nil, window, "PanelTabButtonTemplate")
      button:SetID(index)
      button:SetText(tab.title)
      button:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
        UI.ShowTab(tab.key)
      end)
      if index == 1 then
        button:SetPoint("TOPLEFT", window, "BOTTOMLEFT", 12, 2)
      else
        button:SetPoint("TOPLEFT", window.Tabs[index - 1], "TOPRIGHT", 3, 0)
      end
      PanelTemplates_TabResize(button, 15, nil, 70)
      window.Tabs[index] = button
      tab.buttonIndex = index
    end
  end
  PanelTemplates_SetNumTabs(window, #window.Tabs)

  window:SetScript("OnShow", function()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    updateTitle()
    UI.ShowTab(ns.settings.tab)
  end)
  window:SetScript("OnHide", function()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
  end)
  ns.On("RosterChanged", function()
    if window:IsShown() then
      updateTitle()
    end
  end)
end

function UI.Open(tabKey)
  if not window then
    createWindow()
  end
  if not window:IsShown() then
    window:Show()
  end
  if tabKey then
    UI.ShowTab(tabKey)
  end
end

function UI.Toggle()
  if window and window:IsShown() then
    window:Hide()
  else
    UI.Open()
  end
end

function UI.IsOpen()
  return window ~= nil and window:IsShown()
end

-- J (the TOGGLEGUILDTAB binding) and the guild micro button both call ToggleGuildFrame. While the
-- setting is on and the player has a guild, it opens our window instead of Blizzard's.
local blizzardToggleGuildFrame = ToggleGuildFrame

function ToggleGuildFrame(...)
  if ns.settings and ns.settings.openWithJ and IsInGuild() then
    UI.Toggle()
  else
    blizzardToggleGuildFrame(...)
  end
end

function UI.OpenBlizzardWindow()
  if window then
    window:Hide()
  end
  blizzardToggleGuildFrame()
end
