-- Sharing member profiles and guild data on the guild addon channel. If a guildmate's profile is
-- missing, a private PULL requests that player's own data after they advertise on the guild channel.
--   SUM  {d = {nameKey = newestTs}}            "this is what I know" (after login)
--   PROF {m = name, p = {["171"] = ProfRec}}   records of one member
--   SUM also carries s = {nameKey = statsTs}, STAT {m = name, s = StatRec} (Core/Stats.lua): statistics
--   of one member, own or read nearby; older Guild versions ignore both.
--   SUM also carries f = {ownerKey = ts}, FAM {m = owner, f = FamilyRec} (Core/Family.lua): the characters
--   a Guild user has in the guild (main and twinks); sent only with settings.share, relayed like the rest.
--   SUM also carries b = {at, ts, n} (Core/Bank.lua: newest reading, newest entry, entries), BANK {at, by,
--   money, tabs, logs}: what was read of the guild bank at a banker. Whoever knows more than a summary
--   says offers the entries after its newest one; a reading is shared right after it was taken.
--   SUM also carries j = {n, x, s} (Core/Tenure.lua: join dates known, those from the event log, the sum
--   of their days), JOIN {j = {{name, day, 1 | 0}, ...}}: since when members are in the guild. Whoever
--   sees a summary that differs from what they know offers their dates; both sides end on the same.
--   PROF records carry spec = {id, src, ts} (Core/Specs.lua) where a specialization is known.
--   SUM also carries c = {nameKey = ts}, CD {m = name, c = {ts, cd = {{spellID, readyAt}, ...}}}
--   (Core/Cooldowns.lua): a character's profession cooldowns as read in the game. Own ones are sent only
--   with settings.share, others are relayed like the rest.
--   SUM also carries g = {nameKey = ts}, GEAR {m = name, g = {ts, src, r, x, i = {"slot:id:e:s:l:q", ...},
--   u = {"slot:uniqueID", ...}, t = {"slot:AGILITY=13,...", ...}, b = {"slot:bonusID,bonusID", ...}}}
--   (u, t and b optional; older clients ignore them)
--   (Core/Gear.lua): a member's gear item by item, own or read nearby, records younger than 60 days.
--   Own gear only with settings.share; older Guild versions have no handler for GEAR and drop it.
--   SUM also carries k = {nameKey = ts}, GEAR also k = {ts, src, p = {p1, p2, p3}} (Core/Talents.lua): a
--   member's talent points per tree ride with the gear (no message of their own); a GEAR may carry k
--   without g, which older Guild versions drop as a GEAR without items. Offered on a summary that names
--   older talents (k), never to a Guild that sends no k. Own talents only with settings.share.
--   SUM may carry r = {i, n} (since 1.9.2, Core/Protocol.lua SliceOf): too long for one message (a few
--   hundred members on), the summary goes out in n slices, each naming only the members of slice i; b and
--   j ride in every slice and count with the first. A Guild before it reads a slice as a whole summary
--   and offers too much, at most MAX_OFFERS records of each kind per slice.
--   SUM also carries x = {n, m, s} (Core/Blacklist.lua: entries incl. removed ones, newest event, a
--   checksum of times), with the first slice only; BL {e = {entry, ...}}: entries of the guild's blacklist,
--   one change right away or the whole list (40 entries a message). Whoever sees a summary that knows less
--   offers the whole list once per pair of fingerprints.
--   EVR  {k = key}: "I post the guild chat reminder of this event" (Game/Events.lua, Core/Events.lua: title@start);
--   goes first in line, older Guild versions have no handler and drop it.
--   HI   {q = true}                         "I use Guild" (q: please answer); every envelope since 0.3
--   carries the sender's addon version (v), so any message marks its sender as a Guild user.
-- On a SUM, everyone who knows newer data about some member offers it after a random delay, unless
-- someone else sent it first. Own changes are sent right away (debounced). The member's own data is
-- marked "self" by the receiver; everything else counts as "relay". Sending own data can be switched
-- off (settings.share); relaying others still works.
local _, ns = ...
local P, Proto = ns.Professions, ns.Protocol

local Sync = {}
ns.Sync = Sync

-- The game lets an addon send ten messages in a row and then one a second, per prefix; what goes
-- beyond that it drops without a word, and a message that lost a part never arrives. Up to 1.6.1
-- Guild sent by bytes (about three parts a second), so after a login, when a member who knows little
-- is offered statistics, professions and the bank at once, most of it was lost. Now it counts messages
-- and stays under the game's limit, and what the game still refuses stays in the queue.
local SEND_BURST, SEND_PER_SECOND = 9, 0.9
local EXPIRE_ROOM = 45 -- parts a message can still send at that rate before its receivers give it up
local RESTART_AFTER, MAX_RESTARTS = Proto.EXPIRE - 10, 2
local queue, allowance, lastRefill, ticker = {}, SEND_BURST, nil, nil -- queue: { { parts, next = index } }
local msgCounter = 0
local assembler = Proto.NewAssembler()
local limiter = Proto.NewLimiter(30, 10)
local seen = {}          -- nameKey -> newest ts seen on the channel (to skip duplicate offers)
local seenStats = {}     -- same for statistics
local seenFamilies = {}  -- same for families
local seenCooldowns = {} -- same for cooldowns
local seenGear = {}      -- same for gear
local seenTalents = {}   -- same for talents (they ride in GEAR)
local broadcastSequence = 0
local seenBank, bankMessages = 0, 0 -- newest bank reading seen on the channel, how many of them
local joinMessages = 0   -- JOIN messages seen on the channel
local blacklistMessages = 0 -- BL messages seen on the channel
local warnedNewer = false
local ownTimer
local MAX_OFFERS = 25
local users = {}         -- nameKey -> { name, v = addon version, at = server time, guildAt = session time }
local profilesSeen, profileRequests, profileReplies = {}, {}, {}
local PROFILE_PEER_LIFETIME = 330 -- A normal guild summary can arrive up to five minutes apart.
local lastHello = -math.huge
local activeGuild, started, guildSession = nil, false, 0

local function ProfilePeer(member, now)
  local peer = member and member.online and users[member.key]
  if not peer or not peer.guildAt or now - peer.guildAt > PROFILE_PEER_LIFETIME then return end
  local order = Proto.CompareVersions(peer.v, "2.0.2")
  if peer.v == "dev" or (order and order >= 0) then return peer end
end

local function NextSequence()
  broadcastSequence = broadcastSequence + 1
  return broadcastSequence
end

-- A completed broadcast only covers a request made before its first part went out.
local function RecordBroadcast(seenByKey, key, stamp, sequence)
  local seenRecord = seenByKey[key]
  if seenRecord and (seenRecord.stamp > stamp or (seenRecord.stamp == stamp and seenRecord.sequence > sequence)) then return end
  seenByKey[key] = { sequence = sequence, stamp = stamp }
end

local function Covered(seenByKey, key, stamp, since)
  local sent = seenByKey[key]
  return sent and sent.stamp >= stamp and sent.sequence > since
end

local function AfterGuild(guildKey, delay, callback)
  if not guildKey then return end
  local session = guildSession
  C_Timer.After(delay, function()
    if session == guildSession and guildKey == ns.GuildKey() then ns.SafeCall(callback) end
  end)
end

function Sync.Register()
  local register = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or rawget(_G, "RegisterAddonMessagePrefix")
  if register then pcall(register, Proto.PREFIX) end
end

-- /guildpanel sync: what is sent and received, line by line in the chat, until it is switched off again
-- (for finding out why something does not arrive; nothing is stored)
Sync.debug = false
local function Debug(text, ...)
  if Sync.debug then ns.Print("|cff8fb0ffsync|r " .. text:format(...)) end
end
function Sync.ToggleDebug()
  Sync.debug = not Sync.debug
  ns.Print("sync: " .. (Sync.debug and ("on. Every message sent and received is listed here. %s sync switches it off."):format(ns.COMMAND) or "off"))
  if Sync.debug then
    local guild = ns.GuildData()
    local bank = guild and ns.Bank.Digest(guild.bank)
    ns.Print(("sync: build %s, bank known: %s, messages waiting: %d"):format(ns.Version(),
      bank and (bank.n .. " entries") or "nothing", #queue))
    if Sync.lastBlocked then ns.Print("sync: the game last stopped an addon here: " .. Sync.lastBlocked) end
  end
end

-- The game stopped an addon from doing something ("Interface action failed because of an AddOn"): the
-- last one is remembered and named by /guildpanel sync, so it shows whether Guild was the addon
function Sync.OnBlocked(kind, addon, func)
  Sync.lastBlocked = ("%s: %s in %s"):format(kind, tostring(func), tostring(addon))
  Debug("the game stopped an addon: %s", Sync.lastBlocked)
end

-- True means sent, false asks for a retry, and nil discards the failed message.
local function RawSend(text, target)
  local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or rawget(_G, "SendAddonMessage")
  if not send then return end
  local ok, result = pcall(send, Proto.PREFIX, text, target and "WHISPER" or "GUILD", target)
  if not ok then
    Debug("the game refused an addon message: %s", tostring(result))
    return
  end
  if result == nil or result == true or result == 0 then return true end -- Older clients may return nil or true.
  local codes = rawget(_G, "Enum") and Enum.SendAddonMessageResult or {}
  Debug("the game answered %s to a part", tostring(result))
  if result == (codes.AddonMessageThrottle or 3) or result == (codes.ChannelThrottle or 8)
    or result == (codes.AddOnMessageLockdown or 11) then return false end
end

local function MessageId()
  msgCounter = msgCounter + 1
  return string.format("%x", ns.Now() % 65536) .. msgCounter
end

local function Pump()
  local now = GetTime()
  allowance = math.min(SEND_BURST, allowance + (now - (lastRefill or now)) * SEND_PER_SECOND)
  lastRefill = now
  local guildKey = ns.GuildKey()
  while queue[1] and allowance >= 1 do
    local message = queue[1]
    local target = message.target and ns.Roster.Find(message.target)
    if message.next > 1 and now - message.lastSentAt >= RESTART_AFTER then
      message.restarts = message.restarts + 1
      if message.restarts <= MAX_RESTARTS then
        message.parts = Proto.Chunk(MessageId(), message.payload)
        message.next, message.sequence = 1, nil
        Debug("restarting %s after its parts were held back", message.kind)
      end
    end
    if message.guild ~= guildKey or (message.target and not target)
      or (message.kind == "PULL" and not ProfilePeer(target, now))
      or message.restarts > MAX_RESTARTS
      or (message.next == 1 and message.stillNeeded and not message.stillNeeded()) then
      message.cancelled = true
      table.remove(queue, 1)
    else
      -- Only start a long message when it can finish before the receiver drops it.
      if message.next == 1 and #message.parts - allowance > EXPIRE_ROOM then break end
      local sent = RawSend(message.parts[message.next], message.target)
      if sent == false then
        allowance = 0 -- the game's own count is lower than ours: wait
        break
      end
      allowance = allowance - 1
      if not sent then
        message.cancelled = true
        table.remove(queue, 1)
      else
        if message.next == 1 then message.sequence = NextSequence() end
        message.lastSentAt = now
        message.next = message.next + 1
        if message.next > #message.parts then
          table.remove(queue, 1)
          Debug("sent %s (%d parts), %d messages still wait", message.kind, #message.parts, #queue)
          if message.onSent then message.onSent(message.sequence) end
        end
      end
    end
  end
  if not queue[1] and ticker then
    ticker:Cancel()
    ticker = nil
  end
end

-- How many messages wait to be sent (for /guildpanel debug and tests)
function Sync.Waiting()
  return #queue
end

-- Sends what waits as far as the game's limit allows now (the ticker does that; tests call it)
function Sync.Pump()
  Pump()
end

-- Puts an encoded message in line (nothing when it is too long for its receivers)
local PRIORITY = { EVR = 4, HI = 3, PULL = 3, SUM = 2, BANK = 1, BL = 1 }

local function Enqueue(kind, payload, priority, target, offer)
  local guildKey = ns.GuildKey()
  if not guildKey or ns.Stress.on then return end
  priority = priority or PRIORITY[kind] or 0
  local message = { parts = Proto.Chunk(MessageId(), payload), payload = payload, next = 1, kind = kind,
    guild = guildKey, priority = priority, target = target, restarts = 0,
    stillNeeded = offer and offer.stillNeeded, onSent = offer and offer.onSent }
  -- receivers drop a message of more parts than that, and Pump never starts one beyond EXPIRE_ROOM: it
  -- would hold up everything behind it for good (a summary of a guild of a thousand, 2026-11-16)
  if #message.parts > math.min(Proto.MAX_PARTS, EXPIRE_ROOM + SEND_BURST) then
    Debug("not sent %s: %d parts, more than its receivers take", kind, #message.parts)
    return
  end
  -- Start requests and shared snapshots ahead of waiting member records. Finish any message in flight.
  local at = #queue + 1
  while at > 1 and queue[at - 1].next == 1 and queue[at - 1].priority < priority do at = at - 1 end
  table.insert(queue, at, message)
  Debug("queued %s: %d parts, place %d of %d", kind, #message.parts, at, #queue)
  Pump()
  if queue[1] and not ticker then ticker = C_Timer.NewTicker(0.25, Pump) end
  return not message.cancelled
end

local function SendNow(kind, data, priority, target, offer)
  if not IsInGuild() or ns.Stress.on then return end -- (/guildpanel stress: made-up members stay here)
  return Enqueue(kind, Proto.Encode(kind, data, ns.Version()), priority, target, offer)
end

-- encoding and compressing a message is the expensive part of sending (measured: /guildpanel perf)
local function Send(kind, data, priority, target, offer)
  return ns.Perf.Call("send", kind, SendNow, kind, data, priority, target, offer)
end

local function IsOwnKey(key)
  local db = ns.DB()
  return key == ns.Names.Key(ns.PlayerName()) or not not (db and db.ownChars and db.ownChars[key])
end

-- offers (sorted keys) with the summary sender's own and then the player's own character first: the
-- offers stop at MAX_OFFERS in name order, and these two must not wait behind it (found in game
-- 2026-11-14: a member named "wuzuw ..." never got his own record back, so his gear never went out)
local function FirstOffers(offers, senderKey)
  local front = { senderKey, ns.Names.Key(ns.PlayerName()) }
  for f = #front, 1, -1 do
    for i, key in ipairs(offers) do
      if key == front[f] then
        table.remove(offers, i)
        table.insert(offers, 1, key)
        break
      end
    end
  end
  return offers
end

-- Someone holds a newer record of the player's gear or talents than the player's own reading (bnet-sync's
-- carries the last login, while an unchanged reading keeps its time for a day): read and share them anew,
-- once per moment. Only with settings.share; the reading itself is the game's (Game/Gear.lua, Game/Talents.lua).
local ownRefresh
local function RefreshOwnGear()
  if ownRefresh or not ns.Settings().share then return end
  ownRefresh = true
  C_Timer.After(3 + math.random() * 4, function()
    ownRefresh = nil
    if ns.GameTalents then ns.SafeCall(ns.GameTalents.ReadOwn, true) end
    if ns.GameGear then ns.SafeCall(ns.GameGear.ReadOwn, true) end
  end)
end

local function SendMember(key, target, stillNeeded)
  local guild = ns.GuildData()
  local record = guild and guild.members[key]
  if not record or not next(record.profs or {}) then return end
  if IsOwnKey(key) and not ns.Settings().share then return end
  local profs = {}
  local any = false
  for skillLine, rec in pairs(record.profs) do
    if rec.src ~= "note" then -- everyone reads guild notes themselves
      profs[tostring(skillLine)] = { ts = rec.ts, src = rec.src, rank = rec.rank, max = rec.max, recipes = rec.recipes,
        spec = rec.spec }
      any = true
    end
  end
  if not any then return end
  local digest = not target and P.Digest({ members = { [key] = record } })
  Send("PROF", { m = record.name, p = profs }, nil, target, {
    stillNeeded = stillNeeded,
    onSent = digest and function(sequence) RecordBroadcast(seen, key, digest[key] or 0, sequence) end,
  })
end

-- The summary in slices (Protocol.SliceOf) once it is too long for one message: from a few hundred
-- members on, depending on how much is known of them. A slice has at most SUMMARY_PARTS parts; the
-- slices go out a few seconds apart, so the encoding is no single hitch. Bank and join dates (small)
-- ride in every slice: a Guild before slices reads each as a whole summary and would offer the bank to
-- one that names none.
local SUMMARY_PARTS = 40          -- (well under what Pump starts and receivers take)
local SUMMARY_ENTRIES = 600       -- entries a slice is planned with; a slice that turns out longer splits
local SUMMARY_GAP = 2             -- seconds between slices
local SUMMARY_MAPS = { "d", "s", "f", "c", "g", "k" }

-- A burst of incoming summaries can reuse the same member digests for five seconds.
local DIGESTS = {
  d = function(guild) return P.Digest(guild) end,
  s = function(guild) return ns.Stats.Digest(guild) end,
  f = function(guild) return ns.Family.Digest(guild) end,
  c = function(guild) return ns.Cooldowns.Digest(guild.cooldowns, ns.Now()) end,
  g = function(guild) return ns.Gear.Digest(guild.gear, ns.Now()) end,
  k = function(guild) return ns.Talents.Digest(guild.talents, ns.Now()) end,
}
local digestCache = {}

local function Known(guild, field)
  local entry, now = digestCache[field], GetTime()
  if entry and entry.guild == guild and now - entry.at < 5 then return entry.map end
  local map = DIGESTS[field](guild)
  digestCache[field] = { guild = guild, at = now, map = map }
  return map
end

ns.On("PROFS", function() digestCache.d, digestCache.c = nil, nil end)
ns.On("STATS", function() digestCache.s = nil end)
ns.On("FAMILY", function() digestCache.f = nil end)
ns.On("GEAR", function() digestCache.g = nil end)
ns.On("TALENTS", function() digestCache.k = nil end)
ns.On("ROSTER", function() digestCache = {} end)

local function Fits(kind, data, version)
  return Proto.PartCount(Proto.Encode(kind, data, version)) <= SUMMARY_PARTS
end

local function SendSummarySlice(full, i, n)
  if not IsInGuild() then return end
  local slice = n > 1 and { i, n } or nil
  local data = { b = full.b, j = full.j, x = (not slice or i == 0) and full.x or nil, r = slice }
  for _, field in ipairs(SUMMARY_MAPS) do data[field] = Proto.SliceMap(full[field], slice) end
  local payload = Proto.Encode("SUM", data, ns.Version())
  if Proto.PartCount(payload) > SUMMARY_PARTS and n < Proto.MAX_SLICES then
    SendSummarySlice(full, i, n * 2)
    SendSummarySlice(full, i + n, n * 2)
    return
  end
  Enqueue("SUM", payload)
end

function Sync.SendSummary()
  local guild = ns.GuildData()
  if not guild then return end
  local guildKey = ns.GuildKey()
  -- (b also when nothing of the bank is known yet: "I can take it", so someone offers it)
  local full = { d = P.Digest(guild), s = ns.Stats.Digest(guild), f = ns.Family.Digest(guild),
    b = ns.Bank.Digest(guild.bank) or { at = 0, ts = 0, n = 0, tabs = {}, logs = {} }, j = ns.Tenure.Digest(guild.joined),
    c = ns.Cooldowns.Digest(guild.cooldowns, ns.Now()), g = ns.Gear.Digest(guild.gear, ns.Now()),
    k = ns.Talents.Digest(guild.talents, ns.Now()), x = ns.Blacklist.Digest(guild.blacklist) }
  local entries = 0
  for _, field in ipairs(SUMMARY_MAPS) do
    for _ in pairs(type(full[field]) == "table" and full[field] or {}) do entries = entries + 1 end
  end
  local n = 1
  while entries > n * SUMMARY_ENTRIES and n < Proto.MAX_SLICES do n = n * 2 end
  ns.Perf.Call("send", "SUM", SendSummarySlice, full, 0, n)
  for i = 1, n - 1 do
    AfterGuild(guildKey, i * SUMMARY_GAP, function() ns.Perf.Call("send", "SUM", SendSummarySlice, full, i, n) end)
  end
  if n > 1 then Debug("summary: %d entries in %d slices", entries, n) end
end

-- Since when the members are in the guild, all that is known (a large guild in several messages)
local function SendJoins()
  local guild = ns.GuildData()
  if not guild or type(guild.joined) ~= "table" then return end
  local names = {}
  for _, m in ipairs(ns.Roster.Members()) do names[m.key] = m.fullName end
  for _, list in ipairs(ns.Tenure.Wire(guild.joined, names)) do
    Send("JOIN", { j = list })
  end
  joinMessages = joinMessages + 1
end

-- The blacklist: the given changes or the whole list split to fit the addon channel.
function Sync.ShareBlacklist(entries)
  if entries then
    local items = {}
    for i, entry in ipairs(entries) do items[i] = ns.Blacklist.Item(entry) end
    Send("BL", { e = items })
    return
  end
  local guild = ns.GuildData()
  if not guild then return end
  local version = ns.Version()
  for _, list in ipairs(ns.Blacklist.Wire(guild.blacklist, function(items) return Fits("BL", { e = items }, version) end)) do
    Send("BL", { e = list })
  end
end

-- Claims the guild chat reminder of an event (Game/Events.lua)
function Sync.SendClaim(key)
  Send("EVR", { k = key })
end

local function OnClaim(data, sender)
  ns.GameEvents.OnClaim(data, sender)
end

-- Before the roster is there nobody counts as officer or guild member: messages wait for it (at most 50)
local blacklistWaiting, blacklistGuild = {}

local function ApplyBlacklist(list)
  local guild = ns.GuildData()
  if not guild then return end
  if ns.Blacklist.Apply(ns.Blacklist.Book(guild), list, ns.Now(), ns.GameBlacklist.Ctx()) then
    ns.Fire("BLACKLIST")
  end
end

local function OnBlacklist(data)
  local guildKey = ns.GuildKey()
  if not guildKey or type(data.e) ~= "table" or (ns.Anon and ns.Anon.on) then return end
  blacklistMessages = blacklistMessages + 1
  if #ns.Roster.Members() == 0 then
    if blacklistGuild ~= guildKey then blacklistWaiting, blacklistGuild = {}, guildKey end
    if #blacklistWaiting < 50 then blacklistWaiting[#blacklistWaiting + 1] = data.e end
    return
  end
  ApplyBlacklist(data.e)
end

ns.On("ROSTER", function()
  if #blacklistWaiting == 0 or #ns.Roster.Members() == 0 then return end
  local waiting, guildKey = blacklistWaiting, blacklistGuild
  blacklistWaiting, blacklistGuild = {}, nil
  if guildKey == ns.GuildKey() then
    for _, list in ipairs(waiting) do ns.SafeCall(ApplyBlacklist, list) end
  end
end)

-- Share the bank at the transport's actual part limit, splitting big snapshots without dropping tabs.
function Sync.ShareBank(since)
  local guild = ns.GuildData()
  local bank = guild and guild.bank
  if type(bank) ~= "table" or not bank.at then return end
  bank = ns.Bank.Get(guild)
  local version = ns.Version()
  local parts = ns.Bank.ShareParts(bank, since, function(data)
    return Fits("BANK", data, version)
  end)
  for index, part in ipairs(parts) do
    if Send("BANK", part, index > 1 and -1 or nil) then bankMessages = bankMessages + 1 end
  end
  seenBank = math.max(seenBank, bank.at)
end

-- The account's characters in this guild as the own family records, one per player on the account
-- (kept while they stay the same). Returns the keys of the records that changed.
local function UpdateOwnFamily()
  local guild, db = ns.GuildData(), ns.DB()
  if not guild or not db then return {} end
  local keys, names = {}, {}
  for _, m in ipairs(ns.Roster.Members()) do
    keys[m.key] = true
    names[m.key] = m.name
  end
  local me = ns.Names.Key(ns.PlayerName())
  guild.families = type(guild.families) == "table" and guild.families or {}
  local changed = {}
  for key, rec in pairs(ns.Family.OwnRecords(db.ownChars, keys, names, guild.families, me, ns.Now())) do
    guild.families[key] = rec
    changed[#changed + 1] = key
  end
  table.sort(changed)
  if #changed > 0 then ns.Fire("FAMILY") end -- the activity scores count the account's characters as one player
  return changed
end

local function SendFamily(ownerKey, target, stillNeeded)
  local guild = ns.GuildData()
  local rec = guild and type(guild.families) == "table" and guild.families[ownerKey]
  if type(rec) ~= "table" or not rec.ts then return end
  if IsOwnKey(ownerKey) and not ns.Settings().share then return end
  local owner = guild.members[ownerKey] and guild.members[ownerKey].name or ownerKey
  Send("FAM", { m = owner, f = ns.Family.Wire(rec) }, nil, target, {
    stillNeeded = stillNeeded,
    onSent = not target and function(sequence) RecordBroadcast(seenFamilies, ownerKey, rec.ts, sequence) end,
  })
end

-- A character's profession cooldowns (own ones only with settings.share)
local function SendCooldowns(key, target, stillNeeded)
  local guild = ns.GuildData()
  local rec = guild and type(guild.cooldowns) == "table" and guild.cooldowns[key]
  if type(rec) ~= "table" or type(rec.ts) ~= "number" or type(rec.cd) ~= "table" then return end
  if ns.Now() - rec.ts > ns.Cooldowns.MAX_AGE then return end -- nobody would take it
  if IsOwnKey(key) and not ns.Settings().share then return end
  local member, m = guild.members[key], ns.Roster.Find(key)
  local name = (member and member.name) or (m and ns.Names.Normalize(m.fullName)) or key
  Send("CD", { m = name, c = ns.Cooldowns.Wire(rec) }, nil, target, {
    stillNeeded = stillNeeded,
    onSent = not target and function(sequence) RecordBroadcast(seenCooldowns, key, rec.ts, sequence) end,
  })
end

-- Cooldowns of a character changed (the own ones, read in the game): share them
function Sync.ShareCooldowns(key)
  SendCooldowns(key)
end

-- A member's gear and talents, what is known of them (own ones only with settings.share)
local function SendGear(key, target, stillNeeded)
  local guild = ns.GuildData()
  if not guild or (IsOwnKey(key) and not ns.Settings().share) then return end
  local rec = type(guild.gear) == "table" and guild.gear[key]
  if type(rec) ~= "table" or type(rec.ts) ~= "number" or type(rec.items) ~= "table" or ns.Now() - rec.ts > ns.Gear.MAX_AGE then
    rec = nil
  end
  local tal = type(guild.talents) == "table" and guild.talents[key]
  if type(tal) ~= "table" or type(tal.ts) ~= "number" or type(tal.trees) ~= "table" or ns.Now() - tal.ts > ns.Talents.MAX_AGE then
    tal = nil
  end
  if not rec and not tal then return end
  local member, m = guild.members[key], ns.Roster.Find(key)
  local name = (member and member.name) or (m and ns.Names.Normalize(m.fullName)) or key
  Send("GEAR", { m = name, g = rec and ns.Gear.Wire(rec) or nil, k = tal and ns.Talents.Wire(tal) or nil }, nil, target, {
    stillNeeded = stillNeeded,
    onSent = not target and function(sequence)
      if rec then RecordBroadcast(seenGear, key, rec.ts, sequence) end
      if tal then RecordBroadcast(seenTalents, key, tal.ts, sequence) end
    end,
  })
end

-- Gear or talents of a member changed (own or read nearby): share them
function Sync.ShareGear(key)
  SendGear(key)
end

local function SendStats(key, target, stillNeeded)
  local guild = ns.GuildData()
  local record = guild and guild.members[key]
  local stats = record and record.stats
  if type(stats) ~= "table" or not stats.ts or not stats.v then return end
  if IsOwnKey(key) and not ns.Settings().share then return end
  Send("STAT", { m = record.name, s = ns.Stats.Wire(stats) }, nil, target, {
    stillNeeded = stillNeeded,
    onSent = not target and function(sequence) RecordBroadcast(seenStats, key, stats.ts, sequence) end,
  })
end

-- Statistics of a member changed (own or read nearby): share them
function Sync.ShareStats(key)
  SendStats(key)
end

-- Data of another member changed (their recipe book was opened through a link): share it
function Sync.Share(key)
  SendMember(key)
end

-- Own data changed: share it a few seconds later (several scans in a row become one message)
function Sync.OwnChanged()
  if ownTimer then ownTimer:Cancel() end
  ownTimer = C_Timer.NewTimer(5, function()
    ownTimer = nil
    SendMember(ns.Names.Key(ns.PlayerName()))
  end)
end

local function OnSummary(data, sender)
  local guild = ns.GuildData()
  if not guild or ns.Names.Same(sender, ns.PlayerName()) then return end
  local senderKey = ns.Names.Key(sender)
  local guildKey, since = ns.GuildKey(), broadcastSequence
  local function After(delay, callback) AfterGuild(guildKey, delay, callback) end
  -- a slice of a big guild's summary covers the members of that slice only: what I know is compared
  -- for them alone (else everyone outside it would look missing at the sender)
  local slice = Proto.ValidSlice(data.r)
  local function Mine(map) return Proto.SliceMap(map, slice) end
  local function Offer(mine, theirs, observations, share, delay)
    local offers = FirstOffers(P.Outdated(mine, theirs), senderKey)
    for i = 1, math.min(#offers, MAX_OFFERS) do
      local key = offers[i]
      local function StillNeeded() return not Covered(observations, key, mine[key], since) end
      After(delay + math.random() * 3 + (i - 1) * 0.35, function()
        if StillNeeded() then share(key, nil, StillNeeded) end
      end)
    end
  end
  local whole = not slice or slice[1] == 0 -- (bank and join dates: once, with the first slice)
  Offer(Mine(Known(guild, "d")), data.d, seen, SendMember, 0.5)
  -- families the same way (older Guild versions send no f)
  if type(data.f) == "table" then
    Offer(Mine(Known(guild, "f")), data.f, seenFamilies, SendFamily, 1.5)
  end
  -- An older client sends no j and cannot use join dates.
  if whole and type(data.j) == "table" then
    local digest = ns.Tenure.Digest(guild.joined)
    if digest.n > 0 and ns.Tenure.Differs(digest, data.j) then
      local before = joinMessages
      After(2 + math.random() * 4, function()
        if joinMessages > before then return end -- someone else sent theirs meanwhile
        SendJoins()
      end)
    end
  end
  -- The blacklist is merged by entry, including removals.
  if whole and type(data.x) == "table" then
    local myList = ns.Blacklist.Digest(guild.blacklist)
    if myList.n > 0 and ns.Blacklist.Differs(myList, data.x) then
      local before = blacklistMessages
      After(0.5 + math.random() * 3, function()
        if blacklistMessages > before then return end -- someone else sent theirs meanwhile
        Sync.ShareBlacklist()
        blacklistMessages = blacklistMessages + 1
      end)
    end
  end
  -- cooldowns the same way (a Guild before them sends no c and could not use them)
  if type(data.c) == "table" then
    Offer(Mine(Known(guild, "c")), data.c, seenCooldowns, SendCooldowns, 2)
  end
  -- gear the same way, behind the statistics (a Guild before it sends no g); talents ride with it, offered
  -- where the summary names older ones (a Guild before them sends no k)
  -- The gear offer sends the talents too: it is left out only when both are covered by what others sent
  -- meanwhile (a Guild before talents sends newer gear without k, and the talents would wait for the next SUM).
  local gearOffered, talentsWanted, talentOffers = {}, {}, {}
  local myTalents = type(data.k) == "table" and Mine(Known(guild, "k")) or nil
  if myTalents then
    talentOffers = FirstOffers(P.Outdated(myTalents, data.k), senderKey)
    local ownKey = ns.Names.Key(ns.PlayerName())
    if type(data.k[ownKey]) == "number" and data.k[ownKey] > (myTalents[ownKey] or 0) then RefreshOwnGear() end
    for _, key in ipairs(talentOffers) do talentsWanted[key] = myTalents[key] end
  end
  if type(data.g) == "table" then
    local myGear = Mine(Known(guild, "g"))
    local gearOffers = FirstOffers(P.Outdated(myGear, data.g), senderKey)
    local ownKey = ns.Names.Key(ns.PlayerName())
    if type(data.g[ownKey]) == "number" and data.g[ownKey] > (myGear[ownKey] or 0) then RefreshOwnGear() end
    for i = 1, math.min(#gearOffers, MAX_OFFERS) do
      local key = gearOffers[i]
      local myTs, myTal = myGear[key], talentsWanted[key]
      gearOffered[key] = true
      local function StillNeeded()
        return not Covered(seenGear, key, myTs, since) or (myTal and not Covered(seenTalents, key, myTal, since))
      end
      After(2 + math.random() * 3 + (i - 1) * 0.35, function()
        if StillNeeded() then SendGear(key, nil, StillNeeded) end
      end)
    end
  end
  if myTalents then
    local n = 0
    for _, key in ipairs(talentOffers) do
      if not gearOffered[key] and n < MAX_OFFERS then
        n = n + 1
        local myTs = myTalents[key]
        local function StillNeeded() return not Covered(seenTalents, key, myTs, since) end
        After(2 + math.random() * 3 + (n - 1) * 0.35, function()
          if StillNeeded() then SendGear(key, nil, StillNeeded) end
        end)
      end
    end
  end
  -- the guild bank: one offer for all of it. A Guild before 1.6.0 sends no b and could not use it;
  -- 1.6.0 itself sent no b while it knew nothing of the bank, which is when it needs the offer most
  -- (found 2026-11-12: a member who installed 1.6.0 never got the bank), so its version counts too.
  local myBank = ns.Bank.Digest(guild.bank)
  local theirDigest = type(data.b) == "table" and data.b
    or (Sync.KnowsBank(Sync.UserVersion(sender)) and {} or nil)
  Debug("summary from %s (addon %s): bank %s; mine %s", sender, tostring(Sync.UserVersion(sender)),
    type(data.b) == "table" and ("at " .. tostring(data.b.at) .. ", " .. tostring(data.b.n) .. " entries") or "not named",
    myBank and (myBank.n .. " entries") or "nothing")
  if not whole then
    Debug("bank: slice %d of %d from %s, the first one names the bank", slice[1] + 1, slice[2], sender)
  elseif theirDigest and ns.Bank.Newer(myBank, theirDigest) then
    local theirBank = not ns.Bank.NeedsHistory(myBank, theirDigest) and (tonumber(theirDigest.ts) or 0) or 0
    local before = bankMessages
    local wait = 1 + math.random() * 4
    Debug("bank: I know more than %s, offering it in %d s", sender, wait)
    After(wait, function()
      if bankMessages > before and seenBank >= myBank.at then -- someone else sent it meanwhile
        Debug("bank: not sent, someone else shared it meanwhile")
        return
      end
      Sync.ShareBank(theirBank)
    end)
  else
    Debug("bank: no offer to %s (%s)", sender, not theirDigest and "their addon has no Bank tab"
      or not myBank and "I know nothing of the bank" or "they know as much")
  end
  -- statistics the same way (an older Guild sends no s: then offer nothing, it can't use them)
  if type(data.s) ~= "table" then return end
  Offer(Mine(Known(guild, "s")), data.s, seenStats, SendStats, 1)
end

local function OnStats(data, sender, broadcast)
  local guild = ns.GuildData()
  if not guild or type(data.m) ~= "string" then return end
  if not ns.Roster.IsMember(data.m) and #ns.Roster.Members() > 0 then return end
  local record = ns.Stats.Validate(data.s, ns.Now())
  if not record then return end
  if ns.Names.Same(sender, data.m) then
    record.src = "self"
  elseif record.src == "self" then
    record.src = "relay"
  end
  local key = ns.Names.Key(data.m)
  if broadcast then RecordBroadcast(seenStats, key, record.ts, broadcast) end
  if ns.Stats.Merge(ns.Store.Member(guild, data.m), record) then ns.Fire("STATS", key) end
end

local function OnFamily(data, _, broadcast)
  local guild = ns.GuildData()
  if not guild or type(data.m) ~= "string" then return end
  if not ns.Roster.IsMember(data.m) and #ns.Roster.Members() > 0 then return end
  local rec = ns.Family.Validate(data.f)
  if not rec then return end
  local key = ns.Names.Key(data.m)
  if broadcast then RecordBroadcast(seenFamilies, key, rec.ts, broadcast) end
  if ns.Family.Merge(guild, data.m, rec) then ns.Fire("FAMILY") end
end

local function OnBank(data, sender)
  local guild = ns.GuildData()
  if not guild then return end
  local reading = ns.Bank.Validate(data, sender, ns.Now())
  if not reading then
    Debug("bank from %s: not usable", sender)
    return
  end
  seenBank, bankMessages = math.max(seenBank, reading.at), bankMessages + 1
  local changed = ns.Bank.Apply(ns.Bank.Get(guild), reading)
  Debug("bank from %s: %s", sender, changed and "taken in" or "nothing new in it")
  if changed then ns.Fire("BANK") end
end

local function OnCooldowns(data, _, broadcast)
  local guild = ns.GuildData()
  if not guild or (ns.Anon and ns.Anon.on) or type(data.m) ~= "string" then return end
  if not ns.Roster.IsMember(data.m) and #ns.Roster.Members() > 0 then return end
  local rec = ns.Cooldowns.Validate(data.c, ns.Now())
  if not rec then return end
  local key = ns.Names.Key(data.m)
  if broadcast then RecordBroadcast(seenCooldowns, key, rec.ts, broadcast) end
  if type(guild.cooldowns) ~= "table" then guild.cooldowns = {} end
  if ns.Cooldowns.Merge(guild.cooldowns, key, rec) then ns.Fire("PROFS") end
end

local function OnGear(data, sender, broadcast)
  local guild = ns.GuildData()
  if not guild or (ns.Anon and ns.Anon.on) or type(data.m) ~= "string" then return end
  if not ns.Roster.IsMember(data.m) and #ns.Roster.Members() > 0 then return end
  -- the talents beside the gear (optional, validated on their own)
  local tal = data.k ~= nil and ns.Talents.Validate(data.k, ns.Now())
  if tal then
    if ns.Names.Same(sender, data.m) then
      tal.src = "self"
    elseif tal.src == "self" then
      tal.src = "relay"
    end
    local key = ns.Names.Key(data.m)
    if broadcast then RecordBroadcast(seenTalents, key, tal.ts, broadcast) end
    if type(guild.talents) ~= "table" then guild.talents = {} end
    if ns.Talents.Merge(guild.talents, key, tal) then
      ns.Fire("TALENTS", key)
      if key == ns.Names.Key(ns.PlayerName()) then RefreshOwnGear() end -- a newer record of me: my own goes out anew
    end
  end
  local rec = ns.Gear.Validate(data.g, ns.Now())
  if not rec then return end
  if ns.Names.Same(sender, data.m) then
    rec.src = "self"
  elseif rec.src == "self" then
    rec.src = "relay"
  end
  local key = ns.Names.Key(data.m)
  if broadcast then RecordBroadcast(seenGear, key, rec.ts, broadcast) end
  if type(guild.gear) ~= "table" then guild.gear = {} end
  if ns.Gear.Merge(guild.gear, key, rec) then
    ns.Fire("GEAR", key)
    if key == ns.Names.Key(ns.PlayerName()) then RefreshOwnGear() end -- a newer record of me: my own goes out anew
  end
end

local function OnJoined(data)
  local guild = ns.GuildData()
  if not guild or (ns.Anon and ns.Anon.on) then return end
  joinMessages = joinMessages + 1
  local known = #ns.Roster.Members() > 0
  local changed = ns.Tenure.Apply(ns.Tenure.Book(guild), data.j, ns.Tenure.Day(ns.Now()), function(name)
    return known and ns.Roster.IsMember(name)
  end)
  if changed then ns.Roster.JoinsChanged() end
end

-- Books read through a profession link are only taken from a Guild that reads them right: before
-- 1.6.0 the book of the member read before was stored on the next one (Game/TradeSkill.lua), and such a
-- Guild would hand the wrong data back to everyone who threw it away (Core/Store.lua). What a member
-- shares of themselves is taken from any version.
Sync.LINKS_SINCE = "1.6.0"
function Sync.ReadsLinksRight(version)
  if version == "dev" then return true end
  local order = type(version) == "string" and Proto.CompareVersions(version, Sync.LINKS_SINCE)
  return order ~= nil and order ~= false and order >= 0
end

-- Whether a Guild of that version takes the guild bank (the Bank tab came with 1.6.0 as well)
function Sync.KnowsBank(version)
  return Sync.ReadsLinksRight(version)
end

local function OnProfessions(data, sender, broadcast)
  local guild = ns.GuildData()
  if not guild or type(data.m) ~= "string" or type(data.p) ~= "table" then return end
  local key = ns.Names.Key(data.m)
  if not ns.Roster.IsMember(data.m) and #ns.Roster.Members() > 0 then return end
  local fromSelf = ns.Names.Same(sender, data.m)
  local member = ns.Store.Member(guild, data.m)
  local changed, newest = false, 0
  local linksRight = Sync.ReadsLinksRight(Sync.UserVersion(sender))
  for skillText, raw in pairs(data.p) do
    local skillLine = tonumber(skillText)
    local record = P.ValidateRecord(raw)
    if record and not fromSelf and record.src == "link" and not linksRight then record = nil end
    if skillLine and record then
      if fromSelf then
        record.src = "self"
      elseif record.src ~= "link" then
        record.src = "relay"
      end
      if not P.CLASS_SKILLS[skillLine] then newest = math.max(newest, record.ts) end
      if P.Merge(member, skillLine, record, { isOwnChar = IsOwnKey(key) }) then changed = true end
      -- the specialization has rules of its own; the own characters' come from the game alone
      if not IsOwnKey(key) then
        local rec = member.profs and member.profs[skillLine]
        if ns.Specs.Merge(rec, ns.Specs.Validate(skillLine, raw.spec)) then changed = true end
        if ns.TradeSkill.InferSpec(rec, skillLine) then changed = true end
      end
    end
  end
  if broadcast and newest > 0 then RecordBroadcast(seen, key, newest, broadcast) end
  if changed then ns.Fire("PROFS") end
end

-- Guild users seen this session ---------------------------------------------------------------------

local function MarkUser(name, version, onGuild)
  local key = ns.Names.Key(name)
  local known = users[key]
  local changed = not known or (version and known.v ~= version)
  users[key] = { name = name, v = version or (known and known.v), at = ns.Now(),
    guildAt = onGuild and GetTime() or (known and known.guildAt) }
  if changed then ns.Fire("USERS") end
end

-- Addon version of a member who used Guild this session: "0.3.0", "dev", or "" for a Guild too
-- old to send its version; nil when not seen
function Sync.UserVersion(name)
  local user = name and users[ns.Names.Key(name)]
  if not user then return nil end
  return user.v or ""
end

local function SendHello(ask)
  if Send("HI", { q = ask or nil }) then lastHello = GetTime() end
end

-- "I use Guild" to the guild now (tests)
function Sync.SendHello()
  SendHello()
end

-- Someone logged in and asks who else uses Guild: answer once, after a random delay (a crowd of
-- Guild users mustn't answer at the same moment; one answer covers several askers in a row)
local function OnHello(data)
  if not data.q then return end
  AfterGuild(ns.GuildKey(), 0.25 + math.random() * 2, function()
    if GetTime() - lastHello < 5 then return end
    SendHello(false)
  end)
end

local PROFILE_HANDLERS = { PROF = OnProfessions, STAT = OnStats, FAM = OnFamily, CD = OnCooldowns, GEAR = OnGear }
local GUILD_HANDLERS = { SUM = OnSummary, BANK = OnBank, JOIN = OnJoined, HI = OnHello, BL = OnBlacklist, EVR = OnClaim }

local function RefreshOwnProfile()
  ns.SafeCall(ns.TradeSkill.ScanSkills)
  ns.SafeCall(ns.GameStats.UpdateOwnIfOlder, 3)
end

local function OnProfileRequest(_, sender)
  local member = ns.Roster.Find(sender)
  if not member or not ns.Settings().share then return end
  local now = GetTime()
  if now - (profileReplies[member.key] or -math.huge) < 15 then return end
  profileReplies[member.key] = now
  RefreshOwnProfile()
  local me, target = ns.Names.Key(ns.PlayerName()), ns.Names.ToServer(member.fullName)
  SendMember(me, target)
  SendStats(me, target)
  SendGear(me, target)
  SendCooldowns(me, target)
  SendFamily(me, target)
end

local function AskForProfiles()
  if Sync.Waiting() >= MAX_OFFERS or ns.ChatLockdown() then return end
  local guild = ns.GuildData()
  if not guild then return end
  local now, me = GetTime(), ns.Names.Key(ns.PlayerName())
  local asked = 0
  for _, member in ipairs(ns.Roster.Online()) do
    local peer = member.key ~= me and ProfilePeer(member, now)
    local record = guild.members[member.key]
    local gear = type(guild.gear) == "table" and guild.gear[member.key]
    local stale = now - (profilesSeen[member.key] or -math.huge) >= 180
    local previous = profileRequests[member.key]
    -- Roster presence alone cannot tell whether the recipient can receive addon whispers.
    -- Require new guild traffic before trying again, even if a whisper's failure went unreported.
    if peer and (stale or not record or not record.stats or not gear)
      and (not previous or (now >= previous.nextAt and peer.guildAt > previous.guildAt)) then
      profileRequests[member.key] = { nextAt = now + (previous and 90 or 15), guildAt = peer.guildAt }
      Send("PULL", {}, nil, ns.Names.ToServer(member.fullName))
      asked = asked + 1
      if asked == 4 then break end
    end
  end
end

function Sync.LastSyncAt()
  local guild = ns.GuildData()
  local at = guild and guild.lastSyncAt
  return type(at) == "number" and at or nil
end

-- CHAT_MSG_ADDON: prefix, text, channel, sender
function Sync.OnAddonMessage(prefix, text, channel, sender)
  if ns.AnySecret(prefix, text, channel, sender) then return end
  if prefix ~= Proto.PREFIX or not Proto.IsPart(text) then return end
  local direct = channel == "WHISPER"
  if channel ~= "GUILD" and not (direct and ns.Roster.IsMember(sender)) then return end
  if ns.Names.Same(sender, ns.PlayerName()) then return end
  local now = ns.Now()
  local payload, sequence = Proto.AddPart(assembler, sender, text, GetTime(), not direct and NextSequence() or nil)
  if not payload or not Proto.Allow(limiter, sender, GetTime()) then return end
  local envelope, err = Proto.Decode(payload)
  if not envelope then
    if err == "newer" and not warnedNewer then
      warnedNewer = true
      ns.Print(ns.L.SYNC_NEWER)
    end
    return
  end
  local name = ns.Names.Normalize(sender)
  local profile = PROFILE_HANDLERS[envelope.t]
  local ownProfile = profile and ns.Names.Same(name, envelope.d.m)
  local handler
  if direct then
    handler = envelope.t == "PULL" and OnProfileRequest or ownProfile and profile
    if not handler then return end
  else
    handler = profile or GUILD_HANDLERS[envelope.t]
  end
  -- what the handlers fire while this is set redraws the open tab once a second, not per message (UI/Main.lua)
  Sync.receiving = true
  ns.SafeCall(MarkUser, name, envelope.v, not direct and handler ~= nil)
  if envelope.t ~= "SUM" and envelope.t ~= "BANK" then Debug("received %s from %s", tostring(envelope.t), name) end
  if handler and ns.SafeCall(handler, envelope.d, name, sequence) then
    if ownProfile and envelope.t == "PROF" and type(envelope.d.p) == "table" and next(envelope.d.p) then
      profilesSeen[ns.Names.Key(name)] = GetTime()
    end
    if envelope.t ~= "HI" and envelope.t ~= "EVR" and envelope.t ~= "PULL" then
      local guild = ns.GuildData()
      if guild then guild.lastSyncAt = now end
    end
  end
  Sync.receiving = false
end

local function ContinueSync(guildKey)
  AfterGuild(guildKey, 180 + math.random() * 120, function()
    RefreshOwnProfile()
    if Sync.Waiting() < MAX_OFFERS then Sync.SendSummary() end
    ContinueSync(guildKey)
  end)
end

local function RetryProfiles(guildKey, delay)
  AfterGuild(guildKey, delay, function()
    AskForProfiles()
    RetryProfiles(guildKey, 20)
  end)
end

local function StartGuildSync()
  if not started or ns.Stress.on then return end
  local guildKey = ns.GuildKey()
  if activeGuild and activeGuild ~= guildKey then
    guildSession = guildSession + 1
    activeGuild, lastHello = nil, -math.huge
    assembler, blacklistWaiting, blacklistGuild, users = Proto.NewAssembler(), {}, nil, {}
    digestCache = {}
    seen, seenStats, seenFamilies, seenCooldowns, seenGear, seenTalents = {}, {}, {}, {}, {}, {}
    profilesSeen, profileRequests, profileReplies = {}, {}, {}
    ns.Fire("USERS")
  end
  if not guildKey or activeGuild == guildKey or not ns.Roster.IsMember(ns.PlayerName()) then return end
  activeGuild = guildKey
  -- Retry after startup and keep comparing digests at a low rate for guilds larger than one offer.
  for _, seconds in ipairs({ 15, 45, 100 }) do
    AfterGuild(guildKey, seconds + math.random() * 3, function()
      if seconds == 15 then SendHello(true) end
      RefreshOwnProfile()
      Sync.SendSummary()
    end)
  end
  ContinueSync(guildKey)
  RetryProfiles(guildKey, 3 + math.random() * 2)

  MarkUser(ns.PlayerName(), ns.Version())
  SendHello(true)
  Sync.SendSummary()

  -- The roster and guild key can arrive after login, when the original skill scan had nowhere to write.
  ns.SafeCall(ns.TradeSkill.ScanSkills)
  ns.SafeCall(ns.GameCooldowns.Read)
  local changed = UpdateOwnFamily()
  local me = ns.Names.Key(ns.PlayerName())
  SendMember(me)
  SendFamily(me)
  for _, key in ipairs(changed) do
    if key ~= me then SendFamily(key) end
  end
end

ns.On("ROSTER_SCAN", StartGuildSync)
ns.On("GUILD", StartGuildSync)
ns.On("ROSTER", function()
  for key, user in pairs(users) do
    if user.guildAt then
      local member = ns.Roster.Find(key)
      if not member or not member.online then
        user.guildAt, profileRequests[key] = nil, nil
      end
    end
  end
end)

function Sync.Start()
  started = true
  StartGuildSync()
end
