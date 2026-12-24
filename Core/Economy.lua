local _, ns = ...

local Economy = {}
ns.Economy = Economy

local MAX_COPPER = 1e13

local function Whole(value, lower, upper)
  return type(value) == "number" and value >= lower and value <= upper and value % 1 == 0
end

function Economy.Proceeds(money, deposit)
  if Whole(money, 1, MAX_COPPER) and Whole(deposit, 0, money - 1) then return money - deposit end
end

-- A blank input is unknown. A numeric zero means that the seller spent nothing on materials.
function Economy.ParseCost(text)
  if type(text) ~= "string" then return nil, false end
  text = text:match("^%s*(.-)%s*$")
  if text == "" then return nil, true end
  local gold, fraction = text:match("^(%d+)[.,](%d%d?%d?%d?)$")
  if not gold then gold, fraction = text:match("^(%d+)$"), "" end
  if not gold then return nil, false end
  local copper = tonumber(gold) * 10000 + tonumber(fraction .. string.rep("0", 4 - #fraction))
  if Whole(copper, 0, MAX_COPPER) then return copper, true end
  return nil, false
end

-- Per-profession wire rows: skill line, sales, proceeds, costed sales, costed proceeds, material cost.
function Economy.Totals(receipts, previous)
  local bySkill = {}
  for _, row in ipairs(previous or {}) do bySkill[row[1]] = { unpack(row) } end
  for _, sale in ipairs(receipts) do
    local skill = sale.skill
    if skill then
      local row = bySkill[skill] or { skill, 0, 0, 0, 0, 0 }
      row[2], row[3] = row[2] + 1, row[3] + sale.proceeds
      if sale.cost then
        row[4], row[5], row[6] = row[4] + 1, row[5] + sale.proceeds, row[6] + sale.cost
      end
      bySkill[skill] = row
    end
  end
  local rows = {}
  for _, skill in ipairs(ns.Professions.ORDER) do
    if bySkill[skill] then rows[#rows + 1] = bySkill[skill] end
  end
  return rows
end

function Economy.Validate(raw, now)
  if type(raw) ~= "table" or not Whole(raw.ts, 1000, (now + 301) * 1000)
    or type(raw.p) ~= "table" or #raw.p > #ns.Professions.ORDER then return nil end
  local count = #raw.p
  for index in pairs(raw.p) do
    if not Whole(index, 1, count) then return nil end
  end
  local rows, seen = {}, {}
  for index = 1, count do
    local row = raw.p[index]
    if type(row) ~= "table" or not Whole(row[1], 1, 10000)
      or not ns.Professions.SKILL_LINES[row[1]] or seen[row[1]]
      or not Whole(row[2], 1, 1e7) or not Whole(row[3], row[2], MAX_COPPER)
      or not Whole(row[4], 0, row[2]) or not Whole(row[5], row[4], row[3] - (row[2] - row[4]))
      or not Whole(row[6], 0, MAX_COPPER)
      or (row[4] == row[2] and row[5] ~= row[3])
      or (row[4] == 0 and (row[5] ~= 0 or row[6] ~= 0)) then return nil end
    rows[#rows + 1] = { row[1], row[2], row[3], row[4], row[5], row[6] }
    seen[row[1]] = true
  end
  return { ts = raw.ts, p = rows }
end

function Economy.Digest(guild)
  local digest = {}
  for key, record in pairs(guild.professionSales or {}) do digest[key] = record.ts end
  return digest
end
