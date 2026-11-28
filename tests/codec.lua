local ns, t = ...
local Codec = ns.Codec

local function roundTrip(value)
  return Codec.Decode(Codec.Encode(value))
end

t.test("whole numbers survive in base 36, negative ones too", function()
  for _, number in ipairs({ 0, 1, 35, 36, 1295, 2147483647, -1, -36, 1764160000 }) do
    t.equal(roundTrip(number), number, tostring(number))
  end
  t.equal(Codec.Encode(35), "iz;")
  t.equal(Codec.Encode(36), "i10;")
end)

t.test("other numbers keep their value", function()
  t.equal(roundTrip(1.5), 1.5)
  t.equal(roundTrip(-0.25), -0.25)
end)

t.test("strings keep separators and pipes", function()
  for _, text in ipairs({ "", "Name-Realm", "a;b:c{d}e", "|cffffffffItem|r", "12:34" }) do
    t.equal(roundTrip(text), text, text)
  end
end)

t.test("booleans and nested tables survive", function()
  local value = { 1, "two", true, false, { name = "x", ids = { 3, 5, 8 } }, [100] = { rank = 225, max = 300 } }
  t.equal(roundTrip(value), value)
end)

t.test("a record message survives", function()
  local message = { "recipes", "Player-1234-0ABCDEF0", 1764160000, "Player-1234-0ABCDEF0", { [171] = { base = 171, ids = { 2329, 2330 } } } }
  t.equal(roundTrip(message), message)
end)

t.test("malformed text decodes to nil", function()
  for _, text in ipairs({ "", "x", "i;", "iz", "s5:abc", "{i1;", "{i1;}", "i1;i2;", "{", "d;", "s-1:" }) do
    t.equal(Codec.Decode(text), nil, text)
  end
end)

t.test("tables nested too deep are refused", function()
  local deep = {}
  local current = deep
  for _ = 1, 12 do
    current[1] = {}
    current = current[1]
  end
  t.equal(pcall(Codec.Encode, deep), false)
  t.equal(Codec.Decode(("{i1;"):rep(12) .. "T" .. ("}"):rep(12)), nil)
end)
