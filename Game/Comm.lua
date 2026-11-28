local _, ns = ...

-- Hidden addon messages between Guild users in the guild. A message is one kind character plus a
-- payload of any length. Long messages are cut into parts that fit the game's 255-byte limit, every
-- part waits in a queue that backs off while the game throttles us, and the receiver joins the parts
-- again before handing the message to the handler registered for its kind.
--
-- Wire format of one addon message:
--   =<kind><payload>                        a whole message
--   +<id>,<index>,<total>:<chunk>           one part of a longer message
local Comm = {}
ns.Comm = Comm

local PREFIX = "GuildAddonSync"
local PART_SIZE = 240
local MAX_PARTS = 200
local MAX_OPEN_MESSAGES = 4 -- per sender
local PART_TIMEOUT = 60
local RETRY_DELAY = 1

local SendResult = Enum.SendAddonMessageResult
local RETRY_RESULTS = {
  [SendResult.AddonMessageThrottle] = true,
  [SendResult.ChannelThrottle] = true,
  [SendResult.AddOnMessageLockdown] = true,
}

local handlers = {}
local queues = { alert = {}, normal = {}, bulk = {} } -- sent in this order
local QUEUE_ORDER = { "alert", "normal", "bulk" }
local pumping = false
local messageCount = 0
local incoming = {} -- [senderGUID][id] = { total, parts, received, deadline }

-- handler(payload, senderGUID, guild) receives messages of one kind.
function Comm.RegisterHandler(kind, handler)
  handlers[kind] = handler
end

-- Sending

local function nextQueue()
  for _, name in ipairs(QUEUE_ORDER) do
    if queues[name][1] then
      return queues[name]
    end
  end
end

local function pump()
  local queue = nextQueue()
  if pumping or not queue then
    return
  end

  local delay = 0
  if C_ChatInfo.InChatMessagingLockdown() then
    delay = RETRY_DELAY
  else
    local part = queue[1]
    local result = C_ChatInfo.SendAddonMessage(PREFIX, part.text, "GUILD")
    if RETRY_RESULTS[result] then
      delay = RETRY_DELAY
    else
      -- Sent, or it can never be sent (no guild, invalid message): either way it leaves the queue.
      table.remove(queue, 1)
      if part.onSent then
        part.onSent()
      end
    end
  end

  pumping = true
  C_Timer.After(delay, function()
    pumping = false
    pump()
  end)
end

-- priority: "alert" for short control messages, "normal" for our own data, "bulk" for relays.
-- onSent, if given, runs once the last part has left.
function Comm.Send(kind, payload, priority, onSent)
  local body = kind .. (payload or "")
  local queue = queues[priority or "normal"]

  if #body <= PART_SIZE then
    table.insert(queue, { text = "=" .. body, onSent = onSent })
  else
    local total = math.ceil(#body / PART_SIZE)
    if total > MAX_PARTS then
      return false
    end
    messageCount = messageCount % 1295 + 1
    local id = ns.Codec.ToBase36(messageCount)
    for index = 1, total do
      local chunk = body:sub((index - 1) * PART_SIZE + 1, index * PART_SIZE)
      local part = { text = ("+%s,%d,%d:%s"):format(id, index, total, chunk) }
      if index == total then
        part.onSent = onSent
      end
      table.insert(queue, part)
    end
  end

  pump()
  return true
end

-- Receiving

local function deliver(body, senderGUID, guild)
  local handler = handlers[body:sub(1, 1)]
  if handler then
    handler(body:sub(2), senderGUID, guild)
  end
end

local function openMessage(buffers, id, total, now)
  local open = 0
  for key, buffer in pairs(buffers) do
    if now > buffer.deadline then
      buffers[key] = nil
    else
      open = open + 1
    end
  end
  if open >= MAX_OPEN_MESSAGES then
    return
  end
  buffers[id] = { total = total, parts = {}, received = 0, deadline = now + PART_TIMEOUT }
  return buffers[id]
end

local function receivePart(message, senderGUID, guild)
  local id, index, total, chunk = message:match("^%+(%w+),(%d+),(%d+):(.*)$")
  index, total = tonumber(index), tonumber(total)
  if not id or not index or not total or total > MAX_PARTS or index < 1 or index > total then
    return
  end

  local now = GetTime()
  incoming[senderGUID] = incoming[senderGUID] or {}
  local buffers = incoming[senderGUID]
  local buffer = buffers[id]
  if not buffer or buffer.total ~= total or now > buffer.deadline then
    buffer = openMessage(buffers, id, total, now)
  end
  if not buffer or buffer.parts[index] then
    return
  end

  buffer.parts[index] = chunk
  buffer.received = buffer.received + 1
  if buffer.received == total then
    buffers[id] = nil
    deliver(table.concat(buffer.parts), senderGUID, guild)
  end
end

local function receive(prefix, message, channel, sender)
  local readable = ns.IsReadable
  if not (readable(prefix) and readable(message) and readable(channel) and readable(sender)) then
    return
  end
  if prefix ~= PREFIX or channel ~= "GUILD" or type(message) ~= "string" or type(sender) ~= "string" then
    return
  end

  local guild = ns.Roster.Get()
  if not guild then
    return
  end

  -- Only listen to guild members, and ignore our own messages.
  local senderGUID = guild.names[(sender:lower():gsub("%-+$", ""))]
  if not senderGUID or senderGUID == guild.player then
    return
  end

  local mark = message:sub(1, 1)
  if mark == "=" then
    deliver(message:sub(2), senderGUID, guild)
  elseif mark == "+" then
    receivePart(message, senderGUID, guild)
  end
end

ns.RegisterEvent("PLAYER_LOGIN", function()
  C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end)
ns.RegisterEvent("CHAT_MSG_ADDON", receive)
