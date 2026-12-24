-- Overview and PvP leaderboard share statistic cards, tables, and period selection.
-- Overview owns the statistics catalog and its rankings.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI
local S = ns.Stats

-- Blizzard's badge of a PvP rank (1 .. 14) as inline text: the gold badges of its battleground
-- scoreboard (Interface\PvPRankBadges\PvPRank01 .. 14, compared in game 2026-11-20 with the grey
-- UI-Character-Info-Honor-Icon atlas of its PvP window)
function UI.PvpRankIcon(rank, size)
  if not rank or rank < 1 then return "" end
  size = size or 16
  return ("|TInterface\\PvPRankBadges\\PvPRank%02d:%d:%d|t"):format(rank, size, size)
end

-- The name of a PvP rank (0 civilian .. 14) as the game words it: the client's PVP_RANK_<n>_<faction>
-- strings, the faction of the player (a guild is of one faction), the female form for the player
-- herself when the client has one (Blizzard_UIPanels_Game/Camelot/PVPRankFrame.lua)
function UI.PvpRankTitle(rank, own)
  if not rank or rank <= 0 then return rawget(_G, "PVP_RANK_0_NAME") or ns.L.FAME_PVP_RANK_NONE end
  local faction = UnitFactionGroup and UnitFactionGroup("player") == "Alliance" and 1 or 0
  local key = "PVP_RANK_" .. (4 + rank) .. "_" .. faction
  local female = own and UnitSex and UnitSex("player") == 3 and rawget(_G, key .. "_FEMALE")
  return female or rawget(_G, key) or ns.L.FAME_PVP_RANK_N:format(rank)
end

local SPECIAL = { bosses = "FAME_BOSSES", dungeons = "FAME_DUNGEONS_DONE", spent = "FAME_SPENT",
  dungeonBosses = "FAME_DUNGEON_BOSSES", dungeonClears = "FAME_DUNGEONS_DONE",
  raidBosses = "FAME_RAID_BOSSES", raidClears = "FAME_RAIDS_DONE",
  [S.GEAR.ILVL] = "FAME_GEAR_ILVL", [S.GEAR.EPIC] = "FAME_GEAR_EPIC", [S.GEAR.RARE] = "FAME_GEAR_RARE",
  [S.GEAR.UNCOMMON] = "FAME_GEAR_UNCOMMON", [339] = "FAME_MOUNTS", [338] = "FAME_PETS",
  [342] = "FAME_EPICS", [1044] = "FAME_NEED_ROLLS" }

-- a round dot in an item quality color, one per equipped item (the font has no dot character). Own
-- textures with soft edges (Textures/Dot.tga, Ring.tga): the game's round masks look jagged this small.
local TEXTURES = ns.TEXTURES
local DOT = "|T" .. TEXTURES .. "Dot:9:9:0:0:32:32:0:32:0:32:%d:%d:%d|t"
local QUALITY_DOTS = { { S.GEAR.LEGENDARY, 255, 128, 0 }, { S.GEAR.EPIC, 163, 53, 238 }, { S.GEAR.RARE, 0, 112, 221 },
  { S.GEAR.UNCOMMON, 30, 255, 0 }, { S.GEAR.COMMON, 255, 255, 255 }, { S.GEAR.POOR, 157, 157, 157 } }
-- an empty slot: a hollow ring in muted red, same size as a dot
local EMPTY = "|T" .. TEXTURES .. "Ring:9:9:0:0:32:32:0:32:0:32:210:75:60|t"
-- per slot value (S.GEAR_SLOT_BASE): grey, white, green, blue, purple, orange; an off hand taken by a
-- two-hander is a dim dot so the columns stay aligned
local SLOT_COLORS = { { 157, 157, 157 }, { 255, 255, 255 }, { 30, 255, 0 }, { 0, 112, 221 }, { 163, 53, 238 },
  { 255, 128, 0 }, [S.SLOT_TWO_HANDED] = { 78, 68, 52 } }
-- 4 pixels of nothing between the slot groups: a transparent corner of the dot texture (a space is
-- far wider in this font)
local GROUP_GAP = "|T" .. TEXTURES .. "Dot:9:4:0:0:32:32:0:1:0:1|t"

-- dots = { {count, r, g, b, texture?} } with colors 0-255; texture defaults to DOT
local function DotRow(dots)
  local parts = {}
  for _, d in ipairs(dots) do
    local dot = (d[5] or DOT):format(d[2], d[3], d[4])
    for _ = 1, math.min(d[1] or 0, 30 - #parts) do parts[#parts + 1] = dot end
  end
  return #parts > 0 and table.concat(parts) or "|cff9a8f78–|r"
end

-- one dot per slot in the character window's order (armor, rings and trinkets, weapons), a ring for
-- an empty slot, so members compare column by column
local function SlotDots(groups)
  local parts = {}
  for g, group in ipairs(groups) do
    if g > 1 then parts[#parts + 1] = GROUP_GAP end
    for _, value in ipairs(group) do
      local color = value and SLOT_COLORS[value]
      parts[#parts + 1] = color and DOT:format(color[1], color[2], color[3]) or EMPTY
    end
  end
  return table.concat(parts)
end

-- Readings with slot values: SlotDots. Older readings: one dot per equipped item by quality, then one
-- ring per empty slot; without white, grey or empty counts their items without a quality count show
-- as white.
local function Dots(values)
  local groups = S.GearSlots(values)
  if groups then return SlotDots(groups) end
  local G = S.GEAR
  local dots, colored, common = {}, 0, nil
  for i, quality in ipairs(QUALITY_DOTS) do
    local n = values[quality[1]] or 0
    if quality[1] == G.COMMON then common = i
    elseif quality[1] ~= G.POOR then colored = colored + n end
    dots[i] = { n, quality[2], quality[3], quality[4] }
  end
  local count = values[G.COUNT]
  if count and not values[G.COMMON] and not values[G.POOR] and not values[G.EMPTY] then
    dots[common][1] = math.max(0, count - colored)
  end
  dots[#dots + 1] = { values[G.EMPTY] or 0, 0, 0, 0, EMPTY }
  return DotRow(dots)
end

-- colors of the gold sources and spending rows
local FLOW_COLORS = {
  [326] = { 0.79, 0.64, 0.15 }, [333] = { 0.48, 0.60, 0.23 }, [921] = { 0.54, 0.42, 0.60 }, [919] = { 0.23, 0.48, 0.63 },
  [1146] = { 0.23, 0.48, 0.63 }, [1148] = { 0.48, 0.60, 0.23 }, [1150] = { 0.79, 0.64, 0.15 }, [1147] = { 0.54, 0.42, 0.60 },
}

local function StatName(id)
  if SPECIAL[id] then return ns.L[SPECIAL[id]] end
  local dungeon = S.DungeonOf(id)
  if dungeon and dungeon.boss then
    return ns.L.FAME_DUNGEON_BOSS_STAT:format(dungeon.boss, ns.L["FAME_DUNGEON_" .. dungeon.key:upper()])
  end
  local _, name = ns.Try(rawget(_G, "GetAchievementInfo"), id)
  return name or ("#" .. tostring(id))
end

local function CategoryName(category)
  if category.label then return ns.L[category.label] end
  local name = ns.Try(rawget(_G, "GetCategoryInfo"), category.id)
  return name or ("#" .. tostring(category.id))
end

-- "Todesminen" from "Siege über Edwin van Cleef (Todesminen)"
local function DungeonName(id)
  local name = StatName(id)
  return name:match("%(([^%)]+)%)%s*$") or name
end

-- column icon of a dungeon (Stats.DUNGEONS): the game's dungeon picture, else the placeholder icon
-- (cropped = true: an Interface\Icons icon with its border), nil when the game has neither
local function DungeonIcon(dungeon)
  if dungeon.icon then
    local path = "Interface\\LFGFrame\\LFGIcon-" .. dungeon.icon
    if W.TextureExists(path) then return path, false end
  end
  if dungeon.art then
    local path = "Interface\\Icons\\" .. dungeon.art
    if W.TextureExists(path) then return path, true end
  end
  return nil
end

-- the dungeon's name: from the game's statistic, from the locale while the game has none
local function DungeonTitle(dungeon)
  local id = dungeon.nameStat or dungeon.stats[1]
  if id then return DungeonName(id) end
  return ns.L["FAME_DUNGEON_" .. dungeon.key:upper()]
end

-- short tag for a dungeon without an icon: initials of the capitalized words ("Halle der Thanen" →
-- "HT"), a single word gives its first three letters ("Dalaran" → "Dal")
local function DungeonTag(name)
  local initials = {}
  for word in name:gmatch("[^%s:%-]+") do
    local first = word:sub(1, 1)
    if first:match("%u") then initials[#initials + 1] = first end
  end
  if #initials >= 2 then return table.concat(initials, "", 1, math.min(3, #initials)) end
  return name:sub(1, 3)
end

-- highest kill count over a dungeon's end boss statistics in the period (Dalaran's two bosses are
-- one run), nil when none is known
local function DungeonKills(rec, dungeon, period)
  local best
  for _, id in ipairs(dungeon.stats) do
    local kills = S.Value(rec, id, period, ns.Now(), ns.GameStats.Date)
    if kills and (not best or kills > best) then best = kills end
  end
  return best
end

local function Number(n)
  local big = rawget(_G, "BreakUpLargeNumbers")
  return big and big(n) or tostring(n)
end

local function Format(id, value)
  if not value then return "–" end
  if S.MONEY[id] then
    local gold, silver = math.floor(value / 10000), math.floor(value / 100) % 100
    -- below 100 gold the silver counts too (4g and 59s would otherwise not add up to the total)
    if gold > 0 and (gold >= 100 or silver == 0) then return Number(gold) .. "|cffffd100g|r" end
    if gold > 0 then return gold .. "|cffffd100g|r " .. silver .. "|cffc7c7cfs|r" end
    if silver > 0 then return silver .. "|cffc7c7cfs|r" end
    return (value % 100) .. "|cffeda55fc|r"
  end
  if S.TENTHS[id] then return (string.format("%.1f", value / 10):gsub("%.", ns.L.DECIMAL_MARK)) end
  return Number(value)
end

local function Icon(name)
  local path = "Interface\\Icons\\" .. name
  return W.TextureExists(path) and path or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- shared with the character page (UI/CharacterPage.lua)
UI.Fame = { DungeonIcon = DungeonIcon, DungeonTitle = DungeonTitle, DungeonKills = DungeonKills,
  StatName = StatName, Format = Format, Icon = Icon }
-- Distinct instances are counted once for the guild, even when several members cleared them.
local CLEAR_KIND = { dungeons = "any", dungeonClears = "dungeon", raidClears = "raid" }

local function GuildValue(entries, id, period)
  local kind = CLEAR_KIND[id]
  if not kind then
    local ranking = S.Ranking(entries, id, period, ns.Now(), ns.GameStats.Date)
    return S.Total(ranking), #ranking > 0
  end
  local count, known = 0, false
  for _, dungeon in ipairs(S.DUNGEONS) do
    if kind == "any" or (dungeon.raid == true) == (kind == "raid") then
      for _, entry in ipairs(entries) do
        local kills = DungeonKills(entry.rec, dungeon, period)
        if kills then known = true end
        if kills and kills > 0 then
          count = count + 1
          break
        end
      end
    end
  end
  return count, known
end

function UI.Fame.TileValue(id)
  local total, known = GuildValue(ns.GameStats.Entries(), id, "all")
  return known and Format(id, total) or "–"
end

-- Name of the catalog category a statistic is in ("Deaths", "Wealth", ...), nil for the special ones
local categoryOf
function UI.Fame.CategoryName(id)
  if not categoryOf then
    categoryOf = {}
    for _, category in ipairs(S.CATALOG) do
      for _, stat in ipairs(category.stats) do categoryOf[stat] = categoryOf[stat] or category end
    end
  end
  return categoryOf[id] and CategoryName(categoryOf[id]) or nil
end

-- Name of a tile's statistic, as the tile shows it
function UI.Fame.TileName(id)
  if id == "raidClears" then return ns.L.FAME_GUILD_RAIDS end
  if CLEAR_KIND[id] then return ns.L.FAME_GUILD_DUNGEONS end
  return StatName(id)
end

local function ShortDate(ts)
  local date = rawget(_G, "date") or os.date
  return date(ns.L.DATE_SHORT, ts)
end

local PAGES = {}
local OVERVIEW_PAGES = { "general", "economy", "dungeons", "raids" }
for _, page in ipairs(S.PAGES) do PAGES[page.key] = page end

local MAX_TILES, MAX_CARDS = 7, 8

-- The boxes of each page as Guild ships them: { box, x, y, w, h } on the board's twelve columns
local function Boxes(...)
  local layout = {}
  for i, it in ipairs({ ... }) do layout[i] = { k = it[1], x = it[2], y = it[3], w = it[4], h = it[5] } end
  return layout
end
local LAYOUTS = {
  general = Boxes({ "tiles", 0, 0, 12, 2 }, { "cards", 0, 2, 12, 3 },
    { "levels", 0, 5, 4, 4 }, { "online", 4, 5, 4, 4 }, { "month", 8, 5, 4, 4 },
    { "gear", 0, 9, 12, 5 }),
  economy = Boxes({ "sales", 0, 0, 12, 7 }, { "tiles", 0, 7, 12, 2 }, { "cards", 0, 9, 12, 3 },
    { "income", 0, 12, 6, 3 }, { "spending", 6, 12, 6, 3 }, { "economy", 0, 15, 12, 4 }),
  dungeons = Boxes({ "tiles", 0, 0, 12, 2 }, { "cards", 0, 2, 12, 2 }, { "dungeons", 0, 4, 12, 8 }),
  raids = Boxes({ "tiles", 0, 0, 12, 2 }, { "cards", 0, 2, 12, 2 }, { "dungeons", 0, 4, 12, 8 }),
  pvp = Boxes({ "tiles", 0, 0, 12, 2 }, { "cards", 0, 2, 12, 2 }, { "pvp", 0, 4, 12, 8 }),
}

-- Shared dungeon display helpers and number formatting
UI.DungeonIcon, UI.DungeonTitle, UI.Number = DungeonIcon, DungeonTitle, Number

local function SavedPeriod()
  local period = ns.Settings().famePeriod
  return (period == "month" or period == "last") and period or "all"
end

local function Build(panel, leaderboard)
  local L = ns.L
  local view = { period = SavedPeriod(), page = leaderboard and "pvp" or "general", mode = "home" }

  -- top bar -------------------------------------------------------------------------------------
  local shell = W.Page(panel) -- "page" is a statistics page in this file
  local toolbar = shell.Bar
  panel = shell.Body
  view.Fresh = W.Text(toolbar, "GameFontDisableSmall") -- how many members the values come from
  if not leaderboard then
    local options = {}
    for i, key in ipairs(OVERVIEW_PAGES) do
      options[i] = { value = key, text = L["FAME_PAGE_" .. key:upper()] }
    end
    view.Pages = W.Segmented(toolbar, options, function(value) view:SetPage(value) end)
    shell:Left(view.Pages)
  end
  -- right side: period dropdown (all time / this month / last month) and the button to all
  -- statistics (back to the pages in the detail view); both always in the same place
  local PERIODS = { { value = "all", text = L.FAME_ALL }, { value = "month", text = L.FAME_MONTH },
    { value = "last", text = L.FAME_LAST } }
  view.Period = W.MenuButton(toolbar, L.FAME_ALL, function()
    local items = { { text = L.FAME_PERIOD, isTitle = true } }
    for _, option in ipairs(PERIODS) do
      -- Forever's launch month has no month before it: shown, but greyed out
      local none = option.value == "last" and view:LaunchMonth()
      items[#items + 1] = { text = none and L.FAME_LAST_NONE or option.text, disabled = none,
        checked = view.period == option.value, onClick = function()
          view.period = option.value
          ns.Settings().famePeriod = option.value
          view:Refresh()
        end }
    end
    return items
  end, 180)
  function view:LaunchMonth()
    return S.MonthKey(ns.Now(), ns.GameStats.Date) == S.LAUNCH_MONTH
  end
  function view.Period:SetValue(value)
    for _, option in ipairs(PERIODS) do
      if option.value == value then self:SetText(L.LABEL_VALUE:format(L.FAME_PERIOD, option.text)) end
    end
  end
  local grid = UI.Board(panel, { default = function() return LAYOUTS[view.page] end })
  view.board = grid
  if not leaderboard then
    view.AllButton = W.Button(toolbar, L.FAME_ALL_STATS, function()
      if view.mode == "detail" then view:ShowHome() else view:ShowDetail(view.detailStat or 107) end
    end, 170, { small = true })
    shell:Right(view.AllButton)
  end
  shell:Right(view.Period)
  shell:Fill(view.Fresh)

  -- home: totals, cards, page box -----------------------------------------------------------------
  local home = grid.Content
  view.Home = grid

  -- the tiles and the title cards each fill a box of their own without a frame around them
  local tilesBox = ns.CreateFrame("Frame", nil, home)
  local cardsBox = ns.CreateFrame("Frame", nil, home)
  view.TilesBox, view.CardsBox = tilesBox, cardsBox
  view.Tiles = {}
  for i = 1, MAX_TILES do
    local tile = W.Box(tilesBox)
    tile.Value = W.Text(tile, "GameFontNormalHuge")
    tile.Label = W.Text(tile, "GameFontDisableSmall")
    tile.Label:SetPoint("TOP", tile.Value, "BOTTOM", 0, -2)
    tile.Trend = W.Text(tile, "GameFontHighlightSmall")
    tile.Trend:SetPoint("TOP", tile.Label, "BOTTOM", 0, -2)
    tile:EnableMouse(true)
    tile:SetScript("OnMouseUp", function(self) if self.id then view:ShowDetail(self.id) end end)
    view.Tiles[i] = tile
  end

  -- Text block vertically centered (higher with a trend line)
  local function PlaceTile(tile)
    tile.Value:ClearAllPoints()
    tile.Value:SetPoint("CENTER", 0, (tile.Trend:GetText() or "") ~= "" and 13 or 7)
  end

  view.Cards = {}
  for i = 1, MAX_CARDS do
    local card = W.Box(cardsBox)
    card.Icon = card:CreateTexture(nil, "ARTWORK")
    card.Icon:SetSize(36, 36)
    card.Icon:SetPoint("LEFT", 6, 0)
    -- (the three lines stand around the middle of the card, however tall it is)
    card.Title = W.Text(card, "GameFontNormal")
    card.Title:SetPoint("LEFT", card.Icon, "RIGHT", 8, 14)
    card.Title:SetPoint("RIGHT", -6, 0)
    card.Title:SetWordWrap(false)
    card.Name = W.Text(card, "GameFontHighlightSmall")
    card.Name:SetPoint("TOPLEFT", card.Title, "BOTTOMLEFT", 0, -2)
    card.Name:SetPoint("RIGHT", -6, 0)
    card.Name:SetWordWrap(false)
    card.Value = W.Text(card, "GameFontDisableSmall")
    card.Value:SetPoint("TOPLEFT", card.Name, "BOTTOMLEFT", 0, -2)
    card.Value:SetPoint("RIGHT", -6, 0)
    card.Value:SetWordWrap(false)
    card:EnableMouse(true)
    card:SetScript("OnMouseUp", function(self) if self.stat then view:ShowDetail(self.stat) end end)
    view.Cards[i] = card
  end

  -- a member table filling the rest of a page: the columns share the width by weight, the age column
  -- sits at the right edge. cols = { {key, weight, text, stat, bar} }; bar = true is one bar texture,
  -- bar = "split" a second one (cell.Rest) right after it; fill(row, entry, box) sets the cells
  -- (box.width[key] = width of a column).
  local AGE_WIDTH = 70
  local function MemberTable(titleText, cols, fill)
    local box = W.Box(home)
    local boxTitle = W.Text(box, "GameFontNormal", titleText)
    boxTitle:SetPoint("TOPLEFT", 10, -8)
    box.Hint = W.Text(box, "GameFontDisableSmall")
    box.Hint:SetPoint("LEFT", boxTitle, "RIGHT", 8, 0)
    box.cols, box.heads, box.x, box.width = cols, {}, {}, {}
    for i, col in ipairs(cols) do
      local head = ns.CreateFrame("Button", nil, box)
      head:SetHeight(16)
      head.Text = W.Text(head, "GameFontDisableSmall", col.text or "")
      head.Text:SetAllPoints()
      head.Text:SetJustifyH("LEFT")
      head.Text:SetWordWrap(false)
      if col.stat then head:SetScript("OnClick", function() view:ShowDetail(col.stat) end) end
      box.heads[i] = head
    end
    local age = W.Text(box, "GameFontDisableSmall", L.FAME_GEAR_AGE)
    age:SetPoint("TOPRIGHT", -32, -30)
    box.List = W.ScrollList(box, 18, function(row)
      row.Cols = {}
      for _, col in ipairs(cols) do
        if col.bar then
          local bar = row:CreateTexture(nil, "ARTWORK")
          bar:SetHeight(8)
          if col.bar == "split" then
            bar.Rest = row:CreateTexture(nil, "ARTWORK")
            bar.Rest:SetHeight(8)
            bar.Rest:SetPoint("LEFT", bar, "RIGHT", 0, 0)
          end
          row.Cols[col.key] = bar
        else
          local text = W.Text(row, "GameFontHighlightSmall")
          text:SetJustifyH("LEFT")
          text:SetWordWrap(false)
          row.Cols[col.key] = text
        end
      end
      row.Age = W.Text(row, "GameFontDisableSmall")
      row.Age:SetPoint("RIGHT", -4, 0)
      row.Age:SetJustifyH("RIGHT")
      row.Mine = row:CreateTexture(nil, "BACKGROUND")
      row.Mine:SetAllPoints()
      row.Mine:SetColorTexture(1, 0.82, 0, 0.15)
      -- the row under the mouse, as in the member list
      row.Highlight = row:CreateTexture(nil, "HIGHLIGHT")
      row.Highlight:SetAllPoints()
      row.Highlight:SetColorTexture(1, 0.82, 0, 0.1)
      row:EnableMouse(true)
      -- what the member tooltip promises: click the character page, right click the menu
      row:SetScript("OnMouseUp", function(self, button)
        if not self.member then return end
        if button == "RightButton" then UI.MemberMenu(self.member, self) else UI.MemberClick(self.member) end
      end)
      row:SetScript("OnEnter", function(self) if self.member then UI.MemberTooltip(self, self.member) end end)
      row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end, function(row, entry)
      for _, col in ipairs(cols) do
        local cell = row.Cols[col.key]
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", box.x[col.key] or 0, 0)
        if not col.bar then cell:SetWidth(math.max(1, (box.width[col.key] or 60) - 6)) end
      end
      row.member = entry.member
      row.Cols.name:SetText(W.ClassName(entry.name, entry.classFile))
      fill(row, entry, box)
      row.Age:SetText(UI.Age(entry.rec.ts))
      row.Mine:SetShown(entry.key == ns.Names.Key(ns.PlayerName()))
    end)
    box.List:SetPoint("TOPLEFT", 8, -46)
    box.List:SetPoint("BOTTOMRIGHT", -28, 8)
    box.Empty = W.Text(box, "GameFontDisable")
    box.Empty:SetPoint("TOPLEFT", 12, -50)
    box.Empty:SetPoint("RIGHT", -12, 0)
    box.Empty:SetJustifyH("LEFT")
    function box:Columns()
      local room = math.max(200, (self:GetWidth() or 600) - 36 - AGE_WIDTH)
      local total = 0
      for _, col in ipairs(self.cols) do total = total + col.weight end
      local x = 4
      for i, col in ipairs(self.cols) do
        local w = room * col.weight / total
        self.x[col.key], self.width[col.key] = x, w
        self.heads[i]:ClearAllPoints()
        self.heads[i]:SetPoint("TOPLEFT", self, "TOPLEFT", 8 + x, -28)
        self.heads[i]:SetWidth(math.max(1, w - 6))
        x = x + w
      end
    end
    return box
  end

  if not leaderboard then
    -- general: equipment of Guild users
    local gear = MemberTable(L.FAME_GEAR, {
      { key = "name", weight = 3, text = L.COL_NAME },
      { key = "level", weight = 0.9, text = L.COL_LEVEL },
      { key = "ilvl", weight = 2.6, text = L.FAME_GEAR_ILVL, stat = S.GEAR.ILVL },
      { key = "bar", weight = 2.4, bar = true },
      { key = "quality", weight = 3.2, text = L.FAME_GEAR_QUALITY, stat = S.GEAR.EPIC },
      { key = "month", weight = 1.4, text = L.FAME_THIS_MONTH, stat = S.GEAR.ILVL },
    }, function(row, entry, box)
      local v = entry.rec.v
      local level = entry.member and entry.member.level
      local ilvl = v[S.GEAR.ILVL]
      row.Cols.level:SetText(level or "–")
      local rating = S.GearRating(ilvl and ilvl / 10, level)
      local note = rating == "good" and (" |cff40e040(" .. L.FAME_GEAR_GOOD:format(level) .. ")|r")
        or (rating == "behind" and (" |cffe0a040(" .. L.FAME_GEAR_BEHIND .. ")|r") or "")
      row.Cols.ilvl:SetText(Format(S.GEAR.ILVL, ilvl) .. note)
      local r, g, b = W.ClassColor(entry.classFile)
      row.Cols.bar:SetColorTexture(r, g, b, 0.85)
      local room = math.max(10, (box.width.bar or 100) - 12)
      row.Cols.bar:SetWidth(math.max(1, room * ((ilvl or 0) / math.max(1, box.maxIlvl or 1))))
      row.Cols.quality:SetText(Dots(v))
      local growth = S.Value(entry.rec, S.GEAR.ILVL, "month", ns.Now(), ns.GameStats.Date)
      row.Cols.month:SetText(growth and growth > 0 and ("|cff40e040+" .. Format(S.GEAR.ILVL, growth) .. "|r") or "|cff9a8f78–|r")
    end)
    gear.Empty:SetText(L.FAME_GEAR_EMPTY)
    view.Gear = gear

    -- economy: where the gold comes from and where it goes
    local function FlowBox(titleKey, ids)
      local box = W.Box(home)
      box.Title = W.Text(box, "GameFontNormal", L[titleKey])
      box.Title:SetPoint("TOPLEFT", 10, -8)
      box.Total = W.Text(box, "GameFontHighlightSmall")
      box.Total:SetPoint("TOPRIGHT", -10, -9)
      box.Rows = {}
      for i, id in ipairs(ids) do
        local row = W.BarRow(box, 110)
        row.Count:SetWidth(110)
        row:SetPoint("TOPLEFT", 10, -32 - (i - 1) * 22)
        row:SetPoint("RIGHT", -10, 0)
        row.id = id
        row:SetScript("OnClick", function(self) view:ShowDetail(self.id) end)
        box.Rows[i] = row
      end
      return box
    end
    view.Income = FlowBox("FAME_INCOME", S.INCOME)
    view.Spending = FlowBox("FAME_SPENDING", S.SPENDING)
    -- (what Forever does not count, beside the heading of what was spent)
    view.FlowNote = W.Text(view.Spending, "GameFontDisableSmall", L.FAME_FLOW_NOTE)
    view.FlowNote:SetPoint("LEFT", view.Spending.Title, "RIGHT", 8, 0)
    view.FlowNote:SetPoint("RIGHT", view.Spending.Total, "LEFT", -8, 0)
    view.FlowNote:SetJustifyH("LEFT")
    view.FlowNote:SetWordWrap(false)
    view.Economy = MemberTable(L.FAME_ECONOMY_TABLE, {
      { key = "name", weight = 3, text = L.COL_NAME },
      { key = "earned", weight = 2, text = L.FAME_EARNED, stat = 328 },
      { key = "spent", weight = 2, text = L.FAME_SPENT, stat = "spent" },
      { key = "posted", weight = 1.8, text = L.FAME_POSTED, stat = 329 },
      { key = "bought", weight = 1.8, text = L.FAME_BOUGHT, stat = 330 },
      { key = "best", weight = 2.2, text = L.FAME_BEST_SALE, stat = 332 },
    }, function(row, entry)
      local function Cell(id, period)
        local value = S.Value(entry.rec, id, period or view.period, ns.Now(), ns.GameStats.Date)
        return value and value > 0 and Format(id, value) or "|cff9a8f78–|r"
      end
      row.Cols.earned:SetText(Cell(328))
      row.Cols.spent:SetText(Cell("spent"))
      row.Cols.posted:SetText(Cell(329))
      row.Cols.bought:SetText(Cell(330))
      row.Cols.best:SetText(Cell(332, "all"))
    end)
    view.Economy.Hint:SetText(L.FAME_ECONOMY_HINT)
    view.Economy.Empty:SetText(L.FAME_ECONOMY_EMPTY)

  end

  if leaderboard then
    -- PvP, a leaderboard: the place by honorable kills, the kills with a bar in the class color, world
    -- honorable kills, deaths by other players and honorable kills per such death (the columns of the Guild
    -- addon's leaderboard), duel win rate as a fixed-width green and red bar, win
    -- rate, battlegrounds, honorable kills this month
    local DASH = "|cff9a8f78–|r"
    local WORLD_KILLS, DEATHS_BY_PLAYERS = 381, 1501
    view.Pvp = MemberTable(L.FAME_PVP_TABLE, {
      { key = "place", weight = 0.5, text = "#" },
      { key = "name", weight = 3, text = L.COL_NAME },
      { key = "level", weight = 0.8, text = L.COL_LEVEL },
      { key = "rank", weight = 2.2, text = L.FAME_PVP_RANK },
      { key = "kills", weight = 1.5, text = L.FAME_PVP_KILLS, stat = 588 },
      { key = "killBar", weight = 1.8, bar = true },
      { key = "world", weight = 1.3, text = L.FAME_PVP_WORLD, stat = WORLD_KILLS },
      { key = "deaths", weight = 1.3, text = L.FAME_PVP_DEATHS, stat = DEATHS_BY_PLAYERS },
      { key = "kd", weight = 1.1, text = L.FAME_PVP_KD },
      { key = "duels", weight = 1.1, text = L.FAME_PVP_DUELS, stat = 319 },
      { key = "duelBar", weight = 1.6, bar = "split" },
      { key = "rate", weight = 1, text = L.FAME_PVP_RATE },
      { key = "bgs", weight = 1.5, text = L.FAME_PVP_BGS, stat = 839 },
      { key = "month", weight = 1.4, text = L.FAME_THIS_MONTH, stat = 588 },
    }, function(row, entry, box)
      local function Get(id, period) return S.Value(entry.rec, id, period or view.period, ns.Now(), ns.GameStats.Date) or 0 end
      local kills, won, lost, bgs = Get(588), Get(319), Get(320), Get(839)
      local level = entry.member and entry.member.level
      row.Cols.place:SetText("|cff9a8f78" .. (box.places and box.places[entry.key] or "–") .. "|r")
      row.Cols.level:SetText(level or "–")
      local rank = S.PvpRank(entry.rec.v)
      row.Cols.rank:SetText(rank == nil and DASH or rank == 0 and ("|cff9a8f78" .. UI.PvpRankTitle(0) .. "|r")
        or (UI.PvpRankIcon(rank, 20) .. " " .. L.FAME_PVP_RANK_VALUE:format(rank,
          UI.PvpRankTitle(rank, entry.key == ns.Names.Key(ns.PlayerName())))))
      row.Cols.kills:SetText(kills > 0 and Format(588, kills) or DASH)
      local r, g, b = W.ClassColor(entry.classFile)
      local killBar = row.Cols.killBar
      killBar:SetColorTexture(r, g, b, 0.85)
      killBar:SetWidth(math.max(1, math.max(10, (box.width.killBar or 100) - 12) * kills / math.max(1, box.maxKills or 1)))
      killBar:SetShown(kills > 0) -- no sliver for nothing
      local duels = won + lost
      row.Cols.duels:SetText(duels > 0 and (won .. " : " .. lost) or DASH)
      local length = math.max(10, (box.width.duelBar or 100) - 12)
      local rate = duels > 0 and won / duels or 0
      local winBar = row.Cols.duelBar
      winBar:SetWidth(won > 0 and length * rate or 1)
      winBar:SetColorTexture(0.25, 0.75, 0.25, 0.9)
      winBar:SetShown(won > 0)
      winBar.Rest:SetColorTexture(0.72, 0.25, 0.18, 0.9)
      winBar.Rest:ClearAllPoints()
      winBar.Rest:SetPoint("LEFT", winBar, won > 0 and "RIGHT" or "LEFT", 0, 0)
      winBar.Rest:SetWidth(lost > 0 and length * (1 - rate) or 1)
      winBar.Rest:SetShown(lost > 0)
      row.Cols.rate:SetText(duels > 0 and (math.floor(rate * 100 + 0.5) .. " %") or DASH)
      local world, deaths = Get(WORLD_KILLS), Get(DEATHS_BY_PLAYERS)
      row.Cols.world:SetText(world > 0 and Format(WORLD_KILLS, world) or DASH)
      row.Cols.deaths:SetText(deaths > 0 and Format(DEATHS_BY_PLAYERS, deaths) or DASH)
      row.Cols.kd:SetText(kills > 0 and deaths > 0 and ("%.2f"):format(kills / deaths) or DASH)
      row.Cols.bgs:SetText(bgs > 0 and Format(839, bgs) or DASH)
      local month = Get(588, "month")
      row.Cols.month:SetText(month > 0 and ("|cff40e040+" .. Format(588, month) .. "|r") or DASH)
    end)
    view.Pvp.Empty:SetText(L.FAME_PVP_EMPTY)
  end

  -- Dungeons and raids: end bosses per member, one narrow column per dungeon in level bands
  local NAME_WIDTH, DONE_WIDTH, BAND_GAP = 158, 56, 8
  if not leaderboard then
    local dungeons = W.Box(home)
    view.Dungeons = dungeons
    view.DungeonTitle = W.Text(dungeons, "GameFontNormal", L.FAME_DUNGEONS)
    view.DungeonTitle:SetPoint("TOPLEFT", 10, -8)
    view.DungeonHint = W.Text(dungeons, "GameFontDisableSmall", L.FAME_DUNGEONS_HINT)
    view.DungeonHint:SetPoint("LEFT", view.DungeonTitle, "RIGHT", 8, 0)
    view.DungeonHeads, view.DungeonBands, view.dungeonCols = {}, {}, {}
    view.DungeonDone = W.Text(dungeons, "GameFontDisableSmall", L.FAME_DUNGEON_DONE)
    view.DungeonDone:SetJustifyH("RIGHT")
    -- the column under the mouse (icon or cell), from the header down to the last row
    view.DungeonColHi = dungeons:CreateTexture(nil, "BORDER")
    view.DungeonColHi:SetColorTexture(1, 0.82, 0, 0.10)
    view.DungeonColHi:Hide()
    function view:HighlightDungeon(col)
      local hi = self.DungeonColHi
      if not col then hi:Hide() return end
      hi:ClearAllPoints()
      hi:SetPoint("TOPLEFT", self.Dungeons, "TOPLEFT", 8 + col.x, -42)
      hi:SetPoint("BOTTOM", self.Dungeons, "BOTTOM", 0, 8)
      hi:SetWidth(self.dungeonColWidth)
      hi:Show()
    end
    local function ColumnAt(row)
      local left, scale = row:GetLeft(), row:GetEffectiveScale()
      local getCursor = rawget(_G, "GetCursorPosition")
      if not left or not scale or not getCursor then return nil end
      local x = getCursor() / scale - left
      for _, col in ipairs(view.dungeonCols) do
        if x >= col.x and x < col.x + view.dungeonColWidth then return col end
      end
    end
    view.DungeonRows = W.ScrollList(dungeons, 18, function(row)
      row.Name = W.Text(row, "GameFontHighlightSmall")
      row.Name:SetPoint("LEFT", 4, 0)
      row.Name:SetWidth(NAME_WIDTH - 8)
      row.Name:SetWordWrap(false)
      row.Done = W.Text(row, "GameFontDisableSmall")
      row.Done:SetPoint("RIGHT", -6, 0)
      row.Done:SetJustifyH("RIGHT")
      row.Mine = row:CreateTexture(nil, "BACKGROUND")
      row.Mine:SetAllPoints()
      row.Mine:SetColorTexture(1, 0.82, 0, 0.12)
      row.Highlight = row:CreateTexture(nil, "HIGHLIGHT")
      row.Highlight:SetAllPoints()
      row.Highlight:SetColorTexture(1, 0.82, 0, 0.06) -- softer: the column under the mouse lights up too
      row.Cells = {}
      row:EnableMouse(true)
      -- the column under the mouse: highlighted, and a tooltip with member, dungeon and the exact count
      row:SetScript("OnEnter", function(self)
        self:SetScript("OnUpdate", function(r)
          local col = ColumnAt(r)
          if col == r.hoverCol then return end
          r.hoverCol = col
          view:HighlightDungeon(col)
          if not col or not r.entry then GameTooltip:Hide() return end
          local kills = DungeonKills(r.entry.rec, col.dungeon, view.period) or 0
          GameTooltip:SetOwner(r, "ANCHOR_CURSOR")
          GameTooltip:SetText(W.ClassName(r.entry.name, r.entry.classFile))
          GameTooltip:AddLine(DungeonTitle(col.dungeon), 1, 0.82, 0)
          if kills > 0 then GameTooltip:AddLine(L.FAME_DUNGEON_KILLS:format(kills), 1, 1, 1)
          else GameTooltip:AddLine(L.FAME_DUNGEON_NOT_YET, 0.6, 0.6, 0.6) end
          GameTooltip:Show()
        end)
      end)
      row:SetScript("OnLeave", function(self)
        self:SetScript("OnUpdate", nil)
        self.hoverCol = nil
        view:HighlightDungeon(nil)
        GameTooltip:Hide()
      end)
    end, function(row, entry)
      row.entry = entry
      row.hoverCol = nil
      row.Name:SetText(W.ClassName(entry.name, entry.classFile))
      row.Mine:SetShown(entry.key == ns.Names.Key(ns.PlayerName()))
      local done = 0
      for i, col in ipairs(view.dungeonCols) do
        local cell = row.Cells[i]
        if not cell then
          cell = W.Text(row, "GameFontHighlightSmall")
          cell:SetJustifyH("CENTER")
          -- the kill count as a small number at the check mark's top right, so the column stays narrow
          cell.Count = W.Text(row, "GameFontNormalSmall")
          local font, _, flags = cell.Count:GetFont()
          if font then cell.Count:SetFont(font, 9, flags) end
          cell.Count:SetPoint("BOTTOMLEFT", cell, "CENTER", 4, 0)
          row.Cells[i] = cell
        end
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", col.x, 0)
        cell:SetWidth(view.dungeonColWidth)
        local kills = DungeonKills(entry.rec, col.dungeon, view.period)
        if kills and kills > 0 then
          done = done + 1
          cell:SetText("|T" .. W.ICON_YES .. ":12|t")
          cell.Count:SetText(S.ShortCount(kills))
        else
          cell:SetText("|cff4a3d29·|r")
          cell.Count:SetText("")
        end
        cell:Show()
        cell.Count:Show()
      end
      for i = #view.dungeonCols + 1, #row.Cells do
        row.Cells[i]:Hide()
        row.Cells[i].Count:Hide()
      end
      row.Done:SetText("|cffffd100" .. done .. "|r/" .. view.dungeonCount)
    end)
    view.DungeonRows:SetPoint("TOPLEFT", 8, -66)
    view.DungeonRows:SetPoint("BOTTOMRIGHT", -28, 8)
    view.DungeonEmpty = W.Text(dungeons, "GameFontDisable", L.FAME_DUNGEONS_EMPTY)
    view.DungeonEmpty:SetPoint("TOPLEFT", 12, -70)

  end

  grid:Add("tiles", tilesBox)
  grid:Add("cards", cardsBox)
  local refreshCensus
  if leaderboard then
    grid:Add("pvp", view.Pvp)
  else
    grid:Add("gear", view.Gear)
    grid:Add("income", view.Income)
    grid:Add("spending", view.Spending)
    grid:Add("economy", view.Economy)
    view.Sales = UI.AddEconomySales(grid)
    grid:Add("dungeons", view.Dungeons)
    refreshCensus = UI.AddOverviewCensus(grid)
  end

  local rankBox
  if not leaderboard then
    -- detail: statistic tree and ranking ---------------------------------------------------------
    local detail = ns.CreateFrame("Frame", nil, panel)
    detail:SetPoint("TOPLEFT", 0, 0)
    detail:SetPoint("BOTTOMRIGHT", 0, 0)
    detail:Hide()
    view.Detail = detail

    local tree = W.Box(detail)
    tree:SetPoint("TOPLEFT", 0, 0)
    tree:SetPoint("BOTTOM", 0, 0)
    tree:SetWidth(250)
    view.Tree = W.ScrollList(tree, 18, function(row)
      row.Text = W.Text(row, "GameFontHighlightSmall")
      row.Text:SetPoint("LEFT", 4, 0)
      row.Text:SetPoint("RIGHT", -4, 0)
      row.Text:SetWordWrap(false)
      row.Selected = row:CreateTexture(nil, "BACKGROUND")
      row.Selected:SetAllPoints()
      row.Selected:SetColorTexture(1, 0.82, 0, 0.18)
      row:EnableMouse(true)
      row:SetScript("OnMouseUp", function(self) if self.stat then view:ShowDetail(self.stat) end end)
    end, function(row, item)
      row.stat = item.stat
      if item.stat then
        row.Text:SetText("   " .. item.text)
        row.Text:SetFontObject("GameFontHighlightSmall")
      else
        row.Text:SetText(item.text)
        row.Text:SetFontObject("GameFontNormal")
      end
      row.Selected:SetShown(item.stat ~= nil and item.stat == view.detailStat)
    end)
    view.Tree:SetPoint("TOPLEFT", 8, -8)
    view.Tree:SetPoint("BOTTOMRIGHT", -28, 8)

    rankBox = W.Box(detail)
    rankBox:SetPoint("TOPLEFT", tree, "TOPRIGHT", 8, 0)
    rankBox:SetPoint("BOTTOMRIGHT", 0, 0)
    view.BoardTitle = W.Text(rankBox, "GameFontNormalLarge")
    view.BoardTitle:SetPoint("TOPLEFT", 12, -10)
    view.BoardTitle:SetPoint("RIGHT", -12, 0)
    view.BoardTitle:SetWordWrap(false)
    view.BoardTiles = {}
    for i = 1, 3 do
      local tile = W.Box(rankBox, 0.12)
      tile:SetHeight(52)
      tile.Value = W.Text(tile, "GameFontNormalLarge")
      tile.Value:SetPoint("TOP", 0, -8)
      tile.Label = W.Text(tile, "GameFontDisableSmall")
      tile.Label:SetPoint("TOP", tile.Value, "BOTTOM", 0, -3)
      view.BoardTiles[i] = tile
    end
    view.Board = W.ScrollList(rankBox, 20, function(row)
      row.Rank = W.Text(row, "GameFontDisableSmall")
      row.Rank:SetPoint("LEFT", 2, 0)
      row.Rank:SetWidth(22)
      row.Rank:SetJustifyH("RIGHT")
      row.Name = W.Text(row, "GameFontHighlightSmall")
      row.Name:SetPoint("LEFT", 30, 0)
      row.Name:SetWidth(160)
      row.Name:SetWordWrap(false)
      row.Bar = row:CreateTexture(nil, "ARTWORK")
      row.Bar:SetPoint("LEFT", 196, 0)
      row.Bar:SetHeight(10)
      row.Bar:SetColorTexture(1, 0.82, 0, 0.75)
      row.Value = W.Text(row, "GameFontHighlightSmall")
      row.Value:SetPoint("RIGHT", -120, 0)
      row.Value:SetJustifyH("RIGHT")
      row.Age = W.Text(row, "GameFontDisableSmall")
      row.Age:SetPoint("RIGHT", -4, 0)
      row.Age:SetWidth(110)
      row.Age:SetJustifyH("RIGHT")
      row.Mine = row:CreateTexture(nil, "BACKGROUND")
      row.Mine:SetAllPoints()
      row.Mine:SetColorTexture(1, 0.82, 0, 0.15)
      row:EnableMouse(true)
      row:SetScript("OnEnter", function(self) if self.member then UI.MemberTooltip(self, self.member) end end)
      row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end, function(row, item, i)
      row.member = item.member
      row.Rank:SetText(i)
      row.Name:SetText(W.ClassName(item.name, item.classFile))
      row.Value:SetText(Format(view.detailStat, item.value))
      local barRoom = math.max(10, row:GetWidth() - 196 - 230)
      row.Bar:SetWidth(math.max(1, barRoom * (view.boardMax > 0 and item.value / view.boardMax or 0)))
      local src = item.rec.src == "seen" and L.FAME_SRC_SEEN or (item.rec.src == "self" and L.FAME_SRC_SELF or L.FAME_SRC_RELAY)
      row.Age:SetText(src .. ns.L.SEP .. UI.Age(item.rec.ts))
      row.Mine:SetShown(item.key == ns.Names.Key(ns.PlayerName()))
    end)
    view.Board:SetPoint("TOPLEFT", 8, -104)
    view.Board:SetPoint("BOTTOMRIGHT", -28, 26)
    view.BoardNote = W.Text(rankBox, "GameFontDisableSmall")
    view.BoardNote:SetPoint("BOTTOMLEFT", 12, 8)
    view.BoardNote:SetPoint("RIGHT", -12, 0)

  end

  -- layout ----------------------------------------------------------------------------------------
  -- The tiles side by side, as tall as their box
  function view:LayoutTiles()
    local width, height = tilesBox:GetWidth() or 0, tilesBox:GetHeight() or 0
    local shown = {}
    for _, tile in ipairs(self.Tiles) do
      if tile.id then shown[#shown + 1] = tile end
    end
    if width < 50 or #shown == 0 then return end
    local gap = W.GAP
    local tileWidth = (width - gap * (#shown - 1)) / #shown
    for i, tile in ipairs(shown) do
      tile:ClearAllPoints()
      tile:SetPoint("TOPLEFT", tilesBox, "TOPLEFT", (i - 1) * (tileWidth + gap), 0)
      tile:SetSize(tileWidth, math.max(1, height))
      PlaceTile(tile)
    end
  end

  -- The title cards in as many rows as their box has room for (a card is 34 to 60 pixels tall, four in
  -- a row where they fit); those the box has no room for are left out
  local CARD_MIN, CARD_MAX, CARD_WIDTH = 34, 60, 150
  function view:LayoutCards()
    local width, height = cardsBox:GetWidth() or 0, cardsBox:GetHeight() or 0
    local cards = {}
    for _, card in ipairs(self.Cards) do
      if card.stat then cards[#cards + 1] = card end
    end
    if width < 50 or #cards == 0 then return end
    local gap = W.GAP
    local rowsFit = math.max(1, math.floor((height + gap) / (CARD_MIN + gap)))
    local most = math.max(1, math.floor((width + gap) / (CARD_WIDTH + gap)))
    local perRow = math.max(1, math.min(most, math.max(math.min(#cards, 4), math.ceil(#cards / rowsFit))))
    local shown = math.min(#cards, perRow * rowsFit)
    local rows = math.ceil(shown / perRow)
    local cardWidth = (width - gap * (perRow - 1)) / perRow
    local cardHeight = math.max(CARD_MIN, math.min(CARD_MAX, (height - gap * (rows - 1)) / rows))
    for i, card in ipairs(cards) do
      card:SetShown(i <= shown)
      card:ClearAllPoints()
      local column, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
      card:SetPoint("TOPLEFT", cardsBox, "TOPLEFT", column * (cardWidth + gap), -row * (cardHeight + gap))
      card:SetSize(cardWidth, cardHeight)
      local icon = math.max(20, math.min(36, cardHeight - 6))
      card.Icon:SetSize(icon, icon)
    end
  end
  tilesBox:SetScript("OnSizeChanged", function() view:LayoutTiles() end)
  cardsBox:SetScript("OnSizeChanged", function() view:LayoutCards() end)

  function view:Layout()
    local gap = W.GAP
    self:LayoutTiles()
    self:LayoutCards()
    if not rankBox then return end
    local boardWidth = rankBox:GetWidth() or 0
    local boardTile = (boardWidth - 24 - gap * 2) / 3
    for i, tile in ipairs(self.BoardTiles) do
      tile:ClearAllPoints()
      tile:SetWidth(math.max(60, boardTile))
      tile:SetPoint("TOPLEFT", rankBox, "TOPLEFT", 12 + (i - 1) * (boardTile + gap), -40)
    end
  end

  function view:OnResize()
    self:Refresh()
  end

  -- data ------------------------------------------------------------------------------------------
  local function Ranking(entries, id, period)
    local list = S.Ranking(entries, id, period, ns.Now(), ns.GameStats.Date)
    local byKey = {}
    for _, entry in ipairs(entries) do byKey[entry.key] = entry end
    for _, row in ipairs(list) do
      local entry = byKey[row.key]
      row.classFile, row.member = entry.classFile, entry.member
    end
    return list
  end

  function view:RefreshTiles(entries, page)
    local headline = page.headline
    for i, tile in ipairs(self.Tiles) do
      local id = headline[i]
      tile.id = id
      tile:SetShown(id ~= nil)
      if id then
        tile.Label:SetText(UI.Fame.TileName(id))
        local total, known = GuildValue(entries, id, self.period)
        tile.Value:SetText(known and Format(id, total) or "–")
        local trend = ""
        if CLEAR_KIND[id] and self.period == "all" then
          local month = GuildValue(entries, id, "month")
          local label = id == "raidClears" and L.FAME_RAIDS_MONTH or L.FAME_DUNGEONS_MONTH
          if month > 0 then trend = label:format(month) end
        elseif self.period == "month" then
          local last = GuildValue(entries, id, "last")
          if last > 0 then
            local pct = math.floor((total / last - 1) * 100 + 0.5)
            trend = (pct >= 0 and "|cff40e040+" or "|cffff5a4a-") .. math.abs(pct) .. " %|r " .. L.FAME_VS_LAST
          end
        elseif self.period == "all" then
          local month = GuildValue(entries, id, "month")
          -- in the launch month this month is everything: no trend
          if month > 0 and month ~= total then trend = "|cff40e040+" .. Format(id, month) .. "|r " .. L.FAME_THIS_MONTH end
        end
        tile.Trend:SetText(trend)
      end
    end
    self:LayoutTiles()
  end

  function view:RefreshCards(entries, page)
    local index = 0
    for _, fame in ipairs(page.titles) do
      if index < #self.Cards then
        -- Keep fixed title cards visible even when no guild member holds the title yet.
        local top = Ranking(entries, fame.stat, fame.current and "all" or self.period)[1]
        local held = top and top.value > 0
        index = index + 1
        local card = self.Cards[index]
        card.stat = fame.stat
        card.Icon:SetTexture(Icon(fame.icon))
        card.Icon:SetDesaturated(not held)
        card.Title:SetText(L["FAME_TITLE_" .. fame.key])
        if held then
          card.Name:SetText(W.ClassName(top.name, top.classFile))
          card.Value:SetText(Format(fame.stat, top.value) .. ns.L.SEP .. StatName(fame.stat))
        else
          card.Name:SetText("|cff8d836e" .. L.FAME_TITLE_OPEN .. "|r")
          card.Value:SetText(StatName(fame.stat))
        end
        card:Show()
      end
    end
    for i = index + 1, #self.Cards do
      self.Cards[i].stat = nil
      self.Cards[i]:Hide()
    end
    self:LayoutCards()
  end

  function view:RefreshGear(entries)
    local rows = {}
    for _, entry in ipairs(entries) do
      if entry.rec.v[S.GEAR.ILVL] then rows[#rows + 1] = entry end
    end
    table.sort(rows, function(a, b)
      local x, y = a.rec.v[S.GEAR.ILVL], b.rec.v[S.GEAR.ILVL]
      if x ~= y then return x > y end
      return a.name < b.name
    end)
    self.Gear.maxIlvl = rows[1] and rows[1].rec.v[S.GEAR.ILVL] or 1
    self.Gear.Hint:SetText(L.FAME_GEAR_HINT:format(#rows, #ns.Roster.Members()))
    self.Gear.List:SetItems(rows)
    self.Gear.Empty:SetShown(#rows == 0)
  end

  -- members with a PvP value in the period, by honorable kills, then duels
  function view:RefreshPvp(entries)
    local rows, maxKills = {}, 1
    for _, entry in ipairs(entries) do
      local function Get(id) return S.Value(entry.rec, id, self.period, ns.Now(), ns.GameStats.Date) or 0 end
      local kills, duels, bgs = Get(588), Get(319) + Get(320), Get(839)
      -- a rank counts too: it is a state, the same in every period; so does dying to other players
      if kills > 0 or duels > 0 or bgs > 0 or Get(1501) > 0 or (S.PvpRank(entry.rec.v) or 0) > 0 then
        rows[#rows + 1] = { entry = entry, kills = kills, duels = duels }
        maxKills = math.max(maxKills, kills)
      end
    end
    table.sort(rows, function(a, b)
      if a.kills ~= b.kills then return a.kills > b.kills end
      if a.duels ~= b.duels then return a.duels > b.duels end
      return a.entry.name < b.entry.name
    end)
    local items, places = {}, {}
    for i, row in ipairs(rows) do
      items[i] = row.entry
      places[row.entry.key] = i
    end
    self.Pvp.maxKills, self.Pvp.places = maxKills, places
    self.Pvp.Hint:SetText(L.FAME_GEAR_HINT:format(#items, #ns.Roster.Members()))
    self.Pvp.List:SetItems(items)
    self.Pvp.Empty:SetShown(#items == 0)
  end

  function view:RefreshEconomy(entries)
    local rows = {}
    for _, entry in ipairs(entries) do
      local earned = S.Value(entry.rec, 328, self.period, ns.Now(), ns.GameStats.Date)
      local spent = S.Value(entry.rec, "spent", self.period, ns.Now(), ns.GameStats.Date)
      if (earned or 0) > 0 or (spent or 0) > 0 then rows[#rows + 1] = { entry = entry, earned = earned or 0 } end
    end
    table.sort(rows, function(a, b)
      if a.earned ~= b.earned then return a.earned > b.earned end
      return a.entry.name < b.entry.name
    end)
    local items = {}
    for i, row in ipairs(rows) do items[i] = row.entry end
    self.Economy.List:SetItems(items)
    self.Economy.Empty:SetShown(#items == 0)
  end

  local function FillFlow(box, entries, period)
    local values, total = {}, 0
    for i, row in ipairs(box.Rows) do
      values[i] = S.Total(Ranking(entries, row.id, period))
      total = total + values[i]
    end
    box.Total:SetText(total > 0 and Format(328, total) or "–")
    local step = math.max(14, math.min(22, ((box:GetHeight() or 128) - 36) / #box.Rows))
    for i, row in ipairs(box.Rows) do
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 10, -32 - (i - 1) * step)
      row:SetPoint("RIGHT", -10, 0)
    end
    for i, row in ipairs(box.Rows) do
      local color = FLOW_COLORS[row.id] or { 1, 0.82, 0 }
      local pct = total > 0 and math.floor(values[i] / total * 100 + 0.5) or 0
      row:SetData(L["FAME_FLOW_" .. row.id], values[i], total, color[1], color[2], color[3])
      row.Label:SetTextColor(0.9, 0.86, 0.75) -- the color belongs to the bar, not the label
      row.Fill:SetShown(values[i] > 0)        -- no sliver for nothing
      row.Count:SetText(values[i] > 0 and (Format(328, values[i]) .. "  |cff9a8f78" .. pct .. " %|r") or "|cff9a8f78–|r")
    end
  end

  -- a column head: the dungeon's icon (grey without a statistic, a green edge when new in Forever)
  -- or a short tag; name, level range and end bosses in the tooltip, a click opens the ranking
  local function DungeonHead(parent)
    local head = ns.CreateFrame("Button", nil, parent)
    head:SetHeight(20)
    head.Edge = head:CreateTexture(nil, "ARTWORK")
    head.Edge:SetSize(20, 20)
    head.Edge:SetPoint("CENTER")
    head.Icon = head:CreateTexture(nil, "OVERLAY")
    head.Icon:SetSize(18, 18)
    head.Icon:SetPoint("CENTER")
    head.Text = W.Text(head, "GameFontNormalSmall")
    head.Text:SetAllPoints()
    head.Text:SetJustifyH("CENTER")
    head.Text:SetWordWrap(false)
    head:SetScript("OnClick", function(b)
      if b.col.dungeon.stats[1] then view:ShowDetail(b.col.dungeon.stats[1]) end
    end)
    head:SetScript("OnEnter", function(b)
      local d = b.col.dungeon
      view:HighlightDungeon(b.col)
      GameTooltip:SetOwner(b, "ANCHOR_TOP")
      GameTooltip:SetText(DungeonTitle(d), 1, 0.82, 0)
      GameTooltip:AddLine(d.raid and L.FAME_DUNGEON_RAID or L.FAME_DUNGEON_LEVEL:format(d.min, d.max), 1, 1, 1)
      if d.new then GameTooltip:AddLine(L.FAME_DUNGEON_NEW, 0.31, 0.84, 0.31) end
      for _, id in ipairs(d.stats) do GameTooltip:AddLine(StatName(id), 0.8, 0.8, 0.8, true) end
      if d.encounter then GameTooltip:AddLine(L.FAME_DUNGEON_TRACKED, 0.6, 0.6, 0.6, true) end
      if d.lost then GameTooltip:AddLine(L.FAME_DUNGEON_LOST, 0.6, 0.6, 0.6, true)
      elseif not d.stats[1] then GameTooltip:AddLine(L.FAME_DUNGEON_NO_STAT, 0.6, 0.6, 0.6, true) end
      if d.merged then GameTooltip:AddLine(L.FAME_DUNGEON_MERGED, 0.6, 0.6, 0.6, true) end
      if d.uncounted and not b.col.cleared then GameTooltip:AddLine(L.FAME_DUNGEON_UNCOUNTED, 0.6, 0.6, 0.6, true) end
      GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function()
      view:HighlightDungeon(nil)
      GameTooltip:Hide()
    end)
    return head
  end

  local function SetHead(head, col)
    local dungeon = col.dungeon
    local icon, cropped = DungeonIcon(dungeon)
    head.Icon:SetTexture(icon)
    if cropped then head.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) else head.Icon:SetTexCoord(0, 1, 0, 1) end
    -- grey: no statistic, or one Blizzard does not count yet (until a member has a kill in it)
    local known = dungeon.stats[1] ~= nil and not (dungeon.uncounted and not col.cleared)
    head.Icon:SetDesaturated(not known)
    if known then head.Icon:SetVertexColor(1, 1, 1) else head.Icon:SetVertexColor(0.6, 0.6, 0.6) end
    head.Icon:SetShown(icon ~= nil)
    if not icon then head.Edge:SetColorTexture(0, 0, 0, 0)
    elseif dungeon.new and known then head.Edge:SetColorTexture(0.31, 0.84, 0.31, 0.6)
    elseif known then head.Edge:SetColorTexture(1, 0.82, 0, 0.25)
    else head.Edge:SetColorTexture(0, 0, 0, 0.6) end
    local title = DungeonTitle(dungeon)
    if dungeon.raid then
      head.Icon:ClearAllPoints()
      head.Icon:SetPoint("LEFT", 2, 0)
      head.Edge:ClearAllPoints()
      head.Edge:SetPoint("CENTER", head.Icon)
      head.Text:ClearAllPoints()
      head.Text:SetPoint("LEFT", icon and 24 or 2, 0)
      head.Text:SetPoint("RIGHT", -3, 0)
      head.Text:SetJustifyH("LEFT")
      head.Text:SetText(title)
    else
      head.Icon:ClearAllPoints()
      head.Icon:SetPoint("CENTER")
      head.Edge:ClearAllPoints()
      head.Edge:SetPoint("CENTER")
      head.Text:ClearAllPoints()
      head.Text:SetAllPoints()
      head.Text:SetJustifyH("CENTER")
      head.Text:SetText(icon and "" or DungeonTag(title))
    end
  end

  -- band label centered over its columns, a thin line to each side
  local function BandLabel(parent)
    local band = {}
    band.Label = W.Text(parent, "GameFontNormalSmall")
    band.Label:SetTextColor(0.79, 0.64, 0.15)
    band.Left = parent:CreateTexture(nil, "ARTWORK")
    band.Right = parent:CreateTexture(nil, "ARTWORK")
    for _, line in ipairs({ band.Left, band.Right }) do
      line:SetColorTexture(0.35, 0.29, 0.19, 0.9)
      line:SetHeight(1)
    end
    function band:Place(x, width, text)
      self.Label:SetText(text)
      self.Label:ClearAllPoints()
      self.Label:SetPoint("TOP", parent, "TOPLEFT", 8 + x + width / 2, -28)
      local half = (self.Label:GetStringWidth() or 60) / 2 + 5
      local side = math.max(0, width / 2 - half - 2)
      self.Left:ClearAllPoints()
      self.Left:SetPoint("RIGHT", self.Label, "LEFT", -5, 0)
      self.Left:SetWidth(math.max(1, side))
      self.Right:ClearAllPoints()
      self.Right:SetPoint("LEFT", self.Label, "RIGHT", 5, 0)
      self.Right:SetWidth(math.max(1, side))
      self.Label:Show()
      self.Left:SetShown(side > 4)
      self.Right:SetShown(side > 4)
    end
    function band:Hide()
      for _, part in ipairs({ self.Label, self.Left, self.Right }) do part:Hide() end
    end
    return band
  end

  function view:RefreshDungeons(entries)
    local now = ns.Now()
    local raids = self.page == "raids"
    self.DungeonTitle:SetText(raids and L.RAIDS or L.FAME_DUNGEONS)
    self.DungeonHint:SetText(raids and L.FAME_RAIDS_HINT or L.FAME_DUNGEONS_HINT)
    self.DungeonEmpty:SetText(raids and L.FAME_RAIDS_EMPTY or L.FAME_DUNGEONS_EMPTY)
    local bands, count = {}, 0
    for _, band in ipairs(S.DungeonBands()) do
      if #band.dungeons > 0 and (band.raid == true) == raids then
        bands[#bands + 1] = band
        count = count + #band.dungeons
      end
    end
    self.dungeonCount = count
    local width = (self.Dungeons:GetWidth() or 600) - 36
    local room = width - NAME_WIDTH - DONE_WIDTH - BAND_GAP * math.max(0, #bands - 1)
    self.dungeonColWidth = math.max(24, math.min(raids and 240 or 40, math.floor(room / math.max(1, count))))
    local colWidth, limit = self.dungeonColWidth, width - DONE_WIDTH
    local cols, x = {}, NAME_WIDTH
    for b, band in ipairs(bands) do
      if b > 1 then x = x + BAND_GAP end
      local start, count = x, 0
      for _, dungeon in ipairs(band.dungeons) do
        if x + colWidth <= limit then
          cols[#cols + 1] = { dungeon = dungeon, x = x }
          x = x + colWidth
          count = count + 1
        end
      end
      local label = self.DungeonBands[b] or BandLabel(self.Dungeons)
      self.DungeonBands[b] = label
      if count > 0 then
        label:Place(start, count * colWidth, band.raid and L.FAME_DUNGEON_RAIDS or L.FAME_DUNGEON_BAND:format(band.min, band.max))
      else
        label:Hide()
      end
    end
    for b = #bands + 1, #self.DungeonBands do self.DungeonBands[b]:Hide() end
    self:HighlightDungeon(nil)
    self.dungeonCols = cols
    for i, col in ipairs(cols) do
      local head = self.DungeonHeads[i] or DungeonHead(self.Dungeons)
      self.DungeonHeads[i] = head
      head.col = col
      head:SetWidth(colWidth)
      head:ClearAllPoints()
      head:SetPoint("TOPLEFT", self.Dungeons, "TOPLEFT", 8 + col.x, -42)
      if col.dungeon.uncounted then
        col.cleared = false
        for _, entry in ipairs(entries) do
          if (DungeonKills(entry.rec, col.dungeon, "all") or 0) > 0 then col.cleared = true break end
        end
      end
      SetHead(head, col)
      head:Show()
    end
    for i = #cols + 1, #self.DungeonHeads do self.DungeonHeads[i]:Hide() end
    self.DungeonDone:ClearAllPoints()
    self.DungeonDone:SetPoint("TOPRIGHT", self.Dungeons, "TOPLEFT", 8 + width - 6, -46)
    local rows = {}
    for _, entry in ipairs(entries) do
      local sum = S.Value(entry.rec, raids and "raidBosses" or "dungeonBosses", self.period, now, ns.GameStats.Date)
      if sum and sum > 0 then rows[#rows + 1] = { entry = entry, sum = sum } end
    end
    table.sort(rows, function(a, b)
      if a.sum ~= b.sum then return a.sum > b.sum end
      return a.entry.name < b.entry.name
    end)
    local items = {}
    for i, row in ipairs(rows) do items[i] = row.entry end
    self.DungeonRows:SetItems(items)
    self.DungeonEmpty:SetShown(#items == 0)
  end

  function view:RefreshHome(entries)
    local page = PAGES[self.page]
    grid:Apply()
    self:RefreshTiles(entries, page)
    self:RefreshCards(entries, page)
    local placed = grid.placed
    if placed.sales then self.Sales:Refresh() end
    if placed.levels then refreshCensus() end
    if placed.gear then
      self.Gear:Columns()
      self:RefreshGear(entries)
    end
    if placed.income then FillFlow(self.Income, entries, self.period) end
    if placed.spending then FillFlow(self.Spending, entries, self.period) end
    if placed.economy then
      self.Economy:Columns()
      self:RefreshEconomy(entries)
    end
    if placed.dungeons then self:RefreshDungeons(entries) end
    if placed.pvp then
      self.Pvp:Columns()
      self:RefreshPvp(entries)
    end
  end

  function view:RefreshDetail(entries)
    local id = self.detailStat
    -- tree
    local items = {}
    for _, category in ipairs(S.CATALOG) do
      items[#items + 1] = { text = CategoryName(category) }
      if category.bosses then
        for _, stat in ipairs({ "dungeonBosses", "dungeonClears", "raidBosses", "raidClears" }) do
          items[#items + 1] = { text = StatName(stat), stat = stat }
        end
      end
      for _, stat in ipairs(category.stats) do
        items[#items + 1] = { text = category.bosses and DungeonName(stat) or StatName(stat), stat = stat }
      end
    end
    self.Tree:SetItems(items)
    -- ranking
    self.BoardTitle:SetText(StatName(id))
    local ranking = Ranking(entries, id, self.period)
    local total = S.Total(ranking)
    self.boardMax = ranking[1] and ranking[1].value or 0
    local myKey, myPlace, myValue = ns.Names.Key(ns.PlayerName()), nil, nil
    for i, row in ipairs(ranking) do
      if row.key == myKey then myPlace, myValue = i, row.value end
    end
    local tiles = self.BoardTiles
    tiles[1].Value:SetText(Format(id, total))
    tiles[1].Label:SetText(L.FAME_GUILD_TOTAL)
    tiles[2].Value:SetText(#ranking > 0 and Format(id, math.floor(total / #ranking + 0.5)) or "–")
    tiles[2].Label:SetText(L.FAME_AVERAGE:format(#ranking))
    tiles[3].Value:SetText(myPlace and ("#" .. myPlace) or "–")
    tiles[3].Label:SetText(myPlace and L.FAME_YOUR_PLACE:format(Format(id, myValue)) or L.FAME_NO_PLACE)
    self.Board:SetItems(ranking)
    local since
    if self.period ~= "all" then
      for _, row in ipairs(ranking) do
        local _, start = S.Value(row.rec, id, self.period, ns.Now(), ns.GameStats.Date)
        if start and (not since or start > since) then since = start end
      end
    end
    if S.MISCOUNTED[id] then
      self.BoardNote:SetText(L.FAME_NOTE_MISCOUNTED)
    elseif self.period == "all" then
      self.BoardNote:SetText(L.FAME_NOTE_ALL)
    elseif self.period == "month" and self:LaunchMonth() then
      self.BoardNote:SetText(L.FAME_NOTE_LAUNCH)
    else
      self.BoardNote:SetText(L.FAME_NOTE_MONTH:format(since and ShortDate(since) or "–"))
    end
  end

  function view:Refresh()
    if self.period == "last" and self:LaunchMonth() then self.period = "all" end
    -- the guild's dungeons as the own faction sees them (Stats.SetFaction)
    S.SetFaction((ns.Try(rawget(_G, "UnitFactionGroup"), "player")))
    self.Period:SetValue(self.period)
    if self.Pages then self.Pages:SetValue(self.mode == "home" and self.page or nil) end
    local entries = ns.GameStats.Entries()
    local counts = { self = 0, seen = 0, relay = 0 }
    for _, entry in ipairs(entries) do
      local src = entry.rec.src or "relay"
      counts[src] = (counts[src] or 0) + 1
    end
    self.Fresh:SetText(L.FAME_FRESH:format(#entries, #ns.Roster.Members(), counts.self + counts.relay, counts.seen))
    local inDetail = self.mode == "detail"
    self.Home:SetShown(not inDetail)
    if self.Detail then
      self.Detail:SetShown(inDetail)
      self.AllButton:SetText(inDetail and L.FAME_BACK or L.FAME_ALL_STATS)
    end
    if inDetail then
      self:Layout()
      self:RefreshDetail(entries)
    else
      self:RefreshHome(entries)
    end
  end

  function view:SetPage(key)
    if leaderboard or key == "pvp" or not LAYOUTS[key] or not PAGES[key] then return false end
    if key ~= self.page then
      grid.Scroll:SetVerticalScroll(0)
      self.DungeonRows:SetVerticalScroll(0)
    end
    self.page, self.mode = key, "home"
    self:HighlightDungeon(nil)
    if GameTooltip then GameTooltip:Hide() end
    self:Refresh()
    return true
  end

  function view:ShowDetail(id)
    id = id or self.detailStat or (leaderboard and 588 or 107)
    if leaderboard then
      UI.SelectTab("overview")
      local overview = UI.TabView("overview")
      if overview and overview.ShowDetail then overview:ShowDetail(id) end
      return
    end
    self.mode, self.detailStat = "detail", id
    self:Refresh()
  end

  function view:ShowHome()
    self.mode = "home"
    self:Refresh()
  end

  function view:OnShow()
    self.period = SavedPeriod()
    ns.SafeCall(ns.GameStats.UpdateOwnIfOlder, 60)
  end

  function view:OnHide()
    if self.DungeonColHi then self:HighlightDungeon(nil) end
    if GameTooltip then GameTooltip:Hide() end
  end

  return view
end

UI.RegisterTab("overview", 4, "TAB_OVERVIEW", Build)
UI.RegisterTab("leaderboard", 7, "TAB_LEADERBOARD", function(panel) return Build(panel, true) end)
