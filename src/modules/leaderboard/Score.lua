local _, Guild = ...

local Score = {}
Guild.Score = Score
local db

local STAT_IDS = {
  kills = 588,
  worldKills = 381,
  deaths = 1501,
}

local statLocations = {}
local nextLookup = 0

function Score.IsReadable(value)
  return not issecretvalue or not issecretvalue(value)
end

function Score.Count(value)
  if
    Score.IsReadable(value)
    and type(value) == "number"
    and value >= 0
    and value <= 4294967295
    and value == math.floor(value)
  then
    return value
  end
end

local function readCount(value)
  if not Score.IsReadable(value) then
    return
  end

  if type(value) == "string" then
    if value == "--" then
      return 0
    end
    value = value:gsub("\194\160", ""):gsub("\226\128\175", ""):gsub("[,.%s]", "")
    if not value:match("^%d+$") then
      return
    end
    value = tonumber(value)
  end

  return Score.Count(value)
end

local function findStatistics()
  if GetTime() < nextLookup then
    return
  end
  nextLookup = GetTime() + 60

  local missing = {}
  for field, id in pairs(STAT_IDS) do
    if not statLocations[field] then
      missing[id] = field
    end
  end
  if not next(missing) then
    return
  end

  for _, category in ipairs(GetStatisticsCategoryList() or {}) do
    for index = 1, GetCategoryNumAchievements(category) or 0 do
      local _, hidden, id = GetStatistic(category, index)
      local field = Score.IsReadable(id) and missing[id]
      if field and Score.IsReadable(hidden) and not hidden then
        statLocations[field] = { category = category, index = index }
        missing[id] = nil
        if not next(missing) then
          return
        end
      end
    end
  end
end

function Score.Load()
  db = _G.GuildDB or {}
  db.guilds = db.guilds or {}
  _G.GuildDB = db
end

function Score.GuildID()
  if not IsInGuild() then
    return
  end

  local id = C_Club.GetGuildClubId()
  if Score.IsReadable(id) and id and id ~= 0 then
    return id
  end
end

function Score.GetGuild()
  local id = Score.GuildID()
  local guid = UnitGUID("player")
  if not Score.IsReadable(guid) then
    guid = Score.guild and Score.guild.player
  end

  if Score.guild and Score.guild.id == id and Score.guild.player == guid then
    return Score.guild
  end

  Score.guild = nil
  if not id or not guid then
    return
  end

  local key = tostring(id)
  local guilds = db.guilds
  guilds[key] = guilds[key] or {}

  Score.guild = {
    id = id,
    player = guid,
    entries = guilds[key],
    members = {},
    names = {},
  }

  return Score.guild
end

function Score.RefreshRoster(guild)
  local total = GetNumGuildMembers()
  local realm = GetNormalizedRealmName()
  local members, names = {}, {}

  for index = 1, total do
    local rosterName, _, _, _, _, _, _, _, online, _, class, _, _, _, _, _, guid = GetGuildRosterInfo(index)
    local name = Score.IsReadable(rosterName) and rosterName and rosterName:match("^[^-]+")

    if name and Score.IsReadable(guid) and guid then
      local fullName = rosterName:gsub("%-+$", "")
      members[guid] = {
        name = name,
        fullName = fullName,
        class = Score.IsReadable(class) and class or nil,
        online = Score.IsReadable(online) and online or false,
      }

      if fullName ~= name then
        names[fullName:lower()] = guid
      elseif realm and realm ~= "" then
        names[(name .. "-" .. realm):lower()] = guid
      end

      local shortName = name:lower()
      if names[shortName] == nil then
        names[shortName] = guid
      else
        names[shortName] = false
      end
    end
  end

  if members[guild.player] then
    guild.members, guild.names, guild.size = members, names, total
  end
end

function Score.Save(guild, guid, sample, timestamp, relayed)
  local entry = guild.entries[guid] or {}
  local newer = not entry.updated or timestamp > entry.updated
  local sameTime = timestamp == entry.updated and (not relayed or entry.relayed)
  local changed = false

  for field in pairs(STAT_IDS) do
    local value = sample[field]
    if value ~= nil and (newer or sameTime or entry[field] == nil) and entry[field] ~= value then
      entry[field] = value
      changed = true
    end
  end

  if newer or sameTime then
    entry.updated = timestamp
    entry.relayed = relayed or nil
  end

  guild.entries[guid] = entry
  return changed
end

function Score.Sample(guild)
  findStatistics()

  local sample = {}
  for field, location in pairs(statLocations) do
    local value, hidden, id = GetStatistic(location.category, location.index)
    if Score.IsReadable(id) and id == STAT_IDS[field] and Score.IsReadable(hidden) and not hidden then
      sample[field] = readCount(value)
    end
  end

  if sample.kills == nil and GetPVPLifetimeStats then
    sample.kills = Score.Count(GetPVPLifetimeStats())
  end

  if next(sample) then
    return Score.Save(guild, guild.player, sample, GetServerTime())
  end
end

function Score.GetRows()
  local rows = {}
  local guild = Score.guild
  if not guild then
    return rows
  end

  for guid, entry in pairs(guild.entries) do
    local member = guild.members[guid]
    local own = guid == guild.player

    if member or own then
      rows[#rows + 1] = {
        guid = guid,
        name = member and member.name or "You",
        class = member and member.class or (own and select(2, UnitClass("player")) or nil),
        own = own,
        online = own or member.online,
        kills = entry.kills,
        worldKills = entry.worldKills,
        deaths = entry.deaths,
        ratio = entry.kills and entry.deaths and entry.deaths > 0 and entry.kills / entry.deaths or nil,
      }
    end
  end

  return rows
end
