local addonName, Guild = ...

local scheduled, rosterChanged

local function updateGuild(refreshRoster)
  Guild.Sync.Run(refreshRoster)
  Guild.PollProfessions()
  Guild.PollCraftRequests()
  if refreshRoster then
    Guild.RefreshProfessions()
  end
end

local function queueRefresh(refreshRoster)
  rosterChanged = rosterChanged or refreshRoster
  if scheduled then
    return
  end

  scheduled = true
  C_Timer.After(2, function()
    local refresh = rosterChanged
    scheduled, rosterChanged = nil, nil
    updateGuild(refresh)
  end)
end

local function refreshRoster()
  queueRefresh(true)
end

local function refreshStats()
  queueRefresh(false)
end

local handlers = {
  ADDON_LOADED = function(name)
    if name == addonName then
      Guild.Score.Load()
    end
    if name == addonName or name == "Blizzard_Communities" then
      Guild.Tabs.Attach()
    end
  end,

  PLAYER_LOGIN = function()
    Guild.Sync.Start()
    C_Timer.NewTicker(Guild.Options.statRefreshSeconds, function()
      updateGuild(false)
    end)
    refreshRoster()
  end,

  PLAYER_LOGOUT = function()
    local guild = Guild.Score.GetGuild()
    if guild then
      Guild.Score.Sample(guild)
    end
  end,

  PLAYER_ENTERING_WORLD = refreshRoster,
  PLAYER_GUILD_UPDATE = refreshRoster,
  GUILD_ROSTER_UPDATE = refreshRoster,
  INITIAL_CLUBS_LOADED = refreshRoster,
  PLAYER_PVP_KILLS_CHANGED = refreshStats,
  PLAYER_DEAD = refreshStats,
  CHAT_MSG_ADDON = Guild.Sync.Receive,
}

local events = CreateFrame("Frame")
for event in pairs(handlers) do
  events:RegisterEvent(event)
end

events:SetScript("OnEvent", function(_, event, ...)
  handlers[event](...)
end)
