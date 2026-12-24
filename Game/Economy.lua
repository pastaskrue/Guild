-- Record gold collected from settled Auction House invoices. Mail clicks belong to the game.
local _, ns = ...
local E = ns.Economy
local GameEconomy = {}
ns.GameEconomy = GameEconomy

local mailOpen, pending, hooks

local function OwnLedger(guild, create)
  local key = ns.Names.Key(ns.PlayerName())
  if not guild or key == "" then return end
  if create then guild.saleLedgers = guild.saleLedgers or {} end
  local ledgers = guild.saleLedgers
  if create and not ledgers[key] then ledgers[key] = { receipts = {} } end
  return ledgers and ledgers[key], key
end

function GameEconomy.Receipts()
  local ledger = OwnLedger(ns.GuildData())
  return ledger and ledger.receipts or {}
end

function GameEconomy.Classify(sale, skill, costText)
  local cost, valid = E.ParseCost(costText)
  if not valid or (skill and not ns.Professions.SKILL_LINES[skill]) then return false end
  local guild = ns.GuildData()
  local ledger, key = OwnLedger(guild)
  if not ledger then return false end
  local found
  for _, receipt in ipairs(ledger.receipts) do
    if sale == receipt then found = true; break end
  end
  if not found then return false end
  if sale.skill == skill and sale.cost == cost then return true end
  guild.professionSales = guild.professionSales or {}
  local known = guild.professionSales[key]
  -- Keep totals received from a guildmate if this installation has no local history yet.
  if ledger.previous == nil then ledger.previous = known and known.p or {} end
  sale.skill, sale.cost = skill, cost
  local stamp = math.max(ns.Now() * 1000, known and known.ts + 1 or 0)
  guild.professionSales[key] = { ts = stamp, p = E.Totals(ledger.receipts, ledger.previous) }
  ns.Sync.ShareSales(key)
  ns.Fire("SALES")
  return true
end

local function Payout(index)
  local _, _, _, _, money = ns.Try(rawget(_G, "GetInboxHeaderInfo"), index)
  if not ns.IsSecret(money) and type(money) == "number" then return money end
end

local function ReadInvoice(index, money)
  local invoice, item, _, _, _, deposit, _, _, _, _, count = ns.Try(rawget(_G, "GetInboxInvoiceInfo"), index)
  if ns.AnySecret(invoice, item, deposit, count) or invoice ~= "seller"
    or type(item) ~= "string" or item == "" then return end
  local proceeds = E.Proceeds(money, deposit)
  if proceeds then return { item = item, quantity = count, payout = money, proceeds = proceeds } end
end

local function Confirm()
  local sale = pending
  if not sale or not sale.acknowledged or not sale.paid then return end
  pending = nil
  if ns.GuildData() ~= sale.guild then return end
  local ledger = OwnLedger(sale.guild, true)
  if not ledger then return end
  ledger.receipts[#ledger.receipts + 1] = {
    item = sale.item, quantity = sale.quantity, proceeds = sale.proceeds, at = ns.Now(),
  }
  ns.Fire("SALES")
end

local function Collect(index)
  if not mailOpen or pending or ns.IsSecret(index) or type(index) ~= "number" then return end
  local guild = ns.GuildData()
  if not guild then return end
  local sale = ReadInvoice(index, Payout(index))
  local balance = ns.Try(rawget(_G, "GetMoney"))
  if not sale or ns.IsSecret(balance) or type(balance) ~= "number" then return end
  sale.index, sale.guild, sale.balance = index, guild, balance
  pending = sale
  C_Timer.After(8, function() if pending == sale then pending = nil end end)
end

function GameEconomy.MailShow()
  if not mailOpen then pending = nil end
  mailOpen = true
  if hooks then return end
  hooks = true
  for _, name in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
    if type(rawget(_G, name)) == "function" then
      hooksecurefunc(name, function(index) ns.SafeCall(Collect, index) end)
    end
  end
end

function GameEconomy.MailClosed()
  mailOpen = nil
end

function GameEconomy.MailSuccess(itemID)
  if pending and not ns.IsSecret(itemID) and itemID == nil then
    pending.acknowledged = true
    Confirm()
  end
end

function GameEconomy.InboxUpdated()
  if not pending then return end
  local index = pending.index
  local count = ns.Try(rawget(_G, "GetInboxNumItems"))
  local money = Payout(index)
  local current = ReadInvoice(index, money)
  -- Read failures are not proof that the money was removed from the inbox.
  if (not ns.IsSecret(count) and type(count) == "number" and count < index)
    or (money and money ~= pending.payout) or (current and current.item ~= pending.item) then
    pending.acknowledged = true
    Confirm()
  end
end

function GameEconomy.MoneyChanged()
  if not pending then return end
  local balance = ns.Try(rawget(_G, "GetMoney"))
  if not ns.IsSecret(balance) and type(balance) == "number" and balance - pending.balance == pending.payout then
    pending.paid = true
    Confirm()
  end
end

function GameEconomy.MailFailed()
  pending = nil
end
