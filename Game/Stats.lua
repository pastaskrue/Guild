local _, ns = ...

-- Character statistics by the game's statistic IDs (WoW Forever 1.60). Your own are read every
-- refresh and shared; a guildmate without the addon is read when you target them, by comparing
-- statistics. Synced as "stats": { [statisticID] = count } (gold in copper).
local Stats = {}
ns.Stats = Stats

local MAX_VALUE = 2 ^ 50
local MAX_STATISTIC_ID = 1000000
local COMPARE_TIMEOUT = 5
local COMPARE_AGAIN_AFTER = 600

Stats.HONORABLE_KILLS = 588
Stats.DEATHS_FROM_PLAYERS = 1501

-- The statistics shown in the Hall of Fame, by page. money = shown in gold.
Stats.PAGES = {
  general = {
    { id = 107, label = "Creatures killed", title = "Monster hunter", icon = "Ability_Rogue_Eviscerate" },
    { id = 98, label = "Quests completed", title = "Errand runner", icon = "INV_Misc_Note_01" },
    { id = 60, label = "Total deaths", title = "Spirit healer's friend", icon = "Spell_Shadow_DeathScream" },
    { id = 349, label = "Flight paths taken", title = "Frequent flyer", icon = "INV_Misc_Map_01" },
    { id = 339, label = "Mounts owned", title = "Stable keeper", icon = "Ability_Mount_RidingHorse" },
    { id = 342, label = "Epic items acquired", title = "Purple rain", icon = "INV_Misc_Gem_Amethyst_02" },
    { id = 347, label = "Food eaten", title = "Big appetite", icon = "INV_Misc_Food_14" },
    { id = 112, label = "Deaths from drowning", title = "Forgot to breathe", icon = "Spell_Frost_SummonWaterElemental", tile = false },
    { id = 114, label = "Deaths from falling", title = "Leap of faith", icon = "Spell_Magic_FeatherFall", tile = false },
    { id = 594, label = "Deaths from Hogger", title = "Hogger's chew toy", icon = "Ability_Hunter_Pet_Hyena", tile = false },
    { id = 353, label = "Times hearthed", title = "Homebody", icon = "INV_Misc_Rune_01", tile = false },
  },
  economy = {
    { id = 328, label = "Total gold acquired", title = "Moneybags", icon = "INV_Misc_Coin_02", money = true },
    { id = 333, label = "Gold looted", title = "Treasure hunter", icon = "INV_Misc_Bag_10", money = true },
    { id = 326, label = "Gold from quests", title = "Paid in full", icon = "INV_Misc_Note_02", money = true },
    { id = 921, label = "Gold from vendors", title = "Merchant's delight", icon = "INV_Misc_Coin_04", money = true },
    { id = 919, label = "Gold from auctions", title = "Auction baron", icon = "INV_Misc_Coin_06", money = true },
    { id = 1146, label = "Gold spent on travel", title = "Globetrotter", icon = "Ability_Mount_Gryphon_01", money = true },
    { id = 1148, label = "Gold spent on postage", title = "Pen pal", icon = "INV_Letter_15", money = true, tile = false },
    { id = 334, label = "Most gold ever owned", title = "Dragon's hoard", icon = "INV_Misc_Coin_01", money = true, tile = false },
  },
  pvp = {
    { id = 588, label = "Honorable kills", title = "Headhunter", icon = "INV_BannerPVP_02" },
    { id = 319, label = "Duels won", title = "Duelist", icon = "INV_Sword_27" },
    { id = 320, label = "Duels lost", title = "Punching bag", icon = "Ability_Warrior_Disarm" },
    { id = 839, label = "Battlegrounds played", title = "Battle-hardened", icon = "INV_BannerPVP_01" },
  },
  reputation = {
    { id = 931, label = "Factions encountered", title = "Socialite", icon = "INV_Misc_Book_09" },
    { id = 529, label = "Honored or higher", title = "Well liked", icon = "INV_Misc_Ribbon_01" },
    { id = 378, label = "Revered or higher", title = "Highly regarded", icon = "INV_Jewelry_Talisman_07" },
    { id = 377, label = "Exalted", title = "Ambassador", icon = "INV_Misc_Token_ArgentDawn3" },
  },
}

-- Dungeon and raid final bosses: the statistic counting their kills, grouped for the grid.
Stats.DUNGEON_GROUPS = {
  { label = "Level 13-33", dungeons = {
    { id = 15027, name = "Ragefire Chasm", icon = "LFGIcon-RagefireChasm" },
    { id = 15028, name = "Wailing Caverns", icon = "LFGIcon-WailingCaverns" },
    { id = 63570, name = "Deadmines", icon = "LFGIcon-Deadmines" },
    { id = 1092, name = "Shadowfang Keep", icon = "LFGIcon-ShadowfangKeep" },
    { id = 6137, name = "Blackfathom Deeps", icon = "LFGIcon-BlackfathomDeeps" },
    { id = 15029, name = "Stormwind Stockade", icon = "LFGIcon-StormwindStockades" },
    { id = 6140, name = "Gnomeregan", icon = "LFGIcon-Gnomeregan" },
  } },
  { label = "Level 29-46", dungeons = {
    { id = 6139, name = "Razorfen Kraul", icon = "LFGIcon-RazorfenKraul" },
    { id = 1093, name = "Scarlet Monastery (Mograine)", icon = "LFGIcon-ScarletMonastery" },
    { id = 6786, name = "Scarlet Monastery (Whitemane)", icon = "LFGIcon-ScarletMonastery" },
    { id = 6141, name = "Razorfen Downs", icon = "LFGIcon-RazorfenDowns" },
  } },
  { label = "Level 41-60", dungeons = {
    { id = 6142, name = "Uldaman", icon = "LFGIcon-Uldaman" },
    { id = 1094, name = "Zul'Farrak", icon = "LFGIcon-ZulFarak" },
    { id = 6143, name = "Maraudon", icon = "LFGIcon-Maraudon" },
    { id = 6144, name = "Sunken Temple", icon = "LFGIcon-SunkenTemple" },
    { id = 1095, name = "Blackrock Depths", icon = "LFGIcon-BlackrockDepths" },
    { id = 6146, name = "Dire Maul", icon = "LFGIcon-DireMaul" },
    { id = 6145, name = "Lower Blackrock Spire", icon = "LFGIcon-BlackrockSpire" },
    { id = 1096, name = "Upper Blackrock Spire", icon = "LFGIcon-BlackrockSpire" },
    { id = 15030, name = "Scholomance", icon = "LFGIcon-Scholomance" },
    { id = 15031, name = "Stratholme", icon = "LFGIcon-Stratholme" },
  } },
  { label = "Forever", dungeons = {
    { id = 63571, name = "Ruins of Lordaeron", icon = 135983 },
    { id = 63573, name = "Hall of Thanes", icon = 2102434 },
    { id = 63574, name = "Shaper's Terrace", icon = 254088 },
    { id = 63575, name = "Alcaz Prison", icon = 236234 },
    { id = 63572, name = "City of Dalaran (Shade of the Archmage)", icon = 799786 },
    { id = 63589, name = "City of Dalaran (Lyn the Ignored)", icon = 799786 },
  } },
  { label = "Raids", raid = true, dungeons = {
    { id = 1098, name = "Onyxia's Lair", icon = "LFGIcon-Onyxia" },
    { id = 63580, name = "Hyjal Summit", icon = 7941427 },
    { id = 63581, name = "Barrow Deeps", icon = 1387709 },
  } },
}
Stats.DUNGEONS_ENTERED = 932
Stats.DUNGEON_DEATHS = 918

-- Every statistic we read and share.
local WATCHED = { Stats.DEATHS_FROM_PLAYERS, 840, Stats.DUNGEONS_ENTERED, Stats.DUNGEON_DEATHS }
local MONEY = {}
for _, page in pairs(Stats.PAGES) do
  for _, statistic in ipairs(page) do
    WATCHED[#WATCHED + 1] = statistic.id
    MONEY[statistic.id] = statistic.money
  end
end
for _, group in ipairs(Stats.DUNGEON_GROUPS) do
  for _, dungeon in ipairs(group.dungeons) do
    WATCHED[#WATCHED + 1] = dungeon.id
  end
end

local function count(value)
  if ns.IsInteger(value, 0, MAX_VALUE) then
    return value
  end
end

-- Statistics are display text: "1,234" (separators vary by language), "--" for none, and gold as
-- amounts followed by coin icons.
local function parse(text, money)
  if not ns.IsReadable(text) or text == nil then
    return
  end
  if type(text) == "number" then
    return count(text)
  end
  if text == "--" then
    return 0
  end
  if money and text:find("|T") then
    local copper = 0
    local units = { Gold = 10000, Silver = 100, Copper = 1 }
    for amount, unit in text:gmatch("([%d,%.%s\194\160\226\128\175]+)|T[^|]-(%a+)Icon") do
      amount = tonumber((amount:gsub("[^%d]", "")))
      copper = copper + (amount or 0) * (units[unit] or 0)
    end
    return count(copper)
  end
  local digits = text:gsub("\194\160", ""):gsub("\226\128\175", ""):gsub("[,.%s]", "")
  if digits:match("^%d+$") then
    return count(tonumber(digits))
  end
end

local function readAll(read)
  local values = {}
  for _, id in ipairs(WATCHED) do
    values[id] = parse(read(id), MONEY[id])
  end
  return values
end

-- Runs on every refresh and at logout.
function Stats.Update()
  local values = readAll(GetStatistic)
  if values[Stats.HONORABLE_KILLS] == nil and GetPVPLifetimeStats then
    values[Stats.HONORABLE_KILLS] = count(GetPVPLifetimeStats())
  end
  if next(values) then
    ns.Sync.SetOwn("stats", values)
  end
end

local function validate(data)
  local entries = 0
  for id, value in pairs(data) do
    entries = entries + 1
    if entries > 200 or not ns.IsInteger(id, 1, MAX_STATISTIC_ID) or not count(value) then
      return false
    end
  end
  return true
end

ns.Sync.Register("stats", { validate = validate, debounce = 30 })

-- Reading guildmates nearby: targeting a member without the addon compares statistics with them.

local comparing
local lastCompared = {}

local function stopComparing()
  comparing = nil
  ClearAchievementComparisonUnit()
end

local function compareWith(unit)
  local guild = ns.Roster.Get()
  local guid = UnitGUID(unit)
  if comparing or InCombatLockdown() or not guild or not ns.IsReadable(guid) or not guild.members[guid] then
    return
  end
  if guid == guild.player or ns.Sync.IsAddonUser(guid) or GetTime() - (lastCompared[guid] or -math.huge) < COMPARE_AGAIN_AFTER then
    return
  end
  if SetAchievementComparisonUnit(unit) then
    comparing, lastCompared[guid] = guid, GetTime()
    C_Timer.After(COMPARE_TIMEOUT, function()
      if comparing == guid then
        stopComparing()
      end
    end)
  end
end

ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
  compareWith("target")
end)
ns.RegisterEvent("INSPECT_ACHIEVEMENT_READY", function(guid)
  if guid ~= comparing then
    return
  end
  local values = readAll(GetComparisonStatistic)
  stopComparing()
  if next(values) then
    ns.Sync.SetRead("stats", guid, values)
  end
end)

-- Values and monthly baselines

-- The first numbers seen of a member in a month; "this month" counts from there.
ns.On("DataChanged", function(name, guid)
  local guild = ns.Roster.Get()
  local record = name == "stats" and guild and ns.Sync.Get("stats", guid)
  if not record then
    return
  end
  local store = ns.Store.GetGuild(guild.id).members[guid]
  local month = date("%Y-%m", GetServerTime())
  if not store.month or store.month.key ~= month then
    store.month = { key = month, stats = record.data }
  end
end)

-- A member's statistic: all time, or since their first numbers this month (period "month").
function Stats.Value(guid, id, period)
  local record = ns.Sync.Get("stats", guid)
  local value = record and record.data[id]
  if value == nil or period ~= "month" then
    return value
  end
  local guild = ns.Roster.Get()
  local member = guild and ns.Store.GetGuild(guild.id).members[guid]
  local baseline = member and member.month and member.month.key == date("%Y-%m", GetServerTime()) and member.month.stats[id]
  return value - (baseline or value)
end

-- How many members have numbers, and how many of those shared them versus were read nearby.
function Stats.Coverage(guild)
  local known, shared = 0, 0
  for guid in pairs(guild.members) do
    local record = ns.Sync.Get("stats", guid)
    if record then
      known = known + 1
      shared = shared + (record.by == guid and 1 or 0)
    end
  end
  return known, shared, known - shared
end

function Stats.FormatValue(value, money)
  if value == nil then
    return "–"
  end
  if money then
    return BreakUpLargeNumbers(math.floor(value / 10000)) .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
  end
  return BreakUpLargeNumbers(value)
end

-- Dumps every statistic of this client to chat, for checking IDs: /gw stats
function Stats.Dump()
  for _, category in ipairs(GetStatisticsCategoryList() or {}) do
    local name = GetCategoryInfo(category)
    for index = 1, GetCategoryNumAchievements(category) or 0 do
      local value, _, id = GetStatistic(category, index)
      local _, label = GetAchievementInfo(id)
      ns.Print(("%s · %d %s: %s"):format(name or category, id or 0, label or "?", tostring(value)))
    end
  end
end
