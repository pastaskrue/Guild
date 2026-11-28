local _, ns = ...
local UI = ns.UI

-- A small virtual list: a fixed pool of rows showing items[offset + 1 ...], scrolled with the mouse
-- wheel or an optional scrollbar.
--   renderRow(row, item, index)   fills a row
--   onSelect(item)                makes the rows clickable buttons
--   options = { rowHeight, scrollbar, textOnly (no icon or highlight) }

local ROW_HEIGHT = 22
local VISIBLE_ROWS = 14

function UI.SimpleList(parent, topLeft, bottomRight, renderRow, onSelect, options)
  options = options or {}
  local rowHeight = options.rowHeight or ROW_HEIGHT
  local list = CreateFrame("Frame", nil, parent)
  list:SetPoint("TOPLEFT", unpack(topLeft))
  list:SetPoint("BOTTOMRIGHT", unpack(bottomRight))
  list.rows, list.items, list.offset = {}, {}, 0
  local maxOffset = 0

  local bar
  if options.scrollbar then
    bar = CreateFrame("EventFrame", nil, list, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 0)
    bar:SetHideIfUnscrollable(true)
    bar:Init(1, 1)
  end

  for index = 1, VISIBLE_ROWS do
    local row = CreateFrame(onSelect and "Button" or "Frame", nil, list)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
    row:SetPoint("TOPRIGHT", 0, -(index - 1) * rowHeight)
    row:SetHeight(rowHeight)
    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()
    if not options.textOnly then
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(16, 16)
      row.icon:SetPoint("LEFT", 6, 0)
    end
    row.text = UI.Text(row, "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", 29, 0)
    row.text:SetPoint("RIGHT", -65, 0)
    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.detail:SetPoint("RIGHT", -6, 0)
    if onSelect then
      if not options.textOnly then
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      end
      row:SetScript("OnClick", function(self)
        if self.item then
          onSelect(self.item)
        end
      end)
    end
    list.rows[index] = row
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

    for index, row in ipairs(list.rows) do
      local item = index <= visible and list.items[list.offset + index] or nil
      row.item = item
      row:SetShown(item ~= nil)
      if item then
        renderRow(row, item, list.offset + index)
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
