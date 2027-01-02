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

local function BuildQueue(parent)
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

    row.Message = W.Text(box, "GameFontHighlight")
    row.Message:SetPoint("TOPLEFT", 58, -25)
    row.Message:SetPoint("BOTTOMRIGHT", -12, 4)
    row.Message:SetJustifyV("TOP")
    row.Message:SetWordWrap(true)
    row.Message:SetNonSpaceWrap(true)
    row.Message:SetMaxLines(3)
    W.CellHint(row.Message, L.GUIDES_QUEUE)
  end, function(row, item)
    local state = QUEUE_STATES[item.state]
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
  local queue = BuildQueue(content)
  local heading = W.Text(right, "GameFontNormal")
  heading:SetPoint("BOTTOMLEFT", content, "TOPLEFT", 2, 8)

  local editor
  local edit = W.Button(right, L.GUIDES_EDIT, function()
    if not view.boss or Game.Active() then return end
    view.editing = true
    view:Refresh()
    editor:SetFocus()
  end, 112, { small = true })
  edit:SetPoint("BOTTOMRIGHT", content, "TOPRIGHT", 0, 5)
  local reset = W.Button(right, L.GUIDES_RESET, function() view:Reset() end, 118, { small = true })
  reset:SetPoint("BOTTOMRIGHT", content, "TOPRIGHT", 0, 5)
  local cancel = W.Button(right, L.GUIDES_CANCEL, function() view:CancelEdit() end, 88, { small = true })
  cancel:SetPoint("RIGHT", reset, "LEFT", -6, 0)
  local save = W.Button(right, L.GUIDES_SAVE, function()
    if view:Save() then view:CloseEditor() end
  end, 100, { small = true })
  save:SetPoint("RIGHT", cancel, "LEFT", -6, 0)

  local editorBox = W.Box(content)
  editorBox:SetAllPoints()
  local area = W.InputArea(editorBox)
  area:SetPoint("TOPLEFT", 8, -8)
  area:SetPoint("BOTTOMRIGHT", -24, 8)
  W.SlimScrollBar(area, 5)
  editor = area.EditBox
  area:SetScript("OnSizeChanged", function(self, width)
    self.EditBox:SetWidth(math.max(50, width or 400))
  end)
  area:SetScript("OnMouseDown", function()
    if not Game.Active() and view.boss then editor:SetFocus() end
  end)
  editor:SetScript("OnTextChanged", function()
    if view.loading then return end
    view.problem = nil
    view:Refresh()
  end)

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

  function view:SetWarnings(warnings)
    self.warnings = warnings
    self.savedText = table.concat(warnings, "\n")
    self.loading = true
    editor:SetText(self.savedText)
    editor:SetCursorPosition(0)
    area:SetVerticalScroll(0)
    self.loading = nil
    self.problem = nil
    queue:SetVerticalScroll(0)
  end

  function view:IsDirty()
    return self.boss ~= nil and editor:GetText() ~= self.savedText
  end

  function view:Save()
    if Game.Active() or not self.boss then return false end
    if not self:IsDirty() then return true end
    local lines, err, line = Guides.Save(settings, self.boss, editor:GetText())
    if not lines then
      self.problem = (errors[err] or L.GUIDES_ERROR_FORMAT):format(line or 1)
      self:Refresh()
      return false
    end
    local run = Game.Current()
    if run and run.boss == self.boss then self.ignoredRun = run end
    self:SetWarnings(lines)
    return true
  end

  function view:CloseEditor()
    editor:ClearFocus()
    self.editing = false
    self:Refresh()
  end

  function view:CancelEdit()
    if Game.Active() or not self.boss then return end
    self:SetWarnings(self.warnings)
    self:CloseEditor()
  end

  function view:Pick(boss, raid)
    if self.boss == boss or Game.Active() then return end
    if self:IsDirty() and not self:Save() then return end
    editor:ClearFocus()
    self.boss, self.editing = boss, false
    SetEncounterArt(portrait, boss)
    raidName:SetText(raid.name)
    title:SetText(boss.name)
    url:SetText(boss.url)
    self:SetWarnings(Guides.Warnings(settings, boss))
    self:RefreshNav()
    self:Refresh()
  end

  function view:Reset()
    if Game.Active() or not self.boss then return end
    Guides.Reset(settings, self.boss)
    local run = Game.Current()
    if run and run.boss == self.boss then self.ignoredRun = run end
    self:SetWarnings(Guides.Warnings(settings, self.boss))
    self:Refresh()
  end

  function view:Send(automatic)
    if not self.boss then return end
    if not Game.Active() then
      if not self:Save() then return end
      self.editing = false
    end
    editor:ClearFocus()
    if automatic then Game.Start(self.boss, self.test) else Game.SendNext(self.boss, self.test) end
    self:Refresh()
  end

  function view:RefreshQueue(warnings, run, active)
    local items = {}
    for i, line in ipairs(warnings) do
      items[i] = { index = i, text = line, state = QueueState(run, active, i, false) }
    end
    if self.boss then
      items[#items + 1] = { link = true, text = self.boss.url, state = QueueState(run, active, #items + 1, true) }
    end
    queue:SetItems(items)

    if not active or run ~= active then return end
    local index = active.sent + 1
    if self.followRun == active and self.followIndex == index then return end
    self.followRun, self.followIndex = active, index
    local top = (index - 1) * QUEUE_ROW
    local offset, height = queue:GetVerticalScroll() or 0, queue:GetHeight() or 0
    if height < QUEUE_ROW then return end
    local target = math.min(offset, top)
    if top + QUEUE_ROW > offset + height then target = top + QUEUE_ROW - height end
    queue:SetVerticalScroll(math.max(0, math.min(target, queue:GetVerticalScrollRange() or 0)))
  end

  function view:Refresh()
    local active = Game.Active()
    local locked = active ~= nil
    if self.locked ~= locked then
      self.locked = locked
      if locked then self.editing = false end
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
    local canSend = exists and not reason
    local dirty = self:IsDirty()
    local editing = self.editing == true

    interval:SetText(L.GUIDES_INTERVAL:format(Guides.Interval(settings)))
    interval:SetEnabled(not locked)
    test:SetChecked(self.test)
    test:SetEnabled(not locked)
    copy:SetEnabled(exists)
    heading:SetText(editing and L.GUIDES_WARNINGS or L.GUIDES_QUEUE)
    edit:SetShown(not editing)
    edit:SetEnabled(exists and not locked)
    editorBox:SetShown(editing)
    editor:SetEnabled(editing and not locked)
    save:SetShown(editing)
    save:SetEnabled(not locked and dirty)
    cancel:SetShown(editing)
    reset:SetShown(editing)
    reset:SetEnabled(exists and not locked)
    queue:SetShown(not editing)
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
    status:SetText(self.problem or (dirty and L.GUIDES_DIRTY)
      or (state and L["GUIDES_STATUS_" .. state:upper()]) or "")
    if self.problem then status:SetTextColor(1, 0.4, 0.4) else status:SetTextColor(1, 1, 1) end
    if not editing then self:RefreshQueue(warnings, run, active) end
  end

  function view:OnHide() editor:ClearFocus() end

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
