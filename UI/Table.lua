local _, ns = ...
local UI = ns.UI

-- A sortable table: column titles and a scrolling list of rows under them.
--
-- options = {
--   columns = { {
--     key, title,
--     width,                 -- pixels; one column may leave it out and takes the remaining space
--     align,                 -- "LEFT" (default), "RIGHT" or "CENTER"
--     text(row),             -- the cell text (default: row[key])
--     color(row),            -- text color (default: white)
--     sort(row),             -- the value to sort by (default: row[key]); false: not sortable
--     descending,            -- sort from the highest value down when first clicked
--     icon,                  -- show this texture instead of the title (which becomes the tooltip)
--     render(cell, row),     -- draws the cell itself instead (cell.text, cell:Icon(), cell:Bar())
--   } },
--   sortKey, descending,     -- initial sort
--   section(row),            -- optional: rows are grouped under "<section> · <count>" headers,
--   sections,                --   in the order of this list of section names
--   onClick(row, button),    -- left or right click on a row
--   isSelected(row),         -- gold highlight
--   hideHeader,              -- no column titles
-- }
-- Sort values must be numbers or strings; unknown (nil) values sort last.
-- Rows are plain tables; call table:SetRows(rows) whenever they change.

local HEADER_HEIGHT = 22
local SCROLLBAR_WIDTH = 16

local function cellIcon(cell)
  if not cell.icon then
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetSize(14, 14)
    cell.icon:SetPoint("LEFT")
  end
  cell.text:SetPoint("LEFT", 18, 0)
  return cell.icon
end

-- A bar after the text, which keeps textWidth pixels.
local function cellBar(cell, textWidth)
  if not cell.bar then
    cell.bar = UI.Bar(cell, 8)
    cell.bar:SetPoint("LEFT", cell.text, "RIGHT", 6, 0)
    cell.bar:SetPoint("RIGHT")
  end
  cell.text:ClearAllPoints()
  cell.text:SetPoint("LEFT")
  cell.text:SetWidth(textWidth or 60)
  cell.bar:Show()
  return cell.bar
end

local function defaultSort(a, b)
  if a == b then
    return false
  end
  if a == nil or b == nil then
    return b == nil
  end
  if type(a) == "string" and type(b) == "string" then
    return a:lower() < b:lower()
  end
  return a < b
end

function UI.Table(parent, options)
  local columns = options.columns
  local tbl = {
    frame = CreateFrame("Frame", nil, parent),
    sortKey = options.sortKey,
    descending = options.descending,
    rows = {},
  }
  local frame = tbl.frame

  -- Column positions: fixed widths from the left, the flexible column fills the rest.
  local positions = {}
  local function computeLayout()
    local fixed = 0
    for _, column in ipairs(columns) do
      fixed = fixed + (column.width or 0)
    end
    local flexible = math.max(40, frame:GetWidth() - SCROLLBAR_WIDTH - 8 - fixed)
    local x = 6
    for index, column in ipairs(columns) do
      local width = column.width or flexible
      positions[index] = { x = x, width = width - 8 }
      x = x + width
    end
  end

  local function placeCells(row)
    for index, cell in ipairs(row.cells) do
      local position = positions[index]
      cell:ClearAllPoints()
      cell:SetPoint("LEFT", position.x, 0)
      cell:SetSize(position.width, UI.ROW_HEIGHT)
    end
  end

  -- Header (options.hideHeader leaves it out)
  local header = CreateFrame("Frame", nil, frame)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")
  header:SetHeight(options.hideHeader and 1 or HEADER_HEIGHT)
  header:SetShown(not options.hideHeader)
  header.cells = {}
  for index, column in ipairs(columns) do
    local button = CreateFrame("Button", nil, header)
    button.text = UI.Text(button, "GameFontNormal", column.title)
    button.text:SetPoint("LEFT")
    button.text:SetJustifyH(column.align or "LEFT")
    button.arrow = UI.Text(button, "GameFontNormal")
    button.arrow:SetPoint("LEFT", button.text, "RIGHT", 3, 0)
    if column.align == "RIGHT" then
      button.text:SetPoint("RIGHT")
    end
    -- An icon instead of a title, with the title as tooltip.
    if column.icon then
      local icon = button:CreateTexture(nil, "ARTWORK")
      icon:SetSize(18, 18)
      icon:SetPoint("LEFT")
      icon:SetTexture(column.icon)
      icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      button.text:SetText("")
      button.arrow:SetPoint("LEFT", icon, "RIGHT", 1, 0)
      button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(column.title, 1, 1, 1)
        GameTooltip:Show()
      end)
      button:SetScript("OnLeave", ns.HideTooltip)
    end
    if column.sort ~= false then
      button:SetScript("OnClick", function()
        if tbl.sortKey == column.key then
          tbl.descending = not tbl.descending
        else
          -- Numbers usually read best from the highest down.
          tbl.sortKey, tbl.descending = column.key, column.descending or false
        end
        tbl:Refresh()
      end)
    end
    header.cells[index] = button
  end

  local divider = header:CreateTexture(nil, "ARTWORK")
  divider:SetPoint("BOTTOMLEFT", 4, 0)
  divider:SetPoint("BOTTOMRIGHT", -SCROLLBAR_WIDTH - 4, 0)
  divider:SetHeight(1)
  divider:SetColorTexture(0.6, 0.5, 0.3, 0.35)

  -- Rows
  local scroll = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
  scroll:SetPoint("BOTTOMRIGHT", -SCROLLBAR_WIDTH - 4, 0)
  local scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
  scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
  tbl.scroll = scroll

  local function buildRow(row)
    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()
    row.selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.selected:SetAllPoints()
    row.selected:SetColorTexture(0.83, 0.66, 0.2, 0.25)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.86, 0.6, 0.08)
    row.sectionText = UI.Text(row, "GameFontNormal")
    row.sectionText:SetPoint("LEFT", 6, 0)
    row.cells = {}
    for index, column in ipairs(columns) do
      local cell = CreateFrame("Frame", nil, row)
      cell.text = UI.Text(cell, "GameFontHighlight")
      cell.text:SetPoint("LEFT")
      cell.text:SetPoint("RIGHT")
      cell.text:SetJustifyH(column.align or "LEFT")
      cell.Icon, cell.Bar = cellIcon, cellBar
      row.cells[index] = cell
    end
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
      if self.data and not self.data.section and options.onClick then
        options.onClick(self.data, button)
      end
    end)
    placeCells(row)
  end

  local function initRow(row, data)
    if not row.cells then
      buildRow(row)
    end
    row.data = data
    local isSection = data.section ~= nil
    row.sectionText:SetShown(isSection)
    row:SetEnabled(not isSection)
    row.background:SetColorTexture(1, 1, 1, (not isSection and data.index % 2 == 0) and 0.04 or 0)
    row.selected:SetShown(not isSection and options.isSelected and options.isSelected(data) or false)
    if isSection then
      row.sectionText:SetText(data.section)
    end
    for index, column in ipairs(columns) do
      local cell = row.cells[index]
      cell:SetShown(not isSection)
      if not isSection then
        if cell.icon then
          cell.icon:Hide()
        end
        if cell.bar then
          cell.bar:Hide()
        end
        cell.text:ClearAllPoints()
        cell.text:SetPoint("LEFT")
        cell.text:SetPoint("RIGHT")
        if column.render then
          column.render(cell, data)
        else
          local value = column.text and column.text(data) or data[column.key]
          cell.text:SetText(value ~= nil and tostring(value) or "")
          cell.text:SetTextColor(((column.color and column.color(data)) or UI.WHITE):GetRGB())
        end
      end
    end
  end

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(UI.ROW_HEIGHT)
  view:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(scroll, scrollBar, view)

  local function layout()
    computeLayout()
    for index, button in ipairs(header.cells) do
      local position = positions[index]
      button:ClearAllPoints()
      button:SetPoint("LEFT", position.x, 0)
      button:SetSize(position.width, HEADER_HEIGHT)
    end
    scroll:ForEachFrame(function(row)
      if row.cells then
        placeCells(row)
      end
    end)
  end
  frame:SetScript("OnSizeChanged", layout)

  local function sortValue(column, row)
    if column.sort then
      return column.sort(row)
    end
    return row[column.key]
  end

  function tbl:SetRows(rows)
    self.rows = rows
    self:Refresh()
  end

  -- Sorts and redraws, keeping the scroll position.
  function tbl:Refresh()
    local sortColumn
    for _, column in ipairs(columns) do
      if column.key == self.sortKey then
        sortColumn = column
      end
    end

    local sorted = {}
    for _, row in ipairs(self.rows) do
      sorted[#sorted + 1] = row
    end
    if sortColumn then
      table.sort(sorted, function(a, b)
        local first, second = sortValue(sortColumn, a), sortValue(sortColumn, b)
        if first ~= second then
          -- Unknown values go last in either direction.
          if first == nil or second == nil then
            return second == nil
          end
          if self.descending then
            return defaultSort(second, first)
          end
          return defaultSort(first, second)
        end
        return defaultSort(a.name, b.name)
      end)
    end

    local list = {}
    if options.section then
      for _, name in ipairs(options.sections) do
        local members = {}
        for _, row in ipairs(sorted) do
          if options.section(row) == name then
            members[#members + 1] = row
          end
        end
        if #members > 0 then
          list[#list + 1] = { section = ("%s · %d"):format(name, #members) }
          for index, row in ipairs(members) do
            row.index = index
            list[#list + 1] = row
          end
        end
      end
    else
      for index, row in ipairs(sorted) do
        row.index = index
        list[index] = row
      end
    end

    for index, column in ipairs(columns) do
      local button = header.cells[index]
      local active = column.key == self.sortKey
      button.arrow:SetText(active and (self.descending and "v" or "^") or "")
    end
    scroll:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants.RetainScrollPosition)
  end

  layout()
  return tbl
end
