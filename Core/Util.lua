local _, ns = ...

-- Helpers shared by every file, the game event dispatcher and internal callbacks.

-- Secret values (protected game data) can't be compared or used as table keys, so treat them as missing.
function ns.IsReadable(value)
  return not issecretvalue or not issecretvalue(value)
end

-- Whether value is a readable whole number between min and max.
function ns.IsInteger(value, min, max)
  return ns.IsReadable(value)
    and type(value) == "number"
    and value >= min
    and value <= max
    and value == math.floor(value)
end

-- Whether a list holds at most maxCount whole numbers from 1 to max, sorted without duplicates.
function ns.IsIDList(list, max, maxCount)
  if type(list) ~= "table" then
    return false
  end
  local count = 0
  for _ in pairs(list) do
    count = count + 1
  end
  if count > maxCount or count ~= #list then
    return false
  end
  for index, id in ipairs(list) do
    if not ns.IsInteger(id, 1, max) or id <= (list[index - 1] or 0) then
      return false
    end
  end
  return true
end

function ns.HideTooltip(owner)
  if GameTooltip:IsOwned(owner) then
    GameTooltip:Hide()
  end
end

function ns.Print(text)
  print(("|cffffd200Guild:|r %s"):format(text))
end

-- Game events

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

-- Handlers for the same event run in the order they were registered, which is the TOC load order.
function ns.RegisterEvent(event, handler)
  if not eventHandlers[event] then
    eventHandlers[event] = {}
    eventFrame:RegisterEvent(event)
  end
  table.insert(eventHandlers[event], handler)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  for _, handler in ipairs(eventHandlers[event]) do
    handler(...)
  end
end)

-- Internal callbacks: game modules fire them, pages listen. Names in use:
--   Loaded                   saved data is ready
--   RosterChanged            the guild context or its member list changed
--   DataChanged(name, guid)  a synced record changed (Game/Sync.lua)
--   ProfessionsChanged       recipe names, icons or our own recipe list changed

local callbacks = {}

function ns.On(name, handler)
  callbacks[name] = callbacks[name] or {}
  table.insert(callbacks[name], handler)
end

function ns.Fire(name, ...)
  for _, handler in ipairs(callbacks[name] or {}) do
    handler(...)
  end
end
