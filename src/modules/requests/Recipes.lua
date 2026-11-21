local _, addon = ...

local SKILL_NAMES = {
  [129] = "First Aid",
  [164] = "Blacksmithing",
  [165] = "Leatherworking",
  [171] = "Alchemy",
  [182] = "Herbalism",
  [185] = "Cooking",
  [186] = "Mining",
  [197] = "Tailoring",
  [202] = "Engineering",
  [333] = "Enchanting",
  [356] = "Fishing",
  [393] = "Skinning",
}

local MAX_RECIPE_ID = 2147483647
local MAX_PARTS = 64
local IDS_PER_PART = 16
local SEND_INTERVAL = 0.8
local REQUEST_COOLDOWN = 45
local PART_TIMEOUT = 180

local activeGuild, activePlayer, roster, snapshots
local outgoing, incoming, missing = {}, {}, {}
local sendTimer, replyTimer, scanTimer
local nextRequest, requestsLeft, nextReply = 0, 0, 0
local tradeOpen = false
local labels, recipeDetails = {}, {}
local requestedSpells = {}

local function readable(value)
  return not issecretvalue or not issecretvalue(value)
end

local function positiveInteger(value, limit)
  return readable(value) and type(value) == "number" and value >= 1 and value <= limit and value == math.floor(value)
end

local function changed()
  if addon.RefreshProfessions then
    addon.RefreshProfessions()
  end
end

local function updateContext()
  local guild, player, members = addon.GetProfessionContext()
  roster = members
  if guild == activeGuild and player == activePlayer then
    return
  end

  activeGuild, activePlayer = guild, player
  outgoing, incoming, missing = {}, {}, {}
  if sendTimer then
    sendTimer:Cancel()
  end
  if replyTimer then
    replyTimer:Cancel()
  end
  sendTimer, replyTimer = nil, nil
  nextRequest, requestsLeft, nextReply = 0, 2, 0
  snapshots = nil
  if guild and player then
    local db = _G.GuildDB
    db.professions = db.professions or {}
    local key = tostring(guild)
    db.professions[key] = db.professions[key] or {}
    snapshots = db.professions[key]
    snapshots[player] = snapshots[player] or {}
  end
end

local function sendNext()
  sendTimer = nil
  updateContext()
  local scope, job = next(outgoing)
  if not scope or not job or not snapshots then
    return
  end

  local first = (job.part - 1) * IDS_PER_PART + 1
  local last = math.min(first + IDS_PER_PART - 1, #job.ids)
  local payload = table.concat(job.ids, ",", first, last)
  local message = ("3S;%d;%d;%d;%d;%d;%s"):format(scope, job.base, job.revision, job.part, job.parts, payload)
  if addon.SendGuildMessage(message) then
    job.part = job.part + 1
    if job.part > job.parts then
      outgoing[scope] = nil
    end
  end
  if next(outgoing) then
    sendTimer = C_Timer.NewTimer(SEND_INTERVAL, sendNext)
  end
end

local function enqueue(scope, snapshot)
  local queued = outgoing[scope]
  if queued and queued.revision == snapshot.revision then
    return
  end

  outgoing[scope] = {
    base = snapshot.base,
    revision = snapshot.revision,
    ids = snapshot.ids,
    part = 1,
    parts = math.max(1, math.ceil(#snapshot.ids / IDS_PER_PART)),
  }
  if not sendTimer then
    sendTimer = C_Timer.NewTimer(SEND_INTERVAL, sendNext)
  end
end

local function announce()
  replyTimer = nil
  updateContext()
  if not snapshots then
    return
  end
  for scope, snapshot in pairs(snapshots[activePlayer]) do
    enqueue(scope, snapshot)
  end
end

local function storeOwn(scope, base, ids)
  local previous = snapshots[activePlayer][scope]
  if not previous and #ids == 0 then
    return
  end
  if previous and previous.base == base and #previous.ids == #ids then
    local same = true
    for i, id in ipairs(ids) do
      if previous.ids[i] ~= id then
        same = false
        break
      end
    end
    if same then
      return
    end
  end

  local revision = math.max(GetServerTime(), previous and previous.revision + 1 or 0)
  local snapshot = { base = base, revision = revision, ids = ids }
  snapshots[activePlayer][scope] = snapshot
  enqueue(scope, snapshot)
  changed()
end

function addon.ReceiveProfessions(message, sender)
  updateContext()
  if not snapshots or not roster[sender] then
    return
  end

  local now = GetTime()
  if message == "3Q" then
    if not replyTimer and now >= nextReply and next(snapshots[activePlayer]) then
      nextReply = now + 25
      replyTimer = C_Timer.NewTimer(math.random(10, 55) / 10, announce)
    end
    return
  end

  local scope, base, revision, part, parts, payload = message:match("^3S;(%d+);(%d+);(%d+);(%d+);(%d+);([%d,]*)$")
  if not payload then
    return
  end

  scope, base, revision, part, parts =
    tonumber(scope), tonumber(base), tonumber(revision), tonumber(part), tonumber(parts)
  if not (scope and base and revision and part and parts) then
    return
  end

  if
    not positiveInteger(scope, 1000000)
    or not positiveInteger(base, 1000000)
    or not positiveInteger(revision, GetServerTime() + 60)
    or not positiveInteger(parts, MAX_PARTS)
    or not positiveInteger(part, parts)
  then
    return
  end

  local previous = snapshots[sender] and snapshots[sender][scope]
  if previous and revision <= previous.revision then
    return
  end

  local ids = {}
  for id in payload:gmatch("%d+") do
    id = tonumber(id)
    if not positiveInteger(id, MAX_RECIPE_ID) or id <= (ids[#ids] or 0) then
      return
    end
    ids[#ids + 1] = id
  end
  if
    #ids > IDS_PER_PART
    or (part < parts and #ids ~= IDS_PER_PART)
    or (parts > 1 and #ids == 0)
    or table.concat(ids, ",") ~= payload
  then
    return
  end

  incoming[sender] = incoming[sender] or {}
  local job = incoming[sender][scope]
  if job and now < job.deadline and revision < job.revision then
    return
  end
  if not job or now >= job.deadline or revision > job.revision then
    job = { base = base, revision = revision, parts = parts, received = 0, chunks = {}, deadline = now + PART_TIMEOUT }
    incoming[sender][scope] = job
  end
  if job.base ~= base or job.parts ~= parts or job.chunks[part] then
    return
  end
  job.chunks[part] = ids
  job.received = job.received + 1
  if job.received ~= parts then
    return
  end

  incoming[sender][scope] = nil
  local complete = {}
  for _, chunk in ipairs(job.chunks) do
    for _, id in ipairs(chunk) do
      if id <= (complete[#complete] or 0) then
        return
      end
      complete[#complete + 1] = id
    end
  end
  snapshots[sender] = snapshots[sender] or {}
  snapshots[sender][scope] = { base = base, revision = revision, ids = complete }
  changed()
end

local function forgetUnlearned()
  -- Skill data can be incomplete during login. Confirm before clearing published recipes.
  if not GetProfessions or not GetProfessionInfo or InCombatLockdown() then
    return
  end
  local trade = C_TradeSkillUI
  if not trade.IsRecipeProfessionLearned then
    return
  end

  local slots, known = { GetProfessions() }, {}
  for _, index in pairs(slots) do
    local _, _, _, _, _, _, skillLine = GetProfessionInfo(index)
    if not positiveInteger(skillLine, 1000000) then
      return
    end
    known[skillLine] = true
  end

  local now = GetTime()
  for scope, snapshot in pairs(snapshots[activePlayer]) do
    if
      SKILL_NAMES[snapshot.base]
      and #snapshot.ids > 0
      and not known[snapshot.base]
      and trade.IsRecipeProfessionLearned(snapshot.ids[1]) == false
    then
      missing[scope] = missing[scope] or now
      if now - missing[scope] >= 5 then
        storeOwn(scope, snapshot.base, {})
      end
    else
      missing[scope] = nil
    end
  end
end

function addon.PollProfessions()
  updateContext()
  if not snapshots or not roster[activePlayer] then
    return
  end
  local now = GetTime()
  for guid, pending in pairs(incoming) do
    for scope, job in pairs(pending) do
      if not roster[guid] or now >= job.deadline then
        pending[scope] = nil
      end
    end
    if not next(pending) then
      incoming[guid] = nil
    end
  end

  forgetUnlearned()
  if now >= nextRequest and requestsLeft > 0 and addon.SendGuildMessage("3Q") then
    nextRequest = now + REQUEST_COOLDOWN
    requestsLeft = requestsLeft - 1
    if requestsLeft == 1 then
      announce()
    end
  end
end

function addon.OpenProfessions()
  requestsLeft = math.max(requestsLeft, 1)
  addon.PollProfessions()
  changed()
end

local function recipeListIsFiltered(trade)
  local search = trade.GetRecipeItemNameFilter()
  return not readable(search)
    or (search and search ~= "")
    or not trade.GetShowLearned()
    or (trade.GetOnlyShowMakeableRecipes and trade.GetOnlyShowMakeableRecipes())
    or (trade.GetOnlyShowSkillUpRecipes and trade.GetOnlyShowSkillUpRecipes())
    or (trade.GetOnlyShowFirstCraftRecipes and trade.GetOnlyShowFirstCraftRecipes())
    or (trade.AreAnyInventorySlotsFiltered and trade.AreAnyInventorySlotsFiltered())
    or (trade.AnyRecipeCategoriesFiltered and trade.AnyRecipeCategoriesFiltered())
    or (Professions and Professions.AreAllSourcesUnfiltered and not Professions.AreAllSourcesUnfiltered())
end

local function isCraft(recipe)
  return recipe.learned
    and not recipe.isDummyRecipe
    and not recipe.isGatheringRecipe
    and not recipe.isRecraft
    and not recipe.isSalvageRecipe
end

local function cacheRecipeDetails(id, recipe)
  if readable(recipe.name) and recipe.name and recipe.name ~= "" then
    recipeDetails[id] = { name = recipe.name, icon = readable(recipe.icon) and recipe.icon or nil }
  end
end

local function learnRecipe(id)
  updateContext()
  if not snapshots or not positiveInteger(id, MAX_RECIPE_ID) or InCombatLockdown() then
    return
  end
  local recipe = C_TradeSkillUI.GetRecipeInfo(id)
  if not readable(recipe) or not recipe or not readable(recipe.learned) or not isCraft(recipe) then
    return
  end

  local profession = C_TradeSkillUI.GetProfessionInfoByRecipeID(id)
  local scope = profession and profession.professionID
  if not positiveInteger(scope, 1000000) then
    return
  end
  local base = profession.parentProfessionID
  if not positiveInteger(base, 1000000) then
    base = scope
  end
  local previous = snapshots[activePlayer][scope]
  local ids = {}
  if previous then
    if #previous.ids >= MAX_PARTS * IDS_PER_PART then
      return
    end
    for i, known in ipairs(previous.ids) do
      if known == id then
        return
      end
      ids[i] = known
    end
  end
  ids[#ids + 1] = id
  table.sort(ids)
  cacheRecipeDetails(id, recipe)
  storeOwn(scope, base, ids)
end

local function scan()
  scanTimer = nil
  updateContext()
  if not snapshots or not tradeOpen or InCombatLockdown() then
    return
  end

  local trade = C_TradeSkillUI
  if
    (trade.IsTradeSkillReady and not trade.IsTradeSkillReady())
    or trade.IsNPCCrafting()
    or trade.IsRuneforging()
    or (Professions and Professions.IsViewingExternalCraftingList and Professions.IsViewingExternalCraftingList())
  then
    return
  end

  local base = trade.GetBaseProfessionInfo()
  local child = trade.GetChildProfessionInfo()
  local rootID = base and base.professionID
  if not positiveInteger(rootID, 1000000) and child then
    rootID = child.parentProfessionID or child.professionID
  end
  if not positiveInteger(rootID, 1000000) then
    return
  end
  local childID = child and child.professionID
  local scope = positiveInteger(childID, 1000000) and childID or rootID
  local listRecipes = trade.GetAllRecipeIDs or trade.GetFilteredRecipeIDs
  if not listRecipes or (not trade.GetAllRecipeIDs and recipeListIsFiltered(trade)) then
    return
  end

  local recipeIDs = listRecipes()
  if not readable(recipeIDs) or not recipeIDs or #recipeIDs == 0 then
    return
  end
  local ids, seen = {}, {}
  for _, id in ipairs(recipeIDs) do
    if not positiveInteger(id, MAX_RECIPE_ID) then
      return
    end
    if scope == rootID or trade.IsRecipeInSkillLine(id, scope) then
      local recipe = trade.GetRecipeInfo(id)
      if not readable(recipe) or not recipe or not readable(recipe.learned) then
        return
      end
      if isCraft(recipe) then
        if not seen[id] then
          ids[#ids + 1], seen[id] = id, true
        end
        cacheRecipeDetails(id, recipe)
      end
    end
  end
  if #ids > MAX_PARTS * IDS_PER_PART then
    return
  end
  table.sort(ids)
  storeOwn(scope, rootID, ids)
end

local function queueScan()
  if not tradeOpen then
    return
  end
  if scanTimer then
    scanTimer:Cancel()
  end
  scanTimer = C_Timer.NewTimer(0.4, scan)
end

local function getProfessionName(id)
  if not labels[id] then
    local name = C_TradeSkillUI.GetTradeSkillDisplayName(id)
    labels[id] = readable(name) and name and name ~= "" and name or SKILL_NAMES[id] or ("Profession %d"):format(id)
  end
  return labels[id]
end

local function getRecipeDetails(id)
  if not recipeDetails[id] then
    local info = C_Spell.GetSpellInfo(id)
    if readable(info) and info and readable(info.name) and info.name and info.name ~= "" then
      recipeDetails[id] = { name = info.name, icon = readable(info.iconID) and info.iconID or nil }
    elseif not requestedSpells[id] and C_Spell.DoesSpellExist(id) then
      requestedSpells[id] = true
      C_Spell.RequestLoadSpellData(id)
    end
  end
  return recipeDetails[id]
end

function addon.GetRecipeOutputItemID(recipeID)
  local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
  local itemID = schematic and schematic.outputItemID
  if positiveInteger(itemID, MAX_RECIPE_ID) then
    return itemID
  end
end

local function getReagentQuantity(slot, reagent)
  for _, option in ipairs(slot.variableQuantities or {}) do
    if option.reagent.itemID == reagent.itemID and option.reagent.currencyID == reagent.currencyID then
      return option.quantity
    end
  end
  return slot.quantityRequired
end

function addon.GetRecipeMaterials(recipeID)
  local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
  if not readable(schematic) or not schematic or (schematic.recipeID and schematic.recipeID ~= recipeID) then
    return
  end

  local slots = schematic.reagentSlotSchematics
  if not readable(slots) or not slots then
    return
  end

  local materials, totals = {}, {}
  for _, slot in ipairs(slots) do
    if slot.required ~= false and ((slot.quantityRequired or 0) > 0 or #(slot.variableQuantities or {}) > 0) then
      local first = #materials + 1
      for _, reagent in ipairs(slot.reagents or {}) do
        local itemID = positiveInteger(reagent.itemID, MAX_RECIPE_ID) and reagent.itemID or nil
        local currencyID = positiveInteger(reagent.currencyID, MAX_RECIPE_ID) and reagent.currencyID or nil
        local quantity = getReagentQuantity(slot, reagent)
        if (itemID or currencyID) and positiveInteger(quantity, MAX_RECIPE_ID) then
          materials[#materials + 1] = {
            itemID = itemID,
            currencyID = currencyID,
            quantity = quantity,
            alternative = #materials >= first,
          }
        end
      end

      if #materials < first then
        return
      end
      if #materials == first then
        local material = materials[first]
        local key = material.itemID or -material.currencyID
        local total = totals[key]
        if total then
          total.quantity = total.quantity + material.quantity
          materials[first] = nil
        else
          totals[key] = material
        end
      end
    end
  end
  return materials
end

function addon.GetRecipeRequirements(recipeID)
  local requirements = C_TradeSkillUI.GetRecipeRequirements(recipeID)
  if not readable(requirements) or not requirements then
    return
  end

  local names = {}
  for _, requirement in ipairs(requirements) do
    local name = requirement.name
    if readable(name) and name and name ~= "" then
      names[#names + 1] = name
    end
  end
  if #names > 0 then
    return table.concat(names, ", ")
  end
end

local function getCachedPrice(lookup, itemID)
  if type(lookup) ~= "function" then
    return
  end

  local ok, price = pcall(lookup, "Guild", itemID)
  if ok and type(price) == "number" and price >= 0 and price < math.huge then
    return price
  end
end

local function getAuctionatorAPI()
  local auctionator = rawget(_G, "Auctionator")
  local api = auctionator and auctionator.API and auctionator.API.v1
  if api and type(api.GetAuctionPriceByItemID) == "function" then
    return api
  end
end

function addon.GetRecipeCraftCost(materials)
  local api = getAuctionatorAPI()
  if not api then
    return
  end
  if #materials == 0 then
    return 0
  end

  local total, slotCost = 0, nil
  for index, material in ipairs(materials) do
    if index > 1 and not material.alternative then
      if not slotCost then
        return
      end
      total = total + slotCost
      slotCost = nil
    end

    local itemID = material.itemID
    if itemID then
      local price = getCachedPrice(api.GetVendorPriceByItemID, itemID)
        or getCachedPrice(api.GetAuctionPriceByItemID, itemID)
      if price then
        local cost = price * material.quantity
        slotCost = slotCost and math.min(slotCost, cost) or cost
      end
    end
  end
  if slotCost then
    return math.ceil(total + slotCost)
  end
end

function addon.GetRecipeProfit(recipeID, cost)
  local api = getAuctionatorAPI()
  if not api or cost == nil then
    return
  end

  local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
  if not readable(schematic) or not schematic then
    return
  end

  local itemID, count = schematic.outputItemID, schematic.quantityMin
  if not positiveInteger(itemID, MAX_RECIPE_ID) or not positiveInteger(count, MAX_RECIPE_ID) then
    return
  end

  local price = getCachedPrice(api.GetAuctionPriceByItemID, itemID)
  if price and price > 0 then
    return math.floor(price * count * 0.95 - cost)
  end
end

function addon.GetCraftRequestRecipeName(recipeID)
  local details = getRecipeDetails(recipeID)
  return details and details.name or ("Recipe #%d"):format(recipeID)
end

function addon.IsRecipeLearned(recipeID)
  local recipe = C_TradeSkillUI.GetRecipeInfo(recipeID)
  if readable(recipe) and recipe and readable(recipe.learned) and recipe.learned then
    return isCraft(recipe)
  end

  updateContext()
  if not snapshots or not activePlayer then
    return false
  end
  local trade = C_TradeSkillUI
  if trade.IsRecipeProfessionLearned and trade.IsRecipeProfessionLearned(recipeID) == false then
    return false
  end
  for _, snapshot in pairs(snapshots[activePlayer]) do
    for _, id in ipairs(snapshot.ids) do
      if id == recipeID then
        return true
      end
    end
  end
  return false
end

function addon.GetReagentCount(material)
  if material.itemID then
    return C_Item.GetItemCount(material.itemID) or 0
  end
  if material.currencyID then
    local currency = C_CurrencyInfo.GetCurrencyInfo(material.currencyID)
    return currency and currency.quantity or 0
  end
  return 0
end

function addon.GetProfessionsCatalog()
  updateContext()
  local groups = {}
  for id in pairs(SKILL_NAMES) do
    groups[id] = { id = id, name = getProfessionName(id), recipes = {} }
  end
  for guid, records in pairs(snapshots or {}) do
    local member = roster[guid]
    if member or guid == activePlayer then
      local crafter = {
        guid = guid,
        name = member and member.name or UnitName("player"),
        class = member and member.class or select(2, UnitClass("player")),
        online = guid == activePlayer or member.online,
      }
      for _, snapshot in pairs(records) do
        local base = snapshot.base
        local group = groups[base]
        if not group then
          group = { id = base, name = getProfessionName(base), recipes = {} }
          groups[base] = group
        end
        for _, id in ipairs(snapshot.ids) do
          local recipe = group.recipes[id]
          if not recipe then
            local details = getRecipeDetails(id)
            recipe = {
              id = id,
              name = details and details.name or ("Recipe #%d"):format(id),
              icon = details and details.icon,
              crafters = {},
            }
            group.recipes[id] = recipe
          end
          recipe.crafters[guid] = crafter
        end
      end
    end
  end
  return groups
end

local events = CreateFrame("Frame")
events:RegisterEvent("TRADE_SKILL_SHOW")
events:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
events:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
events:RegisterEvent("TRADE_SKILL_CLOSE")
events:RegisterEvent("NEW_RECIPE_LEARNED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELL_DATA_LOAD_RESULT")
events:SetScript("OnEvent", function(_, event, id, success)
  if event == "TRADE_SKILL_CLOSE" then
    tradeOpen = false
  elseif event == "SPELL_DATA_LOAD_RESULT" then
    if success and requestedSpells[id] and not recipeDetails[id] then
      changed()
    end
    return
  elseif event == "TRADE_SKILL_SHOW" then
    tradeOpen = true
  elseif event == "NEW_RECIPE_LEARNED" then
    learnRecipe(id)
  end
  queueScan()
end)
