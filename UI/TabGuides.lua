local _, ns = ...
local W, UI, L = ns.Widgets, ns.UI, ns.L
local Guides, Game = ns.Guides, ns.GameGuides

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
  local navTitle = W.Text(nav, "GameFontNormal", L.GUIDES_RAIDS)
  navTitle:SetPoint("TOPLEFT", 12, -10)
  local list = W.ScrollList(nav, 25, function(row)
    row.Button = ns.CreateFrame("Button", nil, row)
    row.Button:SetAllPoints()
    row.Button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.Selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(1, 0.82, 0, 0.2)
    row.Caret = W.Text(row.Button, "GameFontNormalSmall")
    row.Caret:SetPoint("LEFT", 8, 0)
    row.Name = W.Text(row.Button, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 24, 0)
    row.Name:SetPoint("RIGHT", -5, 0)
    row.Name:SetWordWrap(false)
    row.Button:SetScript("OnClick", function()
      if row.item.boss then
        view:Pick(row.item.boss)
      else
        local key = row.item.raid.key
        view.expanded[key] = not view.expanded[key]
        view:RefreshNav()
      end
    end)
  end, function(row, item)
    local boss = item.boss
    row.item = item
    row.Caret:SetText(not boss and (view.expanded[item.raid.key] and "-" or "+") or "")
    row.Name:SetFontObject(boss and "GameFontHighlightSmall" or "GameFontNormalSmall")
    row.Name:SetText(boss and boss.name or item.raid.name)
    row.Selected:SetShown(boss ~= nil and boss == view.boss)
    local enabled = not boss or boss == view.boss or not view.locked
    row.Button:SetEnabled(enabled)
    row.Name:SetAlpha(enabled and 1 or 0.55)
  end)
  list:Place(6, -34, -6, 8)

  local right = W.Box(page.Body)
  right:SetPoint("TOPLEFT", nav, "TOPRIGHT", W.GAP, 0)
  right:SetPoint("BOTTOMRIGHT")

  local title = W.Text(right, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 12, -12)
  title:SetPoint("TOPRIGHT", -12, -12)
  title:SetWordWrap(false)

  local copy = W.Button(right, L.GUIDES_COPY, function()
    if view.boss then UI.CopyText(view.boss.url) end
  end, 100, { small = true })
  copy:SetPoint("TOPRIGHT", -12, -40)
  local url = W.Text(right, "GameFontHighlightSmall")
  url:SetPoint("TOPLEFT", 12, -46)
  url:SetPoint("TOPRIGHT", copy, "TOPLEFT", -8, -6)
  url:SetWordWrap(false)

  local reset = W.Button(right, L.GUIDES_RESET, function() view:Reset() end, 118, { small = true })
  reset:SetPoint("TOPRIGHT", -12, -72)
  local save = W.Button(right, L.GUIDES_SAVE, function() view:Save() end, 90, { small = true })
  save:SetPoint("RIGHT", reset, "LEFT", -6, 0)
  local editHint = W.Text(right, "GameFontNormalSmall", L.GUIDES_WARNINGS)
  editHint:SetPoint("TOPLEFT", 12, -79)
  editHint:SetPoint("TOPRIGHT", save, "TOPLEFT", -8, -7)
  editHint:SetWordWrap(false)

  local footer = W.Box(right)
  footer:SetPoint("BOTTOMLEFT", 12, 10)
  footer:SetPoint("BOTTOMRIGHT", -12, 10)
  footer:SetHeight(112)
  local editorBox = W.Box(right)
  editorBox:SetPoint("TOPLEFT", 12, -101)
  editorBox:SetPoint("TOPRIGHT", -12, -101)
  editorBox:SetPoint("BOTTOM", footer, "TOP", 0, 8)
  local area = W.InputArea(editorBox)
  area:SetPoint("TOPLEFT", 8, -8)
  area:SetPoint("BOTTOMRIGHT", -24, 8)
  W.SlimScrollBar(area, 5)
  local editor = area.EditBox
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

  local progress = W.Text(footer, "GameFontNormalSmall")
  progress:SetPoint("TOPLEFT", 10, -9)
  local status = W.Text(footer, "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", progress, "TOPRIGHT", 12, 0)
  status:SetPoint("TOPRIGHT", -10, -9)
  status:SetWordWrap(false)
  local last = W.Text(footer, "GameFontHighlightSmall")
  last:SetPoint("TOPLEFT", 10, -34)
  last:SetPoint("TOPRIGHT", -10, -34)
  last:SetJustifyV("TOP")
  last:SetWordWrap(true)
  last:SetMaxLines(2)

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
    list:SetItems(items)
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
    self:SetWarnings(lines)
    self:Refresh()
    return true
  end

  function view:Pick(boss)
    if self.boss == boss or Game.Active() then return end
    if self:IsDirty() and not self:Save() then return end
    editor:ClearFocus()
    self.boss = boss
    title:SetText(boss.name)
    url:SetText(boss.url)
    self:SetWarnings(Guides.Warnings(settings, boss))
    self:RefreshNav()
    self:Refresh()
  end

  function view:Reset()
    if Game.Active() or not self.boss then return end
    Guides.Reset(settings, self.boss)
    self:SetWarnings(Guides.Warnings(settings, self.boss))
    self:Refresh()
  end

  function view:Send(automatic)
    if not self.boss then return end
    local active = Game.Active()
    if not active and not self:Save() then return end
    editor:ClearFocus()
    if automatic then Game.Start(self.boss, self.test) else Game.SendNext(self.boss, self.test) end
    self:Refresh()
  end

  function view:Refresh()
    local active = Game.Active()
    local locked = active ~= nil
    if self.locked ~= locked then
      self.locked = locked
      if locked then editor:ClearFocus() end
      self:RefreshNav()
    end
    local run = Game.Current()
    if run and run.boss ~= self.boss then run = nil end
    local exists = self.boss ~= nil
    local mode = active and active.test
    if not active then mode = self.test end
    local reason = Game.Availability(mode)
    local paused = locked and active.phase == "paused"
    local waiting = locked and active.pending
    local canConfirm = waiting and waiting.confirm == true
    local canSend = exists and not reason
    local dirty = self:IsDirty()

    interval:SetText(L.GUIDES_INTERVAL:format(Guides.Interval(settings)))
    interval:SetEnabled(not locked)
    test:SetChecked(self.test)
    test:SetEnabled(not locked)
    copy:SetEnabled(exists)
    editor:SetEnabled(exists and not locked)
    save:SetEnabled(not locked and dirty)
    reset:SetEnabled(exists and not locked)
    start:SetEnabled(canSend and not locked)
    pause:SetEnabled(locked and active.phase == "running")
    resume:SetEnabled(canSend and paused and not waiting)
    stop:SetEnabled(locked)
    nextWarning:SetText(locked and active.sent == #active.warnings and L.GUIDES_NEXT_LINK or L.GUIDES_NEXT)
    nextWarning:SetEnabled(canSend and (not locked or (paused and (not waiting or canConfirm))))
    confirm:SetShown(not not canConfirm)
    confirm:SetEnabled(canSend and not not canConfirm)

    local total = run and #run.warnings or (self.warnings and #self.warnings or 0)
    local sent = run and run.sent or 0
    local preview = (run and run.test) or (not run and self.test)
    progress:SetText((preview and L.GUIDES_PROGRESS_TEST or L.GUIDES_PROGRESS):format(math.min(sent + 1, total), total))
    last:SetText(run and run.last and (run.test and L.GUIDES_LAST_TEST or L.GUIDES_LAST):format(run.last) or "")
    local state = (run and run.note) or reason or (run and run.phase)
    if state == "blocked" and canConfirm then state = "uncertain" end
    status:SetText(self.problem or (dirty and L.GUIDES_DIRTY)
      or (state and L["GUIDES_STATUS_" .. state:upper()]) or "")
    if self.problem then status:SetTextColor(1, 0.4, 0.4) else status:SetTextColor(1, 1, 1) end
  end

  function view:OnHide() editor:ClearFocus() end

  local first = Guides.raids[1]
  if first then
    view.expanded[first.key] = true
    if first.bosses[1] then view:Pick(first.bosses[1]) end
  else
    title:SetText(L.GUIDES_EMPTY)
  end
  view:Refresh()
  ns.On("GUIDES", function() if panel:IsShown() then view:Refresh() end end)
  return view
end

UI.RegisterTab("guides", 12, "TAB_GUIDES", Build)
