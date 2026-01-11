-- Ledger.lua
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML
local U = M.Utils

M.Ledger = M.Ledger or {}
local L = M.Ledger

local function Ensure()
  VRML_DB.ledger = VRML_DB.ledger or {}
end

function L.Get(name)
  Ensure()
  return VRML_DB.ledger[name] or 0
end

function L.Set(name, val)
  Ensure()
  VRML_DB.ledger[name] = tonumber(val) or 0
end

function L.Add(name, delta)
  Ensure()
  VRML_DB.ledger[name] = (VRML_DB.ledger[name] or 0) + (tonumber(delta) or 0)
end

-- ML broadcast entire ledger (simple approach for v1)
function L.BroadcastLedger()
  local payload = { type = "LEDGER_SET", ledger = VRML_DB.ledger }
  M.Comms.Broadcast(payload)
end

function L.OnLedgerSet(tbl, sender)
  if type(tbl.ledger) ~= "table" then return end
  VRML_DB.ledger = tbl.ledger
  U.Print("Ledger updated from " .. tostring(sender))
  if M.UI and M.UI.RefreshLedger then M.UI.RefreshLedger() end
end
