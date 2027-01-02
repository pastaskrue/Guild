local _, ns = ...
local W, UI, L = ns.Widgets, ns.UI, ns.L
local Guides, Game = ns.Guides, ns.GameGuides

local QUEUE_ROW = 78
local ACCENT = W.GOLD
local QUEUE_STATES = {
  next = { L.GUIDES_QUEUE_NEXT, ACCENT },
  sending = { L.GUIDES_QUEUE_SENDING, ACCENT },
  confirm = { L.GUIDES_QUEUE_CONFIRM, ACCENT },
  sent = { L.GUIDES_QUEUE_SENT, { 0.62, 0.8, 0.44 }, W.ICON_YES },
  previewed = { L.GUIDES_QUEUE_PREVIEWED, { 0.62, 0.75, 0.92 }, W.ICON_YES },
}

local function SetEncounterArt(texture, encounter)
  if texture.encounterArt == encounter then return end
  texture.encounterArt = encounter
  local icon = encounter.icon and "Interface\\Icons\\" .. encounter.icon or W.LOGO
  texture:SetTexture(W.TextureExists(icon) and icon or W.LOGO)
  local portrait = rawget(_G, "SetPortraitTextureFromCreatureDisplayID")
  if type(portrait) == "function" and encounter.displayID then
    texture:SetTexCoord(0, 1, 0, 1)
    if pcall(portrait, texture, encounter.displayID) then return end
  end
  texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
end

local function BuildRaidList(parent, view)
  local heading = W.Text(parent, "GameFontNormal", L.GUIDES_RAIDS)
  heading:SetPoint("TOPLEFT", 12, -10)
  local list = W.ScrollList(parent, 27, function(row)
    row.Button = ns.CreateFrame("Button", nil, row)
    row.Button:SetAllPoints()
    row.Button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.Selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.26)
    row.Stripe = row:CreateTexture(nil, "BORDER")
    row.Stripe:SetPoint("TOPLEFT", 1, -2)
    row.Stripe:SetPoint("BOTTOMLEFT", 1, 2)
    row.Stripe:SetWidth(2)
    row.Stripe:SetColorTexture(unpack(ACCENT))
    row.Icon = W.Icon(row.Button, 19)
    row.Caret = W.Text(row.Button, "GameFontNormalSmall")
    row.Caret:SetPoint("RIGHT", -8, 0)
    row.Name = W.Text(row.Button, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", row.Icon.Border, "RIGHT", 7, 0)
    row.Name:SetPoint("RIGHT", -23, 0)
    row.Name:SetWordWrap(false)
    row.Button:SetScript("OnClick", function()
      if row.item.boss then
        view:Pick(row.item.boss, row.item.raid)
      else
        local key = row.item.raid.key
        view.expanded[key] = not view.expanded[key]
        view:RefreshNav()
      end
    end)
  end, function(row, item)
    local boss = item.boss
    local selected = boss ~= nil and boss == view.boss
    local enabled = not boss or selected or not view.locked
    row.item = item
    SetEncounterArt(row.Icon, boss or item.raid)
    row.Icon.Border:ClearAllPoints()
    row.Icon.Border:SetPoint("LEFT", row.Button, "LEFT", boss and 22 or 7, 0)
    row.Icon:SetAlpha(enabled and 1 or 0.5)
    row.Icon.Border:SetAlpha(selected and 1 or 0.65)
    row.Caret:SetText(not boss and (view.expanded[item.raid.key] and "-" or "+") or "")
    row.Name:SetFontObject(boss and "GameFontHighlightSmall" or "GameFontNormalSmall")
    row.Name:SetText(boss and boss.name or item.raid.name)
    row.Name:SetAlpha(enabled and 1 or 0.55)
    row.Selected:SetShown(selected)
    row.Stripe:SetShown(selected)
    row.Button:SetEnabled(enabled)
  end)
  list:Place(6, -34, -6, 8)
  W.SlimScrollBar(list, 4)
  return list
end

local function BuildQueue(parent, view)
  local list = W.ScrollList(parent, QUEUE_ROW, function(row)
    local box = W.Box(row, 0.10, 0.55)
    box:SetPoint("TOPLEFT", 1, 0)
    box:SetPoint("BOTTOMRIGHT", -1, 6)

    row.Tint = box:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.Tint:SetPoint("TOPLEFT", 3, -3)
    row.Tint:SetPoint("BOTTOMRIGHT", -3, 3)
    row.Tint:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.12)

    row.Accent = box:CreateTexture(nil, "BORDER")
    row.Accent:SetPoint("TOPLEFT", 4, -5)
    row.Accent:SetPoint("BOTTOMLEFT", 4, 5)
    row.Accent:SetWidth(2)
    row.Accent:SetColorTexture(unpack(ACCENT))

    local number = W.Box(box, 0.045, 0.5)
    number:SetSize(34, 34)
    number:SetPoint("LEFT", 12, 0)
    row.Number = W.Text(number, "GameFontNormalLarge")
    row.Number:SetPoint("CENTER")
    row.LinkIcon = number:CreateTexture(nil, "ARTWORK")
    row.LinkIcon:SetSize(22, 22)
    row.LinkIcon:SetPoint("CENTER")
    row.LinkIcon:SetTexture("Interface\\Icons\\INV_Scroll_03")

    row.Channel = W.Text(box, "GameFontNormalSmall")
    row.Channel:SetPoint("TOPLEFT", 58, -8)
    row.State = W.Text(box, "GameFontHighlightSmall")
    row.State:SetPoint("TOPRIGHT", -10, -8)
    row.Mark = box:CreateTexture(nil, "ARTWORK")
    row.Mark:SetSize(12, 12)
    row.Mark:SetPoint("RIGHT", row.State, "LEFT", -3, 0)

    row.Remove = W.Button(box, L.GUIDES_REMOVE, function()
      if row.item.draft then view:CancelEdit() else view:RemoveWarning(row.item.index) end
    end, 65, { small = true })
    row.Remove:SetPoint("TOPRIGHT", -10, -3)
    row.Edit = W.Button(box, L.GUIDES_EDIT, function()
      if row.item.draft then
        view:SaveEdit(row.item.draft, row.Editor:GetText())
      else
        view:BeginEdit(row.item.index)
      end
    end, 50, { small = true })
    row.Edit:SetPoint("RIGHT", row.Remove, "LEFT", -4, 0)
    row.Down = W.Button(box, L.GUIDES_MOVE_DOWN, function() view:MoveWarning(row.item.index, 1) end, 45, { small = true })
    row.Down:SetPoint("RIGHT", row.Edit, "LEFT", -4, 0)
    row.Up = W.Button(box, L.GUIDES_MOVE_UP, function() view:MoveWarning(row.item.index, -1) end, 36, { small = true })
    row.Up:SetPoint("RIGHT", row.Down, "LEFT", -4, 0)

    row.Display = ns.CreateFrame("Frame", nil, box)
    row.Display:SetPoint("TOPLEFT", 58, -28)
    row.Display:SetPoint("BOTTOMRIGHT", -12, 4)
    row.Message = W.Text(row.Display, "GameFontHighlight")
    row.Message:SetAllPoints()
    row.Message:SetJustifyV("TOP")
    row.Message:SetWordWrap(true)
    row.Message:SetNonSpaceWrap(true)
    row.Message:SetMaxLines(3)
    W.CellHint(row.Message, L.GUIDES_QUEUE)

    function row:ShowEditor(draft, line)
      if not self.Editor then
        local editor = W.EditBox(box)
        editor:SetPoint("TOPLEFT", 58, -29)
        editor:SetPoint("TOPRIGHT", -14, -29)
        editor:SetScript("OnEnterPressed", function(input) view:SaveEdit(row.item.draft, input:GetText()) end)
        editor:SetScript("OnEscapePressed", function() view:CancelEdit() end)
        editor:SetScript("OnTextChanged", function(_, userInput)
          if userInput and view.problem then
            view.problem = nil
            view:Refresh()
          end
        end)
        self.Editor = editor
        self.EditError = W.Text(box, "GameFontHighlightSmall")
        self.EditError:SetPoint("TOPLEFT", editor, "BOTTOMLEFT", 2, -3)
        self.EditError:SetPoint("TOPRIGHT", editor, "BOTTOMRIGHT", 0, -3)
        self.EditError:SetWordWrap(false)
        self.EditError:SetTextColor(1, 0.4, 0.4)
      end
      if self.draft ~= draft then
        self.draft = draft
        self.Editor:SetText(line)
        self.Editor:SetCursorPosition(0)
      end
      self.Editor:Show()
      self.EditError:SetText(view.problem or "")
      self.EditError:SetShown(view.problem ~= nil)
    end
  end, function(row, item)
    row.item = item
    local editing = item.draft ~= nil
    local manage = item.index ~= nil and not Game.Active()
    local available = not view.draft or editing
    row.Remove:SetText(editing and L.GUIDES_CANCEL or L.GUIDES_REMOVE)
    row.Remove:SetEnabled(manage and available and (editing or item.count > 1))
    row.Remove:SetShown(manage)
    row.Edit:SetText(editing and L.GUIDES_SAVE or L.GUIDES_EDIT)
    row.Edit:SetEnabled(manage and available)
    row.Edit:SetShown(manage)
    row.Up:SetEnabled(manage and available and not editing and item.index > 1)
    row.Down:SetEnabled(manage and available and not editing and item.index < item.count)
    row.Up:SetShown(manage and not editing)
    row.Down:SetShown(manage and not editing)

    row.Display:SetShown(not editing)
    if editing then
      row:ShowEditor(item.draft, item.text)
    elseif row.draft then
      row.Editor:ClearFocus()
      row.Editor:Hide()
      row.EditError:Hide()
      row.draft = nil
    end
    row.State:ClearAllPoints()
    if manage then
      row.State:SetPoint("RIGHT", editing and row.Edit or row.Up, "LEFT", -8, 0)
    else
      row.State:SetPoint("TOPRIGHT", -10, -8)
    end
    local state = not editing and QUEUE_STATES[item.state] or nil
    local active = item.state == "next" or item.state == "sending" or item.state == "confirm"
    row.Number:SetText(item.index and ("%02d"):format(item.index) or "")
    row.Number:SetShown(not item.link)
    row.LinkIcon:SetShown(item.link == true)
    row.Channel:SetText(item.link and L.GUIDES_QUEUE_LINK or "/rw")
    row.Message:SetText(item.text)
    row.Message:SetTextColor(unpack(W.PARCHMENT))
    row.State:SetText(state and state[1] or "")
    if state then row.State:SetTextColor(unpack(state[2])) end
    row.Mark:SetTexture(state and state[3] or nil)
    row.Mark:SetShown(state ~= nil and state[3] ~= nil)
    row.Tint:SetShown(active)
    row.Accent:SetShown(active)
  end)
  list:Place(0, 0, 0, 0)
  W.SlimScrollBar(list, 4)
  return list
end

local function QueueState(run, active, index, isLink)
  if not run then return index == 1 and "next" or nil end
  if (isLink and run.phase == "complete") or (not isLink and index <= run.sent) then
    return run.test and "previewed" or "sent"
  end
  if run ~= active or index ~= run.sent + 1 then return nil end
  if run.pending then return run.pending.confirm and "confirm" or "sending" end
  return "next"
end

local function Build(panel)
  local settings = ns.Settings()
  local view = { expanded = {}, test = false }
  local page = W.Page(panel)

  local interval = page:Left(W.MenuButton(page.Bar, "", function()
    local items, current = {}, Guides.Interval(settings)
    for seconds = Guides.MIN_INTERVAL, Guides.MAX_INTERVAL do
      items[#items + 1] = {
        text = L.GUIDES_SECONDS:format(seconds), checked = current == seconds,
        onClick = function()
          if Game.Active() then return end
          Guides.SetInterval(settings, seconds)
          view:Refresh()
        end,
      }
    end
    return items
  end, 156, 156))

  local test = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, page.Bar, "UICheckButtonTemplate"))
  test:SetSize(24, 24)
  test:SetPoint("LEFT", interval, "RIGHT", 12, 0)
  test:SetScript("OnClick", function(self)
    if not Game.Active() then view.test = not not self:GetChecked() end
    view:Refresh()
  end)
  local testLabel = W.Text(page.Bar, "GameFontHighlightSmall", L.GUIDES_TEST)
  testLabel:SetPoint("LEFT", test, "RIGHT", 0, 0)
  W.Tooltip(test, L.GUIDES_TEST, L.GUIDES_TEST_HINT)

  local nav = W.Box(page.Body)
  nav:SetPoint("TOPLEFT")
  nav:SetPoint("BOTTOMLEFT")
  nav:SetWidth(W.SIDE)
  local raids = BuildRaidList(nav, view)

  local right = W.Box(page.Body)
  right:SetPoint("TOPLEFT", nav, "TOPRIGHT", W.GAP, 0)
  right:SetPoint("BOTTOMRIGHT")

  local hero = W.Box(right, 0.11, 0.78)
  hero:SetPoint("TOPLEFT", 11, -11)
  hero:SetPoint("TOPRIGHT", -11, -11)
  hero:SetHeight(88)
  local portrait = W.Icon(hero, 63)
  portrait.Border:SetPoint("LEFT", 12, 0)
  local raidName = W.Text(hero, "GameFontNormalSmall")
  raidName:SetPoint("TOPLEFT", 87, -12)
  local title = W.Text(hero, "GameFontNormalLarge")
  title:SetFont(W.HEADER_FONT, 22, "")
  title:SetTextColor(unpack(W.PARCHMENT))
  title:SetPoint("TOPLEFT", raidName, "BOTTOMLEFT", 0, -3)
  title:SetPoint("RIGHT", -12, 0)
  title:SetWordWrap(false)

  local copy = W.Button(hero, L.GUIDES_COPY, function()
    if view.boss then UI.CopyText(view.boss.url) end
  end, 110, { small = true })
  copy:SetPoint("BOTTOMRIGHT", -12, 10)
  local url = W.Text(hero, "GameFontHighlightSmall")
  url:SetPoint("LEFT", hero, "BOTTOMLEFT", 87, 21)
  url:SetPoint("RIGHT", copy, "LEFT", -8, 0)
  url:SetWordWrap(false)

  local footer = W.Box(right, 0.09, 0.6)
  footer:SetPoint("BOTTOMLEFT", 11, 10)
  footer:SetPoint("BOTTOMRIGHT", -11, 10)
  footer:SetHeight(76)
  local progress = W.Text(footer, "GameFontNormalSmall")
  progress:SetPoint("TOPLEFT", 10, -9)
  local status = W.Text(footer, "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", progress, "TOPRIGHT", 12, 0)
  status:SetPoint("TOPRIGHT", -10, -9)
  status:SetWordWrap(false)
  local bar = ns.CreateFrame("StatusBar", nil, footer)
  bar:SetPoint("TOPLEFT", 10, -28)
  bar:SetPoint("TOPRIGHT", -10, -28)
  bar:SetHeight(3)
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  bar:SetStatusBarColor(unpack(ACCENT))
  bar:SetMinMaxValues(0, 1)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(1, 0.9, 0.64, 0.13)

  local content = ns.CreateFrame("Frame", nil, right)
  content:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, -32)
  content:SetPoint("TOPRIGHT", hero, "BOTTOMRIGHT", 0, -32)
  content:SetPoint("BOTTOM", footer, "TOP", 0, 7)
  local queue = BuildQueue(content, view)
  local heading = W.Text(right, "GameFontNormal", L.GUIDES_QUEUE)
  heading:SetPoint("BOTTOMLEFT", content, "TOPLEFT", 2, 8)

  local reset = W.Button(right, L.GUIDES_RESET, function() view:Reset() end, 118, { small = true })
  reset:SetPoint("BOTTOMRIGHT", content, "TOPRIGHT", 0, 5)
  local add = W.Button(right, L.GUIDES_ADD, function() view:BeginEdit(#view.warnings + 1) end, 102, { small = true })
  add:SetPoint("RIGHT", reset, "LEFT", -6, 0)

  local start = W.Button(footer, L.GUIDES_START, function() view:Send(true) end, 70, { small = true })
  start:SetPoint("BOTTOMLEFT", 10, 10)
  local pause = W.Button(footer, L.GUIDES_PAUSE, function() Game.Pause() end, 70, { small = true })
  pause:SetPoint("LEFT", start, "RIGHT", 6, 0)
  local resume = W.Button(footer, L.GUIDES_RESUME, function() Game.Resume() end, 74, { small = true })
  resume:SetPoint("LEFT", pause, "RIGHT", 6, 0)
  local stop = W.Button(footer, L.GUIDES_STOP, function() Game.Stop() end, 70, { small = true })
  stop:SetPoint("LEFT", resume, "RIGHT", 6, 0)
  local nextWarning = W.Button(footer, L.GUIDES_NEXT, function() view:Send(false) end, 105, { small = true })
  nextWarning:SetPoint("LEFT", stop, "RIGHT", 12, 0)
  local confirm = W.Button(footer, L.GUIDES_CONFIRM, function() Game.ConfirmSent() end, 115, { small = true })
  confirm:SetPoint("LEFT", nextWarning, "RIGHT", 6, 0)
  W.Tooltip(confirm, L.GUIDES_CONFIRM, L.GUIDES_CONFIRM_HINT)

  local errors = {
    length = L.GUIDES_ERROR_LENGTH, count = L.GUIDES_ERROR_COUNT,
    empty = L.GUIDES_ERROR_EMPTY, format = L.GUIDES_ERROR_FORMAT,
  }

  function view:RefreshNav()
    local items = {}
    for _, raid in ipairs(Guides.raids) do
      items[#items + 1] = { raid = raid }
      if self.expanded[raid.key] then
        for _, boss in ipairs(raid.bosses) do
          items[#items + 1] = { raid = raid, boss = boss }
        end
      end
    end
    raids:SetItems(items)
  end

  local function Reveal(index)
    local top = (index - 1) * QUEUE_ROW
    local offset, height = queue:GetVerticalScroll() or 0, queue:GetHeight() or 0
    if height < QUEUE_ROW then return end
    local target = math.min(offset, top)
    if top + QUEUE_ROW > offset + height then target = top + QUEUE_ROW - height end
    queue:SetVerticalScroll(math.max(0, math.min(target, queue:GetVerticalScrollRange() or 0)))
  end

  local function ClearFocus(draft)
    local row = draft and queue.rows[draft.index]
    if row and row.draft == draft then row.Editor:ClearFocus() end
  end

  queue:HookScript("OnVerticalScroll", function(_, offset)
    local draft = view.draft
    if not draft then return end
    local top = (draft.index - 1) * QUEUE_ROW
    if top + QUEUE_ROW <= offset or top >= offset + queue:GetHeight() then ClearFocus(draft) end
  end)

  function view:CancelEdit()
    ClearFocus(self.draft)
    self.draft, self.problem = nil, nil
    self:Refresh()
  end

  function view:BeginEdit(index)
    if Game.Active() or self.draft or not self.boss or index > Guides.MAX_WARNINGS
      or index < 1 or index > #self.warnings + 1 then return end
    local draft = { index = index }
    self.draft, self.problem = draft, nil
    self:Refresh()
    Reveal(index)
    C_Timer.After(0, function()
      if self.draft ~= draft or not panel:IsVisible() then return end
      -- A newly appended card may only get a scroll range on the next frame.
      Reveal(index)
      local row = queue.rows[index]
      if row and row.draft == draft then row.Editor:SetFocus() end
    end)
  end

  function view:SaveWarnings(lines)
    if Game.Active() or not self.boss then return false end
    local warnings, err, line = Guides.Save(settings, self.boss, lines)
    if not warnings then
      local number = err == "count" and Guides.MAX_WARNINGS or (line or 1)
      self.problem = (errors[err] or L.GUIDES_ERROR_FORMAT):format(number)
      self:Refresh()
      return false
    end
    local run = Game.Current()
    if run and run.boss == self.boss then self.ignoredRun = run end
    ClearFocus(self.draft)
    self.warnings, self.draft, self.problem = warnings, nil, nil
    self:Refresh()
    return true
  end

  function view:SaveEdit(draft, text)
    if not draft or draft ~= self.draft then return end
    local lines = { unpack(self.warnings) }
    lines[draft.index] = text
    self:SaveWarnings(lines)
  end

  function view:RemoveWarning(index)
    if Game.Active() or self.draft or not self.warnings[index] or #self.warnings < 2 then return end
    local lines = { unpack(self.warnings) }
    table.remove(lines, index)
    if self:SaveWarnings(lines) then Reveal(math.min(index, #lines)) end
  end

  function view:MoveWarning(index, direction)
    if Game.Active() or self.draft or not index then return end
    local target = index + direction
    if not self.warnings[index] or not self.warnings[target] then return end
    local lines = { unpack(self.warnings) }
    lines[target], lines[index] = lines[index], lines[target]
    if self:SaveWarnings(lines) then Reveal(target) end
  end

  function view:Pick(boss, raid)
    if self.boss == boss or Game.Active() or self.draft then return end
    self.boss, self.problem = boss, nil
    SetEncounterArt(portrait, boss)
    raidName:SetText(raid.name)
    title:SetText(boss.name)
    url:SetText(boss.url)
    self.warnings = Guides.Warnings(settings, boss)
    queue:SetVerticalScroll(0)
    self:RefreshNav()
    self:Refresh()
  end

  function view:Reset()
    if Game.Active() or not self.boss or self.draft then return end
    Guides.Reset(settings, self.boss)
    local run = Game.Current()
    if run and run.boss == self.boss then self.ignoredRun = run end
    self.warnings, self.problem = Guides.Warnings(settings, self.boss), nil
    queue:SetVerticalScroll(0)
    self:Refresh()
  end

  function view:Send(automatic)
    if not self.boss or self.draft then return end
    if automatic then Game.Start(self.boss, self.test) else Game.SendNext(self.boss, self.test) end
    self:Refresh()
  end

  function view:RefreshQueue(warnings, run, active)
    local items = {}
    local draft = self.draft
    for i, line in ipairs(warnings) do
      items[i] = { index = i, count = #warnings, text = line, state = QueueState(run, active, i, false),
        draft = draft and draft.index == i and draft or nil }
    end
    if draft and draft.index > #warnings then
      items[draft.index] = { index = draft.index, count = #warnings, text = "", draft = draft }
    end
    if self.boss then
      items[#items + 1] = { link = true, text = self.boss.url, state = QueueState(run, active, #items + 1, true) }
    end
    queue:SetItems(items)

    if not active or run ~= active then return end
    local index = active.sent + 1
    if self.followRun == active and self.followIndex == index then return end
    self.followRun, self.followIndex = active, index
    Reveal(index)
  end

  function view:Refresh()
    local active = Game.Active()
    local locked = active ~= nil
    local editing = self.draft ~= nil
    local navLocked = locked or editing
    if self.locked ~= navLocked then
      self.locked = navLocked
      self:RefreshNav()
    end
    local run = Game.Current()
    if run and (run.boss ~= self.boss or run == self.ignoredRun) then run = nil end
    local exists = self.boss ~= nil
    local mode = active and active.test
    if not active then mode = self.test end
    local reason = Game.Availability(mode)
    local paused = locked and active.phase == "paused"
    local waiting = locked and active.pending
    local canConfirm = waiting and waiting.confirm == true
    local canSend = exists and not reason and not editing

    interval:SetText(L.GUIDES_INTERVAL:format(Guides.Interval(settings)))
    interval:SetEnabled(not locked)
    test:SetChecked(self.test)
    test:SetEnabled(not locked)
    copy:SetEnabled(exists)
    add:SetEnabled(exists and not navLocked and #self.warnings < Guides.MAX_WARNINGS)
    reset:SetEnabled(exists and not navLocked)
    start:SetEnabled(canSend and not locked)
    pause:SetEnabled(locked and active.phase == "running")
    resume:SetEnabled(canSend and paused and not waiting)
    stop:SetEnabled(locked)
    nextWarning:SetText(locked and active.sent == #active.warnings and L.GUIDES_NEXT_LINK or L.GUIDES_NEXT)
    nextWarning:SetEnabled(canSend and (not locked or (paused and (not waiting or canConfirm))))
    confirm:SetShown(not not canConfirm)
    confirm:SetEnabled(canSend and not not canConfirm)

    local warnings = run and run.warnings or self.warnings or {}
    local total, sent = #warnings, run and run.sent or 0
    local preview = (run and run.test) or (not run and self.test)
    progress:SetText((preview and L.GUIDES_PROGRESS_TEST or L.GUIDES_PROGRESS):format(sent, total))
    bar:SetValue(total > 0 and sent / total or 0)
    local state = (run and run.note) or reason or (run and run.phase)
    if state == "blocked" and canConfirm then state = "uncertain" end
    local problem = not editing and self.problem
    status:SetText(problem or (state and L["GUIDES_STATUS_" .. state:upper()]) or "")
    if problem then status:SetTextColor(1, 0.4, 0.4) else status:SetTextColor(1, 1, 1) end
    self:RefreshQueue(warnings, run, active)
  end

  function view:OnHide() ClearFocus(self.draft) end

  local first = Guides.raids[1]
  if first then
    view.expanded[first.key] = true
    if first.bosses[1] then view:Pick(first.bosses[1], first) end
  else
    title:SetText(L.GUIDES_EMPTY)
  end
  view:Refresh()
  ns.On("GUIDES", function() if panel:IsShown() then view:Refresh() end end)
  return view
end

UI.RegisterTab("guides", 12, "TAB_GUIDES", Build)
