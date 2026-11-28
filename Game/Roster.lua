local _, ns = ...

-- The player's guild and its members, shared by every module. A guild context looks like
--   { id, player, name, members = { [guid] = member }, names = { [name] = guid }, size, online }
-- and is replaced with a new table whenever the guild or the character changes. A member is
--   { guid, name, fullName, class, level, rank, rankIndex, zone, note, officerNote, online, status,
--     mobile, lastOnline }
-- where status is "afk", "dnd" or nil and lastOnline is a server time (now for members online).
local Roster = {}
ns.Roster = Roster

local context

local function getGuildID()
  if not IsInGuild() then
    return
  end
  local id = C_Club.GetGuildClubId()
  if ns.IsReadable(id) and id and id ~= 0 then
    return id
  end
end

-- The current guild context, or nil when the player isn't in that guild (any more).
function Roster.Get()
  if context and context.id == getGuildID() then
    return context
  end
end

local function resolve()
  local id = getGuildID()
  local guid = UnitGUID("player")
  if not ns.IsReadable(guid) then
    guid = context and context.player
  end
  if context and context.id == id and context.player == guid then
    return context
  end

  context = nil
  if id and guid then
    context = { id = id, player = guid, members = {}, names = {}, size = 0, online = 0 }
    context.lastRosterRequest = -math.huge
  end
  return context
end

local STATUS = { [1] = "afk", [2] = "dnd" }

local function readable(value)
  if ns.IsReadable(value) then
    return value
  end
end

-- Offline members report how long ago they were online in years, months, days and hours.
local function lastOnline(index, online, now)
  if online then
    return now
  end
  local years, months, days, hours = GetGuildRosterLastOnline(index)
  if not ns.IsInteger(years, 0, 100) then
    return
  end
  return now - ((years * 365 + (months or 0) * 30 + (days or 0)) * 24 + (hours or 0)) * 3600
end

local function readMember(index, realm, now)
  local rosterName, rank, rankIndex, level, _, zone, note, officerNote, online, status, class, _, _, mobile, _, _, guid =
    GetGuildRosterInfo(index)
  local name = ns.IsReadable(rosterName) and rosterName and rosterName:match("^[^-]+")
  if not name or not ns.IsReadable(guid) or not guid then
    return
  end

  local fullName = rosterName:gsub("%-+$", "")
  online = readable(online) or false
  return {
    guid = guid,
    name = name,
    fullName = fullName,
    realmName = fullName ~= name and fullName or realm and realm ~= "" and name .. "-" .. realm or nil,
    class = readable(class),
    level = readable(level),
    rank = readable(rank),
    rankIndex = readable(rankIndex),
    zone = readable(zone),
    note = readable(note),
    officerNote = readable(officerNote),
    online = online,
    status = STATUS[readable(status)],
    mobile = readable(mobile) or false,
    lastOnline = lastOnline(index, online, now),
  }
end

-- The roster API leaves out race and professions; the club API has the race ID as member.race and
-- the two main professions as member.professions = { [skillLineID] = rank }.
local function readClubInfo(guild, members)
  for _, memberID in ipairs(C_Club.GetClubMembers(guild.id) or {}) do
    local info = C_Club.GetMemberInfo(guild.id, memberID)
    local member = info and ns.IsReadable(info.guid) and members[info.guid]
    if member then
      member.race = ns.IsInteger(info.race, 1, 1000) and info.race or nil
      member.professions = {}
      for slot = 1, 2 do
        local id, rank = info["profession" .. slot .. "ID"], info["profession" .. slot .. "Rank"]
        if ns.IsInteger(id, 1, 1000000) and ns.IsInteger(rank, 0, 1000) then
          member.professions[id] = rank
        end
      end
    end
  end
end

-- names maps lowercase "name-realm", and the short "name" when only one member has it, to a GUID.
local function readRoster(guild)
  local realm = GetNormalizedRealmName()
  local total = GetNumGuildMembers()
  local now = GetServerTime()
  local members, names, online = {}, {}, 0

  for index = 1, total do
    local member = readMember(index, realm, now)
    if member then
      local guid = member.guid
      members[guid] = member
      if member.online then
        online = online + 1
      end
      if member.realmName then
        names[member.realmName:lower()] = guid
      end
      local shortName = member.name:lower()
      if names[shortName] == nil then
        names[shortName] = guid
      else
        names[shortName] = false
      end
    end
  end

  -- A roster we're not in yet is incomplete; keep the previous one.
  if members[guild.player] then
    readClubInfo(guild, members)
    guild.members, guild.names, guild.size, guild.online = members, names, total, online
    guild.name = readable(GetGuildInfo("player"))
    ns.Fire("RosterChanged")
  end
end

-- Runs on every refresh. Re-reads the roster when it changed (or we're still missing from it) and
-- asks the server for a fresh roster every 60 seconds, or every 30 while we're missing.
-- Returns the guild context and whether the roster changed.
function Roster.Update(rosterChanged)
  local previous = context
  local guild = resolve()
  if not guild then
    if previous then
      ns.Fire("RosterChanged")
    end
    return
  end

  rosterChanged = rosterChanged or guild ~= previous
  if rosterChanged or not guild.members[guild.player] then
    readRoster(guild)
  end

  local now = GetTime()
  local interval = guild.members[guild.player] and 60 or 30
  if now - guild.lastRosterRequest >= interval then
    guild.lastRosterRequest = now
    C_GuildInfo.GuildRoster()
  end
  return guild, rosterChanged
end

-- The member a name refers to: "Name", "Name-Realm" or a chat sender.
function Roster.FindByName(guild, name)
  local guid = type(name) == "string" and guild.names[(name:lower():gsub("%-+$", ""))]
  return guid and guild.members[guid]
end

-- Alts point to their main in a note: "Alt of Name", "Name's alt", "Twink: Name", "Main: Name".
local MAIN_PATTERNS = {
  "[Aa]lt of ([^%s,;]+)",
  "([^%s,;]+)'s [Aa]lt",
  "[Tt]wink[%s:]+([^%s,;]+)",
  "[Tt]wink von ([^%s,;]+)",
  "[Mm]ain[:%s]+([^%s,;]+)",
}

function Roster.FindMain(guild, member)
  for _, note in ipairs({ member.note or "", member.officerNote or "" }) do
    for _, pattern in ipairs(MAIN_PATTERNS) do
      local main = Roster.FindByName(guild, note:match(pattern))
      if main and main ~= member then
        return main
      end
    end
  end
end
