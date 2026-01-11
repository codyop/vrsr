-- Roster.lua
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML
local U = M.Utils
M.Roster = M.Roster or {}
local R = M.Roster

R.players = R.players or {}  -- name -> { hasAddon=true, ver=, lastSeen= }

local function NormalizeSender(sender)
  -- sender can include realm already; keep as-is for uniqueness.
  return sender
end

function R.Init()
  R.players = {}
  U.Debug("Roster initialized")
end

function R.OnHello(sender, tbl)
  sender = NormalizeSender(sender)
  R.players[sender] = R.players[sender] or {}
  R.players[sender].hasAddon = true
  R.players[sender].ver = tbl._v
  R.players[sender].lastSeen = time()
end

function R.GetAddonCount()
  return U.TableCount(R.players)
end
