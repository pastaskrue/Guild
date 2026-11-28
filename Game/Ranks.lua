local _, ns = ...

-- Guild ranks and what each may do. Rank order 1 is the guild master; only the guild master can
-- change permissions, and never those of rank 1.
local Ranks = {}
ns.Ranks = Ranks

-- The permissions in display order, by the game's flag number (14 is no longer used).
Ranks.PERMISSIONS = {
  { flag = 1, text = "Listen to guild chat" },
  { flag = 2, text = "Speak in guild chat" },
  { flag = 3, text = "Listen to officer chat" },
  { flag = 4, text = "Speak in officer chat" },
  { flag = 5, text = "Promote" },
  { flag = 6, text = "Demote" },
  { flag = 7, text = "Invite members" },
  { flag = 8, text = "Remove members" },
  { flag = 9, text = "Set message of the day" },
  { flag = 10, text = "Edit public notes" },
  { flag = 11, text = "View officer notes" },
  { flag = 12, text = "Edit officer notes" },
  { flag = 13, text = "Edit guild info" },
  { flag = 15, text = "Repair from the guild bank" },
  { flag = 16, text = "Withdraw gold" },
  { flag = 17, text = "Create guild events" },
  { flag = 18, text = "Requires an authenticator" },
  { flag = 19, text = "Edit bank tabs" },
  { flag = 20, text = "Remove guild events" },
  { flag = 21, text = "Recruitment" },
}

-- Every rank as { order, name, members } with the member count from the roster.
function Ranks.GetAll(guild)
  local counts = {}
  for _, member in pairs(guild and guild.members or {}) do
    if member.rankIndex then
      counts[member.rankIndex + 1] = (counts[member.rankIndex + 1] or 0) + 1
    end
  end
  local ranks = {}
  for order = 1, GuildControlGetNumRanks() do
    ranks[order] = { order = order, name = GuildControlGetRankName(order) or "", members = counts[order] or 0 }
  end
  return ranks
end

-- { [flag] = true/false } for one rank.
function Ranks.GetPermissions(order)
  return C_GuildInfo.GuildControlGetRankFlags(order) or {}
end

function Ranks.CanEdit(order)
  return IsGuildLeader() and order > 1
end

function Ranks.SetPermission(order, flag, enabled)
  if not Ranks.CanEdit(order) then
    return
  end
  GuildControlSetRank(order)
  GuildControlSetRankFlag(flag, enabled)
  GuildControlSaveRank(GuildControlGetRankName(order))
end

ns.RegisterEvent("GUILD_RANKS_UPDATE", function()
  ns.Fire("RanksChanged")
end)
