-- Core.lua
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML
local U = M.Utils

M.VERSION = "0.1.0"

local f = CreateFrame("Frame")
M.CoreFrame = f

local function InitDB()
  VRML_DB = VRML_DB or {}
  VRML_DB.settings = VRML_DB.settings or {
    debug = false,
    srCount = 1,          -- v1 default: 1 SR
  }
  VRML_DB.ledger = VRML_DB.ledger or {}       -- persistent, we may later make per-raid
  VRML_DB.sr = VRML_DB.sr or {
    windowOpen = false,
    locked = false,
    lockInfo = nil,
    snapshot = nil,       -- last locked snapshot
  }
  VRML_DB.lootContext = VRML_DB.lootContext or {
    raidEJID = nil,
    difficultyID = 15, -- default Heroic
  }

end

local function SlashHandler(msg)
  msg = (msg or ""):lower()
  if msg == "" or msg == "help" then
    U.Print("Commands:")
    U.Print("/vrloot debug on|off")
    U.Print("/vrloot setup   (open ML setup panel)")
    U.Print("/vrloot sr      (open SR selection panel)")
    U.Print("/vrloot ledger  (open ledger panel)")
    U.Print("/vrloot status  (print status)")
    return
  end

  if msg:match("^debug") then
    local onoff = msg:match("^debug%s+(%S+)$")
    if onoff == "on" then
      VRML_DB.settings.debug = true
      U.Print("Debug: ON")
    elseif onoff == "off" then
      VRML_DB.settings.debug = false
      U.Print("Debug: OFF")
    else
      U.Print("Usage: /vrloot debug on|off")
    end
    return
  end

  if msg == "setup" then
    M.UI.ShowSetup()
    return
  end

  if msg == "sr" then
    M.UI.ShowSR()
    return
  end

  if msg == "ledger" then
    M.UI.ShowLedger()
    return
  end

  if msg == "status" then
    local pname = U.PlayerName()
    U.Print("Version " .. M.VERSION .. " | Player " .. pname)
    U.Print("Raid: " .. (U.IsInRaid() and "YES" or "NO"))
    U.Print("SR window open: " .. tostring(VRML_DB.sr.windowOpen) .. " | locked: " .. tostring(VRML_DB.sr.locked))
    if VRML_DB.sr.snapshot and VRML_DB.sr.snapshot.id then
      U.Print("Snapshot: " .. VRML_DB.sr.snapshot.id .. " (locked by " .. tostring(VRML_DB.sr.snapshot.lockedBy) .. ")")
    end
    return
  end

  U.Print("Unknown command. Try /vrloot help")
end

local function OnAddonLoaded(name)
  if name ~= ADDON_NAME then return end
  InitDB()

  SLASH_VRML1 = "/vrloot"
  SlashCmdList["VRML"] = SlashHandler

  U.Print("Loaded. Type /vrloot help")
  -- Start comms + roster
  M.Comms.Init()
  M.Roster.Init()
end

f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    OnAddonLoaded(...)
  end
end)
