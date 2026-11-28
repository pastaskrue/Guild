-- Runs the unit tests outside the game: `luajit tests/run.lua` from the repository root.
-- The tested files load into one shared namespace, the way the game loads an addon.

-- Stand-ins for the little game API the tested files touch while loading.
CreateFrame = function()
  return {
    RegisterEvent = function() end,
    SetScript = function() end,
  }
end
GameTooltip = {}

local ns = {}
local function load(path)
  assert(loadfile(path))("Guild", ns)
end
load("Core/Util.lua")
load("Core/Codec.lua")
load("Core/Store.lua")

local passed, failed = 0, 0

local function describe(value)
  if type(value) == "string" then
    return ("%q"):format(value)
  end
  return tostring(value)
end

-- Deep comparison for expected tables.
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

local t = {}

function t.equal(actual, expected, what)
  if not same(actual, expected) then
    error(("%s: expected %s, got %s"):format(what or "value", describe(expected), describe(actual)), 2)
  end
end

function t.test(name, run)
  local ok, problem = pcall(run)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print(("FAIL  %s\n      %s"):format(name, problem))
  end
end

for _, file in ipairs({ "tests/codec.lua", "tests/util.lua", "tests/store.lua" }) do
  assert(loadfile(file))(ns, t)
end

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
