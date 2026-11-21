local addonName, addon = ...

local ROW_HEIGHT = 22
local VISIBLE_ROWS = 14
local REAGENT_HEIGHT = 32
local TOOLBAR_HEIGHT = 20
local REAGENTS_TOP = 76
local STATUS_ICONS = ("Interface\\AddOns\\%s\\assets\\icons\\"):format(addonName)
local MISSING_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local lower = strlower or string.lower

local page, catalog
local selectedProfession, selectedRecipe
local expanded, searchCollapsed = {}, {}
local crafterScope = "All"
local hideOwnRecipes = false
local refreshQueued = false
local pendingWhisper
local pendingAnnouncements = {}
local requestedItems = {}

local function hideOwnedTooltip(row)
  if GameTooltip:IsOwned(row) then
    GameTooltip:Hide()
  end
end

local function showRecipeTooltip(row)
  local recipe = row.item and row.item.recipe
  row.tooltipRecipeID = recipe and recipe.id
  if not row.tooltipRecipeID then
    hideOwnedTooltip(row)
    return
  end

  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local itemID = addon.GetRecipeOutputItemID(recipe.id)
  if itemID then
    GameTooltip:SetItemByID(itemID)
  elseif C_Spell.DoesSpellExist(recipe.id) then
    GameTooltip:SetSpellByID(recipe.id)
  else
    GameTooltip:SetText(recipe.name, NORMAL_FONT_COLOR:GetRGB())
  end
  GameTooltip:Show()
end

local function leaveRecipeRow(row)
  row.recipeHovered, row.tooltipRecipeID = nil, nil
  hideOwnedTooltip(row)
end

local function withRecipeLink(recipe, callback)
  local itemID = addon.GetRecipeOutputItemID(recipe.id)
  local item = itemID and Item:CreateFromItemID(itemID)
  local link = item and item:GetItemLink()
  if link then
    callback(link)
  elseif not item then
    callback(C_Spell.GetSpellLink(recipe.id) or ("[%s]"):format(recipe.name))
  else
    local finished = false
    local function finish()
      if finished then
        return
      end
      finished = true
      callback(item:GetItemLink() or C_Spell.GetSpellLink(recipe.id) or ("[%s]"):format(recipe.name))
    end
    item:ContinueOnItemLoad(finish)
    C_Timer.After(3, finish)
  end
end

local function whisperCrafter(crafter)
  pendingWhisper = nil
  local guildID, playerGUID, roster = addon.GetProfessionContext()
  local member = roster[crafter.guid]
  local group = catalog[selectedProfession]
  local recipe = group and group.recipes[selectedRecipe]
  if not guildID or not member or crafter.guid == playerGUID or not recipe then
    return
  end

  local request = {}
  pendingWhisper = request
  local editBox = ChatFrameUtil.GetActiveWindow()
  local previousText = editBox and editBox:GetText()
  withRecipeLink(recipe, function(link)
    if pendingWhisper ~= request then
      return
    end
    pendingWhisper = nil
    if ChatFrameUtil.GetActiveWindow() ~= editBox or (editBox and editBox:GetText() ~= previousText) then
      return
    end
    local currentGuild, _, members = addon.GetProfessionContext()
    local recipient = currentGuild == guildID and members[crafter.guid]
    if recipient then
      ChatFrameUtil.SendTellWithMessage(recipient.fullName, ("Hi! Could you craft %s for me?"):format(link))
    end
  end)
end

local function matches(name, query)
  return lower(name):find(query, 1, true) ~= nil
end

local function byName(first, second)
  local a, b = lower(first.name), lower(second.name)
  if a == b then
    return (first.id or first.guid) < (second.id or second.guid)
  end
  return a < b
end

local function visibleCrafters(recipe, playerGUID)
  local crafters = {}
  for _, crafter in pairs(recipe.crafters) do
    if (crafterScope == "All" or crafter.online) and (not hideOwnRecipes or crafter.guid ~= playerGUID) then
      crafters[#crafters + 1] = crafter
    end
  end
  table.sort(crafters, function(a, b)
    if a.online ~= b.online then
      return a.online
    end
    return byName(a, b)
  end)
  return crafters
end

local function createList(parent, topLeft, bottomRight, renderRow, onSelect, options)
  local list = CreateFrame("Frame", nil, parent)
  list:SetPoint("TOPLEFT", unpack(topLeft))
  list:SetPoint("BOTTOMRIGHT", unpack(bottomRight))
  list.rows, list.items, list.offset = {}, {}, 0
  local rowHeight = options and options.rowHeight or ROW_HEIGHT
  local textOnly = options and options.textOnly
  local maxOffset = 0

  local bar
  if options and options.scrollbar then
    bar = CreateFrame("EventFrame", nil, list, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 0)
    bar:SetHideIfUnscrollable(true)
    bar:Init(1, 1)
  end

  for i = 1, VISIBLE_ROWS do
    local row = CreateFrame(onSelect and "Button" or "Frame", nil, list)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
    row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowHeight)
    row:SetHeight(rowHeight)
    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()
    if not textOnly then
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(16, 16)
      row.icon:SetPoint("LEFT", 6, 0)
    end
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", 29, 0)
    row.text:SetPoint("RIGHT", -65, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.detail:SetPoint("RIGHT", -6, 0)
    if onSelect then
      if not textOnly then
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      end
      row:SetScript("OnClick", function(self)
        if self.item then
          onSelect(self.item)
        end
      end)
    end
    list.rows[i] = row
  end

  local function scrollTo(offset)
    local visible = math.min(VISIBLE_ROWS, math.max(0, math.floor(list:GetHeight() / rowHeight)))
    maxOffset = math.max(0, #list.items - visible)
    list.offset = math.max(0, math.min(maxOffset, math.floor(offset + 0.5)))

    if bar then
      list.updating = true
      bar:SetVisibleExtentPercentage(maxOffset > 0 and visible / #list.items or 1)
      bar:SetPanExtentPercentage(1 / math.max(1, maxOffset))
      bar:SetScrollPercentage(maxOffset > 0 and list.offset / maxOffset or 0, true)
      list.updating = false
    end

    for i, row in ipairs(list.rows) do
      local index = list.offset + i
      local item = i <= visible and list.items[index] or nil
      row.item = item
      row:SetShown(item ~= nil)
      if item then
        renderRow(row, item, index)
      end
    end
  end

  function list:SetItems(items, reset)
    self.items = items
    scrollTo(reset and 0 or self.offset)
  end

  local function wheel(_, delta)
    scrollTo(list.offset - delta * 3)
  end
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", wheel)
  list:SetScript("OnSizeChanged", function()
    scrollTo(list.offset)
  end)

  if bar then
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", wheel)
    ---@cast bar CallbackRegistryMixin
    bar:RegisterCallback("OnScroll", function(_, percentage)
      if not list.updating then
        scrollTo(percentage * maxOffset)
      end
    end, list)
  end
  return list
end

local function requestItem(itemID)
  if not requestedItems[itemID] and C_Item.DoesItemExistByID(itemID) then
    requestedItems[itemID] = true
    Item:CreateFromItemID(itemID):ContinueOnItemLoad(addon.RefreshProfessions)
  end
end

local function getItemIcon(itemID)
  local _, _, _, _, instantIcon = C_Item.GetItemInfoInstant(itemID)
  local icon = instantIcon or C_Item.GetItemIconByID(itemID)
  if icon and icon ~= 0 then
    return icon
  end
end

local function getRecipeIcon(recipe)
  local itemID = recipe.id and addon.GetRecipeOutputItemID(recipe.id)
  if itemID then
    local icon = getItemIcon(itemID)
    if icon then
      return icon
    end
    requestItem(itemID)
  end

  return recipe.icon or MISSING_ICON
end

local function showMaterialTooltip(row)
  local material = row.item
  if not material then
    return
  end

  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if material.itemID then
    GameTooltip:SetItemByID(material.itemID)
  elseif material.currencyID then
    GameTooltip:SetCurrencyByID(material.currencyID)
  end
  GameTooltip:Show()
end

local function getMaterialDisplay(material)
  local name, icon
  if material.itemID then
    local itemID = material.itemID
    name = C_Item.GetItemNameByID(itemID)
    icon = getItemIcon(itemID)
    if not name or not icon then
      requestItem(itemID)
    end
  elseif material.currencyID then
    local info = C_CurrencyInfo.GetCurrencyInfo(material.currencyID)
    if info then
      name, icon = info.name, info.iconFileID
    end
  end

  local owned = addon.GetReagentCount(material)
  local countColor = owned >= material.quantity and "|cff9fdf85" or "|cffe0d8cc"
  local prefix = material.alternative and "or " or ""
  local text = ("%s%d/%d|r  %s%s"):format(countColor, owned, material.quantity, prefix, name or "Unknown material")
  return text, icon or MISSING_ICON
end

local function renderMaterial(row, material, index)
  local text, icon = getMaterialDisplay(material)
  row.background:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.035 or 0)
  row.icon:SetTexture(icon)
  row.text:SetText(text)
  if GameTooltip:IsOwned(row) then
    showMaterialTooltip(row)
  end
end

local function renderRecipe(row, item)
  local recipe = item.recipe
  local isGroup = recipe == nil
  local selected = recipe and recipe.id and item.groupID == selectedProfession and recipe.id == selectedRecipe
  for _, texture in ipairs(row.sectionArt) do
    texture:SetShown(isGroup)
  end
  row.sectionToggle:SetShown(isGroup)
  row.background:SetShown(selected == true)

  if isGroup then
    row.sectionToggle:SetAtlas(
      item.expanded and "Professions-recipe-header-collapse" or "Professions-recipe-header-expand",
      true
    )
  end

  row.text:SetPoint("LEFT", isGroup and 9 or 21, 0)
  row.text:SetFontObject(isGroup and GameFontNormalSmall or GameFontHighlightSmall)
  row.text:SetText(item.name or (recipe and recipe.name) or "")
  row.detail:SetText(item.count)
  row.detail:SetTextColor(1, isGroup and 0.82 or 1, isGroup and 0 or 1)

  if row.recipeHovered and row.tooltipRecipeID ~= (recipe and recipe.id) then
    showRecipeTooltip(row)
  end
end

local function renderCrafter(row, item, index)
  row.background:SetColorTexture(0.81, 0.81, 0.81, index % 2 == 0 and 0.08 or 0.025)
  local color = RAID_CLASS_COLORS[item.class] or HIGHLIGHT_FONT_COLOR
  local light = item.online and 1 or 0.70
  row.text:SetTextColor(color.r * light, color.g * light, color.b * light)
  row.text:SetText(item.name)
  row.detail:SetFontObject(item.online and GameFontHighlightSmall or GameFontDisableSmall)
  row.detail:SetText(item.online and "Online" or "Offline")
  local _, playerGUID = addon.GetProfessionContext()
  row:SetEnabled(item.guid ~= playerGUID)
  local coords = CLASS_ICON_TCOORDS[item.class]
  row.icon:SetShown(coords ~= nil)
  if coords then
    row.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    row.icon:SetTexCoord(unpack(coords))
  end
end

local function makeRecipeRows(query)
  local _, playerGUID = addon.GetProfessionContext()
  local groups, rows = {}, {}
  local hasRecipes = false
  local selectedCrafters, selection
  for _, group in pairs(catalog) do
    groups[#groups + 1] = group
  end
  table.sort(groups, byName)

  for _, group in ipairs(groups) do
    local recipes = {}
    local groupMatches = matches(group.name, query)
    for _, recipe in pairs(group.recipes) do
      if groupMatches or matches(recipe.name, query) then
        local crafters = visibleCrafters(recipe, playerGUID)
        if #crafters > 0 then
          if group.id == selectedProfession and recipe.id == selectedRecipe then
            selectedCrafters, selection = crafters, recipe
          end
          recipes[#recipes + 1] = {
            groupID = group.id,
            recipe = recipe,
            name = recipe.name,
            id = recipe.id,
            count = #crafters,
          }
        end
      end
    end

    local count = #recipes
    hasRecipes = hasRecipes or count > 0
    if count > 0 then
      local open = (query == "" and expanded[group.id]) or (query ~= "" and not searchCollapsed[group.id])
      rows[#rows + 1] = { groupID = group.id, name = group.name, count = count, expanded = open }
      if open then
        table.sort(recipes, byName)
        for _, item in ipairs(recipes) do
          rows[#rows + 1] = item
        end
      end
    end
  end
  return rows, selectedCrafters, selection, hasRecipes
end

local function formatCoins(copper)
  return copper == 0 and "0" or C_CurrencyInfo.GetCoinTextureString(math.abs(copper), 12)
end

local function layoutDetails(details, materialCount)
  local height = details:GetHeight()
  if height <= REAGENTS_TOP then
    return
  end

  local hasProfit = details.profit:IsShown()
  local priceSpace = hasProfit and 33 or (details.craftCost:IsShown() and 19 or 4)
  local maxDivider = math.max(height - 68, REAGENTS_TOP + priceSpace)
  local materialSpace = math.max(1, materialCount) * REAGENT_HEIGHT
  local divider = math.min(maxDivider, math.max(height * 0.52, REAGENTS_TOP + materialSpace + priceSpace))
  details.divider:SetPoint("TOPLEFT", 0, -divider)
  details.divider:SetPoint("TOPRIGHT", 0, -divider)
  details.materials:SetPoint("BOTTOMRIGHT", details.divider, "TOPRIGHT", 0, priceSpace)
  details.craftCost:SetPoint("BOTTOMLEFT", details.divider, "TOPLEFT", 0, hasProfit and 19 or 5)
end

local function render(resetRecipes, resetDetails)
  if not page or not catalog then
    return
  end
  local query = lower(page.search:GetText():match("^%s*(.-)%s*$"))
  local rows, crafters, selection, hasRecipes = makeRecipeRows(query)
  page.recipes:SetItems(rows, resetRecipes)

  local details = page.details
  details:SetShown(selection ~= nil)
  page.empty:SetShown(selection == nil)
  if selection then
    details.recipeName:SetText(selection.name)
    details.recipeIcon:SetTexture(getRecipeIcon(selection))

    local requirements = addon.GetRecipeRequirements(selection.id)
    details.requirements:SetText(requirements and ("Requires: |cffffffff%s|r"):format(requirements) or "")

    local materials = addon.GetRecipeMaterials(selection.id)
    local cost = materials and addon.GetRecipeCraftCost(materials)
    local profit = addon.GetRecipeProfit(selection.id, cost)
    details.craftCost:SetShown(cost ~= nil)
    details.profit:SetShown(profit ~= nil)
    if cost then
      details.craftCost:SetText("To Craft: |cffffffff" .. formatCoins(cost) .. "|r")
    end
    if profit then
      local color = profit < 0 and "|cffff5050-" or "|cffffffff"
      details.profit:SetText("Profit: " .. color .. formatCoins(profit) .. "|r")
    end
    layoutDetails(details, materials and #materials or 0)
    details.materials:SetItems(materials or {}, resetDetails)
    if not materials then
      details.materialStatus:SetText("Material data unavailable.")
    else
      details.materialStatus:SetText(#materials == 0 and "No materials required." or "")
    end
    details.crafters:SetItems(crafters or {}, resetDetails)
  end
  if hasRecipes then
    page.status:SetText("")
  elseif query ~= "" or crafterScope == "Online" or hideOwnRecipes then
    page.status:SetText("No recipes match.")
  else
    page.status:SetText("Open a crafting profession to share its learned recipes.")
  end
end

function addon.RefreshProfessions()
  if not page or not page:IsVisible() or refreshQueued then
    return
  end
  refreshQueued = true
  C_Timer.After(0, function()
    refreshQueued = false
    if not page:IsVisible() then
      return
    end
    catalog = addon.GetProfessionsCatalog()
    render()
  end)
end

local function createDetails(parent, split)
  local details = CreateFrame("Frame", nil, parent)
  details:SetPoint("TOPLEFT", split, "TOPRIGHT", 10, -2)
  details:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -10, 27)

  local badge = CreateFrame("Button", nil, details, "CircularGiantItemButtonTemplate")
  badge:SetPoint("TOPLEFT", 0, -1)
  badge:EnableMouse(false)
  badge.IconBorder:SetVertexColor(0.89, 0.73, 0.46)
  badge.IconBorder:Show()
  details.recipeIcon = badge.Icon

  local name = details:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  name:SetPoint("TOPLEFT", badge, "TOPRIGHT", 8, -2)
  name:SetPoint("TOPRIGHT", details, "TOPRIGHT", 0, -2)
  name:SetWordWrap(false)
  name:SetJustifyH("LEFT")
  details.recipeName = name

  local requirements = details:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  requirements:SetPoint("TOPLEFT", badge, "TOPRIGHT", 8, -20)
  requirements:SetPoint("TOPRIGHT", details, "TOPRIGHT", 0, -20)
  requirements:SetWordWrap(true)
  requirements:SetMaxLines(2)
  requirements:SetJustifyH("LEFT")
  details.requirements = requirements

  local divider = details:CreateTexture(nil, "ARTWORK")
  divider:SetPoint("TOPLEFT", 0, -180)
  divider:SetPoint("TOPRIGHT", 0, -180)
  divider:SetHeight(1)
  divider:SetColorTexture(0.68, 0.64, 0.54, 0.4)
  details.divider = divider

  local craftCost = details:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  craftCost:SetPoint("BOTTOMLEFT", divider, "TOPLEFT", 0, 5)
  craftCost:Hide()
  details.craftCost = craftCost

  local profit = details:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  profit:SetPoint("BOTTOMLEFT", divider, "TOPLEFT", 0, 5)
  profit:Hide()
  details.profit = profit

  local materialsTitle = details:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  materialsTitle:SetPoint("TOPLEFT", 0, -62)
  materialsTitle:SetText("Reagents")
  details.materials = createList(
    details,
    { details, "TOPLEFT", 0, -REAGENTS_TOP },
    { divider, "TOPRIGHT", 0, 4 },
    renderMaterial,
    nil,
    { rowHeight = REAGENT_HEIGHT }
  )
  for _, row in ipairs(details.materials.rows) do
    row:EnableMouse(true)
    row.icon:SetSize(24, 24)
    row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    row.background:ClearAllPoints()
    row.background:SetPoint("TOPLEFT", 0, -2)
    row.background:SetPoint("BOTTOMRIGHT", 0, 2)

    local border = row:CreateTexture(nil, "OVERLAY")
    border:SetAtlas("auctionhouse-itemicon-small-border")
    border:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 2, -2)

    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", 36, 0)
    row.text:SetPoint("RIGHT", -6, 0)
    row.text:SetWordWrap(true)
    row.text:SetMaxLines(2)
    row.detail:Hide()
    row:SetScript("OnEnter", showMaterialTooltip)
    row:SetScript("OnLeave", hideOwnedTooltip)
    row:SetScript("OnHide", hideOwnedTooltip)
  end

  local materialStatus = details:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  materialStatus:SetPoint("TOPLEFT", details.materials, "TOPLEFT", 1, -4)
  details.materialStatus = materialStatus

  local crafterTitle = details:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  crafterTitle:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -8)
  crafterTitle:SetText("Crafters")
  details.crafters = createList(
    details,
    { crafterTitle, "BOTTOMLEFT", 0, -4 },
    { details, "BOTTOMRIGHT", 0, 0 },
    renderCrafter,
    whisperCrafter
  )
  for _, row in ipairs(details.crafters.rows) do
    row:SetScript("OnEnter", function(self)
      if not self:IsEnabled() or not self.item then
        return
      end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(("Whisper %s"):format(self.item.name), NORMAL_FONT_COLOR:GetRGB())
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", hideOwnedTooltip)
    row:SetScript("OnHide", hideOwnedTooltip)
  end

  details:SetScript("OnSizeChanged", function(self)
    layoutDetails(self, #self.materials.items)
  end)
  details:RegisterEvent("BAG_UPDATE_DELAYED")
  details:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
  details:SetScript("OnEvent", function(self)
    if self:IsVisible() then
      self.materials:SetItems(self.materials.items)
    end
  end)
  details:Hide()
  return details
end

local REQUEST_STATUS_LABEL = {
  unavailable = "Recipe unlearned",
  available = "Materials needed",
  complete = "Ready to craft",
}

local function announceRequest(recipe, removed)
  local guildID, playerGUID, roster = addon.GetProfessionContext()
  local player = playerGUID and roster[playerGUID]
  if not guildID or not player then
    return
  end

  local pending = {}
  pendingAnnouncements[recipe.id] = pending
  withRecipeLink(recipe, function(link)
    if pendingAnnouncements[recipe.id] ~= pending then
      return
    end
    pendingAnnouncements[recipe.id] = nil
    if guildID ~= addon.GetProfessionContext() then
      return
    end

    if not C_ChatInfo.InChatMessagingLockdown() then
      for _, stream in ipairs(C_Club.GetStreams(guildID)) do
        if stream.streamType == Enum.ClubStreamType.Other and lower(stream.name) == "requests" then
          if not C_Club.IsSubscribedToStream(guildID, stream.streamId) then
            if not removed then
              page.status:SetText("Request saved. Open Requests in guild chat, then choose Announce my request.")
              return
            end
            break
          end
          local action = removed and "removed their craft request for" or "requested a craft for"
          local message = ("%s has %s: %s"):format(player.name, action, link)
          if pcall(C_Club.SendMessage, guildID, stream.streamId, message) then
            return
          end
          break
        end
      end
    end
    local status = removed and "Request removed." or "Request saved."
    page.status:SetText(status .. " Requests chat channel unavailable.")
  end)
end

local function showRequestTooltip(tooltip, request)
  tooltip:SetText(request.name, 1, 1, 1)
  tooltip:AddLine(REQUEST_STATUS_LABEL[request.crafterStatus], NORMAL_FONT_COLOR:GetRGB())

  local materials = addon.GetRecipeMaterials(request.id)
  if not materials then
    tooltip:AddLine("Material data unavailable.", 1, 1, 1)
    return
  end

  if #materials > 0 then
    tooltip:AddLine(" ")
    tooltip:AddLine("Reagents", NORMAL_FONT_COLOR:GetRGB())
    for _, material in ipairs(materials) do
      local text = getMaterialDisplay(material)
      tooltip:AddLine(text, 1, 1, 1, true)
    end
  else
    tooltip:AddLine("No reagents required.", 1, 1, 1)
  end

  local cost = addon.GetRecipeCraftCost(materials)
  if cost then
    tooltip:AddLine("To Craft: |cffffffff" .. formatCoins(cost) .. "|r", NORMAL_FONT_COLOR:GetRGB())
  end
end

local function openRequests(button)
  addon.OpenCraftRequests()
  MenuUtil.CreateContextMenu(button, function(_, root)
    root:SetScrollMode(280)
    local mine, others, canRequest = addon.GetCraftRequests()
    local group = page.details:IsShown() and catalog and selectedProfession and catalog[selectedProfession]
    local recipe = group and selectedRecipe and group.recipes[selectedRecipe]
    local alreadyRequested = false
    for _, request in ipairs(mine) do
      if recipe and request.id == recipe.id then
        alreadyRequested = true
      end
    end

    if recipe and not alreadyRequested and canRequest then
      root:CreateButton(("Request %s"):format(recipe.name), function()
        if addon.SetCraftRequest(recipe.id, true) then
          announceRequest(recipe, false)
        end
      end)
    elseif not recipe and canRequest then
      root:CreateTitle("Select a recipe to request")
    elseif not canRequest then
      root:CreateTitle("Request limit reached")
    end

    if #mine > 0 then
      ---@diagnostic disable-next-line: missing-parameter
      local remove = root:CreateButton("Remove my request")
      ---@diagnostic disable-next-line: missing-parameter
      local announce = root:CreateButton("Announce my request")
      for _, request in ipairs(mine) do
        announce:CreateButton(request.name, function()
          announceRequest(request, false)
        end)
        remove:CreateButton(request.name, function()
          if addon.SetCraftRequest(request.id, false) then
            announceRequest(request, true)
          end
        end)
      end
    end

    root:CreateDivider()
    root:CreateTitle("Guild requests")
    if #others == 0 then
      root:CreateTitle("No open requests")
    end
    for _, request in ipairs(others) do
      local icon = ("|T%s%s.png:16:16|t"):format(STATUS_ICONS, request.crafterStatus)
      local text = ("%s %s · %s"):format(icon, request.name, request.requester.name)
      local entry = root:CreateButton(text, function()
        local link = C_Spell.GetSpellLink(request.id) or ("[%s]"):format(request.name)
        ChatFrameUtil.SendTellWithMessage(request.requester.fullName, ("Hi! I saw your request for %s."):format(link))
      end)
      entry:SetTooltip(function(tooltip)
        showRequestTooltip(tooltip, request)
      end)
    end
  end)
end

function addon.CreateProfessionsPage(parent)
  local frame = addon.Tabs.CreatePage(parent, 5)
  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 14, -8)
  title:SetText("Requests")

  local search = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
  search:SetHeight(TOOLBAR_HEIGHT)
  search:SetAutoFocus(false)
  search.Instructions:SetText("Search recipes")
  search:HookScript("OnTextChanged", function()
    searchCollapsed = {}
    render(true, true)
  end)
  search:HookScript("OnEnterPressed", function(self)
    self:ClearFocus()
  end)
  frame.search = search

  local split = CreateFrame("Frame", nil, frame)
  split:SetPoint("TOP", 40, -43)
  split:SetPoint("BOTTOM", 40, 26)
  split:SetWidth(1)
  local divider = split:CreateTexture(nil, "ARTWORK")
  divider:SetAllPoints()
  divider:SetColorTexture(0.68, 0.64, 0.54, 0.4)

  search:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -44)
  search:SetPoint("TOPRIGHT", split, "TOPLEFT", -100, -1)

  frame.recipes = createList(
    frame,
    { search, "BOTTOMLEFT", 0, -7 },
    { split, "BOTTOMLEFT", -22, 0 },
    renderRecipe,
    function(item)
      if item.recipe then
        if not item.recipe.id then
          return
        end
        selectedProfession, selectedRecipe = item.groupID, item.recipe.id
        render(false, true)
      else
        local searching = search:GetText():find("%S")
        local toggles = searching and searchCollapsed or expanded
        toggles[item.groupID] = not toggles[item.groupID]
        render()
      end
    end,
    { scrollbar = true, textOnly = true }
  )
  for _, row in ipairs(frame.recipes.rows) do
    local backing = row:CreateTexture(nil, "BACKGROUND", nil, -1)
    backing:SetPoint("TOPLEFT", 4, -4)
    backing:SetPoint("BOTTOMRIGHT", -4, 4)
    backing:SetColorTexture(0.31, 0.20, 0.10, 1)

    local left = row:CreateTexture(nil, "BACKGROUND")
    left:SetAtlas("Professions-recipe-header-left", true)
    left:SetPoint("LEFT", 0, 0)
    left:SetHeight(20)

    local right = row:CreateTexture(nil, "BACKGROUND")
    right:SetAtlas("Professions-recipe-header-right", true)
    right:SetPoint("RIGHT", 0, 0)
    right:SetHeight(20)

    local middle = row:CreateTexture(nil, "BACKGROUND")
    middle:SetAtlas("Professions-recipe-header-middle")
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    row.sectionArt = { backing, left, middle, right }

    local toggle = row:CreateTexture(nil, "ARTWORK")
    toggle:SetPoint("RIGHT", -9, 0)
    toggle:SetVertexColor(1, 0.85, 0.16)
    row.sectionToggle = toggle

    row.detail:SetPoint("RIGHT", -27, 0)
    row.background:ClearAllPoints()
    row.background:SetPoint("TOPLEFT", 4, -1)
    row.background:SetPoint("BOTTOMRIGHT", -5, 1)
    row.background:SetColorTexture(0.78, 0.61, 0.29, 0.27)

    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(row.background)
    hover:SetColorTexture(1, 0.86, 0.61, 0.10)
    row:SetHighlightTexture(hover)

    row:SetScript("OnEnter", function(self)
      self.recipeHovered = true
      showRecipeTooltip(self)
    end)
    row:SetScript("OnLeave", leaveRecipeRow)
    row:SetScript("OnHide", leaveRecipeRow)
  end

  frame.details = createDetails(frame, split)

  local empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  empty:SetPoint("TOPLEFT", frame.details, "TOPLEFT", 0, -3)
  empty:SetText("Select a recipe to see materials and crafters.")
  frame.empty = empty

  local filter = CreateFrame("DropdownButton", nil, frame)
  filter:SetSize(86, TOOLBAR_HEIGHT)
  filter:SetPoint("LEFT", search, "RIGHT", 9, 0)

  local left = filter:CreateTexture(nil, "BACKGROUND")
  left:SetAtlas("common-search-border-left")
  left:SetSize(8, TOOLBAR_HEIGHT)
  left:SetPoint("LEFT")

  local right = filter:CreateTexture(nil, "BACKGROUND")
  right:SetAtlas("common-search-border-right")
  right:SetSize(8, TOOLBAR_HEIGHT)
  right:SetPoint("RIGHT")

  local middle = filter:CreateTexture(nil, "BACKGROUND")
  middle:SetAtlas("common-search-border-middle")
  middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
  middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")

  local hover = filter:CreateTexture(nil, "HIGHLIGHT")
  hover:SetPoint("TOPLEFT", 2, -2)
  hover:SetPoint("BOTTOMRIGHT", -2, 2)
  hover:SetColorTexture(1, 0.84, 0.58, 0.09)
  filter:SetHighlightTexture(hover)

  local arrow = filter:CreateTexture(nil, "OVERLAY")
  arrow:SetAtlas("minimal-scrollbar-arrow-bottom")
  arrow:SetSize(9, 6)
  arrow:SetPoint("RIGHT", -8, 0)

  local label = filter:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  label:SetPoint("CENTER", -4, 0)
  label:SetText(crafterScope)

  local function isScopeSelected(scope)
    return crafterScope == scope
  end
  local function selectScope(scope)
    crafterScope = scope
    label:SetText(scope)
    render(true, true)
  end

  ---@diagnostic disable-next-line: undefined-field
  filter:SetupMenu(function(_, root)
    root:CreateRadio("Online", isScopeSelected, selectScope, "Online")
    root:CreateRadio("All", isScopeSelected, selectScope, "All")
    root:CreateDivider()
    root:CreateCheckbox("Hide my character", function()
      return hideOwnRecipes
    end, function()
      hideOwnRecipes = not hideOwnRecipes
      render(true, true)
    end)
  end)

  local requests = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  requests:SetSize(130, 20)
  requests:SetPoint("BOTTOMRIGHT")
  requests:SetNormalFontObject(GameFontNormal)
  requests:SetText("Requests")
  requests:SetScript("OnClick", openRequests)

  frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  frame.status:SetPoint("BOTTOMLEFT", 14, 5)
  frame.status:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -144, 5)
  frame.status:SetJustifyH("LEFT")
  frame.status:SetWordWrap(false)
  frame:HookScript("OnHide", function()
    search:ClearFocus()
  end)
  page = frame
  return frame
end

addon.Tabs.Register({
  title = "Requests",
  icon = 134939,
  create = addon.CreateProfessionsPage,
  onOpen = addon.OpenProfessions,
})
