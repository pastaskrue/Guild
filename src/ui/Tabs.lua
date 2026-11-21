local _, Guild = ...

local Tabs = {}
Guild.Tabs = Tabs

local pages = {}
local guild, nativeTabs, activePage, coveredMode
local coveredFrames = {}

function Tabs.Register(page)
  pages[#pages + 1] = page
end

function Tabs.CreatePage(parent, bottomInset)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetPoint("TOPLEFT", parent.CommunitiesList, "TOPRIGHT", 24, -5)
  frame:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -5, bottomInset)
  frame:SetFrameLevel(parent:GetFrameLevel() + 100)
  frame:EnableMouse(true)
  frame:Hide()
  return frame
end

local function close(restoreNativeTab)
  if not activePage then
    return
  end

  activePage.panel:Hide()
  activePage.tab:SetChecked(false)
  activePage, coveredMode = nil, nil

  for frame, alpha in pairs(coveredFrames) do
    frame:SetAlpha(alpha)
  end
  coveredFrames = {}

  if restoreNativeTab and guild:IsShown() then
    guild:UpdateCommunitiesTabs()
  end
end

local function updateTabs()
  local visible = IsInGuild() and guild:IsGuildSelected() and guild.RosterTab:IsShown()
  if not visible or guild:GetDisplayMode() ~= coveredMode then
    close()
  end

  local anchor = guild.RosterTab
  for _, native in ipairs(nativeTabs) do
    if native:IsShown() then
      anchor = native
    end
    if activePage then
      native:SetChecked(false)
    end
  end

  for _, page in ipairs(pages) do
    page.tab:SetShown(visible)
    page.tab:SetChecked(page == activePage)
    if visible then
      page.tab:ClearAllPoints()
      page.tab:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -20)
      anchor = page.tab
    end
  end
end

local function cover(frame)
  if frame and coveredFrames[frame] == nil then
    coveredFrames[frame] = frame:GetAlpha()
    frame:SetAlpha(0)
  end
end

local function open(page)
  local mode = guild:GetDisplayMode()
  if not page.tab:IsVisible() or not mode then
    return
  end

  page.panel = page.panel or page.create(guild)

  if not activePage then
    guild:CloseActiveDialogs()
    guild.ChatEditBox:ClearFocus()
    coveredMode = mode

    for _, field in ipairs(mode) do
      if field ~= "CommunitiesList" then
        cover(guild[field])
      end
    end
    cover(guild.PostingExpirationText)
    cover(guild.AddToChatButton)
    cover(guild.GuildMemberDetailFrame)
  elseif activePage ~= page then
    activePage.panel:Hide()
  end

  activePage = page
  page.panel:Show()
  updateTabs()
  page.onOpen()
end

local function hideTooltip(owner)
  if GameTooltip:IsOwned(owner) then
    GameTooltip:Hide()
  end
end

local function createTab(page)
  local tab = CreateFrame("CheckButton", nil, guild, "CommunitiesFrameTabTemplate")
  tab.Icon:SetTexture(page.icon)
  tab:SetScript("OnClick", function()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    open(page)
  end)
  tab:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(page.title, NORMAL_FONT_COLOR:GetRGB())
    GameTooltip:Show()
  end)
  tab:SetScript("OnLeave", hideTooltip)
  tab:SetScript("OnHide", hideTooltip)
  return tab
end

function Tabs.Attach()
  if guild or not CommunitiesFrame then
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

  for _, page in ipairs(pages) do
    page.tab = createTab(page)
  end
  for _, native in ipairs(nativeTabs) do
    native:HookScript("OnClick", function()
      close(true)
    end)
  end

  hooksecurefunc(guild, "UpdateCommunitiesTabs", updateTabs)
  hooksecurefunc(guild, "OnClubSelected", function()
    close(true)
  end)
  guild:HookScript("OnShow", updateTabs)
  guild:HookScript("OnHide", function()
    close()
  end)
  updateTabs()
end
