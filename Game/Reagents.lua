local addonName, ns = ...

-- What a recipe needs, what you carry, and (with Auctionator) what it costs. A material is
--   { itemID or currencyID, quantity, alternative }
-- where alternative means "or this instead of the material before it".
local Reagents = {}
ns.Reagents = Reagents

local MAX_ID = ns.Professions.MAX_ID
local SELLER_SHARE = 0.95 -- what the seller keeps after the auction house's cut

local function positiveInteger(value)
  return ns.IsInteger(value, 1, MAX_ID)
end

local function getReagentQuantity(slot, reagent)
  for _, option in ipairs(slot.variableQuantities or {}) do
    if option.reagent.itemID == reagent.itemID and option.reagent.currencyID == reagent.currencyID then
      return option.quantity
    end
  end
  return slot.quantityRequired
end

-- The recipe's materials, or nil when the game can't describe them.
function Reagents.Get(recipeID)
  local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
  if not ns.IsReadable(schematic) or not schematic or (schematic.recipeID and schematic.recipeID ~= recipeID) then
    return
  end
  local slots = schematic.reagentSlotSchematics
  if not ns.IsReadable(slots) or not slots then
    return
  end

  local materials, totals = {}, {}
  for _, slot in ipairs(slots) do
    if slot.required ~= false and ((slot.quantityRequired or 0) > 0 or #(slot.variableQuantities or {}) > 0) then
      local first = #materials + 1
      for _, reagent in ipairs(slot.reagents or {}) do
        local itemID = positiveInteger(reagent.itemID) and reagent.itemID or nil
        local currencyID = positiveInteger(reagent.currencyID) and reagent.currencyID or nil
        local quantity = getReagentQuantity(slot, reagent)
        if (itemID or currencyID) and positiveInteger(quantity) then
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

      -- Fold repeated single-choice slots of the same reagent into one line.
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

function Reagents.GetRequirements(recipeID)
  local requirements = C_TradeSkillUI.GetRecipeRequirements(recipeID)
  if not ns.IsReadable(requirements) or not requirements then
    return
  end
  local names = {}
  for _, requirement in ipairs(requirements) do
    local name = requirement.name
    if ns.IsReadable(name) and name and name ~= "" then
      names[#names + 1] = name
    end
  end
  if #names > 0 then
    return table.concat(names, ", ")
  end
end

function Reagents.Count(material)
  if material.itemID then
    return C_Item.GetItemCount(material.itemID) or 0
  end
  if material.currencyID then
    local currency = C_CurrencyInfo.GetCurrencyInfo(material.currencyID)
    return currency and currency.quantity or 0
  end
  return 0
end

-- Whether your bags cover every slot. Slots with alternatives are tried in turn, fewest choices
-- first, so one reagent isn't counted twice.
function Reagents.HaveAll(materials)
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
      counts[key] = Reagents.Count(material)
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

-- One line for the material lists and tooltips: "owned/needed  [or ]Name", plus its icon.
function Reagents.Describe(material)
  local name, icon
  if material.itemID then
    name = C_Item.GetItemNameByID(material.itemID)
    icon = ns.Professions.GetItemIcon(material.itemID)
    if not name or not icon then
      ns.Professions.LoadItem(material.itemID)
    end
  elseif material.currencyID then
    local info = C_CurrencyInfo.GetCurrencyInfo(material.currencyID)
    if info then
      name, icon = info.name, info.iconFileID
    end
  end

  local owned = Reagents.Count(material)
  local countColor = owned >= material.quantity and "|cff9fdf85" or "|cffe0d8cc"
  local prefix = material.alternative and "or " or ""
  local text = ("%s%d/%d|r  %s%s"):format(countColor, owned, material.quantity, prefix, name or "Unknown material")
  return text, icon or ns.Professions.MISSING_ICON
end

-- Prices (Auctionator, optional)

local function getAuctionator()
  local auctionator = rawget(_G, "Auctionator")
  local api = auctionator and auctionator.API and auctionator.API.v1
  if api and type(api.GetAuctionPriceByItemID) == "function" then
    return api
  end
end

local function getPrice(lookup, itemID)
  if type(lookup) ~= "function" then
    return
  end
  local ok, price = pcall(lookup, addonName, itemID)
  if ok and type(price) == "number" and price >= 0 and price < math.huge then
    return price
  end
end

-- Cost in copper of the cheapest priced choice for every slot (vendor price before auction price),
-- or nil when Auctionator is missing or a slot has no price.
function Reagents.GetCost(materials)
  local api = getAuctionator()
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
      local price = getPrice(api.GetVendorPriceByItemID, itemID) or getPrice(api.GetAuctionPriceByItemID, itemID)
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

-- What selling the crafted items earns after the auction house cut, minus the cost.
function Reagents.GetProfit(recipeID, cost)
  local api = getAuctionator()
  if not api or cost == nil then
    return
  end
  local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
  if not ns.IsReadable(schematic) or not schematic then
    return
  end
  local itemID, count = schematic.outputItemID, schematic.quantityMin
  if not positiveInteger(itemID) or not positiveInteger(count) then
    return
  end
  local price = getPrice(api.GetAuctionPriceByItemID, itemID)
  if price and price > 0 then
    return math.floor(price * count * SELLER_SHARE - cost)
  end
end

function Reagents.FormatCoins(copper)
  return copper == 0 and "0" or C_CurrencyInfo.GetCoinTextureString(math.abs(copper), 12)
end
