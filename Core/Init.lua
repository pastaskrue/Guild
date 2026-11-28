local _, ns = ...

-- Entry point, loaded last: refreshes the roster, our own data and syncing on a timer and whenever
-- the game reports a relevant change, and adds the /gw command (/gw stats lists every statistic).

local REFRESH_SECONDS = 15
local DEBOUNCE_SECONDS = 2

local queued, rosterChanged

local function update(refreshRoster)
  if not ns.Roster.Update(refreshRoster) then
    return
  end
  ns.Stats.Update()
  ns.Gear.Update()
  ns.Skills.Update()
  ns.Professions.Update()
  ns.Sync.Update()
end

-- A burst of events becomes a single update a moment later.
local function queueUpdate(refreshRoster)
  rosterChanged = rosterChanged or refreshRoster
  if queued then
    return
  end
  queued = true
  C_Timer.After(DEBOUNCE_SECONDS, function()
    local refresh = rosterChanged
    queued, rosterChanged = nil, nil
    update(refresh)
  end)
end

local function onRosterChanged()
  queueUpdate(true)
end

local function onOwnDataChanged()
  queueUpdate(false)
end

ns.RegisterEvent("PLAYER_LOGIN", function()
  C_Timer.NewTicker(REFRESH_SECONDS, function()
    update(false)
  end)
  onRosterChanged()
end)

-- A last sample so the stored scores are current next session.
ns.RegisterEvent("PLAYER_LOGOUT", function()
  if ns.Roster.Get() then
    ns.Stats.Update()
  end
end)

ns.RegisterEvent("PLAYER_ENTERING_WORLD", onRosterChanged)
ns.RegisterEvent("PLAYER_GUILD_UPDATE", onRosterChanged)
ns.RegisterEvent("GUILD_ROSTER_UPDATE", onRosterChanged)
ns.RegisterEvent("INITIAL_CLUBS_LOADED", onRosterChanged)
ns.RegisterEvent("PLAYER_PVP_KILLS_CHANGED", onOwnDataChanged)
ns.RegisterEvent("PLAYER_DEAD", onOwnDataChanged)
ns.RegisterEvent("SKILL_LINES_CHANGED", onOwnDataChanged)

SLASH_GUILDADDON1 = "/gw"
SlashCmdList.GUILDADDON = function(input)
  if input:match("^%s*stats%s*$") then
    ns.Stats.Dump()
  else
    ns.UI.Toggle()
  end
end
