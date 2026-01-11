-- SR.lua
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML
local U = M.Utils

M.SR = M.SR or {}
local S = M.SR

S.submissions = S.submissions or {}  -- ML only: player -> { itemIDs = {..}, itemLinks={..}, ts= }

local function IsLeaderOrAssistant()
  -- Solo testing: allow
  if not IsInGroup() and not IsInRaid() then return true end

  -- Party: leader only
  if IsInGroup() and not IsInRaid() then
    return UnitIsGroupLeader("player")
  end

  -- Raid: leader or assistant
  return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
end


local function SnapshotId()
  -- readable id (not cryptographic): date + time
  return date("%Y%m%d-%H%M%S")
end

function S.OpenWindow()
  VRML_DB.sr.windowOpen = true
  VRML_DB.sr.locked = false
  VRML_DB.sr.lockInfo = nil
  VRML_DB.sr.snapshot = nil
  S.submissions = {}
  M.Comms.Broadcast({ type = "SR_WINDOW", open = true })
  U.Print("SR window opened.")
end

function S.CloseWindow()
  VRML_DB.sr.windowOpen = false
  M.Comms.Broadcast({ type = "SR_WINDOW", open = false })
  U.Print("SR window closed.")
end

function S.LockSnapshot()
  if not IsLeaderOrAssistant() then
    U.Print("Only raid leader/assistant can lock SRs.")
    return
  end
  VRML_DB.sr.windowOpen = false
  VRML_DB.sr.locked = true
  VRML_DB.sr.lockInfo = { by = U.PlayerName(), at = time() }

  local snap = {
    id = SnapshotId(),
    lockedBy = U.PlayerName(),
    lockedAt = time(),
    srCount = VRML_DB.settings.srCount or 1,
    reserves = U.ShallowCopy(S.submissions),
  }
  VRML_DB.sr.snapshot = snap

  local payload = { type = "SR_SNAPSHOT", snapshot = snap }

  if not (IsInGroup() or IsInRaid()) then
    S.OnSRSnapshot(payload, U.PlayerName())
    U.Print("SRs locked and snapshot broadcast: " .. snap.id .. " (local test mode)")
    return
  end

  M.Comms.Broadcast(payload)
  U.Print("SRs locked and snapshot broadcast: " .. snap.id)

end

-- Player submits SRs (item IDs + links)
function S.SubmitMySR(itemIDs, itemLinks)
  if VRML_DB.sr.locked then
    U.Print("SRs are locked.")
    return
  end
  if not VRML_DB.sr.windowOpen then
    U.Print("SR window is not open.")
    return
  end

  local payload = {
    type = "SR_SUBMIT",
    from = U.PlayerName(),
    itemIDs = itemIDs,
    itemLinks = itemLinks,
  }

  -- If we're not in a party/raid, addon messages won't round-trip.
  -- Loop back locally so solo testing behaves like real comms.
  if not (IsInGroup() or IsInRaid()) then
    S.OnSRSubmit(payload, U.PlayerName())
    U.Print("Submitted SRs. (local test mode)")
    return
  end

  M.Comms.Broadcast(payload)
  U.Print("Submitted SRs.")
end


function S.OnSRWindow(tbl, sender)
  VRML_DB.sr.windowOpen = tbl.open and true or false
  if not tbl.open then return end
  -- When window opens, SRs are not locked yet
  VRML_DB.sr.locked = false
  VRML_DB.sr.lockInfo = nil
  U.Print("SR window opened by " .. tostring(sender) .. ". Use /vrloot sr")
end

function S.OnSRSubmit(tbl, sender)
  -- Only leadership needs to store submissions, but we’ll allow anyone to store for transparency.
  if type(tbl.itemIDs) ~= "table" then return end
  local player = tbl.from or sender
  S.submissions[player] = {
    itemIDs = tbl.itemIDs,
    itemLinks = tbl.itemLinks or {},
    ts = time(),
  }
  U.Print("Received SR submit from " .. tostring(player))
  if M.UI and M.UI.RefreshSetup then M.UI.RefreshSetup() end
end

function S.OnSRSnapshot(tbl, sender)
  if type(tbl.snapshot) ~= "table" then return end
  VRML_DB.sr.snapshot = tbl.snapshot
  VRML_DB.sr.locked = true
  VRML_DB.sr.windowOpen = false
  U.Print("SR snapshot received: " .. tostring(tbl.snapshot.id) .. " (from " .. tostring(sender) .. ")")
  if M.UI and M.UI.RefreshSR then M.UI.RefreshSR() end
end
