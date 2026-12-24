local _, ns = ...
local UI, W, L = ns.UI, ns.Widgets, ns.L

local function Money(value)
  local copper = math.abs(value)
  local coins = ns.Try(rawget(_G, "GetCoinTextureString"), copper)
  if not coins or coins == "" then
    coins = ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
  end
  return value < 0 and "-" .. coins or coins
end

local function Columns(parent, labels, widths, onPick, bottom)
  local headers = {}
  for i, label in ipairs(labels) do headers[i] = W.Text(parent, "GameFontDisableSmall", label) end
  local offsets, lengths = {}, {}
  local list = W.ScrollList(parent, 18, function(row)
    row.cells = {}
    for i = 1, #labels do
      local cell = W.Text(row, "GameFontHighlightSmall")
      cell:SetJustifyH("LEFT")
      cell:SetWordWrap(false)
      row.cells[i] = cell
    end
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", function(self, button)
      if button == "LeftButton" and self.entry then onPick(self.entry) end
    end)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    row.selection = row:CreateTexture(nil, "BACKGROUND")
    row.selection:SetAllPoints()
    row.selection:SetColorTexture(1, 0.82, 0, 0.18)
  end, function(row, entry)
    row.entry = entry
    row.selection:SetShown(entry.selected == true)
    for i, cell in ipairs(row.cells) do
      cell:ClearAllPoints()
      cell:SetPoint("LEFT", offsets[i], 0)
      cell:SetWidth(lengths[i])
      cell:SetText(entry.cells[i])
    end
  end)
  list:SetPoint("TOPLEFT", 10, -52)
  list:SetPoint("BOTTOMRIGHT", -28, bottom)
  local function Fill(entries)
    local room = math.max(1, parent:GetWidth() - 38)
    local left = 0
    for i, header in ipairs(headers) do
      local width = widths[i] * room
      offsets[i], lengths[i] = left, math.max(1, width - 6)
      header:ClearAllPoints()
      header:SetPoint("TOPLEFT", 10 + left, -36)
      header:SetWidth(lengths[i])
      header:SetJustifyH("LEFT")
      header:SetWordWrap(false)
      left = left + width
    end
    list:SetItems(entries)
  end
  return Fill
end

local function GuildRows()
  local rows = {}
  local guild = ns.GuildData()
  local sales = guild and guild.professionSales
  if not sales then return rows end
  for _, member in ipairs(ns.Roster.Members()) do
    local record = sales[member.key]
    for _, row in ipairs(record and record.p or {}) do
      rows[#rows + 1] = {
        member = member, skill = row[1], proceeds = row[3],
        cells = { W.ClassName(member.name, member.classFile), ns.TradeSkill.Name(row[1]), row[2],
          Money(row[3]), row[4] > 0 and Money(row[5] - row[6]) or L.SALES_UNKNOWN, ("%d / %d"):format(row[4], row[2]) },
      }
    end
  end
  table.sort(rows, function(a, b)
    if a.proceeds ~= b.proceeds then return a.proceeds > b.proceeds end
    if a.member.key ~= b.member.key then return a.member.key < b.member.key end
    return a.skill < b.skill
  end)
  return rows
end

function UI.AddEconomySales(board)
  local box = W.Box(board.Content)
  board:Add("sales", box)
  local title = W.Text(box, "GameFontNormal", L.SALES_TITLE)
  title:SetPoint("TOPLEFT", 10, -8)
  local note = W.Text(box, "GameFontDisableSmall", L.SALES_HINT)
  note:SetPoint("TOPLEFT", 10, -22)
  note:SetJustifyH("LEFT")
  note:SetWordWrap(false)
  local empty = W.Text(box, "GameFontDisableSmall")
  empty:SetPoint("TOPLEFT", 10, -56)
  local guildPanel = ns.CreateFrame("Frame", nil, box)
  local ownPanel = ns.CreateFrame("Frame", nil, box)
  guildPanel:SetAllPoints()
  ownPanel:SetAllPoints()
  local reviewing, selected, skill

  local fillGuild = Columns(guildPanel, { L.COL_NAME, L.SALES_PROFESSION, L.SALES_COUNT, L.SALES_PROCEEDS,
    L.SALES_PROFIT, L.SALES_COSTED }, { 0.22, 0.2, 0.09, 0.19, 0.19, 0.11 },
    function(row) UI.MemberClick(row.member) end, 8)

  local profession
  local function SelectSkill(value)
    skill = value
    profession:SetText(skill and ns.TradeSkill.Name(skill) or L.SALES_UNASSIGNED)
  end
  profession = W.MenuButton(ownPanel, L.SALES_UNASSIGNED, function()
    local choices = { { text = L.SALES_UNASSIGNED, onClick = function() SelectSkill(nil) end } }
    for _, id in ipairs(ns.Professions.ORDER) do
      choices[#choices + 1] = { text = ns.TradeSkill.Name(id), onClick = function() SelectSkill(id) end }
    end
    return choices
  end, 144, 144)
  profession:SetPoint("BOTTOMLEFT", 10, 11)
  local costLabel = W.Text(ownPanel, "GameFontHighlightSmall", L.SALES_COST_INPUT)
  costLabel:SetPoint("LEFT", profession, "RIGHT", 8, 0)
  local cost = W.EditBox(ownPanel, 90)
  cost:SetPoint("LEFT", costLabel, "RIGHT", 6, 0)
  cost:SetMaxLetters(16)
  local errorText = W.Text(ownPanel, "GameFontDisableSmall")
  errorText:SetPoint("BOTTOMLEFT", 10, 34)
  local save = W.Button(ownPanel, L.SALES_SAVE, function()
    if ns.GameEconomy.Classify(selected, skill, cost:GetText()) then
      errorText:SetText("")
      cost:ClearFocus()
    else
      errorText:SetText(L.SALES_COST_ERROR)
    end
  end, 106, { small = true })
  save:SetPoint("LEFT", cost, "RIGHT", 8, 0)
  local function Select(entry)
    selected = entry and entry.sale
    local total = selected and selected.cost
    SelectSkill(selected and selected.skill)
    cost:SetText(total and ("%.4f"):format(total / 10000) or "")
    errorText:SetText("")
    profession:SetEnabled(selected ~= nil)
    if selected then cost:Enable() else cost:Disable() end
    save:SetEnabled(selected ~= nil)
  end
  local fillOwn = Columns(ownPanel, { L.SALES_ITEM, L.SALES_PROCEEDS, L.SALES_PROFESSION, L.SALES_MATERIALS },
    { 0.38, 0.2, 0.24, 0.18 }, function(entry)
      Select(entry)
      box:Refresh()
    end, 49)
  Select()

  local toggle = W.Button(box, L.SALES_MY, function()
    reviewing = not reviewing
    box:Refresh()
  end, 120, { small = true })
  toggle:SetPoint("TOPRIGHT", -10, -8)
  note:SetPoint("TOPRIGHT", toggle, "TOPLEFT", -8, -14)

  function box:Refresh()
    guildPanel:SetShown(not reviewing)
    ownPanel:SetShown(reviewing)
    local receipts, unassigned = ns.GameEconomy.Receipts(), 0
    for _, sale in ipairs(receipts) do
      if not sale.skill then unassigned = unassigned + 1 end
    end
    toggle:SetText(reviewing and L.SALES_GUILD
      or unassigned > 0 and L.SALES_MY_COUNT:format(unassigned) or L.SALES_MY)
    note:SetText(reviewing and L.SALES_REVIEW_HINT or L.SALES_HINT)
    local rows
    if reviewing then
      local found = false
      rows = {}
      for i = #receipts, 1, -1 do
        local sale = receipts[i]
        found = found or sale == selected
        local label = sale.item
        if type(sale.quantity) == "number" and sale.quantity > 1 then label = label .. " ×" .. sale.quantity end
        rows[#rows + 1] = { sale = sale, selected = sale == selected, cells = { label, Money(sale.proceeds),
          sale.skill and ns.TradeSkill.Name(sale.skill) or L.SALES_UNASSIGNED,
          sale.cost and Money(sale.cost) or L.SALES_UNKNOWN } }
      end
      if not found and selected then Select() end
      fillOwn(rows)
    else
      rows = GuildRows()
      fillGuild(rows)
    end
    empty:SetText(reviewing and L.SALES_EMPTY_OWN or L.SALES_EMPTY_GUILD)
    empty:SetShown(#rows == 0)
  end
  return box
end
