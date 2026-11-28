-- Read-only adapter for Spy Forever's current-character lists.
local _, ns = ...

local GameSpy = {}
ns.GameSpy = GameSpy

local function Table(value)
  if type(value) == "table" and not ns.IsSecret(value) then return value end
end

local function Lists()
  local spy = Table(rawget(_G, "Spy"))
  local db = Table(rawget(_G, "SpyPerCharDB"))
  -- This method is supplied by the Forever port. Classic Spy uses its second name component for the realm.
  if not spy or not db or type(rawget(spy, "EnemyPlayerName")) ~= "function" then return end
  return Table(rawget(spy, "NearbyList")), Table(rawget(db, "KOSData")), Table(rawget(db, "PlayerData"))
end

function GameSpy.Available()
  local nearby, kos = Lists()
  return nearby ~= nil or kos ~= nil
end

local function PlayerName(key)
  if ns.IsSecret(key) or type(key) ~= "string" or #key > ns.Blacklist.NAME_MAX then return nil end
  -- Spy on Forever stores First-Last. Also accept First Last, but do not guess when a key is incomplete
  -- or carries an extra realm component.
  local first, last = key:match("^([^%s%-]+)%-([^%s%-]+)$")
  if not first then first, last = key:match("^([^%s%-]+)%s+([^%s%-]+)$") end
  return first and ns.Blacklist.FormatName(first .. " " .. last)
end

local FACTIONS = { Alliance = "A", Horde = "H", A = "A", H = "H" }

local function Metadata(data)
  data = Table(data)
  if not data then return nil end
  local class, level = rawget(data, "class"), rawget(data, "level")
  local faction, guess = rawget(data, "faction"), rawget(data, "isGuess")
  class = not ns.IsSecret(class) and type(class) == "string" and class or nil
  level = not ns.AnySecret(level, guess) and not guess and type(level) == "number" and level or nil
  faction = not ns.IsSecret(faction) and type(faction) == "string" and FACTIONS[faction] or nil
  if class or level or faction then return { c = class, l = level, f = faction } end
end

-- Read only nearby sightings and explicitly marked players. Never read Spy notes, locations or
-- account-wide history. Guild saves and synchronization are handled by the normal blacklist form.
function GameSpy.Players()
  local nearby, kos, records = Lists()
  local players, byKey = {}, {}
  local function Include(list, source)
    for rawName, present in pairs(list or {}) do
      local name = not ns.IsSecret(present) and present and PlayerName(rawName)
      if name then
        local key = ns.Names.Key(name)
        local player = byKey[key]
        if not player and not ns.GameBlacklist.IsProtected(name) then
          player = { name = name, key = key }
          byKey[key] = player
          players[#players + 1] = player
        end
        if player then
          player[source] = true
          if not player.seen and records then player.seen = Metadata(rawget(records, rawName)) end
        end
      end
    end
  end
  Include(nearby, "nearby")
  Include(kos, "kos")
  table.sort(players, function(a, b)
    if a.nearby ~= b.nearby then return a.nearby == true end
    return a.key < b.key
  end)
  return players
end
