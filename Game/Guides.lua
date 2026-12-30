-- One raid briefing at a time. Progress comes from our own chat echo or an explicit manual confirmation.
local _, ns = ...
local Guides = ns.Guides
local GameGuides = {}
ns.GameGuides = GameGuides

local current
local ECHO_TIMEOUT = 5

function GameGuides.Current()
  return current
end

function GameGuides.Active()
  if current and (current.phase == "running" or current.phase == "paused") then return current end
end

local function Changed()
  ns.Fire("GUIDES")
end

local function IsTrue(fn, ...)
  local value = ns.Try(fn, ...)
  return not ns.IsSecret(value) and value == true
end

function GameGuides.Availability(test)
  if IsTrue(InCombatLockdown) then return "combat" end
  local home = rawget(_G, "LE_PARTY_CATEGORY_HOME")
  if not test and (not IsTrue(IsInRaid, home)
    or not (IsTrue(UnitIsGroupLeader, "player", home) or IsTrue(UnitIsGroupAssistant, "player"))) then
    return "rank"
  end
end

local function Cancel(run, key)
  if run[key] then
    run[key]:Cancel()
    run[key] = nil
  end
end

function GameGuides.Stop(reason)
  local run = GameGuides.Active()
  if not run then return false end
  Cancel(run, "timer")
  Cancel(run, "timeout")
  run.phase, run.pending, run.note = "stopped", nil, reason
  Changed()
  return true
end

function GameGuides.OnCombat()
  if not GameGuides.Stop("combat") then Changed() end
end

function GameGuides.OnGroupChanged()
  local run = GameGuides.Active()
  local reason = run and GameGuides.Availability(run.test)
  if not reason or not GameGuides.Stop(reason) then Changed() end
end

local Send

local function Schedule(run)
  Cancel(run, "timer")
  run.timer = C_Timer.NewTimer(run.interval, function()
    run.timer = nil
    if run == GameGuides.Active() and run.phase == "running" then Send(run, false) end
  end)
end

local function Delivered(run, step)
  Cancel(run, "timeout")
  run.last, run.note, run.pending = step.text, nil, nil
  if step.channel == "RAID" then
    run.phase = "complete"
  else
    run.sent = run.sent + 1
    if run.phase == "running" then Schedule(run) end
  end
  Changed()
end

local function Blocked(run, note)
  Cancel(run, "timeout")
  run.phase, run.pending, run.note = "paused", nil, note
  Changed()
end

local function Draft(run, step)
  local chat = rawget(_G, "ChatFrameUtil")
  local open = (chat and chat.OpenChat) or rawget(_G, "ChatFrame_OpenChat")
  local slash = step.channel == "RAID_WARNING" and (SLASH_RAID_WARNING1 or "/rw") or (SLASH_RAID1 or "/raid")
  if type(open) ~= "function" or not pcall(open, slash .. " " .. step.text) then
    Blocked(run, "unavailable")
    return
  end
  step.confirm = true
  run.phase, run.note, run.pending = "paused", "draft", step
  Changed()
end

Send = function(run, manual)
  local reason = GameGuides.Availability(run.test)
  if reason then GameGuides.Stop(reason); return false, reason end
  Cancel(run, "timeout")
  local message = run.warnings[run.sent + 1]
  local step = { text = message or run.boss.url, channel = message and "RAID_WARNING" or "RAID", manual = manual }
  if run.test then Delivered(run, step); return true end

  local chat = rawget(_G, "C_ChatInfo")
  local send = (chat and chat.SendChatMessage) or rawget(_G, "SendChatMessage")
  if ns.ChatLockdown() or type(send) ~= "function" or (manual and run.draftOnly) then
    if manual then Draft(run, step) else Blocked(run, "blocked") end
    return true
  end

  -- This API has no success result. Register the attempt before calling it because the
  -- client can report a blocked action synchronously.
  run.pending, run.note, step.inCall = step, "waiting", true
  local ok, result = pcall(send, step.text, step.channel)
  step.inCall = nil
  if run ~= GameGuides.Active() or run.pending ~= step then return true end
  if not ok or result == false or step.blocked then
    if manual then Draft(run, step) else Blocked(run, "blocked") end
    return true
  end
  run.timeout = C_Timer.NewTimer(ECHO_TIMEOUT, function()
    run.timeout = nil
    if run ~= GameGuides.Active() or run.pending ~= step then return end
    step.confirm = true
    run.phase, run.note, run.draftOnly = "paused", manual and "uncertain" or "blocked", manual
    Changed()
  end)
  Changed()
  return true
end

local function Begin(boss, test, manual)
  if GameGuides.Active() then return false, "busy" end
  if not boss then return false end
  local reason = GameGuides.Availability(test)
  if reason then return false, reason end
  local settings = ns.Settings()
  local warnings = {}
  for i, line in ipairs(Guides.Warnings(settings, boss)) do warnings[i] = line end
  current = { boss = boss, test = test, phase = manual and "paused" or "running",
    warnings = warnings, interval = Guides.Interval(settings), sent = 0 }
  return Send(current, manual)
end

function GameGuides.Start(boss, test)
  return Begin(boss, test, false)
end

function GameGuides.SendNext(boss, test)
  local run = GameGuides.Active()
  if not run then return Begin(boss, test, true) end
  if run.boss ~= boss or run.phase ~= "paused" or (run.pending and not run.pending.confirm) then
    return false, "busy"
  end
  return Send(run, true)
end

function GameGuides.Pause()
  local run = GameGuides.Active()
  if not run or run.phase ~= "running" then return false end
  Cancel(run, "timer")
  run.phase = "paused"
  Changed()
  return true
end

function GameGuides.Resume()
  local run = GameGuides.Active()
  if not run or run.phase ~= "paused" or run.pending then return false end
  local reason = GameGuides.Availability(run.test)
  if reason then GameGuides.Stop(reason); return false, reason end
  run.phase, run.note = "running", nil
  Schedule(run)
  Changed()
  return true
end

function GameGuides.ConfirmSent()
  local run = GameGuides.Active()
  if not run or not run.pending or not run.pending.confirm then return false end
  local reason = GameGuides.Availability(run.test)
  if reason then GameGuides.Stop(reason); return false, reason end
  Delivered(run, run.pending)
  return true
end

function GameGuides.OnChat(channel, text, sender, guid)
  local run = GameGuides.Active()
  local step = run and run.pending
  if not step or ns.AnySecret(text, sender, guid) or step.text ~= text or step.channel ~= channel then return end
  local own = ns.Try(UnitGUID, "player")
  if ns.IsSecret(own) then return end
  if type(own) == "string" and own ~= "" and type(guid) == "string" and guid ~= "" then
    if own ~= guid then return end
  elseif not ns.Names.Same(sender, ns.PlayerName()) then
    return
  end
  Delivered(run, step)
end

function GameGuides.OnBlocked(addon, func)
  local run = GameGuides.Active()
  local step = run and run.pending
  if not step or ns.AnySecret(addon, func) or addon ~= ns.ADDON or type(func) ~= "string"
    or not func:find("SendChatMessage", 1, true) then return end
  if step.inCall then
    step.blocked = true
  elseif not step.confirm then
    run.draftOnly = step.manual
    Blocked(run, "blocked")
  end
end
