local _, ns = ...

-- Equipped gear. Yours is read when it changes and shared; a guildmate's is read when you target
-- them and they're close enough to inspect. Synced as "gear":
--   { slots = { [slot] = { id, level, quality, enchant } }, average }
-- where enchant is the enchantment ID (0 for none) and average the mean item level.
local Gear = {}
ns.Gear = Gear

-- Inventory slots in paper doll order, without shirt and tabard.
Gear.SLOTS = {
  { id = 1, name = "Head" },
  { id = 2, name = "Neck" },
  { id = 3, name = "Shoulders" },
  { id = 15, name = "Back" },
  { id = 5, name = "Chest" },
  { id = 9, name = "Wrists" },
  { id = 10, name = "Hands" },
  { id = 6, name = "Waist" },
  { id = 7, name = "Legs" },
  { id = 8, name = "Feet" },
  { id = 11, name = "Finger" },
  { id = 12, name = "Finger" },
  { id = 13, name = "Trinket" },
  { id = 14, name = "Trinket" },
  { id = 16, name = "Main hand" },
  { id = 17, name = "Off hand" },
  { id = 18, name = "Ranged" },
}
-- Slots that are usually enchanted, for the "without enchantment" count.
Gear.ENCHANTABLE = { [1] = true, [3] = true, [5] = true, [7] = true, [8] = true, [9] = true, [10] = true, [15] = true, [16] = true }

local INSPECT_AGAIN_AFTER = 600
local MAX_ID = 2147483647

local inspecting
local lastInspected = {}

-- Reads a unit's equipped items; nil while item data is still loading.
local function readUnit(unit)
  local slots, total, counted = {}, 0, 0
  for _, slot in ipairs(Gear.SLOTS) do
    local link = GetInventoryItemLink(unit, slot.id)
    if link and ns.IsReadable(link) then
      local id, enchant = link:match("item:(%d+):(%d*)")
      local level = C_Item.GetDetailedItemLevelInfo(link)
      local quality = C_Item.GetItemQualityByID(link)
      if not level or not quality then
        return
      end
      slots[slot.id] = { id = tonumber(id), level = level, quality = quality, enchant = tonumber(enchant) or 0 }
      total, counted = total + level, counted + 1
    end
  end
  return { slots = slots, average = counted > 0 and math.floor(total / counted * 10 + 0.5) / 10 or 0 }
end

function Gear.Update()
  local gear = ns.Roster.Get() and readUnit("player")
  if gear then
    ns.Sync.SetOwn("gear", gear)
  end
end

local function inspect(unit)
  local guild = ns.Roster.Get()
  local guid = UnitGUID(unit)
  if inspecting or InCombatLockdown() or not guild or not ns.IsReadable(guid) or not guild.members[guid] then
    return
  end
  if guid == guild.player or ns.Sync.IsAddonUser(guid) or GetTime() - (lastInspected[guid] or -math.huge) < INSPECT_AGAIN_AFTER then
    return
  end
  -- Leave Blizzard's inspect window alone.
  if (InspectFrame and InspectFrame:IsShown()) or not CanInspect(unit) then
    return
  end
  inspecting, lastInspected[guid] = guid, GetTime()
  NotifyInspect(unit)
  C_Timer.After(5, function()
    if inspecting == guid then
      inspecting = nil
    end
  end)
end

ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
  inspect("target")
end)
ns.RegisterEvent("INSPECT_READY", function(guid)
  if guid ~= inspecting then
    return
  end
  inspecting = nil
  local gear = UnitGUID("target") == guid and readUnit("target")
  if not (InspectFrame and InspectFrame:IsShown()) then
    ClearInspectPlayer()
  end
  if gear then
    ns.Sync.SetRead("gear", guid, gear)
  end
end)
ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function()
  C_Timer.After(1, Gear.Update)
end)

local function validate(data)
  if type(data.slots) ~= "table" or type(data.average) ~= "number" or data.average < 0 or data.average > 1000 then
    return false
  end
  local slots = 0
  for slot, item in pairs(data.slots) do
    slots = slots + 1
    if slots > 19 or not ns.IsInteger(slot, 1, 19) or type(item) ~= "table" then
      return false
    end
    if not ns.IsInteger(item.id, 1, MAX_ID) or not ns.IsInteger(item.level, 0, 1000) then
      return false
    end
    if not ns.IsInteger(item.quality, 0, 8) or not ns.IsInteger(item.enchant, 0, MAX_ID) then
      return false
    end
  end
  return true
end

ns.Sync.Register("gear", { validate = validate, debounce = 10 })

-- The first average item level seen of a member in a month; "this month" counts from there.
ns.On("DataChanged", function(name, guid)
  local guild = ns.Roster.Get()
  local record = name == "gear" and guild and ns.Sync.Get("gear", guid)
  if not record then
    return
  end
  local member = ns.Store.GetGuild(guild.id).members[guid]
  local month = date("%Y-%m", GetServerTime())
  if not member.gearMonth or member.gearMonth.key ~= month then
    member.gearMonth = { key = month, average = record.data.average }
  end
end)

-- How much a member's average item level rose this month, or nil.
function Gear.GainedThisMonth(guild, guid)
  local record = ns.Sync.Get("gear", guid)
  local baseline = ns.Store.GetGuild(guild.id).members[guid].gearMonth
  if record and baseline and baseline.key == date("%Y-%m", GetServerTime()) then
    return record.data.average - baseline.average
  end
end

-- A member's gear record, or nil.
function Gear.Get(guid)
  local record = ns.Sync.Get("gear", guid)
  return record and record.data, record
end

function Gear.MissingEnchants(gear)
  local missing = 0
  for slot in pairs(Gear.ENCHANTABLE) do
    local item = gear.slots[slot]
    if item and item.enchant == 0 then
      missing = missing + 1
    end
  end
  return missing
end
