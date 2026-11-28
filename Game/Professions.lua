local _, ns = ...

-- Which recipes guild members can craft. Your own recipes are read when you open a profession
-- window (and when you learn one) and shared; other members' arrive from their Guild.
-- Synced as "recipes": { [scope] = { base = parent profession, ids = { sorted recipe IDs } } }, where
-- a scope is a profession's skill line and base its parent profession.
local Professions = {}
ns.Professions = Professions

Professions.MAX_ID = 2147483647
Professions.MISSING_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local MAX_ID = Professions.MAX_ID
local MAX_SKILL_LINE = 1000000
local MAX_SCOPES = 16
local MAX_RECIPES = 1024 -- per scope

-- Fallback names for the skills in Game/Skills.lua, when the game doesn't give one.
local SKILL_NAMES = {}
for _, skill in ipairs(ns.Skills.LIST) do
  SKILL_NAMES[skill.id] = skill.name
end

local tradeOpen = false
local scanTimer
local missingSince = {} -- scope -> when its profession was first found missing
local professionNames, recipeDetails, requestedSpells, requestedItems = {}, {}, {}, {}

local function positiveInteger(value, max)
  return ns.IsInteger(value, 1, max)
end

local function refresh()
  ns.Fire("ProfessionsChanged")
end

-- Our own recipes

local function ownScopes()
  local guild = ns.Roster.Get()
  local record = guild and ns.Sync.Get("recipes", guild.player)
  return record and record.data or {}
end

local function sameIDs(a, b)
  if #a ~= #b then
    return false
  end
  for index, id in ipairs(a) do
    if b[index] ~= id then
      return false
    end
  end
  return true
end

-- Store (and share) our recipe list for one skill line; an empty list removes it.
local function storeOwn(scope, base, ids)
  if not ns.Roster.Get() then
    return
  end
  local scopes = ownScopes()
  local previous = scopes[scope]
  if not previous and #ids == 0 then
    return
  end
  if previous and previous.base == base and sameIDs(previous.ids, ids) then
    return
  end

  local data = {}
  for key, value in pairs(scopes) do
    data[key] = value
  end
  data[scope] = #ids > 0 and { base = base, ids = ids } or nil
  ns.Sync.SetOwn("recipes", data)
  refresh()
end

-- Clear a list once its profession is really gone. Skill data can be incomplete during login, so the
-- profession has to stay missing for at least five seconds.
local function forgetUnlearned()
  local trade = C_TradeSkillUI
  if not GetProfessions or not trade.IsRecipeProfessionLearned or InCombatLockdown() then
    return
  end

  local known = {}
  -- GetProfessions returns nil for empty slots, so walk it with pairs.
  for _, index in pairs({ GetProfessions() }) do
    local _, _, _, _, _, _, skillLine = GetProfessionInfo(index)
    if not positiveInteger(skillLine, MAX_SKILL_LINE) then
      return
    end
    known[skillLine] = true
  end

  local now = GetTime()
  for scope, snapshot in pairs(ownScopes()) do
    local gone = SKILL_NAMES[snapshot.base]
      and #snapshot.ids > 0
      and not known[snapshot.base]
      and trade.IsRecipeProfessionLearned(snapshot.ids[1]) == false
    if gone then
      missingSince[scope] = missingSince[scope] or now
      if now - missingSince[scope] >= 5 then
        storeOwn(scope, snapshot.base, {})
      end
    else
      missingSince[scope] = nil
    end
  end
end

-- Runs on every refresh.
function Professions.Update()
  forgetUnlearned()
end

-- Scanning the open profession window

-- Blizzard's own Professions table (Blizzard_Professions loads on demand), not this module.
local function blizzardProfessions()
  return rawget(_G, "Professions")
end

local function recipeListIsFiltered(trade)
  local search = trade.GetRecipeItemNameFilter()
  local blizzard = blizzardProfessions()
  return not ns.IsReadable(search)
    or (search and search ~= "")
    or not trade.GetShowLearned()
    or (trade.GetOnlyShowMakeableRecipes and trade.GetOnlyShowMakeableRecipes())
    or (trade.GetOnlyShowSkillUpRecipes and trade.GetOnlyShowSkillUpRecipes())
    or (trade.GetOnlyShowFirstCraftRecipes and trade.GetOnlyShowFirstCraftRecipes())
    or (trade.AreAnyInventorySlotsFiltered and trade.AreAnyInventorySlotsFiltered())
    or (trade.AnyRecipeCategoriesFiltered and trade.AnyRecipeCategoriesFiltered())
    or (blizzard and blizzard.AreAllSourcesUnfiltered and not blizzard.AreAllSourcesUnfiltered())
end

local function isCraft(recipe)
  return recipe.learned
    and not recipe.isDummyRecipe
    and not recipe.isGatheringRecipe
    and not recipe.isRecraft
    and not recipe.isSalvageRecipe
end

local function cacheRecipeDetails(id, recipe)
  if ns.IsReadable(recipe.name) and recipe.name and recipe.name ~= "" then
    recipeDetails[id] = { name = recipe.name, icon = ns.IsReadable(recipe.icon) and recipe.icon or nil }
  end
end

local function learnRecipe(id)
  if not ns.Roster.Get() or not positiveInteger(id, MAX_ID) or InCombatLockdown() then
    return
  end
  local recipe = C_TradeSkillUI.GetRecipeInfo(id)
  if not ns.IsReadable(recipe) or not recipe or not ns.IsReadable(recipe.learned) or not isCraft(recipe) then
    return
  end

  local profession = C_TradeSkillUI.GetProfessionInfoByRecipeID(id)
  local scope = profession and profession.professionID
  if not positiveInteger(scope, MAX_SKILL_LINE) then
    return
  end
  local base = profession.parentProfessionID
  if not positiveInteger(base, MAX_SKILL_LINE) then
    base = scope
  end

  local previous = ownScopes()[scope]
  local ids = {}
  if previous then
    if #previous.ids >= MAX_RECIPES then
      return
    end
    for index, known in ipairs(previous.ids) do
      if known == id then
        return
      end
      ids[index] = known
    end
  end
  ids[#ids + 1] = id
  table.sort(ids)
  cacheRecipeDetails(id, recipe)
  storeOwn(scope, base, ids)
end

local function scan()
  scanTimer = nil
  if not ns.Roster.Get() or not tradeOpen or InCombatLockdown() then
    return
  end

  local trade = C_TradeSkillUI
  local blizzard = blizzardProfessions()
  if
    (trade.IsTradeSkillReady and not trade.IsTradeSkillReady())
    or trade.IsNPCCrafting()
    or trade.IsRuneforging()
    or (blizzard and blizzard.IsViewingExternalCraftingList and blizzard.IsViewingExternalCraftingList())
  then
    return
  end

  local base = trade.GetBaseProfessionInfo()
  local child = trade.GetChildProfessionInfo()
  local rootID = base and base.professionID
  if not positiveInteger(rootID, MAX_SKILL_LINE) and child then
    rootID = child.parentProfessionID or child.professionID
  end
  if not positiveInteger(rootID, MAX_SKILL_LINE) then
    return
  end
  local childID = child and child.professionID
  local scope = positiveInteger(childID, MAX_SKILL_LINE) and childID or rootID
  local listRecipes = trade.GetAllRecipeIDs or trade.GetFilteredRecipeIDs
  if not listRecipes or (not trade.GetAllRecipeIDs and recipeListIsFiltered(trade)) then
    return
  end

  local recipeIDs = listRecipes()
  if not ns.IsReadable(recipeIDs) or not recipeIDs or #recipeIDs == 0 then
    return
  end
  local ids, seen = {}, {}
  for _, id in ipairs(recipeIDs) do
    if not positiveInteger(id, MAX_ID) then
      return
    end
    if scope == rootID or trade.IsRecipeInSkillLine(id, scope) then
      local recipe = trade.GetRecipeInfo(id)
      if not ns.IsReadable(recipe) or not recipe or not ns.IsReadable(recipe.learned) then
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
  if #ids > MAX_RECIPES then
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

ns.RegisterEvent("TRADE_SKILL_SHOW", function()
  tradeOpen = true
  queueScan()
end)
ns.RegisterEvent("TRADE_SKILL_CLOSE", function()
  tradeOpen = false
end)
ns.RegisterEvent("TRADE_SKILL_LIST_UPDATE", queueScan)
ns.RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED", queueScan)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", queueScan)
ns.RegisterEvent("NEW_RECIPE_LEARNED", function(recipeID)
  learnRecipe(recipeID)
  queueScan()
end)
ns.RegisterEvent("SPELL_DATA_LOAD_RESULT", function(spellID, success)
  if success and requestedSpells[spellID] and not recipeDetails[spellID] then
    refresh()
  end
end)

local function validate(data)
  local scopes = 0
  for scope, snapshot in pairs(data) do
    scopes = scopes + 1
    if scopes > MAX_SCOPES or not positiveInteger(scope, MAX_SKILL_LINE) or type(snapshot) ~= "table" then
      return false
    end
    if not positiveInteger(snapshot.base, MAX_SKILL_LINE) or not ns.IsIDList(snapshot.ids, MAX_ID, MAX_RECIPES) then
      return false
    end
  end
  return true
end

ns.Sync.Register("recipes", { validate = validate, debounce = 5 })

-- Names, icons and links

local function getProfessionName(id)
  if not professionNames[id] then
    local name = C_TradeSkillUI.GetTradeSkillDisplayName(id)
    professionNames[id] = ns.IsReadable(name) and name and name ~= "" and name
      or SKILL_NAMES[id]
      or ("Profession %d"):format(id)
  end
  return professionNames[id]
end

local function getRecipeDetails(id)
  if not recipeDetails[id] then
    local info = C_Spell.GetSpellInfo(id)
    if ns.IsReadable(info) and info and ns.IsReadable(info.name) and info.name and info.name ~= "" then
      recipeDetails[id] = { name = info.name, icon = ns.IsReadable(info.iconID) and info.iconID or nil }
    elseif not requestedSpells[id] and C_Spell.DoesSpellExist(id) then
      requestedSpells[id] = true
      C_Spell.RequestLoadSpellData(id)
    end
  end
  return recipeDetails[id]
end

function Professions.GetRecipeName(recipeID)
  local details = getRecipeDetails(recipeID)
  return details and details.name or ("Recipe #%d"):format(recipeID)
end

function Professions.GetRecipeOutputItemID(recipeID)
  local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
  local itemID = schematic and schematic.outputItemID
  if positiveInteger(itemID, MAX_ID) then
    return itemID
  end
end

-- Item data loads lazily; the page refreshes once it arrives.
function Professions.LoadItem(itemID)
  if not requestedItems[itemID] and C_Item.DoesItemExistByID(itemID) then
    requestedItems[itemID] = true
    Item:CreateFromItemID(itemID):ContinueOnItemLoad(refresh)
  end
end

function Professions.GetItemIcon(itemID)
  local _, _, _, _, instantIcon = C_Item.GetItemInfoInstant(itemID)
  local icon = instantIcon or C_Item.GetItemIconByID(itemID)
  if icon and icon ~= 0 then
    return icon
  end
end

function Professions.GetRecipeIcon(recipe)
  local itemID = recipe.id and Professions.GetRecipeOutputItemID(recipe.id)
  if itemID then
    local icon = Professions.GetItemIcon(itemID)
    if icon then
      return icon
    end
    Professions.LoadItem(itemID)
  end
  return recipe.icon or Professions.MISSING_ICON
end

-- Calls back with the crafted item's link, falling back to the recipe's spell link or its name.
function Professions.WithRecipeLink(recipe, callback)
  local itemID = Professions.GetRecipeOutputItemID(recipe.id)
  local item = itemID and Item:CreateFromItemID(itemID)
  local link = item and item:GetItemLink()
  if link then
    callback(link)
  elseif not item then
    callback(C_Spell.GetSpellLink(recipe.id) or ("[%s]"):format(recipe.name))
  else
    local finished = false
    local function finish()
      if not finished then
        finished = true
        callback(item:GetItemLink() or C_Spell.GetSpellLink(recipe.id) or ("[%s]"):format(recipe.name))
      end
    end
    item:ContinueOnItemLoad(finish)
    C_Timer.After(3, finish)
  end
end

function Professions.IsRecipeLearned(recipeID)
  local recipe = C_TradeSkillUI.GetRecipeInfo(recipeID)
  if ns.IsReadable(recipe) and recipe and ns.IsReadable(recipe.learned) and recipe.learned then
    return isCraft(recipe)
  end

  local trade = C_TradeSkillUI
  if trade.IsRecipeProfessionLearned and trade.IsRecipeProfessionLearned(recipeID) == false then
    return false
  end
  for _, snapshot in pairs(ownScopes()) do
    for _, id in ipairs(snapshot.ids) do
      if id == recipeID then
        return true
      end
    end
  end
  return false
end

-- Every known recipe, grouped by profession:
--   { [base] = { id, name, recipes = { [recipeID] = { id, name, icon, crafters = { [guid] = crafter } } } } }
function Professions.GetCatalog()
  local groups = {}
  for id in pairs(SKILL_NAMES) do
    groups[id] = { id = id, name = getProfessionName(id), recipes = {} }
  end

  local guild = ns.Roster.Get()
  if not guild then
    return groups
  end

  for guid, record in ns.Sync.Records("recipes") do
    local member = guild.members[guid]
    if member or guid == guild.player then
      local crafter = {
        guid = guid,
        name = member and member.name or UnitName("player"),
        class = member and member.class or select(2, UnitClass("player")),
        online = guid == guild.player or member.online,
      }
      for _, snapshot in pairs(record.data) do
        local base = snapshot.base
        groups[base] = groups[base] or { id = base, name = getProfessionName(base), recipes = {} }
        local recipes = groups[base].recipes
        for _, id in ipairs(snapshot.ids) do
          if not recipes[id] then
            local details = getRecipeDetails(id)
            recipes[id] = {
              id = id,
              name = details and details.name or ("Recipe #%d"):format(id),
              icon = details and details.icon,
              crafters = {},
            }
          end
          recipes[id].crafters[guid] = crafter
        end
      end
    end
  end
  return groups
end
