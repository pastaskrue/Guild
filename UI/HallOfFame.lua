local _, ns = ...
local UI = ns.UI
local Stats, Gear = ns.Stats, ns.Gear

-- The Hall of Fame tab: guild records from the game's statistics on five pages (General, Economy,
-- Dungeons, Reputation, PvP) and a list of every statistic. A page shows the guild's totals as
-- tiles, the record holders as cards and a table of members, for all time or this month.

local VIEWS = {
  { key = "general", text = "General", width = 90 },
  { key = "economy", text = "Economy", width = 90 },
  { key = "dungeons", text = "Dungeons", width = 90 },
  { key = "reputation", text = "Reputation", width = 100 },
  { key = "pvp", text = "PvP", width = 70 },
}
local QUALITY_COLORS = {}
for quality = 0, 8 do
  local r, g, b = C_Item.GetItemQualityColor(quality)
  QUALITY_COLORS[quality] = CreateColor(r, g, b)
end

local page
local view = "general"
local period = "all"
local views = {}

local function iconPath(icon)
  if type(icon) == "number" then
    return icon
  end
  return (icon:find("^LFGIcon") and "Interface\\LFGFrame\\" or "Interface\\Icons\\") .. icon
end

local function value(guid, id)
  return Stats.Value(guid, id, period)
end

-- Members with known statistics.
local function statRows(guild)
  local rows = {}
  for guid, member in pairs(guild.members) do
    local record = ns.Sync.Get("stats", guid)
    if record then
      rows[#rows + 1] = {
        guid = guid,
        member = member,
        name = member.name,
        class = member.class,
        level = member.level,
        online = member.online,
        rev = record.rev,
      }
    end
  end
  return rows
end

local function sum(rows, valueOf)
  local total = 0
  for _, row in ipairs(rows) do
    total = total + (valueOf(row) or 0)
  end
  return total
end

local function best(rows, valueOf)
  local holder, top = nil, 0
  for _, row in ipairs(rows) do
    local amount = valueOf(row) or 0
    if amount > top then
      holder, top = row, amount
    end
  end
  return holder, top
end

local function statistic(id)
  return function(row)
    return value(row.guid, id)
  end
end

local function setCard(card, rows, icon, title, label, valueOf, money)
  local holder, top = best(rows, valueOf)
  card:Set(iconPath(icon), title, holder, holder and ("%s · %s"):format(Stats.FormatValue(top, money), label))
end

-- Shared columns

local function nameColumn(width)
  return {
    key = "name",
    title = "Name",
    width = width,
    color = function(row)
      return row.online and UI.ClassColor(row.class) or UI.GRAY
    end,
  }
end

local function numberColumn(key, title, width, valueOf, money)
  return {
    key = key,
    title = title,
    width = width,
    align = "RIGHT",
    descending = true,
    text = function(row)
      return Stats.FormatValue(valueOf(row), money)
    end,
    sort = function(row)
      return valueOf(row) or -1
    end,
  }
end

local function asOfColumn()
  return {
    key = "rev",
    title = "As of",
    width = 100,
    align = "RIGHT",
    descending = true,
    text = function(row)
      return UI.FormatAgo(row.rev)
    end,
    color = function()
      return UI.GRAY
    end,
  }
end

-- Draws small squares in a cell, one per entry of colors.
local function drawSquares(cell, colors)
  cell.squares = cell.squares or {}
  for index = 1, math.max(#colors, #cell.squares) do
    local square = cell.squares[index]
    if not square and colors[index] then
      square = cell:CreateTexture(nil, "ARTWORK")
      square:SetSize(7, 7)
      square:SetPoint("LEFT", (index - 1) * 9, 0)
      cell.squares[index] = square
    end
    if square then
      local color = colors[index]
      square:SetShown(color ~= nil)
      if color then
        square:SetColorTexture(color:GetRGB())
      end
    end
  end
  cell.text:SetText("")
end

-- Views

local function createView(spec)
  local frame = CreateFrame("Frame", nil, page.content)
  frame:SetAllPoints()
  frame:Hide()
  frame.spec = spec

  local top = 0
  frame.tiles = {}
  if spec.tiles > 0 then
    for index = 1, spec.tiles do
      frame.tiles[index] = UI.StatTile(frame)
    end
    UI.LayoutRow(frame.tiles, frame, top, 74)
    top = top - 82
  end
  frame.cards = {}
  for _ = 1, spec.cardRows or 0 do
    local row = {}
    for column = 1, 4 do
      row[column] = UI.RecordCard(frame)
      frame.cards[#frame.cards + 1] = row[column]
    end
    UI.LayoutRow(row, frame, top, 56)
    top = top - 64
  end

  local panel = UI.Panel(frame)
  panel:SetPoint("TOPLEFT", 0, top)
  panel:SetPoint("BOTTOMRIGHT")
  frame.heading = UI.Heading(panel, spec.title)
  frame.table = UI.Table(panel, spec.table)
  frame.table.frame:SetPoint("TOPLEFT", 6, -32)
  frame.table.frame:SetPoint("BOTTOMRIGHT", -6, 6)
  return frame
end

local function fillStatisticView(frame, rows, statistics)
  local tile = 0
  for _, stat in ipairs(statistics) do
    if stat.tile ~= false and frame.tiles[tile + 1] then
      tile = tile + 1
      frame.tiles[tile]:Set(Stats.FormatValue(sum(rows, statistic(stat.id)), stat.money), stat.label)
    end
  end
  for index, card in ipairs(frame.cards) do
    local stat = statistics[index]
    if stat then
      setCard(card, rows, stat.icon, stat.title, stat.label, statistic(stat.id), stat.money)
    end
  end
end

-- General: totals, records and everyone's gear.

local function gearRows(guild)
  local rows = {}
  for guid, member in pairs(guild.members) do
    local gear, record = Gear.Get(guid)
    if gear then
      rows[#rows + 1] = {
        guid = guid,
        name = member.name,
        class = member.class,
        level = member.level,
        online = member.online,
        rev = record.rev,
        gear = gear,
        average = gear.average,
        gained = Gear.GainedThisMonth(guild, guid),
      }
    end
  end
  return rows
end

local generalSpec = {
  title = "Gear",
  tiles = 7,
  cardRows = 2,
  table = {
    sortKey = "average",
    descending = true,
    columns = {
      nameColumn(170),
      { key = "level", title = "Lvl", width = 44, descending = true },
      {
        key = "average",
        title = "Average item level",
        width = 300,
        descending = true,
        render = function(cell, row)
          cell.text:SetText(("%.1f"):format(row.average))
          cell.text:SetTextColor(UI.WHITE:GetRGB())
          cell:Bar(48):Set(row.average / math.max(1, page.bestAverage or row.average), UI.ClassColor(row.class))
        end,
      },
      {
        key = "quality",
        title = "Quality",
        sort = false,
        render = function(cell, row)
          local colors = {}
          for _, slot in ipairs(Gear.SLOTS) do
            local item = row.gear.slots[slot.id]
            colors[#colors + 1] = item and QUALITY_COLORS[item.quality] or UI.GRAY
          end
          drawSquares(cell, colors)
        end,
      },
      {
        key = "gained",
        title = "This month",
        width = 90,
        align = "RIGHT",
        descending = true,
        text = function(row)
          return row.gained and ("%+.1f"):format(row.gained) or "–"
        end,
        color = function(row)
          return (row.gained or 0) > 0 and UI.GREEN or UI.GRAY
        end,
        sort = function(row)
          return row.gained or -1000
        end,
      },
      asOfColumn(),
    },
  },
}

local function refreshGeneral(frame, guild)
  local rows = statRows(guild)
  local general = Stats.PAGES.general
  fillStatisticView(frame, rows, general)

  -- Cards: the statistic records, with the best average item level as the third.
  local gear = gearRows(guild)
  page.bestAverage = 0
  for _, row in ipairs(gear) do
    page.bestAverage = math.max(page.bestAverage, row.average)
  end
  local cards = { general[1], general[2], "gear", general[5], general[3], general[8], general[9], general[10] }
  for index, card in ipairs(frame.cards) do
    local stat = cards[index]
    if stat == "gear" then
      local holder, top = best(gear, function(row)
        return row.average
      end)
      card:Set(iconPath("INV_Chest_Plate06"), "Shiniest armor", holder, holder and ("%.1f · average item level"):format(top))
    elseif stat then
      setCard(card, rows, stat.icon, stat.title, stat.label, statistic(stat.id))
    end
  end
  frame.heading.note:SetText(("%d of %d · shared by guildmates with Guild or inspected nearby"):format(#gear, guild.size))
  frame.table:SetRows(gear)
end

-- Economy

local economySpec = {
  title = "Wealth per member",
  tiles = 6,
  cardRows = 2,
  table = {
    sortKey = "total",
    descending = true,
    columns = {
      nameColumn(),
      numberColumn("total", "Gold acquired", 130, statistic(328), true),
      numberColumn("looted", "Looted", 110, statistic(333), true),
      numberColumn("quests", "From quests", 110, statistic(326), true),
      numberColumn("auctions", "From auctions", 120, statistic(919), true),
      numberColumn("travel", "Spent on travel", 130, statistic(1146), true),
      asOfColumn(),
    },
  },
}

local function refreshEconomy(frame, guild)
  local rows = statRows(guild)
  fillStatisticView(frame, rows, Stats.PAGES.economy)
  frame.table:SetRows(rows)
end

-- Dungeons: totals, records and a grid of final bosses.

local DUNGEONS = {}
for _, group in ipairs(Stats.DUNGEON_GROUPS) do
  for _, dungeon in ipairs(group.dungeons) do
    DUNGEONS[#DUNGEONS + 1] = dungeon
  end
end

local function cleared(row)
  local count = 0
  for _, dungeon in ipairs(DUNGEONS) do
    if (value(row.guid, dungeon.id) or 0) > 0 then
      count = count + 1
    end
  end
  return count
end

local function bossKills(row)
  local kills = 0
  for _, dungeon in ipairs(DUNGEONS) do
    kills = kills + (value(row.guid, dungeon.id) or 0)
  end
  return kills
end

local dungeonColumns = { nameColumn(150) }
for _, dungeon in ipairs(DUNGEONS) do
  dungeonColumns[#dungeonColumns + 1] = {
    key = dungeon.id,
    title = dungeon.name,
    icon = iconPath(dungeon.icon),
    width = 27,
    descending = true,
    render = function(cell, row)
      local kills = value(row.guid, dungeon.id) or 0
      cell.text:SetText(kills > 0 and ("|A:common-icon-checkmark:11:11|a%s"):format(kills > 1 and kills or "") or "·")
      cell.text:SetTextColor((kills > 0 and UI.GREEN or UI.GRAY):GetRGB())
    end,
    sort = function(row)
      return value(row.guid, dungeon.id) or 0
    end,
  }
end
dungeonColumns[#dungeonColumns + 1] = {
  key = "cleared",
  title = "Done",
  width = 64,
  align = "RIGHT",
  descending = true,
  text = function(row)
    return ("%d/%d"):format(row.cleared, #DUNGEONS)
  end,
}

local dungeonSpec = {
  title = "Dungeon progress",
  tiles = 4,
  cardRows = 1,
  table = { columns = dungeonColumns, sortKey = "cleared", descending = true },
}

local function refreshDungeons(frame, guild)
  local rows = statRows(guild)
  local done, doneThisMonth = 0, 0
  for _, dungeon in ipairs(DUNGEONS) do
    local anyone, thisMonth = false, false
    for _, row in ipairs(rows) do
      anyone = anyone or (Stats.Value(row.guid, dungeon.id) or 0) > 0
      thisMonth = thisMonth or (Stats.Value(row.guid, dungeon.id, "month") or 0) > 0
    end
    done = done + (anyone and 1 or 0)
    doneThisMonth = doneThisMonth + (thisMonth and 1 or 0)
  end
  local tiles = frame.tiles
  tiles[1]:Set(sum(rows, bossKills), "Dungeon bosses defeated")
  tiles[2]:Set(done, "Different dungeons cleared", ("%d of them this month"):format(doneThisMonth))
  tiles[3]:Set(sum(rows, statistic(Stats.DUNGEONS_ENTERED)), "5-player dungeons entered")
  tiles[4]:Set(sum(rows, statistic(Stats.DUNGEON_DEATHS)), "Deaths in 5-player dungeons")

  local cards = frame.cards
  setCard(cards[1], rows, "INV_Misc_Key_14", "Dungeon veteran", "dungeons cleared", cleared)
  setCard(cards[2], rows, "Ability_Warrior_DecisiveStrike", "Boss hunter", "bosses defeated", bossKills)
  setCard(cards[3], rows, "INV_Misc_Key_10", "Regular guest", "dungeons entered", statistic(Stats.DUNGEONS_ENTERED))
  setCard(cards[4], rows, "Spell_Shadow_RaiseDead", "Wipe magnet", "dungeon deaths", statistic(Stats.DUNGEON_DEATHS))

  local shown = {}
  for _, row in ipairs(rows) do
    row.cleared = cleared(row)
    if row.cleared > 0 then
      shown[#shown + 1] = row
    end
  end
  frame.heading.note:SetText("Final boss defeated · click a dungeon to rank by it")
  frame.table:SetRows(shown)
end

-- Reputation: one square per faction by standing.

local STANDING_COLORS = {
  exalted = CreateColor(0.64, 0.21, 0.93),
  revered = CreateColor(0.2, 0.6, 1),
  honored = CreateColor(0.38, 0.85, 0.36),
  known = CreateColor(0.55, 0.55, 0.55),
}

local reputationSpec = {
  title = "Reputation per member",
  tiles = 4,
  cardRows = 1,
  table = {
    sortKey = "exalted",
    descending = true,
    columns = {
      nameColumn(170),
      {
        key = "squares",
        title = "Factions",
        sort = false,
        render = function(cell, row)
          local colors = {}
          local function add(count, color)
            for _ = 1, math.max(0, count) do
              if #colors < 40 then
                colors[#colors + 1] = color
              end
            end
          end
          add(row.exalted, STANDING_COLORS.exalted)
          add(row.revered - row.exalted, STANDING_COLORS.revered)
          add(row.honored - row.revered, STANDING_COLORS.honored)
          add(row.known - row.honored, STANDING_COLORS.known)
          drawSquares(cell, colors)
        end,
      },
      numberColumn("exalted", "Exalted", 80, function(row)
        return row.exalted
      end),
      numberColumn("revered", "Revered+", 90, function(row)
        return row.revered
      end),
      numberColumn("honored", "Honored+", 90, function(row)
        return row.honored
      end),
      numberColumn("known", "Known", 80, function(row)
        return row.known
      end),
      asOfColumn(),
    },
  },
}

local function refreshReputation(frame, guild)
  local rows = statRows(guild)
  fillStatisticView(frame, rows, Stats.PAGES.reputation)
  for _, row in ipairs(rows) do
    row.exalted = Stats.Value(row.guid, 377) or 0
    row.revered = Stats.Value(row.guid, 378) or 0
    row.honored = Stats.Value(row.guid, 529) or 0
    row.known = Stats.Value(row.guid, 931) or 0
  end
  frame.heading.note:SetText("Current standing · one square per faction")
  frame.table:SetRows(rows)
end

-- PvP: kills, duels, battlegrounds and the kill / death ratio.

local pvpSpec = {
  title = "PvP per member",
  tiles = 4,
  cardRows = 1,
  table = {
    sortKey = "kills",
    descending = true,
    columns = {
      nameColumn(),
      { key = "level", title = "Lvl", width = 44, descending = true },
      {
        key = "kills",
        title = "Honorable kills",
        width = 220,
        descending = true,
        render = function(cell, row)
          cell.text:SetText(BreakUpLargeNumbers(row.kills))
          cell.text:SetTextColor(UI.WHITE:GetRGB())
          cell:Bar(56):Set(row.kills / math.max(1, page.mostKills or 1), UI.ClassColor(row.class))
        end,
      },
      {
        key = "duels",
        title = "Duels won : lost",
        width = 190,
        descending = true,
        render = function(cell, row)
          cell.text:SetText(("%d : %d"):format(row.won, row.lost))
          cell.text:SetTextColor(UI.WHITE:GetRGB())
          cell:Bar(64):Set(row.duelRate or 0, UI.GREEN)
        end,
        sort = function(row)
          return row.duelRate or -1
        end,
      },
      {
        key = "duelRate",
        title = "Win rate",
        width = 76,
        align = "RIGHT",
        descending = true,
        text = function(row)
          return row.duelRate and ("%d %%"):format(row.duelRate * 100 + 0.5) or "–"
        end,
        sort = function(row)
          return row.duelRate or -1
        end,
      },
      numberColumn("battlegrounds", "Battlegrounds", 110, function(row)
        return row.battlegrounds
      end),
      {
        key = "ratio",
        title = "HK/Death",
        width = 84,
        align = "RIGHT",
        descending = true,
        text = function(row)
          return row.ratio and ("%.2f"):format(row.ratio) or "–"
        end,
        sort = function(row)
          return row.ratio or -1
        end,
      },
      {
        key = "monthKills",
        title = "This month",
        width = 90,
        align = "RIGHT",
        descending = true,
        text = function(row)
          return ("+%s"):format(BreakUpLargeNumbers(row.monthKills))
        end,
        color = function(row)
          return row.monthKills > 0 and UI.GREEN or UI.GRAY
        end,
      },
      asOfColumn(),
    },
  },
}

local function refreshPvP(frame, guild)
  local rows = statRows(guild)
  fillStatisticView(frame, rows, Stats.PAGES.pvp)
  page.mostKills = 0
  for _, row in ipairs(rows) do
    row.kills = value(row.guid, Stats.HONORABLE_KILLS) or 0
    row.won, row.lost = value(row.guid, 319) or 0, value(row.guid, 320) or 0
    row.duelRate = row.won + row.lost > 0 and row.won / (row.won + row.lost) or nil
    row.battlegrounds = value(row.guid, 839)
    local deaths = Stats.Value(row.guid, Stats.DEATHS_FROM_PLAYERS)
    local allKills = Stats.Value(row.guid, Stats.HONORABLE_KILLS)
    row.ratio = allKills and deaths and deaths > 0 and allKills / deaths or nil
    row.monthKills = Stats.Value(row.guid, Stats.HONORABLE_KILLS, "month") or 0
    page.mostKills = math.max(page.mostKills, row.kills)
  end
  frame.table:SetRows(rows)
end

-- Every statistic with the guild's total and its record holder.

local allSpec = {
  title = "All statistics",
  tiles = 0,
  table = {
    columns = {
      { key = "label", title = "Statistic" },
      {
        key = "total",
        title = "Guild total",
        width = 160,
        align = "RIGHT",
        descending = true,
        text = function(row)
          return Stats.FormatValue(row.total, row.money)
        end,
      },
      {
        key = "holder",
        title = "Record holder",
        width = 200,
        render = function(cell, row)
          cell.text:SetText(row.holder and row.holder.name or "–")
          cell.text:SetTextColor((row.holder and UI.ClassColor(row.holder.class) or UI.GRAY):GetRGB())
        end,
        sort = function(row)
          return row.holder and row.holder.name or ""
        end,
      },
      {
        key = "top",
        title = "Record",
        width = 140,
        align = "RIGHT",
        descending = true,
        text = function(row)
          return row.holder and Stats.FormatValue(row.top, row.money) or "–"
        end,
      },
    },
  },
}

local function refreshAll(frame, guild)
  local rows = statRows(guild)
  local list = {}
  local function add(id, label, money)
    local holder, top = best(rows, statistic(id))
    list[#list + 1] = { name = label, label = label, total = sum(rows, statistic(id)), holder = holder, top = top, money = money }
  end
  for _, key in ipairs({ "general", "economy", "pvp", "reputation" }) do
    for _, stat in ipairs(Stats.PAGES[key]) do
      add(stat.id, stat.label, stat.money)
    end
  end
  add(Stats.DUNGEONS_ENTERED, "5-player dungeons entered")
  add(Stats.DUNGEON_DEATHS, "Deaths in 5-player dungeons")
  add(840, "Battlegrounds won")
  add(Stats.DEATHS_FROM_PLAYERS, "Deaths from other players")
  for _, dungeon in ipairs(DUNGEONS) do
    add(dungeon.id, ("%s cleared"):format(dungeon.name))
  end
  frame.table:SetRows(list)
end

local SPECS = {
  general = { spec = generalSpec, refresh = refreshGeneral },
  economy = { spec = economySpec, refresh = refreshEconomy },
  dungeons = { spec = dungeonSpec, refresh = refreshDungeons },
  reputation = { spec = reputationSpec, refresh = refreshReputation },
  pvp = { spec = pvpSpec, refresh = refreshPvP },
  all = { spec = allSpec, refresh = refreshAll },
}

local function refresh()
  local guild = ns.Roster.Get()
  if not guild then
    return
  end
  local known, shared, nearby = Stats.Coverage(guild)
  page.coverage:SetText(("%d / %d members · %d shared, %d read nearby"):format(known, guild.size, shared, nearby))

  for key, frame in pairs(views) do
    frame:SetShown(key == view)
  end
  local entry = SPECS[view]
  views[view] = views[view] or createView(entry.spec)
  views[view]:Show()
  entry.refresh(views[view], guild)
end

local function create(frame)
  page = frame

  page.choice = UI.Choice(page, VIEWS, function(key)
    view = key
    refresh()
  end)
  page.choice.first:SetPoint("TOPLEFT", UI.TOOLBAR_LEFT + 8, -4)
  page.choice:Select(view)
  page.coverage = UI.Text(page, "GameFontDisable")
  page.coverage:SetPoint("LEFT", page.choice.buttons.pvp, "RIGHT", 14, 0)

  local all = UI.Button(page, "All statistics", 140, function()
    view = "all"
    page.choice:Select(nil)
    refresh()
  end)
  all:SetPoint("TOPRIGHT", -6, -4)
  local periodButton = UI.Dropdown(page, 170, function(_, root)
    for _, option in ipairs({ { key = "all", text = "All time" }, { key = "month", text = "This month" } }) do
      root:CreateRadio(option.text, function()
        return period == option.key
      end, function()
        period = option.key
        page.period:SetText("Period: " .. option.text)
        refresh()
      end)
    end
  end)
  periodButton:SetPoint("RIGHT", all, "LEFT", -8, 0)
  periodButton:SetText("Period: All time")
  page.period = periodButton

  page.content = CreateFrame("Frame", nil, page)
  page.content:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  page.content:SetPoint("BOTTOMRIGHT")
end

UI.RegisterTab({ key = "fame", title = "Hall of Fame", create = create, refresh = refresh })
