local _, ns = ...
local Comm, Codec = ns.Comm, ns.Codec

-- Per-member data shared between Guild users. A dataset (stats, recipes, requests, ...) keeps one
-- record per guild member:
--   { rev = server time it was read, by = GUID of whoever read it, data = ... }
-- The newer rev wins; at the same rev a member's own reading beats a guildmate's.
--
-- Messages (kind character, then a Codec.Encode'd list):
--   D { name, guid, rev, by, data }   a record
--   Q { token, since, version }       I'm here: send me what changed since `since`
--   O { token, asker, count }         I can relay `count` records the asker may lack
--   G { token, peer }                 the asker picked `peer` to relay them
--   E { token, asker }                that relay is finished
-- Everyone answers a query with their own records. One picked peer relays the rest, so a player who
-- was away catches up on members who are offline now.
local Sync = {}
ns.Sync = Sync

local QUERY_INTERVAL = 900
local OFFER_WINDOW = 4
local OFFER_COOLDOWN = 16
local RELAY_TIMEOUT = 600
local SYNC_MARGIN = 600 -- ask from a little before the last sync; clocks and relays aren't exact
local ADDON_USER_DAYS = 30
local GUID_PATTERN = "^Player%-%d+%-%x+$"

local datasets = {} -- name -> { validate, debounce }
local session -- state for the current guild context

-- options.validate(data) checks received data; options.debounce delays sending our own changes.
function Sync.Register(name, options)
  datasets[name] = { validate = options.validate, debounce = options.debounce or 5 }
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for key, value in pairs(a) do
    if not same(value, b[key]) then
      return false
    end
  end
  for key in pairs(b) do
    if a[key] == nil then
      return false
    end
  end
  return true
end

local function getSession()
  local guild = ns.Roster.Get()
  if not guild then
    session = nil
    return
  end
  if not session or session.guild ~= guild then
    local store = ns.Store.GetGuild(guild.id)
    store.sync = store.sync or { lastSync = 0 }
    session = { guild = guild, store = store, pending = {}, offers = {}, usedPeers = {}, lastQuery = -math.huge }
  end
  return session
end

local function member(state, guid)
  local members = state.store.members
  members[guid] = members[guid] or {}
  return members[guid]
end

-- Reading

function Sync.Get(name, guid)
  local state = getSession()
  local data = state and state.store.members[guid]
  return data and data[name]
end

-- Iterates guid, record over every stored member with a record of this dataset, including members
-- who have since left; callers check the roster.
function Sync.Records(name)
  local state = getSession()
  local members = state and state.store.members or {}
  local guid, data
  return function()
    repeat
      guid, data = next(members, guid)
    until not guid or data[name]
    if guid then
      return guid, data[name]
    end
  end
end

function Sync.IsAddonUser(guid)
  local state = getSession()
  if not state then
    return false
  end
  if guid == state.guild.player then
    return true
  end
  local data = state.store.members[guid]
  return data ~= nil and data.addon ~= nil and GetServerTime() - data.addon.seen < ADDON_USER_DAYS * 86400
end

local function markAddonUser(state, guid, version)
  local data = member(state, guid)
  data.addon = data.addon or {}
  data.addon.seen = GetServerTime()
  data.addon.version = version or data.addon.version
end

-- Writing

local function isNewer(record, old, guid)
  if not old or record.rev > old.rev then
    return true
  end
  return record.rev == old.rev and record.by == guid and old.by ~= guid
end

local function sendRecord(name, guid, record, priority, onSent)
  Comm.Send("D", Codec.Encode({ name, guid, record.rev, record.by, record.data }), priority, onSent)
end

-- Send a record we hold once it has stopped changing for the dataset's debounce time.
local function scheduleSend(state, name, guid)
  local key = name .. guid
  if state.pending[key] then
    return
  end
  state.pending[key] = true
  C_Timer.After(datasets[name].debounce, function()
    state.pending[key] = nil
    local record = session == state and state.store.members[guid][name]
    if record then
      sendRecord(name, guid, record, "normal")
    end
  end)
end

-- Our own current data for a dataset. Nothing happens when it hasn't changed.
function Sync.SetOwn(name, data)
  local state = getSession()
  if not state then
    return
  end
  local guid = state.guild.player
  local old = member(state, guid)[name]
  if old and old.by == guid and same(old.data, data) then
    return
  end

  local now = GetServerTime()
  state.store.members[guid][name] = { rev = old and math.max(now, old.rev + 1) or now, by = guid, data = data }
  ns.Fire("DataChanged", name, guid)
  scheduleSend(state, name, guid)
end

-- Data we read from another member nearby (inspect, statistic comparison).
function Sync.SetRead(name, guid, data)
  local state = getSession()
  if not state or guid == state.guild.player or not state.guild.members[guid] then
    return
  end
  local now = GetServerTime()
  local old = member(state, guid)[name]
  if old and (old.rev >= now or (same(old.data, data) and now - old.rev < 3600)) then
    return
  end

  state.store.members[guid][name] = { rev = now, by = state.guild.player, data = data }
  ns.Fire("DataChanged", name, guid)
  scheduleSend(state, name, guid)
end

-- Receiving records

local function isGUID(value)
  return type(value) == "string" and value:match(GUID_PATTERN) ~= nil
end

local function receiveRecord(payload, sender, guild)
  local state = getSession()
  local message = Codec.Decode(payload)
  if not state or type(message) ~= "table" then
    return
  end
  markAddonUser(state, sender)

  local name, guid, rev, by, data = message[1], message[2], message[3], message[4], message[5]
  local dataset = datasets[name]
  if not dataset or not isGUID(guid) or not guild.members[guid] or not isGUID(by) then
    return
  end
  if not ns.IsInteger(rev, 1, GetServerTime() + 60) or data == nil or not dataset.validate(data) then
    return
  end

  local old = member(state, guid)[name]
  -- We know our own data best; take it back only when ours got lost (new install).
  if guid == guild.player and old then
    return
  end
  local record = { rev = rev, by = by, data = data }
  if isNewer(record, old, guid) then
    state.store.members[guid][name] = record
    ns.Fire("DataChanged", name, guid)
  end
end

-- Catching up

-- Records worth relaying to someone who last synced at `since`: everything newer, except the
-- asker's and our own, and records online members wrote themselves (they answer for themselves).
local function relayable(state, since, asker)
  local list = {}
  for guid, data in pairs(state.store.members) do
    local roster = state.guild.members[guid]
    if roster and guid ~= asker and guid ~= state.guild.player then
      for name, record in pairs(data) do
        if datasets[name] and record.rev > since and not (roster.online and record.by == guid) then
          list[#list + 1] = { name = name, guid = guid, record = record }
        end
      end
    end
  end
  return list
end

local function answer(state, since)
  local guid = state.guild.player
  for name, record in pairs(state.store.members[guid] or {}) do
    if datasets[name] and record.by == guid and record.rev > since then
      sendRecord(name, guid, record, "normal")
    end
  end
end

local function receiveQuery(payload, sender)
  local state = getSession()
  local query = Codec.Decode(payload)
  if not state or type(query) ~= "table" then
    return
  end
  local token, since, version = query[1], query[2], query[3]
  if type(token) ~= "string" or #token > 12 or not ns.IsInteger(since, 0, GetServerTime() + 60) then
    return
  end
  markAddonUser(state, sender, type(version) == "string" and version:sub(1, 24) or nil)

  -- Answer with our own records after a random delay, so a full guild doesn't answer at once.
  if state.answerSince then
    state.answerSince = math.min(state.answerSince, since)
  else
    state.answerSince = since
    C_Timer.After(math.random(10, 50) / 10, function()
      local answerSince = state.answerSince
      state.answerSince = nil
      if session == state then
        answer(state, answerSince)
      end
    end)
  end

  local prior = state.offers[sender]
  if state.relaying or (prior and GetTime() < prior.expires) then
    return
  end
  local count = #relayable(state, since, sender)
  if count > 0 then
    state.offers[sender] = { token = token, since = since, expires = GetTime() + OFFER_COOLDOWN }
    Comm.Send("O", Codec.Encode({ token, sender, count }), "alert")
  end
end

local function receiveOffer(payload, sender)
  local state = getSession()
  local offer = Codec.Decode(payload)
  local query = state and state.query
  if not query or query.selected or type(offer) ~= "table" then
    return
  end
  if offer[1] ~= query.token or offer[2] ~= state.guild.player or not ns.IsInteger(offer[3], 1, 100000) then
    return
  end

  -- Prefer the peer we asked least recently, then the one with the most to give.
  local count, lastUsed = offer[3], state.usedPeers[sender] or -math.huge
  if not query.peer or lastUsed < query.lastUsed or (lastUsed == query.lastUsed and count > query.count) then
    query.peer, query.count, query.lastUsed = sender, count, lastUsed
  end
end

local function receiveGo(payload, sender)
  local state = getSession()
  local go = Codec.Decode(payload)
  if not state or type(go) ~= "table" or go[2] ~= state.guild.player or state.relaying then
    return
  end
  local offer = state.offers[sender]
  if not offer or offer.token ~= go[1] or GetTime() >= offer.expires then
    return
  end

  state.offers[sender] = nil
  state.relaying = true
  for _, item in ipairs(relayable(state, offer.since, sender)) do
    sendRecord(item.name, item.guid, item.record, "bulk")
  end
  Comm.Send("E", Codec.Encode({ offer.token, sender }), "bulk", function()
    state.relaying = nil
  end)
end

local function receiveEnd(payload, sender)
  local state = getSession()
  local done = Codec.Decode(payload)
  local query = state and state.query
  if not query or not query.selected or query.peer ~= sender or type(done) ~= "table" then
    return
  end
  if done[1] == query.token and done[2] == state.guild.player then
    state.store.sync.lastSync = query.started
    state.query = nil
  end
end

local function sendQuery(state)
  local query = {
    token = tostring(math.random(100000, 999999)),
    started = GetServerTime(),
    since = math.max(0, state.store.sync.lastSync - SYNC_MARGIN),
  }
  state.query, state.lastQuery = query, GetTime()
  Comm.Send("Q", Codec.Encode({ query.token, query.since, ns.version }), "alert")

  C_Timer.After(OFFER_WINDOW, function()
    if session ~= state or state.query ~= query then
      return
    end
    if query.peer then
      query.selected = true
      query.deadline = GetTime() + RELAY_TIMEOUT
      state.usedPeers[query.peer] = GetTime()
      Comm.Send("G", Codec.Encode({ query.token, query.peer }), "alert")
    else
      state.query = nil
    end
  end)
end

-- Runs on every refresh: asks to catch up after login and then every 15 minutes.
function Sync.Update()
  local state = getSession()
  if not state or not state.guild.members[state.guild.player] then
    return
  end
  local query = state.query
  if query and query.deadline and GetTime() > query.deadline then
    state.query = nil
  end
  if not state.query and GetTime() - state.lastQuery >= QUERY_INTERVAL then
    sendQuery(state)
  end
end

Comm.RegisterHandler("D", receiveRecord)
Comm.RegisterHandler("Q", receiveQuery)
Comm.RegisterHandler("O", receiveOffer)
Comm.RegisterHandler("G", receiveGo)
Comm.RegisterHandler("E", receiveEnd)
