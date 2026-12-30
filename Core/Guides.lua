-- Raid briefings and their private, account-wide overrides.
local _, ns = ...

local Guides = { raids = {}, MIN_INTERVAL = 3, MAX_INTERVAL = 15, DEFAULT_INTERVAL = 5,
  MAX_WARNINGS = 24, MAX_WARNING_BYTES = 240 }
ns.Guides = Guides

function Guides.RegisterRaid(raid)
  for _, boss in ipairs(raid.bosses) do boss.id = raid.key .. "/" .. boss.key end
  Guides.raids[#Guides.raids + 1] = raid
end

local function Preferences(settings, create)
  if type(settings.guides) ~= "table" then
    if not create then return nil end
    settings.guides = {}
  end
  return settings.guides
end

local function Interval(value)
  value = tonumber(value)
  if not value or value ~= value then return Guides.DEFAULT_INTERVAL end
  return math.max(Guides.MIN_INTERVAL, math.min(Guides.MAX_INTERVAL, math.floor(value)))
end

function Guides.Interval(settings)
  local preferences = Preferences(settings)
  return Interval(preferences and preferences.interval)
end

function Guides.SetInterval(settings, seconds)
  Preferences(settings, true).interval = Interval(seconds)
end

local function WarningError(line)
  if #line > Guides.MAX_WARNING_BYTES then return "length" end
  -- Chat escape codes and control characters are unsafe to send or paste as literal warnings.
  if line:find("[%c|]") then return "format" end
end

function Guides.Warnings(settings, boss)
  local preferences = Preferences(settings)
  local custom = preferences and preferences.warnings
  local warnings = type(custom) == "table" and custom[boss.id]
  if type(warnings) ~= "table" or #warnings == 0 or #warnings > Guides.MAX_WARNINGS then return boss.warnings end
  for i = 1, #warnings do
    local line = warnings[i]
    if type(line) ~= "string" or not line:find("%S") or WarningError(line) then return boss.warnings end
  end
  return warnings
end

function Guides.Save(settings, boss, text)
  if type(text) ~= "string" then return nil, "empty" end
  local warnings, number = {}, 0
  for raw in (text .. "\n"):gmatch("(.-)\n") do
    number = number + 1
    local line = raw:match("^%s*(.-)%s*$")
    if line ~= "" then
      if #warnings == Guides.MAX_WARNINGS then return nil, "count", number end
      local err = WarningError(line)
      if err then return nil, err, number end
      warnings[#warnings + 1] = line
    end
  end
  if #warnings == 0 then return nil, "empty" end
  local preferences = Preferences(settings, true)
  if type(preferences.warnings) ~= "table" then preferences.warnings = {} end
  preferences.warnings[boss.id] = warnings
  return warnings
end

function Guides.Reset(settings, boss)
  local preferences = Preferences(settings)
  if preferences and type(preferences.warnings) == "table" then preferences.warnings[boss.id] = nil end
end
