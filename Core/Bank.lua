-- The guild bank as Guild knows it, pure. The game only tells about the bank while its window is open
-- at a guild banker, and of each log (one per bank tab, one for the money) only the newest entries, each
-- with an age in whole hours. So every reading is kept and joined to what is known (Game/Bank.lua reads,
-- Game/Sync.lua shares readings between Guild users):
--   guild.bank = {
--     v = 1, at = time of the newest reading, by = who read it,
--     money = copper at that reading, samples = { { ts, c } } the money at every reading it changed,
--     cost = copper the next tab costs (nil: not read, 0: none to buy),
--     tabs = { [n] = { name, icon, text, at, slots = { [slot] = { i = item string, id, nm = name, n = count } } } },
--     logs = { money = { Entry }, ["1"] = { Entry }, ... }   oldest first
--     mine = { [nameKey] = { at, gold = copper left today (-1: no limit),
--                            tabs = { [n] = { view, deposit, limit, left } } } }   never shared
--   }
--   Entry = { k = kind as the game names it ("deposit", "withdraw", "move", "repair", "buyTab", ...) or "gap",
--             w = who, i = item string, id = item id, nm = item name, n = count, a = bank tab, b = tab moved to,
--             c = copper, ts = when (reading time minus the age), at = time of the reading, by = who read it }
-- Everything the game hands over is kept, also what no view shows yet (whole item strings, the contents of
-- every tab, tab texts and icons). A "gap" stands where entries may be missing: a reading came back full and
-- joined nothing known before it.
local _, ns = ...

local Bank = {}
ns.Bank = Bank

Bank.VERSION = 1
Bank.LOG_LIMIT = 25     -- a log this long may have lost older entries (the server keeps no more)
Bank.MAX_ENTRIES = 3000 -- kept per log
Bank.MAX_SAMPLES = 600
Bank.MAX_TABS = 12
Bank.SLOTS = 98
Bank.MONEY = "money"
Bank.WIRE_ENTRIES = 240 -- recent log entries per shared snapshot
local TAB_PART_SLOTS, LOG_PART_ENTRIES = 20, 20
local LOG_OVERLAP = 6 * 3600

-- money kinds by what they do to the bank's gold
Bank.PLUS = { deposit = true, depositSummary = true, refundRename = true }
Bank.MINUS = { withdraw = true, repair = true, withdrawForTab = true, buyRename = true }

-- Forever can report an enormous positive sentinel for an unlimited daily withdrawal.
local NO_LIMIT_FROM = 2 ^ 40
function Bank.Unlimited(gold)
  return type(gold) == "number" and (gold < 0 or gold >= NO_LIMIT_FROM)
end

-- kinds that leave the bank's gold as it is: a tab bought with the bank's gold logs the gold leaving
-- as "withdrawForTab" and then the purchase itself as "buyTab" (the same amount, paid by the buyer)
Bank.NEUTRAL = { buyTab = true }

local floor, max, min, abs = math.floor, math.max, math.min, math.abs

function Bank.Get(guild)
  if type(guild.bank) ~= "table" then guild.bank = {} end
  local bank = guild.bank
  bank.v = bank.v or Bank.VERSION
  if type(bank.tabs) ~= "table" then bank.tabs = {} end
  if type(bank.logs) ~= "table" then bank.logs = {} end
  if type(bank.samples) ~= "table" then bank.samples = {} end
  if type(bank.mine) ~= "table" then bank.mine = {} end
  return bank
end

-- "item:13446::::::::60" and 13446 from an item link (or item string); nil for anything else
function Bank.ItemOf(link)
  if type(link) ~= "string" then return nil end
  local item = link:match("(item:[%-%d:]+)")
  if not item then return nil end
  item = item:gsub(":+$", "")
  local id = tonumber(item:match("^item:(%d+)"))
  if not id then return nil end
  return item, id, link:match("%[(.-)%]")
end

-- How far two readings may disagree about when an entry happened: ages come in whole hours, older ones
-- in days and months of thirty days
local function Slack(e)
  return 2 * 3600 + 0.1 * max(0, (e.at or e.ts) - e.ts)
end

local function Same(x, y)
  if x.k ~= y.k or x.k == "gap" then return false end
  if x.w ~= y.w or x.id ~= y.id or x.n ~= y.n or x.c ~= y.c or x.a ~= y.a or x.b ~= y.b then return false end
  return abs(x.ts - y.ts) <= max(Slack(x), Slack(y))
end
Bank.Same = Same

-- First index from `from` on where list holds entry, nil once the list is past its time
local function FindAhead(list, from, entry)
  local limit = entry.ts + Slack(entry)
  for index = from, #list do
    local other = list[index]
    if other.k ~= "gap" then
      if Same(other, entry) then return index end
      if other.ts - Slack(other) > limit then return nil end
    end
  end
  return nil
end

-- Joins two runs of one log (each oldest first, each a stretch of what really happened, with "gap"
-- where something may be missing). Returns the joined run and how many entries of `theirs` were new.
function Bank.Merge(mine, theirs)
  local out, added = {}, 0
  local i, j = 1, 1
  local function Mine() out[#out + 1] = mine[i] i = i + 1 end
  local function Theirs()
    if theirs[j].k ~= "gap" then added = added + 1 end
    out[#out + 1] = theirs[j]
    j = j + 1
  end
  -- a gap of one side goes when the other side knows what stood right before the entry after it
  local function Gap(own, ownIndex, other, otherIndex, takeOther)
    local gap, after = own[ownIndex], own[ownIndex + 1]
    local found = after and after.k ~= "gap" and FindAhead(other, otherIndex, after)
    if found then
      while otherIndex < found do
        takeOther()
        otherIndex = otherIndex + 1
      end
      if not (found > 1 and other[found - 1].k ~= "gap") then out[#out + 1] = gap end
    else
      while other[otherIndex] and other[otherIndex].k ~= "gap" and other[otherIndex].ts < gap.ts do
        takeOther()
        otherIndex = otherIndex + 1
      end
      out[#out + 1] = gap
    end
  end
  while mine[i] or theirs[j] do
    local a, b = mine[i], theirs[j]
    if not a then
      Theirs()
    elseif not b then
      Mine()
    elseif a.k == "gap" then
      Gap(mine, i, theirs, j, Theirs)
      i = i + 1
    elseif b.k == "gap" then
      Gap(theirs, j, mine, i, Mine)
      j = j + 1
    elseif Same(a, b) then
      -- one entry, read twice: the first reading stays (its time was taken closer to the event)
      if not a.i and b.i then a.i, a.nm = b.i, b.nm end
      out[#out + 1] = a
      i, j = i + 1, j + 1
    else
      local inTheirs, inMine = FindAhead(theirs, j + 1, a), FindAhead(mine, i + 1, b)
      if inTheirs and (not inMine or inTheirs - j <= inMine - i) then
        while j < inTheirs do Theirs() end
      elseif inMine then
        while i < inMine do Mine() end
      elseif a.ts <= b.ts then
        Mine()
      else
        Theirs()
      end
    end
  end
  -- no gap at the start or the end, never two in a row; the oldest entries go when the log grows too long
  local clean = {}
  for _, entry in ipairs(out) do
    local last = clean[#clean]
    if entry.k ~= "gap" or (last and last.k ~= "gap") then clean[#clean + 1] = entry end
  end
  if clean[#clean] and clean[#clean].k == "gap" then clean[#clean] = nil end
  local over = #clean - Bank.MAX_ENTRIES
  if over > 0 then
    local kept = {}
    for index = over + 1, #clean do kept[#kept + 1] = clean[index] end
    if kept[1] and kept[1].k == "gap" then table.remove(kept, 1) end
    clean = kept
  end
  return clean, added
end

-- A log as the game returned it (oldest first) as a run to merge: with a gap in front when it came back
-- full, since older entries may have dropped out of it
function Bank.Run(entries, limit)
  local run = {}
  if #entries >= (limit or Bank.LOG_LIMIT) then run[1] = { k = "gap", ts = entries[1].ts } end
  for _, entry in ipairs(entries) do run[#run + 1] = entry end
  return run
end

local function SameSlots(x, y)
  for slot = 1, Bank.SLOTS do
    local p, q = x[slot], y[slot]
    if (p == nil) ~= (q == nil) then return false end
    if p and (p.i ~= q.i or p.n ~= q.n) then return false end
  end
  return true
end

local pendingReads = setmetatable({}, { __mode = "k" })

-- Commit fragmented tab contents and log runs only after all their parts arrive.
local function CompleteParts(bank, key, at, part, items)
  local pending = pendingReads[bank]
  local state = pending and pending[key]
  if state and state.at > at then return nil end
  local number, total, id = part[1], part[2], part[3]
  if not state or state.at ~= at or state.total ~= total or state.id ~= id then
    if not pending then
      pending = {}
      pendingReads[bank] = pending
    end
    state = { at = at, total = total, id = id, count = 0, parts = {} }
    pending[key] = state
  end
  if not state.parts[number] then
    state.parts[number] = items
    state.count = state.count + 1
  end
  if state.count == total then
    pending[key] = nil
    return state.parts
  end
end

-- Takes a reading in: { at, by, money, tabs = { [n] = { name, icon, text, slots } }, logs = { key = run } }.
-- Logs are joined whatever their age; money and tabs only count from a reading newer than the known one.
-- Returns true when anything changed.
function Bank.Apply(bank, reading)
  local changed = false
  local at = reading.at or 0
  local logs = reading.logs or {}
  for key, fragment in pairs(reading.logParts or {}) do
    local parts = CompleteParts(bank, "logs:" .. key, at, fragment.part, fragment.entries)
    if parts then
      local run = {}
      for _, entries in ipairs(parts) do
        for _, entry in ipairs(entries) do run[#run + 1] = entry end
      end
      logs[key] = run
    end
  end
  for key, run in pairs(logs) do
    if #run > 0 then
      local merged, added = Bank.Merge(bank.logs[key] or {}, run)
      if added > 0 or #merged ~= #(bank.logs[key] or {}) then changed = true end
      bank.logs[key] = merged
    end
  end
  if type(reading.money) == "number" then
    local last = bank.samples[#bank.samples]
    if at >= (bank.at or 0) then
      if bank.money ~= reading.money then changed = true end
      bank.money = reading.money
      if not last or last.c ~= reading.money then
        bank.samples[#bank.samples + 1] = { ts = at, c = reading.money }
        while #bank.samples > Bank.MAX_SAMPLES do table.remove(bank.samples, 1) end
      end
    end
  end
  if type(reading.cost) == "number" and at >= (bank.at or 0) and bank.cost ~= reading.cost then
    bank.cost, changed = reading.cost, true
  end
  for index, tab in pairs(reading.tabs or {}) do
    local known = bank.tabs[index] or {}
    local tabAt = tab.at or at
    if at >= (known.at or 0) then
      if tab.name and (known.name ~= tab.name or known.icon ~= tab.icon) then
        known.name, known.icon, changed = tab.name, tab.icon, true
      end
      if tab.text ~= nil and known.text ~= tab.text then known.text, changed = tab.text, true end
    end
    if tab.slots and (not known.slots or tabAt >= (known.at or 0)) then
      local slots = tab.slots
      if tab.part then
        local parts = CompleteParts(bank, "tabs:" .. index, tabAt, tab.part, slots)
        slots = nil
        if parts then
          slots = {}
          for _, items in ipairs(parts) do
            for slot, entry in pairs(items) do slots[slot] = entry end
          end
        end
      else
        local pending = pendingReads[bank]
        local key = "tabs:" .. index
        if pending and pending[key] and pending[key].at <= tabAt then pending[key] = nil end
      end
      if slots then
        if not known.slots or not SameSlots(known.slots, slots) then changed = true end
        known.slots, known.at = slots, tabAt
      end
    end
    known.at = known.at or tabAt
    bank.tabs[index] = known
  end
  if at > (bank.at or 0) then
    bank.at, bank.by = at, (reading.by ~= "" and reading.by) or bank.by
    changed = true
  end
  return changed
end

-- Slots in use in a tab, nil while its contents were never read
function Bank.Used(tab)
  if type(tab) ~= "table" or type(tab.slots) ~= "table" then return nil end
  local used = 0
  for _ in pairs(tab.slots) do used = used + 1 end
  return used
end

local function LogStarts(logs, since, limit)
  local picked, total = {}, 0
  for key, log in pairs(logs) do
    local first = #log + 1
    while first > 1 and (log[first - 1].k == "gap" or log[first - 1].ts > since) do first = first - 1 end
    picked[key] = first
    total = total + (#log - first + 1)
  end
  local keep = min(1, limit / max(1, total))
  for key, log in pairs(logs) do
    local first = picked[key]
    if keep < 1 then first = #log - floor((#log - first + 1) * keep) + 1 end
    while log[first] and log[first].k == "gap" do first = first + 1 end
    picked[key] = first
  end
  return picked
end

-- What a Guild user says about their bank data in the summary after login (Game/Sync.lua)
function Bank.Digest(bank)
  if type(bank) ~= "table" or type(bank.logs) ~= "table" or not bank.at then return nil end
  local newest, count, logs = 0, 0, {}
  local starts = LogStarts(bank.logs, -LOG_OVERLAP, Bank.WIRE_ENTRIES)
  for key, log in pairs(bank.logs) do
    local known, available = 0, 0
    for index, entry in ipairs(log) do
      if entry.k ~= "gap" then
        known = known + 1
        if index >= starts[key] then available = available + 1 end
        if entry.ts > newest then newest = entry.ts end
      end
    end
    logs[key] = { known, available }
    count = count + known
  end
  local tabs = {}
  for index, tab in pairs(bank.tabs or {}) do
    if type(tab.slots) == "table" then tabs[tostring(index)] = tab.at or bank.at end
  end
  return { at = bank.at, ts = newest, n = count, tabs = tabs, logs = logs }
end

-- Compare each log against the number of entries the normal catch-up excerpt can send.
function Bank.NeedsHistory(mine, theirs)
  if type(mine) ~= "table" or type(theirs) ~= "table" or type(theirs.logs) ~= "table" then return false end
  for key, sizes in pairs(mine.logs or {}) do
    local known = theirs.logs[key]
    local count = type(known) == "table" and tonumber(known[1]) or 0
    if sizes[2] > count then return true end
  end
  return false
end

-- True when `mine` knows something `theirs` (a digest, nil: nothing) does not
function Bank.Newer(mine, theirs)
  if type(mine) ~= "table" then return false end
  if type(theirs) ~= "table" then return true end
  if (mine.at or 0) > (tonumber(theirs.at) or 0) or (mine.ts or 0) > (tonumber(theirs.ts) or 0) then return true end
  if type(theirs.tabs) == "table" then
    for index, at in pairs(mine.tabs or {}) do
      if at > (tonumber(theirs.tabs[index]) or 0) then return true end
    end
  end
  return Bank.NeedsHistory(mine, theirs)
end

-- The part of the bank to share: money, tabs (with contents unless slots == false) and of every log
-- the entries after `since`, the newest `limit` in all. A log cut off that way starts with a gap.
function Bank.Excerpt(bank, since, limit, slots)
  local wire = { at = bank.at, by = bank.by, money = bank.money, cost = bank.cost, tabs = {}, logs = {} }
  for index, tab in pairs(bank.tabs) do
    wire.tabs[tostring(index)] = { name = tab.name, icon = tab.icon, text = tab.text, at = tab.at,
      slots = slots ~= false and tab.slots and Bank.PackSlots(tab.slots) or nil }
  end
  local picked = LogStarts(bank.logs, (since or 0) - LOG_OVERLAP, limit or Bank.WIRE_ENTRIES)
  for key, log in pairs(bank.logs) do
    local first = picked[key]
    if first <= #log then
      local run = {}
      if first > 1 then run[1] = { k = "gap", ts = log[first].ts } end
      for index = first, #log do
        local e = log[index]
        run[#run + 1] = { k = e.k, w = e.w, i = e.i, nm = e.nm, n = e.n, a = e.a, b = e.b, c = e.c, ts = e.ts,
          at = e.at ~= bank.at and e.at or nil, by = e.by ~= bank.by and e.by or nil }
      end
      wire.logs[key] = run
    end
  end
  return wire
end

-- Share the normal wire format when it fits, or send the same snapshot in smaller BANK messages.
-- Older clients read the balance and complete tabs and logs, and ignore their fragments.
function Bank.ShareParts(bank, since, fits)
  local wire = Bank.Excerpt(bank, since)
  if fits(wire) then return { wire } end
  local parts = {}
  local function Add(part)
    part.at, part.by = wire.at, wire.by
    if not fits(part) then return false end
    parts[#parts + 1] = part
    return true
  end
  Add({ money = wire.money, cost = wire.cost })
  for index = 1, Bank.MAX_TABS do
    local key = tostring(index)
    local tab = wire.tabs[key]
    if tab and not Add({ tabs = { [key] = tab } }) and tab.slots then
      local width = TAB_PART_SLOTS * 4
      local total = math.ceil(#tab.slots / width)
      for number = 1, total do
        local slots = {}
        for i = (number - 1) * width + 1, min(number * width, #tab.slots) do slots[#slots + 1] = tab.slots[i] end
        Add({ tabs = { [key] = { name = tab.name, icon = tab.icon, text = tab.text, at = tab.at,
          part = { number, total, slots } } } })
      end
    end
  end
  for key, run in pairs(wire.logs) do
    if not Add({ logs = { [key] = run } }) then
      local total = math.ceil(#run / LOG_PART_ENTRIES)
      -- A complete catch-up run and an incremental run may use the same reading timestamp.
      local id = #run .. ":" .. run[1].ts
      for number = 1, total do
        local entries = {}
        for i = (number - 1) * LOG_PART_ENTRIES + 1, min(number * LOG_PART_ENTRIES, #run) do
          entries[#entries + 1] = run[i]
        end
        Add({ logParts = { [key] = { number, total, id, entries } } })
      end
    end
  end
  return parts
end

-- Tab contents for the wire: { slot, item string, count, name, ... } in one flat list
function Bank.PackSlots(slots)
  local flat = {}
  for slot = 1, Bank.SLOTS do
    local s = slots[slot]
    if s then
      flat[#flat + 1] = slot
      flat[#flat + 1] = s.i
      flat[#flat + 1] = s.n or 1
      flat[#flat + 1] = s.nm or ""
    end
  end
  return flat
end

local function Text(value, length)
  if type(value) ~= "string" or value == "" or #value > length then return nil end
  return value
end

local function Whole(value, low, high)
  if type(value) ~= "number" or value ~= value or value < low or value > high then return nil end
  return floor(value)
end

local function UnpackSlots(flat)
  if type(flat) ~= "table" then return nil end
  local slots = {}
  for index = 1, min(#flat, Bank.SLOTS * 4), 4 do
    local slot = Whole(flat[index], 1, Bank.SLOTS)
    local item, id = Bank.ItemOf(Text(flat[index + 1], 160))
    if slot and item then
      slots[slot] = { i = item, id = id, n = Whole(flat[index + 2], 1, 100000) or 1, nm = Text(flat[index + 3], 120) }
    end
  end
  return slots
end

local function CleanLog(run, limit, latest, at, by)
  local clean, last = {}, 0
  for index = 1, min(#run, limit) do
    local entry = run[index]
    local ts = type(entry) == "table" and Whole(entry.ts, 1, latest)
    local kind = type(entry) == "table" and Text(entry.k, 24)
    -- Oldest first, as every run is: an entry far out of order would break the joining.
    if ts and kind and kind:match("^%a+$") and ts >= last - 30 * 86400 then
      if kind == "gap" then
        clean[#clean + 1] = { k = "gap", ts = ts }
      else
        local item, id = Bank.ItemOf(Text(entry.i, 160))
        clean[#clean + 1] = { k = kind, w = Text(entry.w, 60), i = item, id = id, nm = item and Text(entry.nm, 120) or nil,
          n = Whole(entry.n, 1, 100000), a = Whole(entry.a, 1, Bank.MAX_TABS), b = Whole(entry.b, 1, Bank.MAX_TABS),
          c = Whole(entry.c, 0, 1e13), ts = ts, at = Whole(entry.at, 1, latest) or at, by = Text(entry.by, 60) or by }
      end
      last = max(last, ts)
    end
  end
  return clean
end

-- A shared reading made safe to take in (Bank.Apply), nil when it is none. sender: who it came from.
function Bank.Validate(wire, sender, now)
  if type(wire) ~= "table" then return nil end
  local latest = now + 86400
  local at = Whole(wire.at, 1, latest)
  if not at then return nil end
  local by = Text(wire.by, 60) or sender
  local reading = { at = at, by = by, money = Whole(wire.money, 0, 1e13), cost = Whole(wire.cost, 0, 1e13),
    tabs = {}, logs = {}, logParts = {} }
  if type(wire.tabs) == "table" then
    for key, tab in pairs(wire.tabs) do
      local index = Whole(tonumber(key), 1, Bank.MAX_TABS)
      if index and type(tab) == "table" then
        local icon = tab.icon
        if type(icon) ~= "number" then icon = Text(icon, 200) end
        local total = type(tab.part) == "table" and Whole(tab.part[2], 1, math.ceil(Bank.SLOTS / TAB_PART_SLOTS))
        local number = total and Whole(tab.part[1], 1, total)
        local part = number and type(tab.part[3]) == "table" and { number, total, by } or nil
        reading.tabs[index] = { name = Text(tab.name, 60), icon = icon, text = Text(tab.text, 600),
          at = Whole(tab.at, 1, at), part = part, slots = UnpackSlots(part and tab.part[3] or tab.slots) }
      end
    end
  end
  if type(wire.logs) == "table" then
    for key, run in pairs(wire.logs) do
      local known = key == Bank.MONEY or Whole(tonumber(key), 1, Bank.MAX_TABS)
      if known and type(run) == "table" then
        local clean = CleanLog(run, 600, latest, at, by)
        if #clean > 0 then reading.logs[tostring(key)] = clean end
      end
    end
  end
  if type(wire.logParts) == "table" then
    for key, chunk in pairs(wire.logParts) do
      local known = key == Bank.MONEY or Whole(tonumber(key), 1, Bank.MAX_TABS)
      if known and type(chunk) == "table" then
        local total = Whole(chunk[2], 1, math.ceil((Bank.WIRE_ENTRIES + 1) / LOG_PART_ENTRIES))
        local number = total and Whole(chunk[1], 1, total)
        local id = Text(chunk[3], 40)
        if number and id and type(chunk[4]) == "table" then
          local clean = CleanLog(chunk[4], LOG_PART_ENTRIES, latest, at, by)
          if #clean > 0 then
            reading.logParts[tostring(key)] = { part = { number, total, id .. "@" .. tostring(by) }, entries = clean }
          end
        end
      end
    end
  end
  return reading
end

-- Views -----------------------------------------------------------------------------------------------

-- The bank's gold after every entry of the money log, newest first as far as it is known for sure:
-- from the money of the newest reading back to the first gap or unknown kind
local function After(bank)
  local after = {}
  local log = bank.logs[Bank.MONEY] or {}
  local money = bank.money
  for index = #log, 1, -1 do
    local e = log[index]
    if not money or e.k == "gap" or not e.c then break end
    after[e] = money
    if Bank.PLUS[e.k] then
      money = money - e.c
    elseif Bank.MINUS[e.k] then
      money = money + e.c
    elseif not Bank.NEUTRAL[e.k] then
      break
    end
  end
  return after
end

-- Every entry of every log, newest first. filter = { kind = "gold" | "items" | nil, tab = n | nil,
-- who = nameKey | nil, since = ts | nil (nothing older) }. Rows are { e = Entry, log = key,
-- after = copper or nil }.
function Bank.Ledger(bank, filter)
  filter = filter or {}
  local after = After(bank)
  local since = filter.since or 0
  local rows = {}
  for key, log in pairs(bank.logs) do
    local isMoney = key == Bank.MONEY
    local shown = (isMoney and filter.kind ~= "items" and not filter.tab)
      or (not isMoney and filter.kind ~= "gold" and (not filter.tab or tostring(filter.tab) == key))
    if shown then
      for index, e in ipairs(log) do
        if (e.ts or 0) >= since then -- nothing older than the days looked at
          if e.k == "gap" then
            if not filter.who then rows[#rows + 1] = { e = e, log = key, index = index } end
          elseif not filter.who or (e.w and ns.Names.Key(e.w) == filter.who) then
            rows[#rows + 1] = { e = e, log = key, index = index, after = after[e] }
          end
        end
      end
    end
  end
  table.sort(rows, function(x, y)
    if x.e.ts ~= y.e.ts then return x.e.ts > y.e.ts end
    if x.log ~= y.log then return x.log < y.log end
    return x.index > y.index
  end)
  return rows
end

-- Sums over the last `days`: { paid, taken, repairs, itemsIn, itemsOut }
function Bank.Sums(bank, now, days)
  local since = now - days * 86400
  local sums = { paid = 0, taken = 0, repairs = 0, itemsIn = 0, itemsOut = 0 }
  for key, log in pairs(bank.logs) do
    for _, e in ipairs(log) do
      if e.k ~= "gap" and e.ts >= since then
        if key == Bank.MONEY then
          if e.k == "repair" then
            sums.repairs = sums.repairs + (e.c or 0)
          elseif Bank.PLUS[e.k] then
            sums.paid = sums.paid + (e.c or 0)
          elseif Bank.MINUS[e.k] then
            sums.taken = sums.taken + (e.c or 0)
          end
        elseif e.k == "deposit" then
          sums.itemsIn = sums.itemsIn + (e.n or 1)
        elseif e.k == "withdraw" then
          sums.itemsOut = sums.itemsOut + (e.n or 1)
        end
      end
    end
  end
  return sums
end

-- The bank's gold over the last `days` as steps: { steps = { { ts, c } } oldest first ("from ts on the
-- bank held c"), start = copper before the first step or nil, days = { [n] = { plus, minus } } with n = 0
-- today, low, high }. nil while no money is known.
function Bank.Chart(bank, now, days)
  if not bank.money then return nil end
  local since = now - days * 86400
  local after = After(bank)
  local log = bank.logs[Bank.MONEY] or {}
  local perDay = {}
  for _, e in ipairs(log) do
    if e.k ~= "gap" and e.ts >= since then
      local day = floor((now - e.ts) / 86400)
      perDay[day] = perDay[day] or { plus = 0, minus = 0 }
      if Bank.PLUS[e.k] then
        perDay[day].plus = perDay[day].plus + (e.c or 0)
      elseif Bank.MINUS[e.k] then
        perDay[day].minus = perDay[day].minus + (e.c or 0)
      end
    end
  end
  -- the sure part of the log, newest first
  local steps, start, oldest, reached = {}, nil, now, false
  for index = #log, 1, -1 do
    local e = log[index]
    if not after[e] then break end
    if e.ts >= since then
      local before = after[e] + (Bank.PLUS[e.k] and -e.c or Bank.MINUS[e.k] and e.c or 0)
      -- a step of the log also says what happened: k = kind, w = who, b = the gold before it
      table.insert(steps, 1, { ts = e.ts, c = after[e], k = e.k, w = e.w, b = before })
      start, oldest = before, e.ts
    else
      if #steps == 0 then start = after[e] end
      reached = true
      break
    end
  end
  -- before it: the money at earlier readings
  if not reached then
    for index = #bank.samples, 1, -1 do
      local sample = bank.samples[index]
      if sample.ts < oldest then
        if sample.ts < since then
          start = sample.c
          break
        end
        table.insert(steps, 1, { ts = sample.ts, c = sample.c })
        start, oldest = nil, sample.ts
      end
    end
  end
  local low, high = bank.money, bank.money
  for _, step in ipairs(steps) do low, high = min(low, step.c), max(high, step.c) end
  if start then low, high = min(low, start), max(high, start) end
  return { steps = steps, start = start, days = perDay, low = low, high = high }
end

-- The steps of a chart worth a mark: every tab bought, and what moved at least `share` of the bank's
-- gold (of the larger of before and after) in one go; repairs never. The `limit` largest, oldest first.
function Bank.Marks(steps, share, limit)
  local picked = {}
  for _, step in ipairs(steps) do
    if step.k and step.b then
      local amount = abs(step.c - step.b)
      local tab = step.k == "buyTab"
      if tab or (step.k ~= "repair" and amount > 0 and amount >= share * max(step.c, step.b)) then
        picked[#picked + 1] = { step = step, amount = amount, tab = tab }
      end
    end
  end
  table.sort(picked, function(x, y)
    if x.tab ~= y.tab then return x.tab end
    if x.amount ~= y.amount then return x.amount > y.amount end
    return x.step.ts > y.step.ts
  end)
  local marks = {}
  for index = 1, min(#picked, limit) do marks[index] = picked[index].step end
  table.sort(marks, function(x, y) return x.ts < y.ts end)
  return marks
end

-- What every member put in and took out over the last `days` (nil: everything known):
-- { { key, name, paid, taken (repairs and tab purchases included), repairs, net = paid - taken,
--     itemsIn, itemsOut, last = time of the newest movement, count } }, in no order
function Bank.Balance(bank, now, days)
  local since = days and now - days * 86400 or 0
  local by, list = {}, {}
  for key, log in pairs(bank.logs) do
    for _, e in ipairs(log) do
      if e.k ~= "gap" and e.w and e.ts >= since then
        local id = ns.Names.Key(e.w)
        local m = by[id]
        if not m then
          m = { key = id, name = e.w, paid = 0, taken = 0, repairs = 0, itemsIn = 0, itemsOut = 0, last = 0, count = 0 }
          by[id] = m
          list[#list + 1] = m
        end
        m.count = m.count + 1
        m.last = max(m.last, e.ts)
        if key == Bank.MONEY then
          if Bank.PLUS[e.k] then
            m.paid = m.paid + (e.c or 0)
          elseif Bank.MINUS[e.k] then
            m.taken = m.taken + (e.c or 0)
            if e.k == "repair" then m.repairs = m.repairs + (e.c or 0) end
          end
        elseif e.k == "deposit" then
          m.itemsIn = m.itemsIn + (e.n or 1)
        elseif e.k == "withdraw" then
          m.itemsOut = m.itemsOut + (e.n or 1)
        end
      end
    end
  end
  for _, m in ipairs(list) do m.net = m.paid - m.taken end
  return list
end

-- The largest withdrawals of the last `days` (nil: all): gold by amount (repairs included), items by
-- count, half of the `limit` rows each where there are both. Rows { e = Entry, log = key }, gold first.
function Bank.Largest(bank, now, days, limit)
  local since = days and now - days * 86400 or 0
  local gold, items = {}, {}
  for key, log in pairs(bank.logs) do
    for _, e in ipairs(log) do
      if e.k ~= "gap" and e.ts >= since then
        if key == Bank.MONEY then
          if Bank.MINUS[e.k] and (e.c or 0) > 0 then gold[#gold + 1] = { e = e, log = key } end
        elseif e.k == "withdraw" then
          items[#items + 1] = { e = e, log = key }
        end
      end
    end
  end
  table.sort(gold, function(x, y)
    if x.e.c ~= y.e.c then return x.e.c > y.e.c end
    return x.e.ts > y.e.ts
  end)
  table.sort(items, function(x, y)
    local p, q = x.e.n or 1, y.e.n or 1
    if p ~= q then return p > q end
    return x.e.ts > y.e.ts
  end)
  local half = floor(limit / 2)
  local golds = min(#gold, max(limit - half, limit - #items))
  local rows = {}
  for index = 1, golds do rows[#rows + 1] = gold[index] end
  for index = 1, min(#items, limit - golds) do rows[#rows + 1] = items[index] end
  return rows
end

-- Slots in use over all tabs whose contents were read, the room of those tabs, and how many tabs there are
function Bank.Slots(bank)
  local used, read, tabs = 0, 0, 0
  for _, tab in pairs(bank.tabs) do
    tabs = tabs + 1
    local count = Bank.Used(tab)
    if count then used, read = used + count, read + 1 end
  end
  return used, read * Bank.SLOTS, tabs
end

-- The same item in a slot and in a log entry: by its id, else by its item string
function Bank.ItemKey(x)
  return x.id and ("id:" .. x.id) or x.i
end

-- What every item did over the last `days`: { [ItemKey] = put in minus taken out }, moves not counted
function Bank.ItemFlow(bank, now, days)
  local since, flow = now - days * 86400, {}
  for key, log in pairs(bank.logs) do
    if key ~= Bank.MONEY then
      for _, e in ipairs(log) do
        if e.ts and e.ts >= since and (e.k == "deposit" or e.k == "withdraw") and (e.id or e.i) then
          local item = Bank.ItemKey(e)
          flow[item] = (flow[item] or 0) + (e.k == "deposit" and 1 or -1) * (e.n or 1)
        end
      end
    end
  end
  return flow
end

-- What lies in the tabs whose contents were read: every item once, { key, i, id, nm, n = count over
-- all its stacks, stacks, tabs = { tab index, ... } ascending }. tab: that tab only (nil: all).
-- query: only items whose name (nm, or name(entry) where given) holds it, ignoring case. In no order.
function Bank.Contents(bank, tab, query, name)
  local find = type(query) == "string" and query ~= "" and query:lower() or nil
  local by, list = {}, {}
  for index = 1, Bank.MAX_TABS do
    local t = bank.tabs[index]
    if t and type(t.slots) == "table" and (not tab or tab == index) then
      for slot = 1, Bank.SLOTS do
        local s = t.slots[slot]
        if s and s.i then
          local key = Bank.ItemKey(s)
          local entry = by[key]
          if not entry then
            entry = { key = key, i = s.i, id = s.id, nm = s.nm, n = 0, stacks = 0, tabs = {}, seen = {} }
            by[key] = entry
          end
          entry.n = entry.n + (s.n or 1)
          entry.stacks = entry.stacks + 1
          entry.nm = entry.nm or s.nm
          if not entry.seen[index] then
            entry.seen[index] = true
            entry.tabs[#entry.tabs + 1] = index
          end
        end
      end
    end
  end
  for _, entry in pairs(by) do
    entry.seen = nil
    local text = (name and name(entry)) or entry.nm or ""
    if not find or text:lower():find(find, 1, true) then list[#list + 1] = entry end
  end
  return list
end

-- What the items of Bank.Contents fetch: price(entry) = copper per item or nil. Sets entry.value (nil
-- without a price) and returns the sum and how many items had no price.
function Bank.Worth(list, price)
  local total, missing = 0, 0
  for _, entry in ipairs(list) do
    local each = price(entry)
    entry.value = each and each * entry.n or nil
    if entry.value then total = total + entry.value else missing = missing + 1 end
  end
  return total, missing
end

-- Where a slot of a tab stands in the game's grid: the slots run down the columns, seven to a column,
-- fourteen columns. Returns column, row (from 1).
function Bank.SlotPlace(slot)
  return floor((slot - 1) / 7) + 1, (slot - 1) % 7 + 1
end
