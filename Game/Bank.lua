local _, ns = ...

-- The guild bank as the guild knows it. The game only tells about the bank while someone has it open
-- at a guild banker, and only the newest log entries with their age in hours. So every reading is
-- shared (each reader's latest is their "bank" record), joined into one ledger without duplicates,
-- and the gold balance over time is worked back from the money log.
--
-- A reading: { at, money, cost, tabs = { { name, icon, used } }, entries = { entry } } where an entry is
--   { kind = "item" | "money", type, name, at, item, count, tab, tab2, amount }
local Bank = {}
ns.Bank = Bank

local MAX_TABS = MAX_GUILDBANK_TABS or 8
local MONEY_LOG = MAX_TABS + 1
local SLOTS_PER_TAB = 98
local MAX_ENTRIES = 400
local SAME_ENTRY_SECONDS = 2 * 3600 -- two readings round the same entry's age differently
local READ_DELAY = 1

-- Money log types by their effect on the balance.
local MONEY_SIGN = {
  deposit = 1,
  depositSummary = 1,
  refundRename = 1,
  withdraw = -1,
  repair = -1,
  withdrawForTab = -1,
  buyTab = -1,
  buyRename = -1,
}

local bankOpen = false
local readQueued = false

local function readable(value)
  if ns.IsReadable(value) then
    return value
  end
end

local function age(years, months, days, hours)
  return (((years or 0) * 365 + (months or 0) * 30 + (days or 0)) * 24 + (hours or 0)) * 3600
end

local function readEntries(now)
  local entries = {}
  for tab = 1, GetNumGuildBankTabs() do
    for index = 1, GetNumGuildBankTransactions(tab) do
      local kind, name, link, count, tab1, tab2, years, months, days, hours = GetGuildBankTransaction(tab, index)
      local item = readable(link) and link and tonumber(link:match("item:(%d+)"))
      if readable(kind) and item then
        entries[#entries + 1] = {
          kind = "item",
          type = kind,
          name = readable(name) or "?",
          item = item,
          count = readable(count) or 1,
          tab = readable(tab1) or tab,
          tab2 = readable(tab2),
          at = now - age(years, months, days, hours),
        }
      end
    end
  end
  for index = 1, GetNumGuildBankMoneyTransactions() do
    local kind, name, amount, years, months, days, hours = GetGuildBankMoneyTransaction(index)
    if readable(kind) and MONEY_SIGN[kind] then
      entries[#entries + 1] = {
        kind = "money",
        type = kind,
        name = readable(name) or "?",
        amount = readable(amount) or 0,
        at = now - age(years, months, days, hours),
      }
    end
  end
  return entries
end

local function readTabs()
  local tabs = {}
  for tab = 1, GetNumGuildBankTabs() do
    local name, icon, isViewable = GetGuildBankTabInfo(tab)
    local used
    if isViewable then
      used = 0
      for slot = 1, SLOTS_PER_TAB do
        if GetGuildBankItemInfo(tab, slot) then
          used = used + 1
        end
      end
    end
    tabs[tab] = { name = readable(name) or ("Tab %d"):format(tab), icon = readable(icon) or 0, used = used }
  end
  return tabs
end

-- What you may still take today; personal, so it isn't shared.
local function readAccess(guild)
  local tabs = {}
  for tab = 1, GetNumGuildBankTabs() do
    local _, _, isViewable, _, perDay, left = GetGuildBankTabInfo(tab)
    tabs[tab] = { viewable = isViewable and true or false, perDay = perDay or 0, left = left or 0 }
  end
  local member = guild.members[guild.player]
  return { gold = GetGuildBankWithdrawMoney(), tabs = tabs, rank = member and member.rank, at = GetServerTime() }
end

local function read()
  readQueued = false
  local guild = ns.Roster.Get()
  if not bankOpen or not guild then
    return
  end
  local now = GetServerTime()
  local entries = readEntries(now)
  while #entries > MAX_ENTRIES do
    table.remove(entries)
  end
  ns.Store.GetGuild(guild.id).bankAccess = readAccess(guild)
  ns.Sync.SetOwn("bank", { at = now, money = GetGuildBankMoney(), cost = GetGuildBankTabCost(), tabs = readTabs(), entries = entries })
end

local function queueRead()
  if bankOpen and not readQueued then
    readQueued = true
    C_Timer.After(READ_DELAY, read)
  end
end

local function open()
  if not C_GuildBank.IsGuildBankEnabled() or not ns.Roster.Get() then
    return
  end
  bankOpen = true
  for tab = 1, GetNumGuildBankTabs() do
    QueryGuildBankTab(tab)
    QueryGuildBankLog(tab)
  end
  QueryGuildBankLog(MONEY_LOG)
  queueRead()
end

ns.RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
  if kind == Enum.PlayerInteractionType.GuildBanker then
    open()
  end
end)
ns.RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
  if kind == Enum.PlayerInteractionType.GuildBanker then
    bankOpen = false
  end
end)
for _, event in ipairs({ "GUILDBANKLOG_UPDATE", "GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_MONEY", "GUILDBANK_UPDATE_TABS" }) do
  ns.RegisterEvent(event, queueRead)
end

-- Joining readings

local function signature(entry)
  return table.concat({ entry.kind, entry.type, entry.name, entry.item or "", entry.count or "", entry.tab or "", entry.tab2 or "", entry.amount or "" }, "|")
end

-- Adds a reading's entries to the ledger unless an equal entry of about the same time is there.
local function merge(ledger, entries)
  local bySignature = {}
  for _, entry in ipairs(ledger) do
    local key = signature(entry)
    bySignature[key] = bySignature[key] or {}
    table.insert(bySignature[key], entry)
  end
  local matched = {}
  local added = false
  for _, entry in ipairs(entries) do
    local found
    for _, existing in ipairs(bySignature[signature(entry)] or {}) do
      if not matched[existing] and math.abs(existing.at - entry.at) <= SAME_ENTRY_SECONDS then
        found = existing
        break
      end
    end
    if found then
      matched[found] = true
    else
      ledger[#ledger + 1] = entry
      added = true
    end
  end
  return added
end

ns.On("DataChanged", function(name, guid)
  local guild = ns.Roster.Get()
  local record = name == "bank" and guild and ns.Sync.Get("bank", guid)
  if not record then
    return
  end
  local store = ns.Store.GetGuild(guild.id)
  store.bankLedger = store.bankLedger or {}
  merge(store.bankLedger, record.data.entries)
  ns.Fire("BankChanged")
end)

-- The newest reading, who made it, the joined ledger (newest first) and balanceAfter[entry], the gold
-- after each money entry, worked back from that reading.
function Bank.Get(guild)
  local latest, reader
  for guid, record in ns.Sync.Records("bank") do
    if not latest or record.data.at > latest.at then
      latest, reader = record.data, guid
    end
  end
  if not latest then
    return
  end

  local store = ns.Store.GetGuild(guild.id)
  local ledger = {}
  for _, entry in ipairs(store.bankLedger or {}) do
    ledger[#ledger + 1] = entry
  end
  table.sort(ledger, function(a, b)
    return a.at > b.at
  end)

  local balanceAfter, balance = {}, latest.money
  for _, entry in ipairs(ledger) do
    if entry.kind == "money" and entry.at <= latest.at then
      balanceAfter[entry] = balance
      balance = balance - MONEY_SIGN[entry.type] * entry.amount
    end
  end
  return { reading = latest, reader = reader, ledger = ledger, balanceAfter = balanceAfter, access = store.bankAccess }
end

function Bank.Sign(entry)
  if entry.kind == "money" then
    return MONEY_SIGN[entry.type] or 0
  end
  return entry.type == "deposit" and 1 or entry.type == "withdraw" and -1 or 0
end

local function validEntry(entry)
  if type(entry) ~= "table" or type(entry.type) ~= "string" or type(entry.name) ~= "string" or #entry.name > 64 then
    return false
  end
  if not ns.IsInteger(entry.at, 0, 2 ^ 40) then
    return false
  end
  if entry.kind == "money" then
    return MONEY_SIGN[entry.type] ~= nil and ns.IsInteger(entry.amount, 0, 2 ^ 50)
  end
  return entry.kind == "item"
    and ns.IsInteger(entry.item, 1, 2147483647)
    and ns.IsInteger(entry.count, 0, 100000)
    and ns.IsInteger(entry.tab, 1, MONEY_LOG)
end

local function validate(data)
  if not ns.IsInteger(data.at, 0, 2 ^ 40) or not ns.IsInteger(data.money, 0, 2 ^ 50) then
    return false
  end
  if type(data.tabs) ~= "table" or type(data.entries) ~= "table" or #data.entries > MAX_ENTRIES then
    return false
  end
  for _, tab in pairs(data.tabs) do
    if type(tab) ~= "table" or type(tab.name) ~= "string" or #tab.name > 64 then
      return false
    end
  end
  for _, entry in pairs(data.entries) do
    if not validEntry(entry) then
      return false
    end
  end
  return true
end

ns.Sync.Register("bank", { validate = validate, debounce = 5 })
