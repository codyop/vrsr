-- Adjudicator.lua
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML
local U = M.Utils
M.Adjudicator = M.Adjudicator or {}
local A = M.Adjudicator

-- v1 stub: winner selection will be built once we have loot inbox working.
-- This will eventually:
-- 1) determine SR bucket claimants
-- 2) sort by +1 ascending
-- 3) tie-break by roll / ML decision
function A.SuggestWinner(itemID, eligiblePlayers, snapshot, ledger)
  return nil, "Not implemented"
end
