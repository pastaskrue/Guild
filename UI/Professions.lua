local _, ns = ...
local UI = ns.UI
local Skills, Professions = ns.Skills, ns.Professions

-- The Professions tab: every profession, secondary skill and the rogue's Lockpicking and Poisons
-- with how many guildmates have it; the members who do, with their skill; and the selected
-- member's recipes. Lockpicking lists the rogues who can open lockboxes.

local page
local selectedSkill = Skills.LIST[1].id
local selectedMember
local onlineOnly = false

local WHISPERS = {
  [Skills.LOCKPICKING] = "Hi! Could you open a lockbox for me?",
}

-- Recipe IDs a member shared for one profession (all its skill lines).
local function memberRecipes(guid, skillID)
  local record = ns.Sync.Get("recipes", guid)
  local ids = {}
  for scope, snapshot in pairs(record and record.data or {}) do
    if snapshot.base == skillID or scope == skillID then
      for _, id in ipairs(snapshot.ids) do
        ids[#ids + 1] = id
      end
    end
  end
  return ids
end

-- For every listed skill: the members who have it, how many are online and the best rank.
local function collect(guild)
  local bySkill = {}
  for _, skill in ipairs(Skills.LIST) do
    bySkill[skill.id] = { skill = skill, rows = {}, online = 0, best = 0 }
  end
  for guid, member in pairs(guild.members) do
    for id, known in pairs(Skills.ForMember(member)) do
      local entry = bySkill[id]
      if entry then
        entry.rows[#entry.rows + 1] = {
          guid = guid,
          member = member,
          name = member.name,
          class = member.class,
          online = member.online,
          rank = known.rank,
          max = known.max,
          shared = known.shared,
          rev = known.rev,
          recipes = #memberRecipes(guid, id),
        }
        entry.online = entry.online + (member.online and 1 or 0)
        entry.best = math.max(entry.best, known.rank)
      end
    end
  end
  return bySkill
end

-- Right column: the selected member

local function showRecipeTooltip(row)
  local recipe = row.item
  if not recipe then
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local itemID = Professions.GetRecipeOutputItemID(recipe.id)
  if itemID then
    GameTooltip:SetItemByID(itemID)
  else
    GameTooltip:SetSpellByID(recipe.id)
  end
  GameTooltip:Show()
end

local function renderRecipe(row, recipe, index)
  row.background:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.04 or 0)
  row.icon:SetTexture(Professions.GetRecipeIcon(recipe))
  row.text:SetText(recipe.name)
end

local function renderMember(entry)
  local detail = page.detail
  local row
  for _, candidate in ipairs(entry and entry.rows or {}) do
    if candidate.guid == selectedMember then
      row = candidate
    end
  end
  detail.empty:SetShown(row == nil)
  detail.content:SetShown(row ~= nil)
  if not row then
    return
  end

  detail.name:SetText(("%s · %s"):format(UI.ColorText(row.name, UI.ClassColor(row.class)), entry.skill.name))
  local skillText = row.max and ("%d/%d"):format(row.rank, row.max) or tostring(row.rank)
  local source = row.shared and ("shared %s"):format(UI.FormatAgo(row.rev)) or "from the guild roster"
  detail.summary:SetText(("%s · %d recipes · %s"):format(skillText, row.recipes, source))
  local guild = ns.Roster.Get()
  local isSelf = guild and row.guid == guild.player
  detail.whisper:SetEnabled(not isSelf and row.online)
  detail.invite:SetEnabled(not isSelf and row.online)

  local query = UI.Query(detail.search)
  local recipes = {}
  for _, id in ipairs(memberRecipes(row.guid, entry.skill.id)) do
    local name = Professions.GetRecipeName(id)
    if query == "" or name:lower():find(query, 1, true) then
      recipes[#recipes + 1] = { id = id, name = name }
    end
  end
  table.sort(recipes, function(a, b)
    return a.name < b.name
  end)
  detail.recipes:SetItems(recipes)
  detail.search.Instructions:SetText(("Search in %d recipes"):format(row.recipes))
  if entry.skill.id == Skills.LOCKPICKING then
    detail.note:SetText(("Can open locks up to skill %d."):format(row.rank))
  elseif row.recipes == 0 then
    detail.note:SetText(row.shared and "No recipes shared for this skill." or "Recipes show once they open the profession with Guild.")
  else
    detail.note:SetText("")
  end
end

-- Middle column: the members of the selected skill

local function memberColumns()
  return {
    {
      key = "name",
      title = "Member",
      render = function(cell, row)
        local dot = UI.ColorText("●", row.online and UI.GREEN or UI.GRAY)
        cell.text:SetText(("%s %s"):format(dot, row.name))
        cell.text:SetTextColor((row.online and UI.ClassColor(row.class) or UI.GRAY):GetRGB())
      end,
    },
    {
      key = "rank",
      title = "Skill",
      width = 190,
      render = function(cell, row)
        cell.text:SetText(row.max and ("%d/%d"):format(row.rank, row.max) or tostring(row.rank))
        cell.text:SetTextColor(UI.WHITE:GetRGB())
        -- Without a known maximum the bar measures against the game's highest rank, 300.
        cell:Bar(64):Set(row.rank / (row.max or 300), UI.GOLD)
      end,
    },
    {
      key = "recipes",
      title = "Recipes",
      width = 80,
      text = function(row)
        return row.recipes > 0 and row.recipes or "–"
      end,
    },
    {
      key = "rev",
      title = "Source",
      width = 150,
      text = function(row)
        return row.shared and ("shared, %s"):format(UI.FormatAgo(row.rev)) or "guild roster"
      end,
      color = function()
        return UI.GRAY
      end,
      sort = function(row)
        return row.rev or 0
      end,
    },
  }
end

-- Left column: the skills

local function skillColumns()
  return {
    {
      key = "name",
      render = function(cell, row)
        local icon = cell:Icon()
        icon:SetTexture(row.skill.icon)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:Show()
        cell.text:SetText(row.skill.name)
        cell.text:SetTextColor(UI.GOLD:GetRGB())
      end,
    },
    {
      key = "count",
      width = 90,
      render = function(cell, row)
        cell.text:SetText(("%d · %s"):format(#row.rows, UI.ColorText(row.online .. " online", UI.GREEN)))
        cell.text:SetTextColor(UI.WHITE:GetRGB())
      end,
    },
    {
      key = "best",
      width = 40,
      align = "RIGHT",
      text = function(row)
        return row.best > 0 and row.best or ""
      end,
      color = function()
        return UI.GRAY
      end,
    },
  }
end

local function refresh()
  local guild = ns.Roster.Get()
  if not guild then
    return
  end
  local bySkill = collect(guild)

  local skills = {}
  for _, skill in ipairs(Skills.LIST) do
    local entry = bySkill[skill.id]
    entry.name, entry.count = skill.name, #entry.rows
    skills[#skills + 1] = entry
  end
  page.skills:SetRows(skills)

  local entry = bySkill[selectedSkill]
  page.header.icon:SetTexture(entry.skill.icon)
  page.header.title:SetText(entry.skill.name)
  page.header.note:SetText(("%d members · %s"):format(#entry.rows, UI.ColorText(entry.online .. " online", UI.GREEN)))
  local rows = {}
  for _, row in ipairs(entry.rows) do
    if not onlineOnly or row.online then
      rows[#rows + 1] = row
    end
  end
  page.members:SetRows(rows)
  renderMember(entry)
end

local function createDetail(panel)
  local detail = CreateFrame("Frame", nil, panel)
  detail:SetAllPoints()
  detail.empty = UI.Text(detail, "GameFontDisable", "Select a member to see their recipes.")
  detail.empty:SetPoint("TOPLEFT", 12, -12)

  local content = CreateFrame("Frame", nil, detail)
  content:SetAllPoints()
  detail.content = content
  detail.name = UI.Text(content, "GameFontNormalLarge")
  detail.name:SetPoint("TOPLEFT", 12, -10)
  detail.summary = UI.Text(content, "GameFontHighlightSmall")
  detail.summary:SetPoint("TOPLEFT", detail.name, "BOTTOMLEFT", 0, -6)

  local function selected()
    local guild = ns.Roster.Get()
    return guild and guild.members[selectedMember]
  end
  detail.whisper = UI.Button(content, "Whisper", 100, function()
    local member = selected()
    if member then
      ChatFrameUtil.SendTellWithMessage(member.fullName, WHISPERS[selectedSkill] or "")
    end
  end)
  detail.whisper:SetPoint("TOPLEFT", detail.summary, "BOTTOMLEFT", 0, -10)
  detail.invite = UI.Button(content, "Invite", 100, function()
    local member = selected()
    if member then
      C_PartyInfo.InviteUnit(member.fullName)
    end
  end)
  detail.invite:SetPoint("LEFT", detail.whisper, "RIGHT", 6, 0)

  detail.search = UI.SearchBox(content, "Search recipes", UI.RequestRefresh)
  detail.search:SetPoint("TOPLEFT", detail.whisper, "BOTTOMLEFT", 4, -12)
  detail.search:SetPoint("RIGHT", -12, 0)
  detail.note = UI.Text(content, "GameFontDisableSmall")
  detail.note:SetPoint("TOPLEFT", detail.search, "BOTTOMLEFT", -2, -8)
  detail.recipes = UI.SimpleList(content, { detail.search, "BOTTOMLEFT", -4, -24 }, { content, "BOTTOMRIGHT", -24, 8 }, renderRecipe, nil, { scrollbar = true })
  for _, row in ipairs(detail.recipes.rows) do
    row:EnableMouse(true)
    row:SetScript("OnEnter", showRecipeTooltip)
    row:SetScript("OnLeave", ns.HideTooltip)
  end
  return detail
end

local function create(frame)
  page = frame

  local note = UI.Text(page, "GameFontDisable", "From the guild roster and the profession windows of guildmates with Guild.")
  note:SetPoint("TOPLEFT", UI.TOOLBAR_LEFT + 10, -9)

  local skillsPanel = UI.Panel(page)
  skillsPanel:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  skillsPanel:SetPoint("BOTTOMLEFT")
  skillsPanel:SetWidth(280)
  local detailPanel = UI.Panel(page)
  detailPanel:SetPoint("TOPRIGHT", 0, UI.CONTENT_TOP)
  detailPanel:SetPoint("BOTTOMRIGHT")
  detailPanel:SetWidth(330)
  local membersPanel = UI.Panel(page)
  membersPanel:SetPoint("TOPLEFT", skillsPanel, "TOPRIGHT", 8, 0)
  membersPanel:SetPoint("BOTTOMRIGHT", detailPanel, "BOTTOMLEFT", -8, 0)

  page.skills = UI.Table(skillsPanel, {
    hideHeader = true,
    columns = skillColumns(),
    isSelected = function(row)
      return row.skill.id == selectedSkill
    end,
    onClick = function(row)
      selectedSkill, selectedMember = row.skill.id, nil
      refresh()
    end,
  })
  page.skills.frame:SetPoint("TOPLEFT", 6, -6)
  page.skills.frame:SetPoint("BOTTOMRIGHT", -4, 6)

  local header = CreateFrame("Frame", nil, membersPanel)
  header:SetPoint("TOPLEFT", 10, -8)
  header:SetPoint("TOPRIGHT", -10, -8)
  header:SetHeight(40)
  header.icon = header:CreateTexture(nil, "ARTWORK")
  header.icon:SetSize(36, 36)
  header.icon:SetPoint("LEFT")
  header.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  header.title = UI.Text(header, "GameFontNormalLarge")
  header.title:SetPoint("TOPLEFT", header.icon, "TOPRIGHT", 8, -2)
  header.note = UI.Text(header, "GameFontHighlightSmall")
  header.note:SetPoint("BOTTOMLEFT", header.icon, "BOTTOMRIGHT", 8, 2)
  page.header = header

  local filter = UI.Choice(header, {
    { key = "all", text = "All", width = 70 },
    { key = "online", text = "Online", width = 70 },
  }, function(key)
    onlineOnly = key == "online"
    refresh()
  end)
  -- The two 70-pixel buttons end at the header's right edge.
  filter.first:SetPoint("RIGHT", header, "RIGHT", -76, 0)
  filter:Select("all")

  page.members = UI.Table(membersPanel, {
    columns = memberColumns(),
    sortKey = "rank",
    descending = true,
    section = function(row)
      return row.online and "Online" or "Offline"
    end,
    sections = { "Online", "Offline" },
    isSelected = function(row)
      return row.guid == selectedMember
    end,
    onClick = function(row, button)
      if button == "RightButton" then
        UI.ShowMemberMenu(page, row.member)
      else
        selectedMember = row.guid
        refresh()
      end
    end,
  })
  page.members.frame:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -4, -8)
  page.members.frame:SetPoint("BOTTOMRIGHT", -6, 6)

  page.detail = createDetail(detailPanel)
end

UI.RegisterTab({ key = "professions", title = "Professions", create = create, refresh = refresh })
