local _, ns = ...
local UI = ns.UI

-- The PvP leaderboard (until the Hall of Fame replaces it): lifetime honorable kills, world
-- honorable kills, deaths from players and the kill / death ratio of every member with known scores.

local page

local function refresh()
  page.table:SetRows(ns.Stats.GetLeaderboardRows())
end

local function create(frame)
  page = frame

  local panel = UI.Panel(page)
  panel:SetPoint("TOPLEFT", 0, UI.CONTENT_TOP)
  panel:SetPoint("BOTTOMRIGHT")
  UI.Heading(panel, "Leaderboard", "Lifetime PvP of guildmates with Guild")

  local function number(key)
    return function(row)
      return UI.FormatNumber(row[key])
    end
  end
  local function shade(row)
    return row.online and UI.WHITE or UI.GRAY
  end

  page.table = UI.Table(panel, {
    sortKey = "kills",
    descending = true,
    columns = {
      { key = "index", title = "Rank", width = 50, sort = false },
      {
        key = "name",
        title = "Guildmate",
        render = function(cell, row)
          UI.SetClassIcon(cell:Icon(), row.class)
          cell.text:SetText(row.name)
          cell.text:SetTextColor((row.online and UI.ClassColor(row.class) or UI.GRAY):GetRGB())
        end,
      },
      { key = "kills", title = "Honorable kills", width = 140, text = number("kills"), color = shade },
      { key = "worldKills", title = "World HK", width = 110, text = number("worldKills"), color = shade },
      { key = "deaths", title = "Deaths", width = 110, text = number("deaths"), color = shade },
      {
        key = "ratio",
        title = "HK/Death",
        width = 110,
        color = shade,
        text = function(row)
          return row.ratio and ("%.2f"):format(row.ratio) or "-"
        end,
      },
    },
    isSelected = function(row)
      return row.own
    end,
    onClick = function(row, button)
      local guild = ns.Roster.Get()
      local member = guild and guild.members[row.guid]
      if button == "RightButton" and member then
        UI.ShowMemberMenu(page, member)
      end
    end,
  })
  page.table.frame:SetPoint("TOPLEFT", 6, -36)
  page.table.frame:SetPoint("BOTTOMRIGHT", -6, 6)
end

UI.RegisterTab({ key = "leaderboard", title = "Leaderboard", create = create, refresh = refresh })
