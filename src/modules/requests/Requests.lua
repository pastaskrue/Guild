local _, Guild = ...

local MAX_REQUESTS = 12
local MAX_RECIPE_ID = 2147483647
local SYNC_INTERVAL = 45

local activeGuild, activePlayer, records
local nextQuery, nextReply, replyAt, needsSync, queriesLeft

local function getContext()
  local guildID, player, roster = Guild.GetProfessionContext()
  if guildID ~= activeGuild or player ~= activePlayer then
    activeGuild, activePlayer = guildID, player
    nextQuery, nextReply, replyAt, needsSync, queriesLeft = 0, 0, nil, false, 2
    records = nil
    if guildID and player then
      local db = _G.GuildDB
      db.craftRequests = db.craftRequests or {}
      local key = tostring(guildID)
      db.craftRequests[key] = db.craftRequests[key] or {}
      records = db.craftRequests[key]
      needsSync = true
    end
  end
  return roster
end

local function sendOwn()
  if not records or not activePlayer then
    return false
  end
  local record = records[activePlayer]
  return not record or Guild.SendGuildMessage(("4S;%d;%s"):format(record.revision, table.concat(record.ids, ",")))
end

function Guild.PollCraftRequests()
  local roster = getContext()
  if not records or not activePlayer or not roster[activePlayer] then
    return
  end

  local now = GetTime()
  if (needsSync or (replyAt and now >= replyAt)) and sendOwn() then
    needsSync, replyAt = false, nil
  end
  if queriesLeft > 0 and now >= nextQuery and Guild.SendGuildMessage("4Q") then
    nextQuery = now + SYNC_INTERVAL
    queriesLeft = queriesLeft - 1
  end
end

function Guild.OpenCraftRequests()
  getContext()
  queriesLeft = math.max(queriesLeft or 0, 1)
  Guild.PollCraftRequests()
end

function Guild.ReceiveCraftRequests(message, sender)
  local roster = getContext()
  if not records or not roster[sender] or sender == activePlayer then
    return
  end

  if message == "4Q" then
    local now = GetTime()
    if activePlayer and records[activePlayer] and now >= nextReply then
      nextReply = now + SYNC_INTERVAL
      replyAt = now + math.random(1, 5)
      C_Timer.After(5, Guild.PollCraftRequests)
    end
    return
  end

  local revisionText, payload = message:match("^4S;(%d+);([%d,]*)$")
  local revision = tonumber(revisionText)
  if not revision or revision < 1 or revision > GetServerTime() + 60 or not payload then
    return
  end
  local previous = records[sender]
  if previous and previous.revision >= revision then
    return
  end

  local ids = {}
  for value in payload:gmatch("%d+") do
    local id = tonumber(value)
    if not id or id <= (ids[#ids] or 0) or id > MAX_RECIPE_ID or #ids >= MAX_REQUESTS then
      return
    end
    ids[#ids + 1] = id
  end
  if table.concat(ids, ",") ~= payload then
    return
  end
  records[sender] = { revision = revision, ids = ids }
end

function Guild.SetCraftRequest(recipeID, enabled)
  getContext()
  if not records or not activePlayer or recipeID < 1 or recipeID > MAX_RECIPE_ID then
    return false
  end

  local previous = records[activePlayer]
  local ids, exists = {}, false
  for _, id in ipairs(previous and previous.ids or {}) do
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
    if #ids >= MAX_REQUESTS then
      return false
    end
    ids[#ids + 1] = recipeID
    table.sort(ids)
  end

  local revision = math.max(GetServerTime(), previous and previous.revision + 1 or 0)
  records[activePlayer] = { revision = revision, ids = ids }
  needsSync = not sendOwn()
  return true
end

local function canSupply(materials)
  local slots, counts = {}, {}
  for _, material in ipairs(materials) do
    if not material.alternative then
      slots[#slots + 1] = {}
    end
    local slot = slots[#slots]
    if not slot then
      return false
    end
    local key = material.itemID or -(material.currencyID or 0)
    if counts[key] == nil then
      counts[key] = Guild.GetReagentCount(material)
    end
    slot[#slot + 1] = { key = key, quantity = material.quantity }
  end

  table.sort(slots, function(a, b)
    return #a < #b
  end)
  local function fill(index)
    local slot = slots[index]
    if not slot then
      return true
    end

    for _, option in ipairs(slot) do
      local available = counts[option.key]
      if available >= option.quantity then
        counts[option.key] = available - option.quantity
        if fill(index + 1) then
          return true
        end
        counts[option.key] = available
      end
    end
    return false
  end
  return fill(1)
end

local function getStatus(recipeID)
  if not Guild.IsRecipeLearned(recipeID) then
    return "unavailable"
  end
  local materials = Guild.GetRecipeMaterials(recipeID)
  return materials and canSupply(materials) and "complete" or "available"
end

function Guild.GetCraftRequests()
  local roster = getContext()
  local mine, others, statusByRecipe = {}, {}, {}
  for guid, record in pairs(records or {}) do
    local member = roster[guid]
    if member then
      for _, recipeID in ipairs(record.ids) do
        local name = Guild.GetCraftRequestRecipeName(recipeID)
        if guid == activePlayer then
          mine[#mine + 1] = { id = recipeID, name = name }
        else
          local status = statusByRecipe[recipeID] or getStatus(recipeID)
          statusByRecipe[recipeID] = status
          others[#others + 1] = { id = recipeID, name = name, crafterStatus = status, requester = member }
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
  return mine, others, #mine < MAX_REQUESTS
end
