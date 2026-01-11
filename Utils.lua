-- Utils.lua
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML

M.Utils = M.Utils or {}
local U = M.Utils

function U.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff7aa2ffVRML|r: " .. tostring(msg))
end

function U.Debug(msg)
  if not (VRML_DB and VRML_DB.settings and VRML_DB.settings.debug) then return end
  U.Print("|cff999999DEBUG|r " .. tostring(msg))
end

function U.TableCount(t)
  if type(t) ~= "table" then return 0 end
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

function U.ShallowCopy(t)
  local out = {}
  for k, v in pairs(t or {}) do out[k] = v end
  return out
end

-- Basic stable-ish player name (no realm if same realm)
function U.PlayerName()
  local n, r = UnitName("player")
  if not n then return "UNKNOWN" end
  if r and r ~= "" then return n .. "-" .. r end
  return n
end

function U.IsInRaid()
  return IsInRaid() == true
end
