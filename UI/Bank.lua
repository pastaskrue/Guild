local _, ns = ...
local UI = ns.UI
local Bank, Stats = ns.Bank, ns.Stats

-- The Bank tab: the guild bank as last read at a banker by anyone with Guild. The balance with what
-- went in and out, gold over time with daily bars and the biggest movements, the bank tabs, what
-- you may still take today, and the ledger.

local DAY = 86400
local PERIODS = {
  { key = 7, text = "7 days", width = 80 },
  { key = 30, text = "30 days", width = 80 },
  { key = 90, text = "90 days", width = 80 },
}
local ACTIONS = {
  deposit = "+ deposits",
  withdraw = "– withdraws",
  move = "moves",
  repair = "– repairs",
  withdrawForTab = "– pays for a tab",
  buyTab = "– buys a tab",
  depositSummary = "+ earnings",
  buyRename = "– renames guild",
  refundRename = "+ rename refund",
}

local page
local days = 7
local ledgerKind = "all"
local ledgerTab

local function gold(copper)
  return Stats.FormatValue(copper, true)
end

local function signedGold(copper, sign)
  return UI.ColorText((sign >= 0 and "+" or "–") .. gold(math.abs(copper)), sign >= 0 and UI.GREEN or UI.RED)
end

-- Summary: what went in and out during the period.

local function summarize(state, since)
  local totals = { deposited = 0, withdrawn = 0, repairs = 0, itemsIn = 0, itemsOut = 0 }
  for _, entry in ipairs(state.ledger) do
    if entry.at >= since then
      local sign = Bank.Sign(entry)
      if entry.kind == "money" then
        if entry.type == "repair" then
          totals.repairs = totals.repairs + entry.amount
        elseif sign > 0 then
          totals.deposited = totals.deposited + entry.amount
        else
          totals.withdrawn = totals.withdrawn + entry.amount
        end
      elseif sign > 0 then
        totals.itemsIn = totals.itemsIn + entry.count
      elseif sign < 0 then
        totals.itemsOut = totals.itemsOut + entry.count
      end
    end
  end
  return totals
end

-- Chart: the balance as a step line, deposits and withdrawals per day as bars, the biggest
-- movements labeled.

local function pooled(chart, kind, index, create)
  chart.pools[kind] = chart.pools[kind] or {}
  local pool = chart.pools[kind]
  pool[index] = pool[index] or create()
  pool[index]:Show()
  return pool[index]
end

local function hidePools(chart)
  for _, pool in pairs(chart.pools) do
    for _, item in ipairs(pool) do
      item:Hide()
    end
  end
end

local function drawChart(chart, state, since, now)
  hidePools(chart)
  local width, height = chart:GetWidth(), chart:GetHeight()
  if width <= 0 or height <= 0 then
    return
  end

  -- Balance points, oldest first, starting with the balance before the first entry in range.
  local points = { { at = now, value = state.reading.money } }
  local before = state.reading.money
  for _, entry in ipairs(state.ledger) do
    local after = state.balanceAfter[entry]
    if after and entry.at >= since then
      before = after - Bank.Sign(entry) * entry.amount
      table.insert(points, 1, { at = entry.at, value = after })
    end
  end
  table.insert(points, 1, { at = since, value = before })

  local low, high = math.huge, -math.huge
  for _, point in ipairs(points) do
    low, high = math.min(low, point.value), math.max(high, point.value)
  end
  if high - low < 10000 then
    low, high = math.max(0, low - 10000), high + 10000
  end
  local function x(at)
    return (at - since) / (now - since) * width
  end
  local function y(amount)
    return 8 + (amount - low) / (high - low) * (height - 16)
  end

  -- Daily bars along the bottom, at most a third of the height.
  local deposits, withdrawals, most = {}, {}, 1
  for _, entry in ipairs(state.ledger) do
    if entry.kind == "money" and entry.at >= since then
      local day = math.floor((entry.at - since) / DAY)
      local bucket = Bank.Sign(entry) > 0 and deposits or withdrawals
      bucket[day] = (bucket[day] or 0) + entry.amount
      most = math.max(most, bucket[day])
    end
  end
  local barWidth = math.max(2, width / days / 2 - 2)
  local index = 0
  for day = 0, days - 1 do
    for side, bucket in ipairs({ deposits, withdrawals }) do
      if bucket[day] then
        index = index + 1
        local bar = pooled(chart, "bars", index, function()
          return chart:CreateTexture(nil, "BACKGROUND", nil, 1)
        end)
        local color = side == 1 and UI.GREEN or UI.RED
        bar:SetColorTexture(color.r, color.g, color.b, 0.35)
        bar:SetSize(barWidth, math.max(1, bucket[day] / most * height / 3))
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", day * width / days + (side - 1) * (barWidth + 1) + 1, 0)
      end
    end
  end

  -- The step line.
  local line = 0
  local function segment(x1, y1, x2, y2)
    line = line + 1
    local item = pooled(chart, "lines", line, function()
      local created = chart:CreateLine(nil, "ARTWORK")
      created:SetThickness(2)
      created:SetColorTexture(1, 0.82, 0.2)
      return created
    end)
    item:SetStartPoint("BOTTOMLEFT", chart, x1, y1)
    item:SetEndPoint("BOTTOMLEFT", chart, x2, y2)
  end
  for point = 1, #points - 1 do
    local current, nextPoint = points[point], points[point + 1]
    segment(x(current.at), y(current.value), x(nextPoint.at), y(current.value))
    segment(x(nextPoint.at), y(current.value), x(nextPoint.at), y(nextPoint.value))
  end

  -- Labels: the range on the left, the time along the bottom, the three biggest movements.
  local labels = 0
  local function label(text, point, offsetX, offsetY, font)
    labels = labels + 1
    local fontString = pooled(chart, "labels", labels, function()
      return chart:CreateFontString(nil, "OVERLAY")
    end)
    fontString:SetFontObject(font or "GameFontDisableSmall")
    fontString:SetText(text)
    fontString:ClearAllPoints()
    fontString:SetPoint(point, chart, "BOTTOMLEFT", offsetX, offsetY)
  end
  label(gold(high), "RIGHT", -6, y(high))
  label(gold(low), "RIGHT", -6, y(low))
  label(("%d days ago"):format(days), "TOP", 20, -4)
  label("today", "TOP", width - 16, -4)
  label(gold(state.reading.money), "LEFT", width + 6, y(state.reading.money), "GameFontNormalSmall")

  local movements = {}
  for _, entry in ipairs(state.ledger) do
    if state.balanceAfter[entry] and entry.at >= since then
      movements[#movements + 1] = entry
    end
  end
  table.sort(movements, function(a, b)
    return a.amount > b.amount
  end)
  for rank = 1, math.min(3, #movements) do
    local entry = movements[rank]
    if entry.amount >= (high - low) * 0.15 then
      local text = ("%s %s"):format(entry.name, signedGold(entry.amount, Bank.Sign(entry)))
      label(text, "BOTTOM", x(entry.at), y(state.balanceAfter[entry]) + 6, "GameFontHighlightSmall")
    end
  end
end

-- Left column panels

local function renderTabs(state)
  local panel, tabs = page.tabsPanel, state.reading.tabs
  local cost = state.reading.cost
  panel.heading.note:SetText(cost and ("Next tab costs %s"):format(gold(cost)) or "")
  for index, row in ipairs(panel.rows) do
    local tab = tabs[index]
    row:SetShown(tab ~= nil)
    if tab then
      row.icon:SetTexture(tab.icon)
      row.name:SetText(tab.name)
      row.count:SetText(tab.used and ("%d / 98"):format(tab.used) or "–")
      row.bar:Set((tab.used or 0) / 98, (tab.used or 0) > 85 and UI.ORANGE or UI.GOLD)
    end
  end
end

local function renderAccess(state)
  local panel, access = page.accessPanel, state.access
  panel.empty:SetShown(access == nil)
  panel.content:SetShown(access ~= nil)
  if not access then
    return
  end
  panel.heading.note:SetText(access.rank and ("Rank %s"):format(access.rank) or "")
  panel.goldValue:SetText(access.gold < 0 and "unlimited" or gold(access.gold))
  for index, row in ipairs(panel.rows) do
    local tab, info = state.reading.tabs[index], access.tabs[index]
    row:SetShown(tab ~= nil and info ~= nil)
    if tab and info then
      row.name:SetText(tab.name)
      local text
      if not info.viewable then
        text = "no access"
      elseif info.perDay == 0 then
        text = "view only"
      elseif info.left < 0 then
        text = "unlimited"
      else
        text = ("%d / %d"):format(info.left, info.perDay)
      end
      row.value:SetText(text)
    end
  end
end

-- Ledger

local function tabName(state, tab)
  local info = tab and state.reading.tabs[tab]
  return info and info.name or (tab and ("Tab %d"):format(tab) or "")
end

local function ledgerRows(state, guild)
  local rows = {}
  for _, entry in ipairs(state.ledger) do
    local matchesKind = ledgerKind == "all" or (ledgerKind == "gold") == (entry.kind == "money")
    local matchesTab = not ledgerTab or (ledgerTab == "gold" and entry.kind == "money") or entry.tab == ledgerTab
    if matchesKind and matchesTab then
      local member = ns.Roster.FindByName(guild, entry.name)
      rows[#rows + 1] = {
        entry = entry,
        name = entry.name,
        at = entry.at,
        class = member and member.class,
        after = state.balanceAfter[entry],
        state = state,
      }
    end
  end
  return rows
end

local function ledgerColumns()
  return {
    {
      key = "at",
      title = "When",
      width = 90,
      descending = true,
      text = function(row)
        return UI.FormatAgo(row.at)
      end,
      color = function()
        return UI.GRAY
      end,
    },
    {
      key = "name",
      title = "Who",
      width = 140,
      color = function(row)
        return row.class and UI.ClassColor(row.class) or UI.WHITE
      end,
    },
    {
      key = "action",
      title = "Action",
      width = 130,
      sort = false,
      render = function(cell, row)
        local sign = Bank.Sign(row.entry)
        cell.text:SetText(ACTIONS[row.entry.type] or row.entry.type)
        cell.text:SetTextColor((sign > 0 and UI.GREEN or sign < 0 and UI.RED or UI.GRAY):GetRGB())
      end,
    },
    {
      key = "what",
      title = "Item / amount",
      sort = false,
      render = function(cell, row)
        local entry = row.entry
        if entry.kind == "money" then
          cell.text:SetText(gold(entry.amount))
        else
          local icon = cell:Icon()
          icon:SetTexture(C_Item.GetItemIconByID(entry.item))
          icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
          icon:Show()
          local name = C_Item.GetItemNameByID(entry.item)
          if not name then
            ns.Professions.LoadItem(entry.item)
            name = ("Item %d"):format(entry.item)
          end
          cell.text:SetText(("%s |cffffd200x %d|r"):format(name, entry.count))
        end
        cell.text:SetTextColor(UI.WHITE:GetRGB())
      end,
    },
    {
      key = "tab",
      title = "Tab",
      width = 150,
      sort = false,
      text = function(row)
        local entry = row.entry
        if entry.kind == "money" then
          return "Gold"
        elseif entry.type == "move" then
          return ("%s → %s"):format(tabName(row.state, entry.tab), tabName(row.state, entry.tab2))
        end
        return tabName(row.state, entry.tab)
      end,
      color = function()
        return UI.GRAY
      end,
    },
    {
      key = "after",
      title = "Gold after",
      width = 110,
      align = "RIGHT",
      descending = true,
      text = function(row)
        return row.after and gold(row.after) or ""
      end,
    },
  }
end

local function refresh()
  local guild = ns.Roster.Get()
  local state = guild and Bank.Get(guild)
  page.empty:SetShown(state == nil)
  page.body:SetShown(state ~= nil)
  if not state then
    page.asOf:SetText("")
    return
  end

  local reader = guild.members[state.reader]
  page.asOf:SetText(("As of %s · read at the banker by %s"):format(
    UI.FormatAgo(state.reading.at),
    reader and UI.ColorText(reader.name, UI.ClassColor(reader.class)) or "a guildmate"
  ))

  local now = GetServerTime()
  local since = now - days * DAY
  local totals = summarize(state, since)
  local summary = page.summary
  summary.balance:SetText(gold(state.reading.money))
  summary.period:SetText(("in the last %d days"):format(days))
  summary.values.deposited:SetText(signedGold(totals.deposited, 1))
  summary.values.withdrawn:SetText(signedGold(totals.withdrawn, -1))
  summary.values.repairs:SetText(signedGold(totals.repairs, -1))
  summary.values.items:SetText(("%s / %s"):format(UI.ColorText("+" .. totals.itemsIn, UI.GREEN), UI.ColorText("–" .. totals.itemsOut, UI.RED)))

  page.chartPanel.heading.note:SetText(("%d days · bars: deposits and withdrawals per day"):format(days))
  drawChart(page.chart, state, since, now)
  renderTabs(state)
  renderAccess(state)

  local rows = ledgerRows(state, guild)
  page.ledgerCount:SetText(("%d entries"):format(#rows))
  page.ledger:SetRows(rows)
  page.state = state
end

-- Building the page

local function createSummary(parent)
  local panel = UI.Panel(parent)
  UI.Heading(panel, "Guild bank")
  panel.balance = UI.Text(panel, "GameFontNormalHuge")
  panel.balance:SetPoint("TOPLEFT", 12, -34)
  panel.period = UI.Text(panel, "GameFontDisable")
  panel.period:SetPoint("TOPLEFT", panel.balance, "BOTTOMLEFT", 0, -6)
  panel.values = {}
  for index, item in ipairs({ { "deposited", "Deposited" }, { "withdrawn", "Withdrawn" }, { "repairs", "Repairs" }, { "items", "Items" } }) do
    local label = UI.Text(panel, "GameFontHighlight", item[2])
    label:SetPoint("TOPLEFT", panel.period, "BOTTOMLEFT", 0, -8 - (index - 1) * 20)
    local value = UI.Text(panel, "GameFontHighlight")
    value:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
    value:SetPoint("TOP", label, "TOP")
    value:SetJustifyH("RIGHT")
    panel.values[item[1]] = value
  end
  return panel
end

local function createTabs(parent)
  local panel = UI.Panel(parent)
  panel.heading = UI.Heading(panel, "Tabs")
  panel.heading.note:ClearAllPoints()
  panel.heading.note:SetPoint("TOPRIGHT", -12, -12)
  panel.rows = {}
  for index = 1, 8 do
    local row = CreateFrame("Frame", nil, panel)
    row:SetPoint("TOPLEFT", 10, -32 - (index - 1) * 34)
    row:SetPoint("RIGHT", -12, 0)
    row:SetHeight(30)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(26, 26)
    row.icon:SetPoint("LEFT")
    row.name = UI.Text(row, "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
    row.count = UI.Text(row, "GameFontNormal")
    row.count:SetPoint("TOPRIGHT")
    row.bar = UI.Bar(row, 6)
    row.bar:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 0)
    row.bar:SetPoint("RIGHT")
    panel.rows[index] = row
  end
  return panel
end

local function createAccess(parent)
  local panel = UI.Panel(parent)
  panel.heading = UI.Heading(panel, "Your access")
  panel.empty = UI.Text(panel, "GameFontDisable", "Open the guild bank once to see your limits.")
  panel.empty:SetPoint("TOPLEFT", 12, -36)
  local content = CreateFrame("Frame", nil, panel)
  content:SetAllPoints()
  panel.content = content
  local goldLabel = UI.Text(content, "GameFontHighlight", "Gold left today")
  goldLabel:SetPoint("TOPLEFT", 12, -36)
  panel.goldValue = UI.Text(content, "GameFontNormal")
  panel.goldValue:SetPoint("TOPRIGHT", -12, -36)
  local withdrawals = UI.Text(content, "GameFontDisable", "Withdrawals left today")
  withdrawals:SetPoint("TOPLEFT", goldLabel, "BOTTOMLEFT", 0, -12)
  panel.rows = {}
  for index = 1, 8 do
    local row = CreateFrame("Frame", nil, content)
    row:SetPoint("TOPLEFT", withdrawals, "BOTTOMLEFT", 0, -6 - (index - 1) * 18)
    row:SetPoint("RIGHT", -12, 0)
    row:SetHeight(16)
    row.name = UI.Text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT")
    row.value = UI.Text(row, "GameFontNormal")
    row.value:SetPoint("RIGHT")
    panel.rows[index] = row
  end
  return panel
end

local function createLedger(parent)
  local panel = UI.Panel(parent)
  UI.Heading(panel, "Ledger")
  local kinds = UI.Choice(panel, {
    { key = "all", text = "All", width = 70 },
    { key = "gold", text = "Gold", width = 70 },
    { key = "items", text = "Items", width = 80 },
  }, function(key)
    ledgerKind = key
    refresh()
  end)
  kinds.first:SetPoint("TOPLEFT", 110, -6)
  kinds:Select("all")

  local tabs = UI.Dropdown(panel, 150, function(_, root)
    local function option(text, value)
      root:CreateRadio(text, function()
        return ledgerTab == value
      end, function()
        ledgerTab = value
        page.tabFilter:SetText(text)
        refresh()
      end)
    end
    option("All tabs", nil)
    option("Gold", "gold")
    for index, tab in ipairs(page.state and page.state.reading.tabs or {}) do
      option(tab.name, index)
    end
  end)
  tabs:SetPoint("LEFT", kinds.buttons.items, "RIGHT", 12, 0)
  tabs:SetText("All tabs")
  page.tabFilter = tabs
  page.ledgerCount = UI.Text(panel, "GameFontDisable")
  page.ledgerCount:SetPoint("TOPRIGHT", -12, -12)

  page.ledger = UI.Table(panel, { columns = ledgerColumns(), sortKey = "at", descending = true })
  page.ledger.frame:SetPoint("TOPLEFT", 6, -34)
  page.ledger.frame:SetPoint("BOTTOMRIGHT", -6, 6)
  return panel
end

local function create(frame)
  page = frame

  local periodLabel = UI.Text(page, "GameFontNormal", "Period")
  periodLabel:SetPoint("TOPLEFT", UI.TOOLBAR_LEFT + 10, -9)
  local period = UI.Choice(page, PERIODS, function(key)
    days = key
    refresh()
  end)
  period.first:SetPoint("LEFT", periodLabel, "RIGHT", 10, 0)
  period:Select(days)
  page.asOf = UI.Text(page, "GameFontDisable")
  page.asOf:SetPoint("TOPRIGHT", -8, -9)

  page.empty = UI.Text(page, "GameFontDisable", "Nobody with Guild has opened the guild bank at a banker yet.")
  page.empty:SetPoint("TOP", 0, -120)

  local body = CreateFrame("Frame", nil, page)
  body:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  body:SetPoint("BOTTOMRIGHT")
  page.body = body

  local left = CreateFrame("Frame", nil, body)
  left:SetPoint("TOPLEFT")
  left:SetPoint("BOTTOMLEFT")
  left:SetWidth(360)
  page.summary = createSummary(left)
  page.summary:SetPoint("TOPLEFT")
  page.summary:SetPoint("TOPRIGHT")
  page.summary:SetHeight(196)
  page.tabsPanel = createTabs(left)
  page.tabsPanel:SetPoint("TOPLEFT", page.summary, "BOTTOMLEFT", 0, -8)
  page.tabsPanel:SetPoint("TOPRIGHT", page.summary, "BOTTOMRIGHT", 0, -8)
  page.tabsPanel:SetHeight(180)
  page.accessPanel = createAccess(left)
  page.accessPanel:SetPoint("TOPLEFT", page.tabsPanel, "BOTTOMLEFT", 0, -8)
  page.accessPanel:SetPoint("BOTTOMRIGHT")

  local chartPanel = UI.Panel(body)
  chartPanel:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
  chartPanel:SetPoint("RIGHT")
  chartPanel:SetHeight(196)
  chartPanel.heading = UI.Heading(chartPanel, "Gold in the bank")
  page.chartPanel = chartPanel
  local chart = CreateFrame("Frame", nil, chartPanel)
  chart:SetPoint("TOPLEFT", 70, -36)
  chart:SetPoint("BOTTOMRIGHT", -80, 24)
  chart.pools = {}
  chart:SetScript("OnSizeChanged", function()
    if page.state then
      local now = GetServerTime()
      drawChart(chart, page.state, now - days * DAY, now)
    end
  end)
  page.chart = chart

  local ledger = createLedger(body)
  ledger:SetPoint("TOPLEFT", chartPanel, "BOTTOMLEFT", 0, -8)
  ledger:SetPoint("BOTTOMRIGHT")
end

UI.RegisterTab({ key = "bank", title = "Bank", create = create, refresh = refresh })
