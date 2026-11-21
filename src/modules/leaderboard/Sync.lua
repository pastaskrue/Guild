local _, Guild = ...
local Score = Guild.Score
local Options = Guild.Options

local Sync = {}
Guild.Sync = Sync

local PREFIX = "GuildPvPBoard"
local GUID = "(Player%-%d+%-%x+)"
local TOKEN = "(%d%d%d%d%d%d)"
local MAX_MESSAGE = 230
local CACHE_TIMEOUT = 240
local MIN_SEND_INTERVAL = 5

local session

local function active(state)
  return session == state and Score.GuildID() == state.guild.id
end

local function send(message)
  if C_ChatInfo.InChatMessagingLockdown() then
    return false
  end
  return C_ChatInfo.SendAddonMessage(PREFIX, message, "GUILD") == Enum.SendAddonMessageResult.Success
end

Sync.Send = send

local function encodeValues(entry, separator)
  return table.concat({ entry.kills or "-", entry.worldKills or "-", entry.deaths or "-" }, separator)
end

local function encode(guid, entry, separator)
  return guid .. separator .. entry.updated .. separator .. encodeValues(entry, separator)
end

local function decodeCount(text)
  if text == "-" then
    return nil, true
  end

  local count = text:match("^%d+$") and Score.Count(tonumber(text))
  return count, count ~= nil
end

local function saveMessage(guild, guid, stamp, kills, worldKills, deaths, relayed)
  local timestamp = tonumber(stamp)
  if not timestamp or timestamp <= 0 or timestamp > GetServerTime() + 60 then
    return false
  end

  local k, validKills = decodeCount(kills)
  local w, validWorldKills = decodeCount(worldKills)
  local d, validDeaths = decodeCount(deaths)

  if not validKills or not validWorldKills or not validDeaths or not (k or w or d) then
    return false
  end

  return Score.Save(guild, guid, { kills = k, worldKills = w, deaths = d }, timestamp, relayed)
end

local function announce(state)
  local guild = state.guild
  local entry = guild.entries[guild.player]
  local now = GetTime()

  if not entry or not entry.updated or now - state.lastSent < MIN_SEND_INTERVAL then
    return
  end

  local values = encodeValues(entry, ";")
  local due = now - state.lastSent >= Options.syncHeartbeatSeconds
  if not state.reply and values == state.lastValues and not due then
    return
  end

  if send("1S;" .. encode(guild.player, entry, ";")) then
    state.lastSent, state.lastValues, state.reply = now, values, nil
  end
end

local function offlineRows(guild, target)
  local rows = {}

  for guid, entry in pairs(guild.entries) do
    local member = guild.members[guid]
    if member and not member.online and guid ~= target and guid ~= guild.player and entry.updated then
      rows[#rows + 1] = { guid = guid, payload = encode(guid, entry, ",") }
    end
  end

  return rows
end

local function requestCache(state)
  local token = tostring(math.random(100000, 999999))
  if not send("2Q;" .. token) then
    return
  end

  local query = { token = token, deadline = GetTime() + CACHE_TIMEOUT }
  state.query, state.lastCache = query, GetTime()

  C_Timer.After(4, function()
    if not active(state) or state.query ~= query then
      return
    end

    if query.peer and send("2G;" .. query.peer .. ";" .. token) then
      query.selected = true
      state.usedPeers[query.peer] = GetTime()
    else
      state.query = nil
    end
  end)
end

local function relay(state, job)
  if not active(state) or state.relay ~= job then
    return
  end
  if GetTime() >= job.deadline or not state.guild.members[job.target] then
    state.relay = nil
    return
  end

  if job.index > #job.rows then
    if send("2E;" .. job.address) then
      state.relay = nil
      return
    end
  else
    local header = "2R;" .. job.address
    local message = header
    local index = job.index

    while index <= #job.rows do
      local row = job.rows[index]
      if state.guild.members[row.guid] then
        if #message + #row.payload + 1 > MAX_MESSAGE then
          break
        end
        message = message .. ";" .. row.payload
      end
      index = index + 1
    end

    if message == header or send(message) then
      job.index = index
    end
  end

  C_Timer.After(0.75, function()
    relay(state, job)
  end)
end

local function receiveCache(state, sender, message)
  local guild = state.guild
  local now = GetTime()
  local request = message:match("^2Q;" .. TOKEN .. "$")

  if request then
    local prior = state.offers[sender]
    if state.relay or (prior and now < prior.expires) then
      return
    end

    local count = #offlineRows(guild, sender)
    if count > 0 and send(("2O;%s;%s;%d"):format(sender, request, count)) then
      state.offers[sender] = { token = request, expires = now + 16 }
    end
    return
  end

  local kind, target, token, payload = message:match("^2([OGRE]);" .. GUID .. ";" .. TOKEN .. "(.*)$")
  if target ~= guild.player then
    return
  end

  if kind == "G" and payload == "" then
    local offer = state.offers[sender]
    if state.relay or not offer or offer.token ~= token or now >= offer.expires then
      return
    end

    state.offers[sender] = nil
    state.relay = {
      address = sender .. ";" .. token,
      target = sender,
      rows = offlineRows(guild, sender),
      index = 1,
      deadline = now + CACHE_TIMEOUT,
    }
    relay(state, state.relay)
    return
  end

  local query = state.query
  if not query or query.token ~= token or now >= query.deadline then
    return
  end

  if kind == "O" and not query.selected then
    local count = tonumber(payload:match("^;(%d+)$"))
    if not count or count < 1 or count > (guild.size or 0) then
      return
    end

    local lastUsed = state.usedPeers[sender] or -math.huge
    if not query.peer or lastUsed < query.lastUsed or (lastUsed == query.lastUsed and count > query.count) then
      query.peer, query.count, query.lastUsed = sender, count, lastUsed
    end
    return
  end

  if not query.selected or query.peer ~= sender then
    return
  end
  if kind == "E" and payload == "" then
    state.query = nil
  end
  if kind ~= "R" then
    return
  end

  local changed = false
  for row in payload:gmatch(";([^;]+)") do
    local guid, stamp, kills, worldKills, deaths = row:match("^" .. GUID .. ",(%d+),([^,]+),([^,]+),([^,]+)$")
    if guid and guild.members[guid] and guid ~= guild.player and guid ~= sender then
      changed = saveMessage(guild, guid, stamp, kills, worldKills, deaths, true) or changed
    end
  end

  if changed then
    Guild.View.Refresh()
  end
end

function Sync.Receive(prefix, message, channel, sender)
  if
    not Score.IsReadable(prefix)
    or not Score.IsReadable(message)
    or not Score.IsReadable(channel)
    or not Score.IsReadable(sender)
  then
    return
  end

  if
    prefix ~= PREFIX
    or channel ~= "GUILD"
    or type(message) ~= "string"
    or type(sender) ~= "string"
    or #message > MAX_MESSAGE
    or not session
    or not active(session)
  then
    return
  end

  local state = session
  local guild = state.guild
  local senderGUID = guild.names[sender:lower():gsub("%-+$", "")]
  if not senderGUID or senderGUID == guild.player then
    return
  end

  if message:sub(1, 1) == "4" then
    Guild.ReceiveCraftRequests(message, senderGUID)
    return
  end

  if message:sub(1, 1) == "3" then
    Guild.ReceiveProfessions(message, senderGUID)
    return
  end

  if message == "1Q" then
    if state.reply then
      return
    end
    state.reply = true

    local cooldown = math.max(0, MIN_SEND_INTERVAL - (GetTime() - state.lastSent))
    C_Timer.After(cooldown + math.random(10, 45) / 10, function()
      if active(state) and state.reply then
        announce(state)
      end
    end)
    return
  end

  if message:sub(1, 1) == "2" then
    receiveCache(state, senderGUID, message)
    return
  end

  local guid, stamp, kills, worldKills, deaths = message:match("^1S;" .. GUID .. ";(%d+);([^;]+);([^;]+);([^;]+)$")

  if guid == senderGUID and saveMessage(guild, guid, stamp, kills, worldKills, deaths) then
    Guild.View.Refresh()
  end
end

function Sync.Run(rosterChanged)
  local guild = Score.GetGuild()
  if not guild then
    session = nil
    Guild.View.Refresh()
    return
  end

  if not session or session.guild ~= guild then
    session = {
      guild = guild,
      offers = {},
      usedPeers = {},
      lastSent = -math.huge,
      lastCache = -math.huge,
      lastRoster = -math.huge,
    }
    rosterChanged = true
  end

  local state = session
  local now = GetTime()
  if rosterChanged or not guild.members[guild.player] then
    Score.RefreshRoster(guild)
  end

  local rosterInterval = guild.members[guild.player] and 60 or 30
  if now - state.lastRoster >= rosterInterval then
    state.lastRoster = now
    C_GuildInfo.GuildRoster()
  end

  local changed = Score.Sample(guild)

  if guild.members[guild.player] and C_ChatInfo.IsAddonMessagePrefixRegistered(PREFIX) then
    announce(state)
    if not state.requested and send("1Q") then
      state.requested = true
    end

    local cacheInProgress = state.query and now < state.query.deadline
    if not cacheInProgress and now - state.lastCache >= Options.syncHeartbeatSeconds then
      requestCache(state)
    end
  end

  if changed or rosterChanged then
    Guild.View.Refresh()
  end
end

function Sync.Start()
  C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end
