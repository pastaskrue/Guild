local _, ns = ...

-- Turns numbers, strings, booleans and nested tables into a compact string for addon messages, and
-- back. Decode returns nil for anything malformed.
--   i<base 36>;   whole number        d<number>;   other number
--   s<length>:…   string              T / F        true / false
--   { … }         table: key, value, key, value, …
local Codec = {}
ns.Codec = Codec

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local MAX_DEPTH = 10

function Codec.ToBase36(number)
  local negative = number < 0
  number = math.abs(number)
  local text = ""
  repeat
    local digit = number % 36
    text = DIGITS:sub(digit + 1, digit + 1) .. text
    number = (number - digit) / 36
  until number == 0
  return negative and "-" .. text or text
end

local encodeValue

local function encodeTable(value, parts, depth)
  if depth > MAX_DEPTH then
    error("table too deep")
  end
  parts[#parts + 1] = "{"
  for key, item in pairs(value) do
    encodeValue(key, parts, depth)
    encodeValue(item, parts, depth)
  end
  parts[#parts + 1] = "}"
end

function encodeValue(value, parts, depth)
  local kind = type(value)
  if kind == "number" then
    if value == math.floor(value) and math.abs(value) < 2 ^ 53 then
      parts[#parts + 1] = "i" .. Codec.ToBase36(value) .. ";"
    else
      parts[#parts + 1] = ("d%.17g;"):format(value)
    end
  elseif kind == "string" then
    parts[#parts + 1] = "s" .. #value .. ":" .. value
  elseif kind == "boolean" then
    parts[#parts + 1] = value and "T" or "F"
  elseif kind == "table" then
    encodeTable(value, parts, depth + 1)
  else
    error("can't encode a " .. kind)
  end
end

function Codec.Encode(value)
  local parts = {}
  encodeValue(value, parts, 0)
  return table.concat(parts)
end

-- Returns the value and the position after it, or nil.
local function decodeValue(text, position, depth)
  local mark = text:sub(position, position)
  if mark == "i" then
    -- tonumber only reads unsigned numbers in base 36, so the sign is handled here.
    local sign, digits, after = text:match("^(%-?)(%w+);()", position + 1)
    local number = digits and tonumber(digits, 36)
    if number then
      return sign == "-" and -number or number, after
    end
  elseif mark == "d" then
    local digits, after = text:match("^([^;]+);()", position + 1)
    local number = digits and tonumber(digits)
    if number then
      return number, after
    end
  elseif mark == "s" then
    local length, start = text:match("^(%d+):()", position + 1)
    length = tonumber(length)
    if length and start + length - 1 <= #text then
      return text:sub(start, start + length - 1), start + length
    end
  elseif mark == "T" or mark == "F" then
    return mark == "T", position + 1
  elseif mark == "{" and depth < MAX_DEPTH then
    local result = {}
    position = position + 1
    while text:sub(position, position) ~= "}" do
      local key, value
      key, position = decodeValue(text, position, depth + 1)
      if key == nil then
        return
      end
      value, position = decodeValue(text, position, depth + 1)
      if value == nil then
        return
      end
      result[key] = value
    end
    return result, position + 1
  end
end

function Codec.Decode(text)
  local ok, value, position = pcall(decodeValue, text, 1, 0)
  if ok and value ~= nil and position == #text + 1 then
    return value
  end
end
