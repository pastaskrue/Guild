local _, ns = ...
local UI = ns.UI
local Stats, Gear, Skills = ns.Stats, ns.Gear, ns.Skills

-- The character page of one member, opened by clicking them on any page: model (or class emblem),
-- notes and actions on the left; their place in the guild for kills, quests, deaths and item level
-- on top; gear by slot in the middle; family and professions on the right.

local page
local selected
local talentsUnit

function UI.ShowCharacter(guid)
  selected = guid
  UI.Open("character")
end

-- A unit token for the member when the game can show them (you, your target, your group).
local function findUnit(guid)
  for _, unit in ipairs({ "player", "target", "mouseover" }) do
    if UnitGUID(unit) == guid then
      return unit
    end
  end
  local prefix, count = IsInRaid() and "raid" or "party", IsInRaid() and 40 or 4
  for index = 1, count do
    if UnitGUID(prefix .. index) == guid then
      return prefix .. index
    end
  end
end

-- "Place 3 of 42" among members with a known value.
local function place(guild, guid, valueOf)
  local own = valueOf(guid)
  if not own then
    return
  end
  local better, known = 0, 0
  for other in pairs(guild.members) do
    local amount = valueOf(other)
    if amount then
      known = known + 1
      if amount > own then
        better = better + 1
      end
    end
  end
  return ("Place %d of %d"):format(better + 1, known)
end

local function statistic(id)
  return function(guid)
    return Stats.Value(guid, id)
  end
end

local function averageItemLevel(guid)
  local gear = Gear.Get(guid)
  return gear and gear.average
end

-- Left column

local function renderProfile(guild, member)
  local profile = page.profile
  local unit = findUnit(member.guid)
  local showModel = unit ~= nil and UnitIsVisible(unit)
  profile.model:SetShown(showModel)
  profile.emblem:SetShown(not showModel)
  if showModel then
    profile.model:SetUnit(unit)
  else
    profile.emblem:SetTexCoord(unpack(CLASS_ICON_TCOORDS[member.class] or { 0, 1, 0, 1 }))
  end
  profile.level:SetText(member.level or "")

  profile.name:SetText(UI.ColorText(member.name, UI.ClassColor(member.class)))
  local race = member.race and C_CreatureInfo.GetRaceInfo(member.race)
  local className = LOCALIZED_CLASS_NAMES_MALE[member.class] or member.class or ""
  profile.race:SetText(race and ("%s · %s"):format(race.raceName, className) or className)
  local seen = member.online and UI.ColorText("online", UI.GREEN) or UI.FormatAgo(member.lastOnline)
  profile.where:SetText(("%s · %s · %s"):format(UI.ColorText(member.rank or "", UI.GOLD), member.zone or "", seen))

  profile.note:SetText(member.note ~= "" and member.note or "–")
  profile.officerNote:SetText(member.officerNote ~= "" and member.officerNote or "–")
  profile.officerNoteLabel:SetShown(C_GuildInfo.CanViewOfficerNote())
  profile.officerNote:SetShown(C_GuildInfo.CanViewOfficerNote())

  local isSelf = member.guid == guild.player
  profile.whisper:SetEnabled(not isSelf and member.online)
  profile.invite:SetEnabled(not isSelf and member.online)
  talentsUnit = unit
  profile.talents:SetEnabled(unit ~= nil and (isSelf or CanInspect(unit)))
end

local function openTalents()
  if not talentsUnit or not PlayerSpellsUtil then
    return
  end
  if UnitIsUnit(talentsUnit, "player") then
    PlayerSpellsUtil.OpenToClassTalentsTab()
  else
    page.waitingForTalents = UnitGUID(talentsUnit)
    NotifyInspect(talentsUnit)
  end
end

-- Top tiles

local function renderTiles(guild, member)
  local tiles, guid = page.tiles, member.guid
  tiles[1]:Set(Stats.FormatValue(Stats.Value(guid, 107)), "Kills", place(guild, guid, statistic(107)))
  tiles[2]:Set(Stats.FormatValue(Stats.Value(guid, 98)), "Quests", place(guild, guid, statistic(98)))
  tiles[3]:Set(Stats.FormatValue(Stats.Value(guid, 60)), "Deaths", place(guild, guid, statistic(60)))
  local average = averageItemLevel(guid)
  tiles[4]:Set(average and ("%.1f"):format(average) or "–", "Average item level", place(guild, guid, averageItemLevel))
  tiles[5]:Set(member.online and "online" or UI.FormatAgo(member.lastOnline), "Last seen", member.status and member.status:upper())
end

-- Gear

local function showItemTooltip(row)
  if row.item then
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(("item:%d:%d"):format(row.item.id, row.item.enchant))
    GameTooltip:Show()
  end
end

local function renderGear(guild, member)
  local panel = page.gear
  local gear, record = Gear.Get(member.guid)
  panel.empty:SetShown(gear == nil)
  if not gear then
    panel.heading.note:SetText("")
    panel.source:SetText("")
    for _, row in ipairs(panel.rows) do
      row:Hide()
    end
    return
  end

  panel.heading.note:SetText(("average %.1f · %d without enchantment"):format(gear.average, Gear.MissingEnchants(gear)))
  local reader = guild.members[record.by]
  local who = record.by == member.guid and "shared by themselves" or ("inspected by %s"):format(reader and reader.name or "a guildmate")
  panel.source:SetText(("%s, %s"):format(who, UI.FormatAgo(record.rev)))

  local highest = 1
  for _, item in pairs(gear.slots) do
    highest = math.max(highest, item.level)
  end
  for index, slot in ipairs(Gear.SLOTS) do
    local row, item = panel.rows[index], gear.slots[slot.id]
    row:Show()
    row.item = item
    row.slot:SetText(slot.name)
    row.icon:SetShown(item ~= nil)
    row.bar:SetShown(item ~= nil)
    if item then
      row.icon:SetTexture(C_Item.GetItemIconByID(item.id))
      local name = C_Item.GetItemNameByID(item.id)
      if not name then
        ns.Professions.LoadItem(item.id)
      end
      local r, g, b = C_Item.GetItemQualityColor(item.quality)
      local missing = Gear.ENCHANTABLE[slot.id] and item.enchant == 0
      row.name:SetText(("%s%s"):format(
        CreateColor(r, g, b):WrapTextInColorCode(name or ("Item %d"):format(item.id)),
        missing and UI.ColorText("  no enchantment", UI.ORANGE) or ""
      ))
      row.level:SetText(item.level)
      row.bar:Set(item.level / highest, CreateColor(r, g, b))
    else
      row.name:SetText(UI.ColorText("–", UI.GRAY))
      row.level:SetText("")
    end
  end
end

-- Right column

local function renderFamily(guild, member)
  local main = ns.Roster.FindMain(guild, member) or member
  local family = { main }
  for _, other in pairs(guild.members) do
    if other ~= main and ns.Roster.FindMain(guild, other) == main then
      family[#family + 1] = other
    end
  end
  local lines = {}
  for index, relative in ipairs(family) do
    local role = index == 1 and "main" or "alt"
    lines[#lines + 1] = ("%s  %s  %s"):format(UI.ColorText(relative.name, UI.ClassColor(relative.class)), relative.level or "", UI.ColorText(role, UI.GRAY))
  end
  page.family.text:SetText(#family > 1 and table.concat(lines, "\n") or "No alts known. A note like \"Alt of Name\" links an alt to its main.")
end

local function renderProfessions(member)
  local panel = page.professions
  local known = Skills.ForMember(member)
  local index = 0
  for _, skill in ipairs(Skills.LIST) do
    local entry = known[skill.id]
    if entry then
      index = index + 1
      local row = panel.rows[index]
      if row then
        row:Show()
        row.icon:SetTexture(skill.icon)
        row.name:SetText(skill.name)
        row.value:SetText(entry.max and ("%d/%d"):format(entry.rank, entry.max) or entry.rank)
        row.bar:Set(entry.rank / (entry.max or 300), UI.GOLD)
      end
    end
  end
  for rest = index + 1, #panel.rows do
    panel.rows[rest]:Hide()
  end
  panel.empty:SetShown(index == 0)
end

local function refresh()
  local guild = ns.Roster.Get()
  local member = guild and guild.members[selected]
  if not member then
    UI.GoBack()
    return
  end
  UI.SetPortraitClass(member.class)
  renderProfile(guild, member)
  renderTiles(guild, member)
  renderGear(guild, member)
  renderFamily(guild, member)
  renderProfessions(member)
end

-- Building the page

local function label(parent, text, font)
  return UI.Text(parent, font or "GameFontNormalSmall", text)
end

local function createProfile(parent)
  local panel = UI.Panel(parent)
  local scene = CreateFrame("Frame", nil, panel)
  scene:SetPoint("TOPLEFT", 6, -6)
  scene:SetPoint("TOPRIGHT", -6, -6)
  scene:SetHeight(300)
  local backdrop = scene:CreateTexture(nil, "BACKGROUND")
  backdrop:SetAllPoints()
  backdrop:SetColorTexture(0.05, 0.05, 0.08, 0.9)
  panel.model = CreateFrame("PlayerModel", nil, scene)
  panel.model:SetAllPoints()
  panel.emblem = scene:CreateTexture(nil, "ARTWORK")
  panel.emblem:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
  panel.emblem:SetSize(128, 128)
  panel.emblem:SetPoint("CENTER")
  panel.level = UI.Text(scene, "GameFontNormalLarge")
  panel.level:SetPoint("TOPRIGHT", -12, -10)

  panel.name = UI.Text(panel, "GameFontNormalHuge")
  panel.name:SetPoint("TOP", scene, "BOTTOM", 0, -12)
  panel.race = UI.Text(panel, "GameFontHighlight")
  panel.race:SetPoint("TOP", panel.name, "BOTTOM", 0, -6)
  panel.where = UI.Text(panel, "GameFontHighlightSmall")
  panel.where:SetPoint("TOP", panel.race, "BOTTOM", 0, -4)

  local noteLabel = label(panel, "Note")
  noteLabel:SetPoint("TOPLEFT", scene, "BOTTOMLEFT", 8, -86)
  panel.note = UI.Text(panel, "GameFontHighlight")
  panel.note:SetPoint("TOPLEFT", noteLabel, "BOTTOMLEFT", 0, -2)
  panel.officerNoteLabel = label(panel, "Officer note")
  panel.officerNoteLabel:SetPoint("TOPLEFT", panel.note, "BOTTOMLEFT", 0, -8)
  panel.officerNote = UI.Text(panel, "GameFontHighlight")
  panel.officerNote:SetPoint("TOPLEFT", panel.officerNoteLabel, "BOTTOMLEFT", 0, -2)

  local function selectedMember()
    local guild = ns.Roster.Get()
    return guild and guild.members[selected]
  end
  panel.whisper = UI.Button(panel, "Whisper", 104, function()
    local member = selectedMember()
    if member then
      ChatFrameUtil.SendTell(member.fullName)
    end
  end)
  panel.whisper:SetPoint("BOTTOMLEFT", 10, 40)
  panel.invite = UI.Button(panel, "Invite", 104, function()
    local member = selectedMember()
    if member then
      C_PartyInfo.InviteUnit(member.fullName)
    end
  end)
  panel.invite:SetPoint("LEFT", panel.whisper, "RIGHT", 6, 0)
  panel.talents = UI.Button(panel, "Talents", 104, openTalents)
  panel.talents:SetPoint("LEFT", panel.invite, "RIGHT", 6, 0)
  local more = UI.Button(panel, "More ...", 104, function(self)
    local member = selectedMember()
    if member then
      UI.ShowMemberMenu(self, member)
    end
  end)
  more:SetPoint("BOTTOMLEFT", 10, 12)
  return panel
end

local function createGear(parent)
  local panel = UI.Panel(parent)
  panel.heading = UI.Heading(panel, "Equipment")
  local levelTitle = label(panel, "Item level")
  levelTitle:SetPoint("TOPRIGHT", -12, -12)
  panel.empty = UI.Text(panel, "GameFontDisable", "Not seen yet: they share it with Guild, or you target them nearby.")
  panel.empty:SetPoint("TOPLEFT", 12, -40)
  panel.rows = {}
  for index = 1, #Gear.SLOTS do
    local row = CreateFrame("Frame", nil, panel)
    row:SetPoint("TOPLEFT", 10, -34 - (index - 1) * 24)
    row:SetPoint("RIGHT", -12, 0)
    row:SetHeight(22)
    row:EnableMouse(true)
    row:SetScript("OnEnter", showItemTooltip)
    row:SetScript("OnLeave", ns.HideTooltip)
    row.slot = UI.Text(row, "GameFontDisable")
    row.slot:SetPoint("LEFT")
    row.slot:SetWidth(90)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 96, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.level = UI.Text(row, "GameFontHighlight")
    row.level:SetPoint("RIGHT")
    row.level:SetJustifyH("RIGHT")
    row.bar = UI.Bar(row, 6)
    row.bar:SetPoint("RIGHT", -34, 0)
    row.bar:SetWidth(90)
    row.name = UI.Text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.bar, "LEFT", -10, 0)
    panel.rows[index] = row
  end
  panel.source = UI.Text(panel, "GameFontDisableSmall")
  panel.source:SetPoint("BOTTOMLEFT", 12, 8)
  return panel
end

local function createProfessions(parent)
  local panel = UI.Panel(parent)
  UI.Heading(panel, "Professions")
  panel.empty = UI.Text(panel, "GameFontDisable", "No professions known.")
  panel.empty:SetPoint("TOPLEFT", 12, -36)
  panel.rows = {}
  for index = 1, #Skills.LIST do
    local row = CreateFrame("Frame", nil, panel)
    row:SetPoint("TOPLEFT", 10, -32 - (index - 1) * 22)
    row:SetPoint("RIGHT", -12, 0)
    row:SetHeight(20)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT")
    row.name = UI.Text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.bar = UI.Bar(row, 6)
    row.bar:SetPoint("RIGHT")
    row.bar:SetWidth(110)
    row.value = UI.Text(row, "GameFontHighlight")
    row.value:SetPoint("RIGHT", row.bar, "LEFT", -8, 0)
    row:Hide()
    panel.rows[index] = row
  end
  return panel
end

local function create(frame)
  page = frame

  local back = UI.Button(page, "Back", 110, UI.GoBack)
  back:SetPoint("TOPLEFT", UI.TOOLBAR_LEFT + 8, -4)

  page.profile = createProfile(page)
  page.profile:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  page.profile:SetPoint("BOTTOMLEFT")
  page.profile:SetWidth(340)

  local right = CreateFrame("Frame", nil, page)
  right:SetPoint("TOPLEFT", page.profile, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT")

  page.tiles = {}
  for index = 1, 5 do
    page.tiles[index] = UI.StatTile(right)
  end
  UI.LayoutRow(page.tiles, right, 0, 78)

  local side = CreateFrame("Frame", nil, right)
  side:SetPoint("TOPRIGHT", 0, -86)
  side:SetPoint("BOTTOMRIGHT")
  side:SetWidth(320)
  page.family = UI.Panel(side)
  page.family:SetPoint("TOPLEFT")
  page.family:SetPoint("TOPRIGHT")
  page.family:SetHeight(140)
  UI.Heading(page.family, "Family")
  page.family.text = UI.Text(page.family, "GameFontHighlight")
  page.family.text:SetPoint("TOPLEFT", 12, -34)
  page.family.text:SetPoint("RIGHT", -12, 0)
  page.family.text:SetWordWrap(true)
  page.family.text:SetJustifyV("TOP")
  page.professions = createProfessions(side)
  page.professions:SetPoint("TOPLEFT", page.family, "BOTTOMLEFT", 0, -8)
  page.professions:SetPoint("BOTTOMRIGHT")

  page.gear = createGear(right)
  page.gear:SetPoint("TOPLEFT", 0, -86)
  page.gear:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT", -8, 0)

  -- Talents of someone nearby open in Blizzard's talent window once inspected.
  page:RegisterEvent("INSPECT_READY")
  page:SetScript("OnEvent", function(_, _, guid)
    if guid and guid == page.waitingForTalents then
      page.waitingForTalents = nil
      if talentsUnit and UnitGUID(talentsUnit) == guid then
        PlayerSpellsUtil.OpenToClassTalentsTab(talentsUnit)
      end
    end
  end)
end

UI.RegisterTab({ key = "character", title = "Character", hidden = true, create = create, refresh = refresh })
