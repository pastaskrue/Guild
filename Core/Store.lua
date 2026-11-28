local addonName, ns = ...

-- The saved data (GuildDB) and its settings.
--
-- GuildDB = {
--   version  = 2,
--   settings = { ... },                                    see SETTINGS
--   guilds   = { [guildClubID] = {
--     members    = { [guid] = { [dataset] = record, addon = { seen, version } } },
--     sync       = { lastSync },                           Game/Sync.lua
--     lastLogout = server time,                            UI/Chat.lua
--   } },
-- }
local Store = {}
ns.Store = Store

local VERSION = 2

local SETTINGS = {
  tab = "chat", -- the window's last open tab
  openWithJ = true, -- J and the guild micro button open our window instead of Blizzard's
}

-- 1.0.0 kept leaderboard scores, recipe lists and craft requests in three separate tables.
function Store.MigrateFromV1(db)
  local guilds = {}
  local function member(key, guid)
    guilds[key] = guilds[key] or { members = {} }
    local members = guilds[key].members
    members[guid] = members[guid] or {}
    return members[guid]
  end

  for key, scores in pairs(db.guilds or {}) do
    for guid, entry in pairs(scores) do
      if entry.updated then
        local data = { [588] = entry.kills, [381] = entry.worldKills, [1501] = entry.deaths }
        member(key, guid).stats = { rev = entry.updated, by = guid, data = data }
      end
    end
  end

  for key, players in pairs(db.professions or {}) do
    for guid, scopes in pairs(players) do
      local data, rev = {}, 0
      for scope, snapshot in pairs(scopes) do
        if #snapshot.ids > 0 then
          data[scope] = { base = snapshot.base, ids = snapshot.ids }
        end
        rev = math.max(rev, snapshot.revision)
      end
      if rev > 0 then
        member(key, guid).recipes = { rev = rev, by = guid, data = data }
      end
    end
  end

  for key, players in pairs(db.craftRequests or {}) do
    for guid, record in pairs(players) do
      member(key, guid).requests = { rev = record.revision, by = guid, data = record.ids }
    end
  end

  db.guilds, db.professions, db.craftRequests = guilds, nil, nil
end

-- One guild's saved data, created on first use.
function Store.GetGuild(guildID)
  local key = tostring(guildID)
  local store = GuildDB.guilds[key]
  if not store then
    store = { members = {} }
    GuildDB.guilds[key] = store
  end
  return store
end

ns.RegisterEvent("ADDON_LOADED", function(name)
  if name ~= addonName then
    return
  end

  GuildDB = GuildDB or {}
  if not GuildDB.version then
    Store.MigrateFromV1(GuildDB)
  end
  GuildDB.version = VERSION
  GuildDB.guilds = GuildDB.guilds or {}
  GuildDB.settings = GuildDB.settings or {}
  for key, value in pairs(SETTINGS) do
    if GuildDB.settings[key] == nil then
      GuildDB.settings[key] = value
    end
  end
  ns.settings = GuildDB.settings
  ns.version = C_AddOns.GetAddOnMetadata(addonName, "Version")
  ns.Fire("Loaded")
end)
