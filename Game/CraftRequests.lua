local _, ns = ...

-- Craft requests: every player can ask the guild for up to 12 recipes.
-- Synced as "requests": { sorted recipe IDs }.
local CraftRequests = {}
ns.CraftRequests = CraftRequests

CraftRequests.MAX = 12

local Professions, Reagents = ns.Professions, ns.Reagents

local function ownRequests()
  local guild = ns.Roster.Get()
  local record = guild and ns.Sync.Get("requests", guild.player)
  return record and record.data or {}
end

-- Adds or removes one of our requests. Returns true when the list changed.
function CraftRequests.Set(recipeID, enabled)
  if not ns.Roster.Get() or not ns.IsInteger(recipeID, 1, Professions.MAX_ID) then
    return false
  end

  local ids, exists = {}, false
  for _, id in ipairs(ownRequests()) do
    if id == recipeID then
      exists = true
    else
      ids[#ids + 1] = id
    end
  end
  if exists == enabled then
    return false
  end
  if enabled then
    if #ids >= CraftRequests.MAX then
      return false
    end
    ids[#ids + 1] = recipeID
    table.sort(ids)
  end

  ns.Sync.SetOwn("requests", ids)
  return true
end

-- Whether we could fill a request: "unavailable" (recipe not learned), "available" (materials
-- missing) or "complete" (our bags cover it).
local function getStatus(recipeID)
  if not Professions.IsRecipeLearned(recipeID) then
    return "unavailable"
  end
  local materials = Reagents.Get(recipeID)
  return materials and Reagents.HaveAll(materials) and "complete" or "available"
end

-- Our requests, everyone else's (sorted by recipe, then requester) and whether we may add one.
function CraftRequests.GetAll()
  local mine, others, statusByRecipe = {}, {}, {}
  local guild = ns.Roster.Get()
  if not guild then
    return mine, others, false
  end

  for guid, record in ns.Sync.Records("requests") do
    local member = guild.members[guid]
    if member then
      for _, recipeID in ipairs(record.data) do
        local name = Professions.GetRecipeName(recipeID)
        if guid == guild.player then
          mine[#mine + 1] = { id = recipeID, name = name }
        else
          statusByRecipe[recipeID] = statusByRecipe[recipeID] or getStatus(recipeID)
          others[#others + 1] = { id = recipeID, name = name, crafterStatus = statusByRecipe[recipeID], requester = member }
        end
      end
    end
  end

  table.sort(others, function(a, b)
    if a.name ~= b.name then
      return a.name < b.name
    end
    return a.requester.fullName < b.requester.fullName
  end)
  return mine, others, #mine < CraftRequests.MAX
end

local function validate(data)
  return ns.IsIDList(data, Professions.MAX_ID, CraftRequests.MAX)
end

ns.Sync.Register("requests", { validate = validate, debounce = 2 })
