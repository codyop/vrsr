-- EJ.lua
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML
local U = M.Utils

M.EJ = M.EJ or {}
local EJ = M.EJ
EJ.__version = "EJ_UPDATED4"
U.Print("VRML EJ loaded: " .. EJ.__version)


local function EnsureEncounterJournalLoaded()
  -- If EJ API is already present, we're good.
  if EJ_GetNumTiers and EJ_GetInstanceByIndex then
    return true
  end

  -- Preferred: Blizzard-provided loader
  if EncounterJournal_LoadUI then
    EncounterJournal_LoadUI()
  end

  -- Fallback loaders (varies by client)
  if not (EJ_GetNumTiers and EJ_GetInstanceByIndex) then
    if UIParentLoadAddOn then
      UIParentLoadAddOn("Blizzard_EncounterJournal")
    elseif LoadAddOn then
      LoadAddOn("Blizzard_EncounterJournal")
    end
  end

  return (EJ_GetNumTiers ~= nil) and (EJ_GetInstanceByIndex ~= nil)
end

-- Difficulty IDs for raids
EJ.DIFFICULTIES = {
  { id = 17, name = "LFR" },
  { id = 14, name = "Normal" },
  { id = 15, name = "Heroic" },
  { id = 16, name = "Mythic" },
}

-- Returns a list of raids from Encounter Journal:
-- { {id=<raidEJID>, name=<raidName>} ... }
function EJ.GetRaidList()
  local raids = {}

  if not EnsureEncounterJournalLoaded() then
    return raids
  end

  if not (EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex) then
    return raids
  end

  local function normalizeInstanceReturn(a, b)
    -- Some clients return (name, id), others (id, name)
    if type(a) == "number" and type(b) == "string" then
      return b, a
    end
    return a, b
  end

  -- Deduplicate across tiers (the EJ list may repeat instances)
  local seen = {}
  local tiers = EJ_GetNumTiers()
  for tier = 1, tiers do
    EJ_SelectTier(tier)

    local idx = 1
    while true do
      local a, b = EJ_GetInstanceByIndex(idx, true) -- true = raid
      local name, raidEJID = normalizeInstanceReturn(a, b)
      if not name or not raidEJID then break end

      local idn = tonumber(raidEJID)
      if idn and not seen[idn] then
        seen[idn] = true
        table.insert(raids, { id = idn, name = name })
      end

      idx = idx + 1
    end
  end

  table.sort(raids, function(x, y) return (x.name or "") < (y.name or "") end)
  return raids
end


local function normalizeEncounterReturn(a, b, c)
  -- Typical: (name, description, encounterID)
  -- Some clients: (encounterID, name, description)
  if type(a) == "number" and type(b) == "string" then
    return b, c, a
  end
  return a, b, c
end

local function GetLootInfo(index, encounterID)
  -- If the global exists (not on your client), use it
  if type(EJ_GetLootInfoByIndex) == "function" then
    return EJ_GetLootInfoByIndex(index, encounterID)
  end

  -- Retail: C_EncounterJournal functions usually read from the selected encounter,
  -- so they typically want ONLY (index).
  if C_EncounterJournal then
    if type(C_EncounterJournal.GetLootInfoByIndex) == "function" then
      return C_EncounterJournal.GetLootInfoByIndex(index)
    end
    if type(C_EncounterJournal.GetLootInfo) == "function" then
      return C_EncounterJournal.GetLootInfo(index)
    end
  end

  return nil
end



-- Scan bosses + loot for the selected raid+difficulty.
-- Returns bosses = { {encounterID, name, lootCount, items={itemID...}} ... }
function EJ.ScanRaidLoot(raidEJID, difficultyID)
  if not EnsureEncounterJournalLoaded() then
    return {}
  end

  raidEJID = tonumber(raidEJID) or raidEJID
  difficultyID = tonumber(difficultyID) or difficultyID
  if not (raidEJID and difficultyID) then
    U.Print("EJ scan: missing raidEJID or difficultyID")
    return {}
  end

  if not (EJ_GetNumTiers and EJ_SelectTier and EJ_SelectInstance and EJ_SetDifficulty and EJ_GetEncounterInfoByIndex) then
    U.Print("EJ scan: EJ APIs not available")
    return {}
  end

  -- Find a tier that exposes encounters for this instance.
  local numTiers = EJ_GetNumTiers()
  local foundTier = nil
  for t = numTiers, 1, -1 do
    EJ_SelectTier(t)
    EJ_SetDifficulty(difficultyID)
    EJ_SelectInstance(raidEJID)

    local bossName = EJ_GetEncounterInfoByIndex(1)
    if bossName then
      foundTier = t
      break
    end
  end

  if not foundTier then
    U.Print(("EJ scan: no tier found for instance=%s diff=%s"):format(tostring(raidEJID), tostring(difficultyID)))
    return {}
  end

  -- Apply tier + difficulty + instance again for consistent state
  EJ_SelectTier(foundTier)
  EJ_SetDifficulty(difficultyID)
  EJ_SelectInstance(raidEJID)

  -- TEMP: enumerate encounters only (no loot yet)
  local bosses = {}
  for i = 1, 80 do
    local bossName, bossDesc, encounterID = EJ_GetEncounterInfoByIndex(i)
    if not bossName then break end
    bosses[#bosses + 1] = {
      encounterID = encounterID,
      name = bossName,
      lootCount = 0,
      items = {},
    }
  end

-- Populate loot for each boss (this client requires encounterID parameter)
for _, b in ipairs(bosses) do
  local encID = b.encounterID

  EJ_SelectEncounter(encID)
  if EJ_SetDifficulty then EJ_SetDifficulty(difficultyID) end
  if EJ_ResetLootFilter then EJ_ResetLootFilter() end
  if EJ_ClearLootFilter then EJ_ClearLootFilter() end

  local numLoot = (EJ_GetNumLoot and EJ_GetNumLoot()) or 0

  b.items = {}
  b.lootCount = 0


  for i = 1, numLoot do
    local lootInfo = GetLootInfo(i, encID)
    if lootInfo and lootInfo.itemID then
table.insert(b.items, {
  itemID = lootInfo.itemID,
  link = lootInfo.link,       -- EJ link includes difficulty/bonus IDs
  name = lootInfo.name,
  itemLevel = lootInfo.itemLevel,
})
      b.lootCount = b.lootCount + 1
    end
  end
end



  U.Print(("EJ scan: tier=%s bosses found = %d"):format(tostring(foundTier), #bosses))
  return bosses



end
