local _, ns = ...

-- Character statistics. Your own are read from the game's statistics every refresh and shared;
-- other members' arrive from their Guild or from a guildmate who read them nearby.
-- Synced as "stats": { [statisticID] = count }.
local Stats = {}
ns.Stats = Stats

local MAX_COUNT = 4294967295
local MAX_STATISTIC_ID = 1000000

Stats.HONORABLE_KILLS = 588
Stats.WORLD_HONORABLE_KILLS = 381
Stats.DEATHS_FROM_PLAYERS = 1501

-- The statistics we read and share.
local WATCHED = { Stats.HONORABLE_KILLS, Stats.WORLD_HONORABLE_KILLS, Stats.DEATHS_FROM_PLAYERS }

local locations = {} -- statisticID -> { category, index }
local nextSearch = 0

local function count(value)
  if ns.IsInteger(value, 0, MAX_COUNT) then
    return value
  end
end

-- Statistics are display strings such as "1,234" (separators vary by language) or "--" for none.
local function parseStatistic(value)
  if not ns.IsReadable(value) then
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
  return count(value)
end

-- Statistics are read by category and position, so find where ours are. Retried at most once a
-- minute until every one is found.
local function findStatistics()
  if GetTime() < nextSearch then
    return
  end
  nextSearch = GetTime() + 60

  local missing = {}
  for _, id in ipairs(WATCHED) do
    if not locations[id] then
      missing[id] = true
    end
  end
  if not next(missing) then
    return
  end

  for _, category in ipairs(GetStatisticsCategoryList() or {}) do
    for index = 1, GetCategoryNumAchievements(category) or 0 do
      local _, hidden, id = GetStatistic(category, index)
      if ns.IsReadable(id) and missing[id] and ns.IsReadable(hidden) and not hidden then
        locations[id] = { category = category, index = index }
        missing[id] = nil
        if not next(missing) then
          return
        end
      end
    end
  end
end

function Stats.ReadOwn()
  findStatistics()
  local values = {}
  for id, location in pairs(locations) do
    local value, hidden, readID = GetStatistic(location.category, location.index)
    if ns.IsReadable(readID) and readID == id and ns.IsReadable(hidden) and not hidden then
      values[id] = parseStatistic(value)
    end
  end
  if values[Stats.HONORABLE_KILLS] == nil and GetPVPLifetimeStats then
    values[Stats.HONORABLE_KILLS] = count(GetPVPLifetimeStats())
  end
  return values
end

-- Runs on every refresh and at logout.
function Stats.Update()
  local values = Stats.ReadOwn()
  if next(values) then
    ns.Sync.SetOwn("stats", values)
  end
end

local function validate(data)
  local entries = 0
  for id, value in pairs(data) do
    entries = entries + 1
    if entries > 500 or not ns.IsInteger(id, 1, MAX_STATISTIC_ID) or not count(value) then
      return false
    end
  end
  return true
end

ns.Sync.Register("stats", { validate = validate, debounce = 30 })

-- One row per member with known scores (and always ourselves) for the leaderboard.
function Stats.GetLeaderboardRows()
  local rows = {}
  local guild = ns.Roster.Get()
  if not guild then
    return rows
  end

  for guid, record in ns.Sync.Records("stats") do
    local member = guild.members[guid]
    local own = guid == guild.player
    if member or own then
      local data = record.data
      local kills, deaths = data[Stats.HONORABLE_KILLS], data[Stats.DEATHS_FROM_PLAYERS]
      local class = member and member.class
      if own and not class then
        class = select(2, UnitClass("player"))
      end
      rows[#rows + 1] = {
        guid = guid,
        name = member and member.name or UnitName("player"),
        class = class,
        own = own,
        online = own or member.online,
        kills = kills,
        worldKills = data[Stats.WORLD_HONORABLE_KILLS],
        deaths = deaths,
        ratio = kills and deaths and deaths > 0 and kills / deaths or nil,
      }
    end
  end
  return rows
end
