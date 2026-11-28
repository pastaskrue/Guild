local _, ns = ...
local UI = ns.UI
local GuildInfo = ns.GuildInfo

-- The Info & Log tab: message of the day and guild information (editable with the permission),
-- the guild's preferred language and region, and the guild log.

local page

-- A panel with a heading and a text that the Edit button turns into an edit box.
local function createTextPanel(parent, title, maxLetters, canEdit, save)
  local panel = UI.Panel(parent)
  UI.Heading(panel, title)

  panel.text = UI.Text(panel, "GameFontHighlight")
  panel.text:SetPoint("TOPLEFT", 12, -34)
  panel.text:SetPoint("RIGHT", -12, 0)
  panel.text:SetJustifyV("TOP")
  panel.text:SetWordWrap(true)
  panel.text:SetNonSpaceWrap(true)

  local box = CreateFrame("EditBox", nil, panel)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetFontObject(GameFontHighlight)
  box:SetMaxLetters(maxLetters)
  box:SetPoint("TOPLEFT", 12, -34)
  box:SetPoint("BOTTOMRIGHT", -12, 36)
  box:SetScript("OnEscapePressed", box.ClearFocus)
  box:Hide()
  local boxBackground = box:CreateTexture(nil, "BACKGROUND")
  boxBackground:SetPoint("TOPLEFT", -4, 4)
  boxBackground:SetPoint("BOTTOMRIGHT", 4, -4)
  boxBackground:SetColorTexture(0, 0, 0, 0.45)

  local edit, saveButton, cancel
  local function setEditing(editing)
    box:SetShown(editing)
    panel.text:SetShown(not editing)
    saveButton:SetShown(editing)
    cancel:SetShown(editing)
    edit:SetShown(not editing)
  end
  edit = UI.Button(panel, "Edit", 90, function()
    box:SetText(panel.text:GetText() or "")
    setEditing(true)
    box:SetFocus()
  end)
  edit:SetPoint("TOPRIGHT", -8, -6)
  saveButton = UI.Button(panel, "Save", 90, function()
    save(box:GetText())
    panel.text:SetText(box:GetText())
    setEditing(false)
  end)
  saveButton:SetPoint("BOTTOMRIGHT", -8, 8)
  cancel = UI.Button(panel, "Cancel", 90, function()
    setEditing(false)
  end)
  cancel:SetPoint("RIGHT", saveButton, "LEFT", -6, 0)
  setEditing(false)

  function panel:Update(text)
    if not box:IsShown() then
      self.text:SetText(text)
    end
    edit:SetEnabled(canEdit())
  end
  return panel
end

local function refresh()
  page.motd:Update(GuildInfo.GetMOTD())
  page.info:Update(GuildInfo.GetText())

  local language, region = GuildInfo.GetPreferredPlay()
  page.language:SetText(language or "–")
  page.region:SetText(region or "–")

  local rows = {}
  for _, entry in ipairs(GuildInfo.GetLog()) do
    rows[#rows + 1] = { text = entry.text, time = entry.time, name = entry.text }
  end
  page.log:SetRows(rows)
  page.empty:SetShown(#rows == 0)
end

local function createSettings(parent)
  local panel = UI.Panel(parent)
  UI.Heading(panel, "Guild settings")
  local function row(label, top)
    local name = UI.Text(panel, "GameFontNormal", label)
    name:SetPoint("TOPLEFT", 14, top)
    local value = UI.Text(panel, "GameFontHighlight")
    value:SetPoint("LEFT", name, "LEFT", 230, 0)
    return value
  end
  page.language = row("Preferred online language", -40)
  page.region = row("Preferred guild location", -70)
  return panel
end

local function create(frame)
  page = frame

  local ranks = UI.Button(page, "Ranks & permissions", 200, function()
    UI.Open("ranks")
  end)
  ranks:SetPoint("TOPLEFT", UI.TOOLBAR_LEFT + 8, -4)
  local blizzard = UI.Button(page, "Blizzard guild window", 200, UI.OpenBlizzardWindow)
  blizzard:SetPoint("LEFT", ranks, "RIGHT", 10, 0)

  local left = CreateFrame("Frame", nil, page)
  left:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  left:SetPoint("BOTTOMRIGHT", page, "BOTTOM", -4, 0)

  page.motd = createTextPanel(left, "Message of the day", 255, CanEditMOTD, GuildInfo.SetMOTD)
  page.motd:SetPoint("TOPLEFT")
  page.motd:SetPoint("TOPRIGHT")
  page.motd:SetHeight(120)

  local settings = createSettings(left)
  settings:SetPoint("BOTTOMLEFT")
  settings:SetPoint("BOTTOMRIGHT")
  settings:SetHeight(110)

  page.info = createTextPanel(left, "Guild information", 499, CanEditGuildInfo, GuildInfo.SetText)
  page.info:SetPoint("TOPLEFT", page.motd, "BOTTOMLEFT", 0, -8)
  page.info:SetPoint("BOTTOMRIGHT", settings, "TOPRIGHT", 0, 8)

  local logPanel = UI.Panel(page)
  logPanel:SetPoint("TOPLEFT", page, "TOP", 4, UI.CONTENT_TOP)
  logPanel:SetPoint("BOTTOMRIGHT")
  UI.Heading(logPanel, "Guild log")
  page.log = UI.Table(logPanel, {
    hideHeader = true,
    columns = {
      { key = "text" },
      {
        key = "time",
        width = 110,
        align = "RIGHT",
        text = function(row)
          return UI.FormatAgo(row.time)
        end,
        color = function()
          return UI.GRAY
        end,
      },
    },
  })
  page.log.frame:SetPoint("TOPLEFT", 6, -34)
  page.log.frame:SetPoint("BOTTOMRIGHT", -6, 6)
  page.empty = UI.Text(logPanel, "GameFontDisable", "No guild events yet.")
  page.empty:SetPoint("TOPLEFT", 14, -40)

  -- The log and play settings only arrive after asking.
  page:SetScript("OnShow", GuildInfo.Request)
  GuildInfo.Request()
end

UI.RegisterTab({ key = "info", title = "Info & Log", create = create, refresh = refresh })
