local _, ns = ...
local UI = ns.UI
local Ranks = ns.Ranks

-- The Ranks tab: every rank with its member count, the selected rank's permissions as a check list
-- (the guild master can click them to change them) and the rank's members.

local page
local selectedOrder = 2

local CHECK = "|A:common-icon-checkmark:16:16|a"
local CROSS = "|A:common-icon-redx:14:14|a"

local function refresh()
  local guild = ns.Roster.Get()
  local ranks = Ranks.GetAll(guild)
  if not ranks[selectedOrder] then
    selectedOrder = math.min(2, #ranks)
  end
  page.ranks:SetRows(ranks)

  local rank = ranks[selectedOrder]
  if not rank then
    return
  end
  page.note:SetText(IsGuildLeader() and "Click a permission to change it for this rank."
    or "Ranks and permissions can only be changed by the guild master.")
  page.permissionsTitle:SetText(("Permissions: %s"):format(rank.name))
  local granted = Ranks.GetPermissions(rank.order)
  local editable = Ranks.CanEdit(rank.order)
  for _, check in ipairs(page.checks) do
    local on = granted[check.flag] == true
    check.text:SetText(("%s  %s"):format(on and CHECK or CROSS, check.label))
    check.text:SetTextColor((on and UI.WHITE or UI.GRAY):GetRGB())
    check:SetEnabled(editable)
    check.on = on
  end

  local members = {}
  for _, member in pairs(guild and guild.members or {}) do
    if member.rankIndex and member.rankIndex + 1 == rank.order then
      members[#members + 1] = member
    end
  end
  page.membersTitle:SetText(("Members: %s (%d)"):format(rank.name, #members))
  page.members:SetRows(members)
end

local function createPermissions(panel)
  page.permissionsTitle = UI.Text(panel, "GameFontNormalLarge")
  page.permissionsTitle:SetPoint("TOPLEFT", 10, -8)
  page.checks = {}
  for index, permission in ipairs(Ranks.PERMISSIONS) do
    local check = CreateFrame("Button", nil, panel)
    check:SetSize(320, 24)
    local column, row = (index - 1) % 2, math.floor((index - 1) / 2)
    check:SetPoint("TOPLEFT", 10 + column * 340, -36 - row * 26)
    check.text = UI.Text(check, "GameFontHighlight")
    check.text:SetPoint("LEFT")
    check.flag, check.label = permission.flag, permission.text
    local hover = check:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.86, 0.6, 0.08)
    check:SetScript("OnClick", function(self)
      Ranks.SetPermission(selectedOrder, self.flag, not self.on)
    end)
    page.checks[index] = check
  end
  return -36 - math.ceil(#Ranks.PERMISSIONS / 2) * 26
end

local function create(frame)
  page = frame

  page.note = UI.Text(page, "GameFontDisable")
  page.note:SetPoint("TOPLEFT", UI.TOOLBAR_LEFT + 10, -9)

  local ranksPanel = UI.Panel(page)
  ranksPanel:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  ranksPanel:SetPoint("BOTTOMLEFT")
  ranksPanel:SetWidth(360)
  UI.Heading(ranksPanel, "Ranks")
  page.ranks = UI.Table(ranksPanel, {
    hideHeader = true,
    columns = {
      {
        key = "name",
        text = function(row)
          return ("%d. %s"):format(row.order, row.name)
        end,
      },
      {
        key = "members",
        width = 110,
        align = "RIGHT",
        text = function(row)
          return ("%d members"):format(row.members)
        end,
        color = function()
          return UI.GRAY
        end,
      },
    },
    isSelected = function(row)
      return row.order == selectedOrder
    end,
    onClick = function(row)
      selectedOrder = row.order
      refresh()
    end,
  })
  page.ranks.frame:SetPoint("TOPLEFT", 6, -34)
  page.ranks.frame:SetPoint("BOTTOMRIGHT", -6, 6)

  local detail = UI.Panel(page)
  detail:SetPoint("TOPLEFT", ranksPanel, "TOPRIGHT", 8, 0)
  detail:SetPoint("BOTTOMRIGHT")
  local bottom = createPermissions(detail)

  page.membersTitle = UI.Text(detail, "GameFontNormalLarge")
  page.membersTitle:SetPoint("TOPLEFT", 10, bottom - 20)
  page.members = UI.Table(detail, {
    hideHeader = true,
    sortKey = "lastOnline",
    descending = true,
    columns = {
      { key = "name", width = 220, color = function(row)
        return UI.ClassColor(row.class)
      end },
      { key = "level", width = 60 },
      { key = "zone", color = function()
        return UI.GRAY
      end },
      {
        key = "lastOnline",
        width = 110,
        align = "RIGHT",
        text = function(row)
          return row.online and "online" or UI.FormatAgo(row.lastOnline)
        end,
        sort = function(row)
          return row.online and math.huge or row.lastOnline
        end,
      },
    },
    onClick = function(row, button)
      if button == "RightButton" then
        UI.ShowMemberMenu(page, row)
      elseif UI.ShowCharacter then
        UI.ShowCharacter(row.guid)
      end
    end,
  })
  page.members.frame:SetPoint("TOPLEFT", page.membersTitle, "BOTTOMLEFT", -4, -6)
  page.members.frame:SetPoint("BOTTOMRIGHT", -6, 6)
end

UI.RegisterTab({ key = "ranks", title = "Ranks", create = create, refresh = refresh })
