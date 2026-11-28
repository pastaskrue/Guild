local ns, t = ...

t.test("IsInteger accepts whole numbers within the range only", function()
  t.equal(ns.IsInteger(5, 1, 10), true)
  t.equal(ns.IsInteger(1, 1, 10), true)
  t.equal(ns.IsInteger(10, 1, 10), true)
  t.equal(ns.IsInteger(0, 1, 10), false)
  t.equal(ns.IsInteger(11, 1, 10), false)
  t.equal(ns.IsInteger(2.5, 1, 10), false)
  t.equal(ns.IsInteger("5", 1, 10), false)
  t.equal(ns.IsInteger(nil, 1, 10), false)
  t.equal(ns.IsInteger(0 / 0, 1, 10), false)
end)

t.test("IsIDList wants sorted, unique, whole IDs", function()
  t.equal(ns.IsIDList({}, 100, 5), true)
  t.equal(ns.IsIDList({ 1, 5, 99 }, 100, 5), true)
  t.equal(ns.IsIDList({ 5, 1 }, 100, 5), false)
  t.equal(ns.IsIDList({ 1, 1 }, 100, 5), false)
  t.equal(ns.IsIDList({ 1, 101 }, 100, 5), false)
  t.equal(ns.IsIDList({ 1, 2, 3 }, 100, 2), false)
  t.equal(ns.IsIDList({ 1, 2, x = 3 }, 100, 5), false)
  t.equal(ns.IsIDList({ [1] = 1, [3] = 3 }, 100, 5), false)
  t.equal(ns.IsIDList("1,2", 100, 5), false)
end)

t.test("callbacks reach every listener in order", function()
  local heard = {}
  ns.On("TestEvent", function(value)
    heard[#heard + 1] = "a" .. value
  end)
  ns.On("TestEvent", function(value)
    heard[#heard + 1] = "b" .. value
  end)
  ns.Fire("TestEvent", 1)
  ns.Fire("NobodyListens")
  t.equal(heard, { "a1", "b1" })
end)
