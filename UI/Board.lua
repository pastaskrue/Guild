-- Places fixed dashboard boxes in twelve columns. If rows need more height than the window has,
-- the board scrolls and maintains a minimum row height.
local _, ns = ...
local W, UI, Grid = ns.Widgets, ns.UI, ns.Grid

local MIN_ROW = 30
local SCROLLBAR = 14

function UI.Board(parent, opts)
  local board = ns.CreateFrame("Frame", nil, parent)
  board:SetAllPoints()
  board.placed = {}
  local boxes = {}

  local scroll = ns.CreateFrame("ScrollFrame", nil, board, "UIPanelScrollFrameTemplate")
  scroll:SetAllPoints()
  local content = ns.CreateFrame("Frame", nil, scroll)
  content:SetSize(1, 1)
  scroll:SetScrollChild(content)
  W.SlimScrollBar(scroll, 4)
  board.Scroll, board.Content = scroll, content

  function board:Add(key, box)
    boxes[key] = box
    box.opts = {}
  end

  function board:Apply()
    local layout = Grid.Copy(opts.default())
    local rows = math.max(Grid.PAGE, Grid.Rows(layout))
    local cellHeight = ((self:GetHeight() or 0) + W.GAP) / rows
    local scrolls = cellHeight < MIN_ROW
    local ch = math.max(MIN_ROW, cellHeight)
    local cw = ((self:GetWidth() or 0) - (scrolls and SCROLLBAR or 0) + W.GAP) / Grid.COLS
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", scrolls and -SCROLLBAR or 0, 0)
    content:SetSize(math.max(1, Grid.COLS * cw - W.GAP), math.max(1, rows * ch - W.GAP))
    local bar = scroll.ScrollBar
    if type(bar) == "table" and bar.SetShown then bar:SetShown(scrolls) end
    for key in pairs(self.placed) do self.placed[key] = nil end
    for _, item in ipairs(layout) do
      local box = boxes[item.k]
      -- The gamepad interface can resize the board during construction.
      if box then
        self.placed[item.k] = item
        box.opts = item.o or {}
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", content, "TOPLEFT", item.x * cw, -item.y * ch)
        box:SetSize(math.max(1, item.w * cw - W.GAP), math.max(1, item.h * ch - W.GAP))
        box:Show()
      end
    end
    for key, box in pairs(boxes) do
      if not self.placed[key] then box:Hide() end
    end
  end

  board:SetScript("OnSizeChanged", function() board:Apply() end)
  return board
end
