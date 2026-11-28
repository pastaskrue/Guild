local _, ns = ...
local UI = ns.UI
local Professions, Reagents = ns.Professions, ns.Reagents

-- The Requests tab (until the Professions tab replaces it): recipes guildmates can craft, grouped by
-- profession, and the selected recipe's reagents, cost and crafters. The Requests button opens the
-- craft request menu (UI/RequestsMenu.lua).

local REAGENT_HEIGHT = 32
local REAGENTS_TOP = 76

local page, catalog
local selectedProfession, selectedRecipe
local expanded, searchCollapsed = {}, {}
local crafterScope = "All"
local hideOwnRecipes = false
local pendingWhisper

local function playerGUID()
  local guild = ns.Roster.Get()
  return guild and guild.player
end

-- Tooltips

local function showRecipeTooltip(row)
  local recipe = row.item and row.item.recipe
  row.tooltipRecipeID = recipe and recipe.id
  if not row.tooltipRecipeID then
    ns.HideTooltip(row)
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local itemID = Professions.GetRecipeOutputItemID(recipe.id)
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
  ns.HideTooltip(row)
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

-- Clicking a crafter opens a whisper asking them to craft the selected recipe.
local function whisperCrafter(crafter)
  pendingWhisper = nil
  local guild = ns.Roster.Get()
  local group = catalog[selectedProfession]
  local recipe = group and group.recipes[selectedRecipe]
  if not guild or not guild.members[crafter.guid] or crafter.guid == guild.player or not recipe then
    return
  end

  local request = {}
  pendingWhisper = request
  local editBox = ChatFrameUtil.GetActiveWindow()
  local previousText = editBox and editBox:GetText()
  Professions.WithRecipeLink(recipe, function(link)
    if pendingWhisper ~= request then
      return
    end
    pendingWhisper = nil
    -- Don't take over the chat box if the player started typing meanwhile.
    if ChatFrameUtil.GetActiveWindow() ~= editBox or (editBox and editBox:GetText() ~= previousText) then
      return
    end
    local current = ns.Roster.Get()
    local recipient = current and current.id == guild.id and current.members[crafter.guid]
    if recipient then
      ChatFrameUtil.SendTellWithMessage(recipient.fullName, ("Hi! Could you craft %s for me?"):format(link))
    end
  end)
end

-- Rows

local function matches(name, query)
  return name:lower():find(query, 1, true) ~= nil
end

local function byName(first, second)
  local a, b = first.name:lower(), second.name:lower()
  if a == b then
    return (first.id or first.guid) < (second.id or second.guid)
  end
  return a < b
end

local function visibleCrafters(recipe, player)
  local crafters = {}
  for _, crafter in pairs(recipe.crafters) do
    if (crafterScope == "All" or crafter.online) and (not hideOwnRecipes or crafter.guid ~= player) then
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

local function renderMaterial(row, material, index)
  local text, icon = Reagents.Describe(material)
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
  local color = UI.ClassColor(item.class)
  local light = item.online and 1 or 0.70
  row.text:SetTextColor(color.r * light, color.g * light, color.b * light)
  row.text:SetText(item.name)
  row.detail:SetFontObject(item.online and GameFontHighlightSmall or GameFontDisableSmall)
  row.detail:SetText(item.online and "Online" or "Offline")
  row:SetEnabled(item.guid ~= playerGUID())
  UI.SetClassIcon(row.icon, item.class)
end

-- Profession headers with their recipes (when expanded), the selected recipe's crafters, and whether
-- there are any recipes at all.
local function makeRecipeRows(query)
  local player = playerGUID()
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
        local crafters = visibleCrafters(recipe, player)
        if #crafters > 0 then
          if group.id == selectedProfession and recipe.id == selectedRecipe then
            selectedCrafters, selection = crafters, recipe
          end
          recipes[#recipes + 1] =
            { groupID = group.id, recipe = recipe, name = recipe.name, id = recipe.id, count = #crafters }
        end
      end
    end

    if #recipes > 0 then
      hasRecipes = true
      local open = (query == "" and expanded[group.id]) or (query ~= "" and not searchCollapsed[group.id])
      rows[#rows + 1] = { groupID = group.id, name = group.name, count = #recipes, expanded = open }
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

-- Details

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

local function renderDetails(selection, crafters, resetDetails)
  local details = page.details
  details.recipeName:SetText(selection.name)
  details.recipeIcon:SetTexture(Professions.GetRecipeIcon(selection))

  local requirements = Reagents.GetRequirements(selection.id)
  details.requirements:SetText(requirements and ("Requires: |cffffffff%s|r"):format(requirements) or "")

  local materials = Reagents.Get(selection.id)
  local cost = materials and Reagents.GetCost(materials)
  local profit = Reagents.GetProfit(selection.id, cost)
  details.craftCost:SetShown(cost ~= nil)
  details.profit:SetShown(profit ~= nil)
  if cost then
    details.craftCost:SetText("To Craft: |cffffffff" .. Reagents.FormatCoins(cost) .. "|r")
  end
  if profit then
    local color = profit < 0 and "|cffff5050-" or "|cffffffff"
    details.profit:SetText("Profit: " .. color .. Reagents.FormatCoins(profit) .. "|r")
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

local function render(resetRecipes, resetDetails)
  if not page or not catalog then
    return
  end
  local query = UI.Query(page.search)
  local rows, crafters, selection, hasRecipes = makeRecipeRows(query)
  page.recipes:SetItems(rows, resetRecipes)

  page.details:SetShown(selection ~= nil)
  page.empty:SetShown(selection == nil)
  if selection then
    renderDetails(selection, crafters, resetDetails)
  end

  if hasRecipes then
    page.status:SetText("")
  elseif query ~= "" or crafterScope == "Online" or hideOwnRecipes then
    page.status:SetText("No recipes match.")
  else
    page.status:SetText("Open a crafting profession to share its learned recipes.")
  end
end

local function refresh()
  catalog = Professions.GetCatalog()
  render()
end

-- For the requests menu: the recipe shown in the details, if any, and the status line.
function UI.GetSelectedRecipe()
  local group = page and page.details:IsShown() and catalog and catalog[selectedProfession]
  return group and group.recipes[selectedRecipe]
end

function UI.SetRequestStatus(text)
  if page then
    page.status:SetText(text)
  end
end

-- Building the page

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

  details.recipeName = UI.Text(details, "GameFontHighlight")
  details.recipeName:SetPoint("TOPLEFT", badge, "TOPRIGHT", 8, -2)
  details.recipeName:SetPoint("TOPRIGHT", details, "TOPRIGHT", 0, -2)

  details.requirements = UI.Text(details, "GameFontNormalSmall")
  details.requirements:SetPoint("TOPLEFT", badge, "TOPRIGHT", 8, -20)
  details.requirements:SetPoint("TOPRIGHT", details, "TOPRIGHT", 0, -20)
  details.requirements:SetWordWrap(true)
  details.requirements:SetMaxLines(2)

  details.divider = details:CreateTexture(nil, "ARTWORK")
  details.divider:SetPoint("TOPLEFT", 0, -180)
  details.divider:SetPoint("TOPRIGHT", 0, -180)
  details.divider:SetHeight(1)
  details.divider:SetColorTexture(0.68, 0.64, 0.54, 0.4)

  details.craftCost = UI.Text(details, "GameFontNormalSmall")
  details.craftCost:SetPoint("BOTTOMLEFT", details.divider, "TOPLEFT", 0, 5)
  details.craftCost:Hide()
  details.profit = UI.Text(details, "GameFontNormalSmall")
  details.profit:SetPoint("BOTTOMLEFT", details.divider, "TOPLEFT", 0, 5)
  details.profit:Hide()

  local reagentsTitle = UI.Text(details, "GameFontNormalSmall", "Reagents")
  reagentsTitle:SetPoint("TOPLEFT", 0, -62)
  details.materials = UI.SimpleList(
    details,
    { details, "TOPLEFT", 0, -REAGENTS_TOP },
    { details.divider, "TOPRIGHT", 0, 4 },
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
    row:SetScript("OnLeave", ns.HideTooltip)
    row:SetScript("OnHide", ns.HideTooltip)
  end
  details.materialStatus = UI.Text(details, "GameFontDisableSmall")
  details.materialStatus:SetPoint("TOPLEFT", details.materials, "TOPLEFT", 1, -4)

  local craftersTitle = UI.Text(details, "GameFontNormalSmall", "Crafters")
  craftersTitle:SetPoint("TOPLEFT", details.divider, "BOTTOMLEFT", 0, -8)
  details.crafters = UI.SimpleList(
    details,
    { craftersTitle, "BOTTOMLEFT", 0, -4 },
    { details, "BOTTOMRIGHT", 0, 0 },
    renderCrafter,
    whisperCrafter
  )
  for _, row in ipairs(details.crafters.rows) do
    row:SetScript("OnEnter", function(self)
      if self:IsEnabled() and self.item then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(("Whisper %s"):format(self.item.name), NORMAL_FONT_COLOR:GetRGB())
        GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", ns.HideTooltip)
    row:SetScript("OnHide", ns.HideTooltip)
  end

  details:SetScript("OnSizeChanged", function(self)
    layoutDetails(self, #self.materials.items)
  end)
  -- Owned counts change as bags and currencies do.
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

local function styleRecipeRows(list)
  for _, row in ipairs(list.rows) do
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

    row.sectionToggle = row:CreateTexture(nil, "ARTWORK")
    row.sectionToggle:SetPoint("RIGHT", -9, 0)
    row.sectionToggle:SetVertexColor(1, 0.85, 0.16)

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
end

local function create(frame)
  page = frame

  page.search = UI.SearchBox(page, "Search recipes", function()
    searchCollapsed = {}
    render(true, true)
  end)
  page.search:SetPoint("TOPLEFT", UI.TOOLBAR_LEFT + 8, -4)
  page.search:SetWidth(240)
  page:HookScript("OnHide", function()
    page.search:ClearFocus()
  end)

  local filter = UI.Dropdown(page, 100, function(_, root)
    local function isSelected(scope)
      return crafterScope == scope
    end
    local function select(scope)
      crafterScope = scope
      page.filter:SetText(scope)
      render(true, true)
    end
    root:CreateRadio("Online", isSelected, select, "Online")
    root:CreateRadio("All", isSelected, select, "All")
    root:CreateDivider()
    root:CreateCheckbox("Hide my character", function()
      return hideOwnRecipes
    end, function()
      hideOwnRecipes = not hideOwnRecipes
      render(true, true)
    end)
  end)
  filter:SetPoint("LEFT", page.search, "RIGHT", 10, 0)
  filter:SetText(crafterScope)
  page.filter = filter

  local requests = UI.Button(page, "Requests", 130, function(self)
    UI.OpenRequestsMenu(self)
  end)
  requests:SetPoint("TOPRIGHT", -6, -4)

  local panel = UI.Panel(page)
  panel:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  panel:SetPoint("BOTTOMRIGHT")

  local split = CreateFrame("Frame", nil, panel)
  split:SetPoint("TOP", -60, -10)
  split:SetPoint("BOTTOM", -60, 28)
  split:SetWidth(1)
  local line = split:CreateTexture(nil, "ARTWORK")
  line:SetAllPoints()
  line:SetColorTexture(0.68, 0.64, 0.54, 0.4)

  page.recipes = UI.SimpleList(panel, { panel, "TOPLEFT", 10, -10 }, { split, "BOTTOMLEFT", -22, 0 }, renderRecipe, function(item)
    if item.recipe then
      selectedProfession, selectedRecipe = item.groupID, item.recipe.id
      render(false, true)
    else
      local toggles = page.search:GetText():find("%S") and searchCollapsed or expanded
      toggles[item.groupID] = not toggles[item.groupID]
      render()
    end
  end, { scrollbar = true, textOnly = true })
  styleRecipeRows(page.recipes)

  page.details = createDetails(panel, split)
  page.empty = UI.Text(panel, "GameFontHighlightSmall", "Select a recipe to see materials and crafters.")
  page.empty:SetPoint("TOPLEFT", page.details, "TOPLEFT", 0, -3)

  page.status = UI.Text(panel, "GameFontDisableSmall")
  page.status:SetPoint("BOTTOMLEFT", 12, 8)
  page.status:SetPoint("BOTTOMRIGHT", -12, 8)
end

UI.RegisterTab({ key = "requests", title = "Requests", create = create, refresh = refresh })
