local addonName, ns = ...
local UI = ns.UI
local Professions, Reagents, CraftRequests = ns.Professions, ns.Reagents, ns.CraftRequests

-- The craft request menu: request the selected recipe, remove or announce your requests, and see
-- everyone else's with whether you could craft them. Announcements go to the guild's "Requests"
-- chat channel.

local STATUS_ICONS = ("Interface\\AddOns\\%s\\Textures\\"):format(addonName)
local STATUS_LABELS = {
  unavailable = "Recipe unlearned",
  available = "Materials needed",
  complete = "Ready to craft",
}

local pendingAnnouncements = {}

local function findRequestsStream(guildID)
  for _, stream in ipairs(C_Club.GetStreams(guildID)) do
    if stream.streamType == Enum.ClubStreamType.Other and stream.name:lower() == "requests" then
      return stream
    end
  end
end

-- Posts "<name> requested a craft for <link>" (or removed it) in the Requests channel. Falls back to
-- a status line when the channel is missing, not joined, or chat is locked down.
local function announce(recipe, removed)
  local guild = ns.Roster.Get()
  local player = guild and guild.members[guild.player]
  if not player then
    return
  end
  local guildID = guild.id

  local pending = {}
  pendingAnnouncements[recipe.id] = pending
  Professions.WithRecipeLink(recipe, function(link)
    if pendingAnnouncements[recipe.id] ~= pending then
      return
    end
    pendingAnnouncements[recipe.id] = nil
    local current = ns.Roster.Get()
    if not current or current.id ~= guildID then
      return
    end

    local stream = not C_ChatInfo.InChatMessagingLockdown() and findRequestsStream(guildID)
    if stream then
      if not C_Club.IsSubscribedToStream(guildID, stream.streamId) then
        if not removed then
          UI.SetRequestStatus("Request saved. Open Requests in guild chat, then choose Announce my request.")
          return
        end
      else
        local action = removed and "removed their craft request for" or "requested a craft for"
        local message = ("%s has %s: %s"):format(player.name, action, link)
        if pcall(C_Club.SendMessage, guildID, stream.streamId, message) then
          return
        end
      end
    end
    UI.SetRequestStatus((removed and "Request removed." or "Request saved.") .. " Requests chat channel unavailable.")
  end)
end

local function showRequestTooltip(tooltip, request)
  tooltip:SetText(request.name, 1, 1, 1)
  tooltip:AddLine(STATUS_LABELS[request.crafterStatus], NORMAL_FONT_COLOR:GetRGB())

  local materials = Reagents.Get(request.id)
  if not materials then
    tooltip:AddLine("Material data unavailable.", 1, 1, 1)
    return
  end
  if #materials > 0 then
    tooltip:AddLine(" ")
    tooltip:AddLine("Reagents", NORMAL_FONT_COLOR:GetRGB())
    for _, material in ipairs(materials) do
      tooltip:AddLine((Reagents.Describe(material)), 1, 1, 1, true)
    end
  else
    tooltip:AddLine("No reagents required.", 1, 1, 1)
  end

  local cost = Reagents.GetCost(materials)
  if cost then
    tooltip:AddLine("To Craft: |cffffffff" .. Reagents.FormatCoins(cost) .. "|r", NORMAL_FONT_COLOR:GetRGB())
  end
end

function UI.OpenRequestsMenu(button)
  MenuUtil.CreateContextMenu(button, function(_, root)
    root:SetScrollMode(280)
    local mine, others, canRequest = CraftRequests.GetAll()
    local recipe = UI.GetSelectedRecipe()
    local alreadyRequested = false
    for _, request in ipairs(mine) do
      if recipe and request.id == recipe.id then
        alreadyRequested = true
      end
    end

    if recipe and not alreadyRequested and canRequest then
      root:CreateButton(("Request %s"):format(recipe.name), function()
        if CraftRequests.Set(recipe.id, true) then
          announce(recipe, false)
        end
      end)
    elseif not recipe and canRequest then
      root:CreateTitle("Select a recipe to request")
    elseif not canRequest then
      root:CreateTitle("Request limit reached")
    end

    if #mine > 0 then
      ---@diagnostic disable-next-line: missing-parameter
      local remove = root:CreateButton("Remove my request")
      ---@diagnostic disable-next-line: missing-parameter
      local repeatAnnouncement = root:CreateButton("Announce my request")
      for _, request in ipairs(mine) do
        repeatAnnouncement:CreateButton(request.name, function()
          announce(request, false)
        end)
        remove:CreateButton(request.name, function()
          if CraftRequests.Set(request.id, false) then
            announce(request, true)
          end
        end)
      end
    end

    root:CreateDivider()
    root:CreateTitle("Guild requests")
    if #others == 0 then
      root:CreateTitle("No open requests")
    end
    for _, request in ipairs(others) do
      local icon = ("|T%s%s.png:16:16|t"):format(STATUS_ICONS, request.crafterStatus)
      local text = ("%s %s · %s"):format(icon, request.name, request.requester.name)
      local entry = root:CreateButton(text, function()
        local link = C_Spell.GetSpellLink(request.id) or ("[%s]"):format(request.name)
        ChatFrameUtil.SendTellWithMessage(request.requester.fullName, ("Hi! I saw your request for %s."):format(link))
      end)
      entry:SetTooltip(function(tooltip)
        showRequestTooltip(tooltip, request)
      end)
    end
  end)
end
