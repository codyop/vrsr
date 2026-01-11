-- Comms.lua (safe, minimal, no serialization libs)
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML
local U = M.Utils

M.Comms = M.Comms or {}
local C = M.Comms

C.PREFIX = "VRML1"

-- Message formats (single-line, pipe-delimited):
-- HELLO|<version>|<player>
-- SR_WINDOW|1 or 0
-- SR_SUBMIT|<player>|<itemid,itemid,...>
-- SR_SNAPSHOT|<id>|<lockedBy>|<lockedAt>|<srCount>|<player=itemid,itemid;player=itemid,...>
-- LEDGER_SET|<player:count;player:count;...>

local function split(str, delim)
  local out = {}
  if not str or str == "" then return out end
  local pattern = "([^" .. delim .. "]+)"
  for part in string.gmatch(str, pattern) do
    table.insert(out, part)
  end
  return out
end

local function splitCSVNums(s)
  local t = {}
  if not s or s == "" then return t end
  for v in string.gmatch(s, "([^,]+)") do
    local n = tonumber(v)
    if n then table.insert(t, n) end
  end
  return t
end

local function joinCSV(nums)
  local t = {}
  for _, n in ipairs(nums or {}) do
    table.insert(t, tostring(n))
  end
  return table.concat(t, ",")
end

function C.Send(channel, payload, target)
  if type(payload) ~= "table" then return end
  local kind = payload.type
  if not kind then return end

  local msg = nil

  if kind == "HELLO" then
    msg = "HELLO|" .. tostring(M.VERSION) .. "|" .. tostring(payload.from or U.PlayerName())

  elseif kind == "SR_WINDOW" then
    msg = "SR_WINDOW|" .. (payload.open and "1" or "0")

  elseif kind == "SR_SUBMIT" then
    msg = "SR_SUBMIT|" .. tostring(payload.from or U.PlayerName()) .. "|" .. joinCSV(payload.itemIDs or {})

  elseif kind == "SR_SNAPSHOT" then
    local snap = payload.snapshot or {}
    local reserves = snap.reserves or {}

    local reserveParts = {}
    for player, sub in pairs(reserves) do
      local ids = {}
      if type(sub) == "table" and type(sub.itemIDs) == "table" then
        ids = sub.itemIDs
      end
      -- player=itemid,itemid
      table.insert(reserveParts, tostring(player) .. "=" .. joinCSV(ids))
    end

    msg = "SR_SNAPSHOT|"
      .. tostring(snap.id or "")
      .. "|" .. tostring(snap.lockedBy or "")
      .. "|" .. tostring(snap.lockedAt or "")
      .. "|" .. tostring(snap.srCount or 1)
      .. "|" .. table.concat(reserveParts, ";")

  elseif kind == "LEDGER_SET" then
    local parts = {}
    local ledger = payload.ledger or {}
    for player, count in pairs(ledger) do
      table.insert(parts, tostring(player) .. ":" .. tostring(count))
    end
    msg = "LEDGER_SET|" .. table.concat(parts, ";")
  end

  if not msg then return end

  if channel == "WHISPER" and target then
    C_ChatInfo.SendAddonMessage(C.PREFIX, msg, "WHISPER", target)
  else
    C_ChatInfo.SendAddonMessage(C.PREFIX, msg, channel)
  end
end

function C.Broadcast(payload)
  if U.IsInRaid() then
    C.Send("RAID", payload)
  else
    C.Send("PARTY", payload)
  end
end

function C.Init()
  C_ChatInfo.RegisterAddonMessagePrefix(C.PREFIX)

  local frame = CreateFrame("Frame")
  frame:RegisterEvent("CHAT_MSG_ADDON")
  frame:SetScript("OnEvent", function(_, _, prefix, message, channel, sender)
    if prefix ~= C.PREFIX then return end
    C.OnMessage(message, sender, channel)
  end)

  C_Timer.After(2, function()
    C.Broadcast({ type = "HELLO", from = U.PlayerName() })
  end)

  U.Debug("Comms initialized (safe)")
end

function C.OnMessage(message, sender, channel)
  if not message or message == "" then return end
  local parts = split(message, "|")
  local kind = parts[1]
  U.Debug("Recv " .. tostring(kind) .. " from " .. tostring(sender))

  if kind == "HELLO" then
    M.Roster.OnHello(sender, { _v = parts[2], from = parts[3] })
    return
  end

  if kind == "SR_WINDOW" then
    M.SR.OnSRWindow({ open = parts[2] == "1" }, sender)
    return
  end

  if kind == "SR_SUBMIT" then
    M.SR.OnSRSubmit({
      from = parts[2],
      itemIDs = splitCSVNums(parts[3] or ""),
      itemLinks = {},
    }, sender)
    return
  end

  if kind == "SR_SNAPSHOT" then
    local snap = {
      id = parts[2],
      lockedBy = parts[3],
      lockedAt = tonumber(parts[4]) or time(),
      srCount = tonumber(parts[5]) or 1,
      reserves = {},
    }

    local reserveBlob = parts[6] or ""
    if reserveBlob ~= "" then
      local entries = split(reserveBlob, ";")
      for _, e in ipairs(entries) do
        local kv = split(e, "=")
        local player = kv[1]
        local ids = splitCSVNums(kv[2] or "")
        if player and player ~= "" then
          snap.reserves[player] = { itemIDs = ids, itemLinks = {}, ts = time() }
        end
      end
    end

    M.SR.OnSRSnapshot({ snapshot = snap }, sender)
    return
  end

  if kind == "LEDGER_SET" then
    local ledger = {}
    local blob = parts[2] or ""
    if blob ~= "" then
      local entries = split(blob, ";")
      for _, e in ipairs(entries) do
        local kv = split(e, ":")
        local player = kv[1]
        local count = tonumber(kv[2] or "0") or 0
        if player and player ~= "" then
          ledger[player] = count
        end
      end
    end
    M.Ledger.OnLedgerSet({ ledger = ledger }, sender)
  end
end
