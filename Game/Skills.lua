local _, ns = ...

-- Skill levels in professions, secondary skills and the rogue's Lockpicking and Poisons. Your own are
-- read from the game's skill list and shared; for members without the addon the guild roster still
-- tells their two main professions (Game/Roster.lua).
-- Synced as "skills": { [skillLineID] = { rank, max } }.
local Skills = {}
ns.Skills = Skills

Skills.LOCKPICKING = 633
Skills.POISONS = 40

-- Every skill the Professions tab lists, in its order.
Skills.LIST = {
  { id = 171, name = "Alchemy", icon = "Interface\\Icons\\Trade_Alchemy" },
  { id = 164, name = "Blacksmithing", icon = "Interface\\Icons\\Trade_BlackSmithing" },
  { id = 333, name = "Enchanting", icon = "Interface\\Icons\\Trade_Engraving" },
  { id = 202, name = "Engineering", icon = "Interface\\Icons\\Trade_Engineering" },
  { id = 182, name = "Herbalism", icon = "Interface\\Icons\\Spell_Nature_NatureTouchGrow" },
  { id = 165, name = "Leatherworking", icon = "Interface\\Icons\\INV_Misc_ArmorKit_17" },
  { id = 186, name = "Mining", icon = "Interface\\Icons\\Trade_Mining" },
  { id = 393, name = "Skinning", icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
  { id = 197, name = "Tailoring", icon = "Interface\\Icons\\Trade_Tailoring" },
  { id = 185, name = "Cooking", icon = "Interface\\Icons\\INV_Misc_Food_15" },
  { id = 129, name = "First Aid", icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice" },
  { id = 356, name = "Fishing", icon = "Interface\\Icons\\Trade_Fishing" },
  { id = Skills.LOCKPICKING, name = "Lockpicking", icon = "Interface\\Icons\\Spell_Nature_MoonKey" },
  { id = Skills.POISONS, name = "Poisons", icon = "Interface\\Icons\\Trade_BrewPoison" },
}

local MAX_RANK = 1000
local MAX_SKILL_LINE = 1000000

function Skills.ReadOwn()
  local skills = {}
  for _, skill in ipairs(Skills.LIST) do
    local info = C_SkillInfo.GetSkillLineInfoByID(skill.id)
    if ns.IsReadable(info) and info and ns.IsInteger(info.rank, 1, MAX_RANK) and ns.IsInteger(info.maxRank, 1, MAX_RANK) then
      skills[skill.id] = { rank = info.rank, max = info.maxRank }
    end
  end
  return skills
end

-- Runs on every refresh.
function Skills.Update()
  ns.Sync.SetOwn("skills", Skills.ReadOwn())
end

-- A member's skills as { [skillLineID] = { rank, max, shared } }: what they shared themselves, or else
-- their two main professions from the guild roster (no maximum known, shared = false).
function Skills.ForMember(member)
  local record = ns.Sync.Get("skills", member.guid)
  if record then
    local skills = {}
    for id, skill in pairs(record.data) do
      skills[id] = { rank = skill.rank, max = skill.max, shared = true, rev = record.rev }
    end
    return skills
  end
  local skills = {}
  for id, rank in pairs(member.professions or {}) do
    skills[id] = { rank = rank, shared = false }
  end
  return skills
end

local function validate(data)
  local entries = 0
  for id, skill in pairs(data) do
    entries = entries + 1
    if entries > 32 or not ns.IsInteger(id, 1, MAX_SKILL_LINE) or type(skill) ~= "table" then
      return false
    end
    if not ns.IsInteger(skill.rank, 0, MAX_RANK) or not ns.IsInteger(skill.max, 1, MAX_RANK) then
      return false
    end
  end
  return true
end

ns.Sync.Register("skills", { validate = validate, debounce = 10 })
