-- Loot.lua
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML
local U = M.Utils
M.Loot = M.Loot or {}
local L = M.Loot

-- v1: not wiring into Group Loot yet.
-- We'll add:
-- - roll detection
-- - auto pass for non-ML
-- - auto need for ML
-- after SR snapshot is stable.
