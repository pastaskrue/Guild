-- Dimensions and layout data shared by the fixed dashboard boards.
local _, ns = ...

local Grid = { COLS = 12, PAGE = 12 }
ns.Grid = Grid

-- The rows the layout reaches down to
function Grid.Rows(layout)
  local rows = 0
  for _, item in ipairs(layout) do rows = math.max(rows, item.y + item.h) end
  return rows
end

function Grid.Copy(layout)
  local out = {}
  for i, item in ipairs(layout) do
    local o
    if item.o then
      o = {}
      for key, value in pairs(item.o) do o[key] = value end
    end
    out[i] = { k = item.k, x = item.x, y = item.y, w = item.w, h = item.h, o = o }
  end
  return out
end
