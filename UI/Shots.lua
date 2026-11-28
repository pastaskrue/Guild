-- /guildpanel shots: walks through every view of Guild and takes a screenshot of each, with made-up
-- names, notes and chat (Core/Anon.lua) in front of a plain backdrop. Guild has to be open (J).
-- The game names a screenshot after the second it was taken in, so the views are two seconds apart.
local _, ns = ...
local UI = ns.UI

local function Tab(key)
  return function()
    UI.HideOptions()
    UI.SelectTab(key)
  end
end

local function Overview(key)
  return function()
    Tab("overview")()
    local view = UI.TabView("overview")
    if view then view:SetPage(key) end
  end
end

local function Options(key, tab)
  return function()
    UI.SelectTab(tab)
    UI.ShowOptions(key)
  end
end

UI.SHOTS = {
  { "chat", Tab("chat") },
  { "members", Tab("members") },
  { "overview-general", Overview("general") },
  { "overview-economy", Overview("economy") },
  { "overview-dungeons", Overview("dungeons") },
  { "overview-raids", Overview("raids") },
  { "overview-statistics", function()
    Overview("general")()
    local view = UI.TabView("overview")
    if view then view:ShowDetail(107) end
  end },
  { "leaderboard", Tab("leaderboard") },
  { "professions", Tab("professions") },
  { "info", Tab("info") },
  { "ranks", Tab("ranks") },
  { "communities", Tab("communities") },
  { "character", function()
    Tab("members")()
    UI.ShowMember(ns.Roster.Me())
  end },
  { "options-general", Options("general", "members") },
  { "options-chat", Options("chat", "chat") },
  { "options-members", Options("members", "members") },
  { "options-professions", Options("professions", "professions") },
}

-- Supply sample bank data while taking screenshots. The bank's saved data is untouched.
local SAMPLE_ITEMS = { { 13446, "Major Healing Potion" }, { 13444, "Major Mana Potion" }, { 13452, "Elixir of the Mongoose" },
  { 12210, "Roast Raptor" }, { 15564, "Rugged Armor Kit" }, { 13463, "Dreamfoil" }, { 8170, "Rugged Leather" } }
local SAMPLE_TABS = { { "Consumables", "INV_Potion_54", 71 }, { "Crafting", "Trade_BlackSmithing", 44 },
  { "Herbs & Ore", "Trade_Herbalism", 88 }, { "Cloth & Leather", "Trade_Tailoring", 23 } }

local function SampleBank()
  local seed = 41
  local function Random(n) -- 1..n, the same numbers every run
    seed = (seed * 1103515245 + 12345) % 2147483648
    return math.floor(seed / 2147483648 * n) + 1
  end
  local now = ns.Now()
  local names = {}
  for _, m in ipairs(ns.Roster.Members()) do
    if #names < 24 then names[#names + 1] = ns.Names.Normalize(m.fullName or m.name) end
  end
  if #names == 0 then names[1] = ns.PlayerName() end
  local reader = ns.PlayerName()
  local bank = { v = 1, at = now - 2 * 3600, by = reader, cost = 5000000, tabs = {}, logs = { money = {} }, samples = {}, mine = {} }
  for index, tab in ipairs(SAMPLE_TABS) do
    local slots = {}
    for slot = 1, tab[3] do
      local item = SAMPLE_ITEMS[(slot + index) % #SAMPLE_ITEMS + 1]
      slots[slot] = { i = "item:" .. item[1], id = item[1], nm = item[2], n = 20 }
    end
    bank.tabs[index] = { name = tab[1], icon = "Interface\\Icons\\" .. tab[2], at = bank.at, slots = slots }
    bank.logs[tostring(index)] = {}
  end
  -- 150 movements over 30 days, oldest first; officers (the first names) take, everyone gives
  local money, events = 8000000, {}
  for n = 1, 150 do
    events[n] = math.floor(30 * 86400 * (1 - ((n - 1) / 150) ^ 0.6)) + Random(3000)
  end
  table.sort(events, function(x, y) return x > y end)
  local bought = false
  for _, age in ipairs(events) do
    local who = names[Random(#names)]
    local ts, roll = now - age - 2 * 3600, Random(100)
    local entry = { w = who, ts = ts, at = bank.at, by = reader }
    if roll <= 62 then
      local item = SAMPLE_ITEMS[Random(#SAMPLE_ITEMS)]
      local tab = Random(#SAMPLE_TABS)
      entry.k = Random(100) <= 58 and "deposit" or "withdraw"
      entry.i, entry.id, entry.nm, entry.n, entry.a = "item:" .. item[1], item[1], item[2], ({ 1, 2, 5, 10, 20, 20 })[Random(6)], tab
      table.insert(bank.logs[tostring(tab)], entry)
    else
      if not bought and age < 11 * 86400 then
        bought = true
        entry.k, entry.c, entry.w = "buyTab", 2500000, names[1]
      elseif roll <= 80 then
        entry.k, entry.c = "deposit", ({ 5, 10, 10, 20, 25, 50, 50, 100, 220 })[Random(9)] * 10000
      elseif roll <= 88 then
        entry.k, entry.c, entry.w = "withdraw", ({ 5, 10, 15, 20, 40 })[Random(5)] * 10000, names[Random(math.min(4, #names))]
      else
        entry.k, entry.c = "repair", Random(600) * 100 + Random(99)
      end
      money = money + (entry.k == "deposit" and entry.c or -entry.c)
      table.insert(bank.logs.money, entry)
    end
  end
  bank.money = math.max(0, money)
  bank.samples[1] = { ts = bank.at, c = bank.money }
  local mine = { at = bank.at, gold = 380000, tabs = { { view = true, deposit = true, limit = 10, left = 8 },
    { view = true, deposit = true, limit = 10, left = 10 }, { view = true, deposit = true, limit = 5, left = 3 },
    { view = true, deposit = false, limit = 0, left = 0 } } }
  return bank, mine
end

local function Bank(page, extra)
  return function()
    UI.HideOptions()
    ns.Widgets.CloseMenu()
    local bank, mine = SampleBank()
    UI.bankShot = { bank = bank, mine = mine, page = page }
    for key, value in pairs(extra or {}) do UI.bankShot[key] = value end
    UI.SelectTab("bank")
    local view = UI.TabView("bank")
    if view then view:Refresh() end
  end
end

UI.BANK_SHOTS = {
  { "bank-overview", Bank("overview") },
  { "bank-seven-days", Bank("overview", { days = 7 }) },
  { "bank-contents", Bank("contents") },
  { "bank-contents-grid", Bank("contents", { contents = "grid" }) },
  { "bank-members", Bank("members") },
  { "bank-empty", Bank("overview", { empty = true }) },
  { "bank-options", function()
    Bank("overview")()
    UI.ShowOptions("bank")
  end },
}
UI.SHOTS[#UI.SHOTS + 1] = { "bank-overview", Bank("overview") }
UI.SHOTS[#UI.SHOTS + 1] = { "bank-contents", Bank("contents") }

function UI.TakeBankShots()
  return UI.TakeShots(UI.BANK_SHOTS)
end

-- A plain dark sheet over the whole screen, right behind Guild: the pictures show the window alone,
-- without the game world, the action bars and the game's own chat. It sits one level below Guild's
-- window in its strata (one level below Blizzard's guild window, action bars and quest tracker still
-- showed: first run, 2026-11-10); Guild's options are in a higher strata. Blizzard's own parts shown
-- inside Guild (the rank editor, the member panel) lie below Guild and are covered too.
-- /guildpanel shots backdrop switches it on and off for pictures taken by hand.
local backdrop
local function Backdrop(on)
  if not on then
    if backdrop then backdrop:Hide() end
    return
  end
  if not backdrop then
    backdrop = ns.CreateFrame("Frame", nil, UIParent)
    backdrop:SetAllPoints(UIParent)
    backdrop.Fill = backdrop:CreateTexture(nil, "BACKGROUND")
    -- beyond UIParent's edges too (an ultrawide screen, a UI scale that leaves a margin)
    backdrop.Fill:SetPoint("TOPLEFT", -2000, 2000)
    backdrop.Fill:SetPoint("BOTTOMRIGHT", 2000, -2000)
    backdrop.Fill:SetColorTexture(0.07, 0.07, 0.08, 1)
    backdrop:EnableMouse(true) -- nothing behind it lights up under the mouse
  end
  local window = UI.frame
  if window and window.GetFrameStrata then
    backdrop:SetFrameStrata(window:GetFrameStrata())
    backdrop:SetFrameLevel(math.max(0, (window:GetFrameLevel() or 1) - 1))
  end
  backdrop:Show()
end

function UI.ToggleShotBackdrop()
  Backdrop(not (backdrop and backdrop:IsShown()))
end

-- Made-up names, notes and chat on or off: the roster is read again and every view drawn anew
local function Anonymous(on)
  if ns.Anon.on == (on and true or false) then return end
  ns.Anon.Enable(on)
  ns.Roster.Scan()
  ns.Fire("GUILD") -- the guild name in the title
  ns.Fire("CHAT")
  ns.Fire("COMMUNITY")
end

-- /guildpanel shots anon: the same for pictures taken by hand
function UI.ToggleShotNames()
  Anonymous(not ns.Anon.on)
  ns.Print("shots: made-up names " .. (ns.Anon.on and "on" or "off"))
end

local STEP = 2 -- seconds per view: shown, one second to settle, the picture, one second to the next
local running -- the pictures being taken: { stopped }

-- True when the pictures were started.
function UI.TakeShots(shots)
  shots = shots or UI.SHOTS
  local shoot = rawget(_G, "Screenshot")
  if running then return false end
  if not shoot then
    ns.Print("shots: this client has no Screenshot()")
    return false
  end
  if not UI.IsShown() then
    ns.Print("shots: open the addon window with J first")
    return false
  end
  local this = {}
  running = this
  -- the "screen captured" line of one picture would be in the next one
  local status = rawget(_G, "ActionStatus")
  if status and status.UnregisterEvent then status:UnregisterEvent("SCREENSHOT_SUCCEEDED") end
  local back = UI.Current()
  local hadBackdrop = backdrop and backdrop:IsShown()
  local wasAnonymous = ns.Anon.on
  Backdrop(true)
  Anonymous(true)
  ns.Print(("shots: %d pictures, about %d seconds. Leave mouse and keyboard alone."):format(#shots, #shots * STEP))
  for i, shot in ipairs(shots) do
    C_Timer.After((i - 1) * STEP, function()
      if this.stopped then return end
      UI.fromTimer = true -- no click behind this: nothing protected (community avatars)
      ns.SafeCall(shot[2])
      UI.fromTimer = nil
      local tip = rawget(_G, "GameTooltip")
      if tip then tip:Hide() end
    end)
    C_Timer.After((i - 1) * STEP + 1, function()
      if this.stopped then return end
      local tip = rawget(_G, "GameTooltip")
      if tip then tip:Hide() end -- of whatever the resting mouse is on
      ns.SafeCall(shoot)
    end)
  end
  C_Timer.After(#shots * STEP, function()
    running = nil
    if status and status.RegisterEvent then status:RegisterEvent("SCREENSHOT_SUCCEEDED") end
    UI.HideOptions()
    UI.bankShot = nil
    ns.Widgets.CloseMenu()
    if not hadBackdrop then Backdrop(false) end
    if not wasAnonymous then Anonymous(false) end
    if back then UI.SelectTab(back) end
    if this.stopped then return end
    ns.Print("shots: saved to the Screenshots folder.")
  end)
  return true
end

function UI.StopShots()
  if running then
    running.stopped = true
    ns.Print("shots: stopped.")
  else
    ns.Print("shots: no run is on.")
  end
end
