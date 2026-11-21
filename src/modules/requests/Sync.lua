local _, Guild = ...

local emptyRoster = {}

function Guild.GetProfessionContext()
  local guild = Guild.Score.guild
  if guild and guild.id == Guild.Score.GuildID() then
    return guild.id, guild.player, guild.members
  end
  return nil, nil, emptyRoster
end

Guild.SendGuildMessage = Guild.Sync.Send
