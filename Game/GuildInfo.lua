local _, ns = ...

-- The guild's message of the day, information text, preferred language and region, and its event
-- log ("Name invites Name", "Name leaves the guild", ...).
local GuildInfo = {}
ns.GuildInfo = GuildInfo

local function readable(value)
  if ns.IsReadable(value) then
    return value
  end
end

function GuildInfo.GetMOTD()
  return readable(C_GuildInfo.GetMOTD()) or ""
end

function GuildInfo.GetText()
  return readable(C_GuildInfo.GetInfoText()) or ""
end

function GuildInfo.SetMOTD(text)
  C_GuildInfo.SetMOTD(text)
end

function GuildInfo.SetText(text)
  C_GuildInfo.SetInfoText(text)
end

local function nameFor(id, ids, names)
  for index, candidate in ipairs(ids or {}) do
    if candidate == id then
      return names and names[index]
    end
  end
end

-- The preferred language and region the guild master chose, as display names (nil until known).
function GuildInfo.GetPreferredPlay()
  local loaded, localeID, regionID = C_GuildInfo.GetPreferredPlaySettings()
  if not loaded then
    return
  end
  local language = localeID ~= 0 and nameFor(localeID, C_AccountServices.GetPreferredLocales())
  local region = regionID ~= 0 and nameFor(regionID, C_AccountServices.GetPreferredDatacenterLocalities())
  return language or nil, region or nil
end

-- Log texts per event type: who did it, to whom, and the new rank.
local LOG_TEXTS = {
  invite = "%s invites %s",
  join = "%s joins the guild",
  promote = "%s promotes %s to %s",
  demote = "%s demotes %s to %s",
  remove = "%s removes %s from the guild",
  quit = "%s leaves the guild",
}

-- The guild log, newest first: { text, time } where time is a server time to the hour.
function GuildInfo.GetLog()
  local entries, now = {}, GetServerTime()
  for index = 1, GetNumGuildEvents() do
    local kind, player1, player2, rank, years, months, days, hours = GetGuildEventInfo(index)
    local format = ns.IsReadable(kind) and LOG_TEXTS[kind]
    if format and ns.IsReadable(player1) and ns.IsReadable(player2) and ns.IsReadable(rank) then
      local ago = (((years or 0) * 365 + (months or 0) * 30 + (days or 0)) * 24 + (hours or 0)) * 3600
      entries[#entries + 1] = {
        text = format:format(player1 or "?", player2 or "?", rank or "?"),
        time = now - ago,
        order = index,
      }
    end
  end
  table.sort(entries, function(a, b)
    if a.time ~= b.time then
      return a.time > b.time
    end
    return a.order > b.order
  end)
  return entries
end

-- Asks the server for the log and the play settings; GUILD_EVENT_LOG_UPDATE and
-- GUILD_PREFERRED_PLAY_SETTINGS_UPDATED follow.
function GuildInfo.Request()
  QueryGuildEventLog()
  C_GuildInfo.RequestPreferredPlaySettings()
end

for _, event in ipairs({ "GUILD_EVENT_LOG_UPDATE", "GUILD_MOTD", "GUILD_PREFERRED_PLAY_SETTINGS_UPDATED" }) do
  ns.RegisterEvent(event, function()
    ns.Fire("GuildInfoChanged")
  end)
end
