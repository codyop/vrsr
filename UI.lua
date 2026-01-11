-- UI.lua
local ADDON_NAME = ...
VRML = VRML or {}
local M = VRML
local U = M.Utils
M.UI = M.UI or {}
local UI = M.UI

-- ============================================================
-- Helpers / DB safety
-- ============================================================

function EnsureLootContext()
  VRML_DB = VRML_DB or {}
  VRML_DB.lootContext = VRML_DB.lootContext or {}

  -- Set defaults ONLY if nil (never overwrite existing values)
  if VRML_DB.lootContext.difficultyID == nil then
    VRML_DB.lootContext.difficultyID = 15
  end
  -- (Do NOT set raidEJID here unless you ONLY do it when nil AND you truly want a default)
end


-- ============================================================
-- Shift-click item link insertion into our SR EditBox
-- (Reliable hook point: HandleModifiedItemClick)
-- ============================================================

UI.linkTarget = nil

do
  local orig_HandleModifiedItemClick = HandleModifiedItemClick
  HandleModifiedItemClick = function(link, ...)
    if UI.linkTarget and UI.linkTarget:IsShown() and UI.linkTarget:HasFocus() and type(link) == "string" then
      UI.linkTarget:Insert(link)
      return true
    end
    return orig_HandleModifiedItemClick(link, ...)
  end
end

-- ============================================================
-- UI primitives
-- ============================================================

local function MakeFrame(name, title, w, h)
  local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  f:SetSize(w, h)
  f:SetPoint("CENTER")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)

  f:SetBackdrop({
    bgFile = "Interface/Tooltips/UI-Tooltip-Background",
    edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 }
  })
  f:SetBackdropColor(0, 0, 0, 0.9)

  local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  t:SetPoint("TOP", 0, -10)
  t:SetText(title)

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -3, -3)

  f:Hide()
  return f
end

local function MakeButton(parent, text, x, y, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(160, 24)
  b:SetPoint("TOPLEFT", x, y)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end


local function MakeDropdown(parent, globalName, x, y, width)
  -- Dropdown templates have built-in left padding; offset slightly to align with our TOPLEFT grid
  local dd = CreateFrame("Frame", globalName, parent, "UIDropDownMenuTemplate")
  dd:SetPoint("TOPLEFT", x - 16, y + 6)
  UIDropDownMenu_SetWidth(dd, width or 160)
  UIDropDownMenu_SetText(dd, "(select)")
  -- Cap visible items so long raid lists don't run off-screen
  if UIDropDownMenu_SetMaxVisibleButtons then
    UIDropDownMenu_SetMaxVisibleButtons(dd, 18)
  end

  return dd
end


local function MakeLabel(parent, x, y, text)
  local l = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  l:SetPoint("TOPLEFT", x, y)
  l:SetText(text)
  return l
end

-- EditBox with real placeholder behavior + helper methods
local function MakeEditBox(parent, x, y, w, h, hint)
  local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  eb:SetSize(w, h)
  eb:SetPoint("TOPLEFT", x, y)
  eb:SetAutoFocus(false)
  eb:SetText("")
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  eb._vrml_hint = hint
  if hint then
    eb:SetText(hint)
    eb:SetTextColor(0.55, 0.55, 0.55)
  end

  function eb:VRML_ClearHintIfNeeded()
    if self._vrml_hint and self:GetText() == self._vrml_hint then
      self:SetText("")
      self:SetTextColor(1, 1, 1)
    end
  end

  function eb:VRML_RestoreHintIfEmpty()
    if self._vrml_hint and (self:GetText() == nil or self:GetText() == "") then
      self:SetText(self._vrml_hint)
      self:SetTextColor(0.55, 0.55, 0.55)
    end
  end

  return eb
end

-- ============================================================
-- SETUP FRAME
-- ============================================================

UI.setup = MakeFrame("VRML_SetupFrame", "VRML - Setup", 640, 360)

UI.setup.status    = MakeLabel(UI.setup, 20, -50,  "Status: (loading...)")
UI.setup.addonSeen = MakeLabel(UI.setup, 20, -75,  "Addon seen: 0")
UI.setup.srStatus  = MakeLabel(UI.setup, 20, -100, "SR: closed")

UI.setup.raidLabel = MakeLabel(UI.setup, 20, -130, "Raid (Encounter Journal):")
UI.setup.raidValue = MakeLabel(UI.setup, 240, -130, "(not set)")

UI.setup.diffLabel = MakeLabel(UI.setup, 20, -155, "Difficulty:")
UI.setup.diffValue = MakeLabel(UI.setup, 240, -155, "(not set)")

-- SR controls
MakeButton(UI.setup, "Open SR Window", 20, -190, function()
  M.SR.OpenWindow()
  UI.RefreshSetup()
end)

MakeButton(UI.setup, "Close SR Window", 200, -190, function()
  M.SR.CloseWindow()
  UI.RefreshSetup()
end)

MakeButton(UI.setup, "Lock SR Snapshot", 380, -190, function()
  M.SR.LockSnapshot()
  UI.RefreshSetup()
end)


-- Loot context controls
MakeButton(UI.setup, "Clear Raid", 20, -245, function()
  EnsureLootContext()
  VRML_DB.lootContext.raidEJID = nil
  U.Print("Raid selection cleared.")
  UI.RefreshSetup()
end)




-- Raid selection (dropdown)
UI.setup.raidDropdown = MakeDropdown(UI.setup, "VRML_SetupRaidDropdown", 200, -245, 160)
-- Override the dropdown button click to open our scrolling raid picker
do
  local btn = _G["VRML_SetupRaidDropdownButton"]
  if btn then
    btn:SetScript("OnClick", function()
      if UI.setup.raidPicker and UI.setup.raidPicker:IsShown() then
        UI.setup.raidPicker:Hide()
      else
        if UI.setup.raidPicker then
          UI.setup.raidPicker:Show()
        end
      end
    end)
  end
end

-- Raid picker (scrolling list) - replaces the giant UIDropDownMenu raid list
local RAID_PICK_VISIBLE = 12
local RAID_PICK_ROW_H = 18

UI.setup.raidPicker = UI.setup.raidPicker or CreateFrame("Frame", nil, UI.setup, "BackdropTemplate")
UI.setup.raidPicker:Hide()
UI.setup.raidPicker:SetFrameStrata("DIALOG")
UI.setup.raidPicker:SetFrameLevel((UI.setup.raidDropdown:GetFrameLevel() or 1) + 20)

-- Anchor directly under the dropdown "text area" (UIDropDownMenuTemplate has left padding)
UI.setup.raidPicker:ClearAllPoints()
UI.setup.raidPicker:SetPoint("TOPLEFT", UI.setup.raidDropdown, "BOTTOMLEFT", 16, 2)
UI.setup.raidPicker:SetSize(160, RAID_PICK_VISIBLE * RAID_PICK_ROW_H + 10)

UI.setup.raidPicker:SetBackdrop({
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 3, right = 3, top = 3, bottom = 3 }
})
UI.setup.raidPicker:SetBackdropColor(0, 0, 0, 0.95)

UI.setup.raidPicker.clip = UI.setup.raidPicker.clip or CreateFrame("Frame", nil, UI.setup.raidPicker)
UI.setup.raidPicker.clip:ClearAllPoints()
UI.setup.raidPicker.clip:SetPoint("TOPLEFT", UI.setup.raidPicker, "TOPLEFT", 5, -5)
UI.setup.raidPicker.clip:SetPoint("BOTTOMRIGHT", UI.setup.raidPicker, "BOTTOMRIGHT", -25, 5)
UI.setup.raidPicker.clip:SetClipsChildren(true)
UI.setup.raidPicker.clip:EnableMouseWheel(true)
UI.setup.raidPicker.clip:SetScript("OnMouseWheel", function(_, delta)
  local cur = FauxScrollFrame_GetOffset(UI.setup.raidPicker.scroll)
  local new = cur - delta
  if new < 0 then new = 0 end
  FauxScrollFrame_SetOffset(UI.setup.raidPicker.scroll, new)
if UI.setup.raidPicker and UI.setup.raidPicker.Refresh then
  UI.setup.raidPicker.Refresh()
end
end)


UI.setup.raidPicker.scroll = UI.setup.raidPicker.scroll or CreateFrame("ScrollFrame", nil, UI.setup.raidPicker, "FauxScrollFrameTemplate")
UI.setup.raidPicker.scroll:ClearAllPoints()
UI.setup.raidPicker.scroll:SetPoint("TOPLEFT", UI.setup.raidPicker.clip, "TOPLEFT", 0, 0)
UI.setup.raidPicker.scroll:SetPoint("BOTTOMRIGHT", UI.setup.raidPicker.clip, "BOTTOMRIGHT", 0, 0)

UI.setup.raidPicker.rows = UI.setup.raidPicker.rows or {}
for i = 1, RAID_PICK_VISIBLE do
  if not UI.setup.raidPicker.rows[i] then
    local b = CreateFrame("Button", nil, UI.setup.raidPicker.clip)
    b:SetHeight(RAID_PICK_ROW_H)
    b:SetPoint("TOPLEFT", 0, -((i-1) * RAID_PICK_ROW_H))
    b:SetPoint("TOPRIGHT", 0, -((i-1) * RAID_PICK_ROW_H))

    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 4, 0)
    b.text:SetJustifyH("LEFT")

    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")

    UI.setup.raidPicker.rows[i] = b
  end
end

local function RefreshRaidPicker()
  EnsureLootContext()
  UI.setup._raidList = (M.EJ and M.EJ.GetRaidList and M.EJ.GetRaidList()) or {}

  local raids = UI.setup._raidList
  local offset = FauxScrollFrame_GetOffset(UI.setup.raidPicker.scroll)
  local total = #raids

  FauxScrollFrame_Update(UI.setup.raidPicker.scroll, total, RAID_PICK_VISIBLE, RAID_PICK_ROW_H)

  for i = 1, RAID_PICK_VISIBLE do
    local idx = i + offset
    local row = UI.setup.raidPicker.rows[i]
    local r = raids[idx]

    if r then
      local rid = tonumber(r.id) or r.id
      row.rid = rid
      row.rname = tostring(r.name)
      row.text:SetText(row.rname)
      row:Show()

      row:SetScript("OnClick", function()
        VRML_DB.lootContext.raidEJID = rid
        UIDropDownMenu_SetText(UI.setup.raidDropdown, row.rname)
        U.Print("Raid set to: " .. row.rname .. " (EJID " .. tostring(rid) .. ")")
        UI.setup.raidPicker:Hide()
        UI.RefreshSetup()
      end)
    else
      row:Hide()
    end
  end
end
UI.setup.raidPicker.Refresh = RefreshRaidPicker
UI.setup.raidPicker.scroll:SetScript("OnVerticalScroll", function(self, delta)
  FauxScrollFrame_OnVerticalScroll(self, delta, RAID_PICK_ROW_H, RefreshRaidPicker)
end)

UI.setup.raidPicker:SetScript("OnShow", RefreshRaidPicker)


-- Difficulty selection (dropdown)
UI.setup.diffDropdown = MakeDropdown(UI.setup, "VRML_SetupDifficultyDropdown", 380, -245, 160)

-- Labels anchored to dropdowns (more robust than absolute x/y labels)
if not UI.setup.raidDropdownLabel then
  UI.setup.raidDropdownLabel = UI.setup:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  UI.setup.raidDropdownLabel:SetPoint("BOTTOMLEFT", UI.setup.raidDropdown, "TOPLEFT", 20, 2)
  UI.setup.raidDropdownLabel:SetText("Raid")
end

if not UI.setup.diffDropdownLabel then
  UI.setup.diffDropdownLabel = UI.setup:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  UI.setup.diffDropdownLabel:SetPoint("BOTTOMLEFT", UI.setup.diffDropdown, "TOPLEFT", 20, 2)
  UI.setup.diffDropdownLabel:SetText("Difficulty")
end


UIDropDownMenu_Initialize(UI.setup.diffDropdown, function(self, level)
  EnsureLootContext()

  local diffs = (M.EJ and M.EJ.DIFFICULTIES) or {
    { id = 17, name = "LFR" }, { id = 14, name = "Normal" }, { id = 15, name = "Heroic" }, { id = 16, name = "Mythic" }
  }

  for _, d in ipairs(diffs) do
    local info = UIDropDownMenu_CreateInfo()
    info.text = tostring(d.name)
    info.value = d.id
    info.func = function()
      VRML_DB.lootContext.difficultyID = d.id
      UIDropDownMenu_SetSelectedValue(UI.setup.diffDropdown, d.id)
      UIDropDownMenu_SetText(UI.setup.diffDropdown, tostring(d.name))
      U.Print("Difficulty set to: " .. tostring(d.name) .. " (" .. tostring(d.id) .. ")")
      UI.RefreshSetup()
    end
    UIDropDownMenu_AddButton(info, level)
  end
end)

MakeButton(UI.setup, "Scan EJ Loot (test)", 20, -280, function()
  EnsureLootContext()
  local ctx = VRML_DB.lootContext
  if not ctx.raidEJID then
    U.Print("Set Raid first.")
    return
  end
  if not ctx.difficultyID then
    U.Print("Set Difficulty first.")
    return
  end
  if not (M.EJ and M.EJ.ScanRaidLoot) then
    U.Print("EJ module not available.")
    return
  end

-- Ensure difficulty is set (fallback to current raid difficulty if missing)
if not ctx.difficultyID then
  if GetRaidDifficultyID then
    ctx.difficultyID = GetRaidDifficultyID()
  end
end

-- Force EJ difficulty right before scanning (EJ can be sticky)
if EJ_SetDifficulty and ctx.difficultyID then
  EJ_SetDifficulty(ctx.difficultyID)
end

-- Update the loot browser title so we can visually confirm context
if UI.sr.lootBrowser and UI.sr.lootBrowser.title then
  UI.sr.lootBrowser.title:SetText(("Loot Browser (WIP)  |  raid=%s  diff=%s"):format(
    tostring(ctx.raidEJID),
    tostring(ctx.difficultyID)
  ))
end


  local bosses = M.EJ.ScanRaidLoot(ctx.raidEJID, ctx.difficultyID)
  U.Print("EJ scan: bosses found = " .. tostring(#bosses))
  for _, b in ipairs(bosses) do
    U.Print(" - " .. tostring(b.name) .. ": loot items = " .. tostring(b.lootCount or 0))
  end
end)

-- Navigation buttons
MakeButton(UI.setup, "Open SR Panel", 200, -280, function() UI.ShowSR() end)
MakeButton(UI.setup, "Open Ledger", 380, -280, function() UI.ShowLedger() end)

-- ============================================================
-- SR FRAME
-- ============================================================

UI.sr = MakeFrame("VRML_SRFrame", "VRML - Soft Reserve", 680, 380)

UI.sr.info = MakeLabel(UI.sr, 20, -50, "Pick your SR(s) and submit. v1 uses item links; EJ list UI comes next.")

UI.sr.box1Label = MakeLabel(UI.sr, 20, -90, "SR #1 (shift-click an item):")
UI.sr.box1 = MakeEditBox(UI.sr, 20, -110, 620, 28, "|cff888888Shift-click an item link here|r")

-- Link target + placeholder behavior wiring
local function setTarget(self) UI.linkTarget = self end
local function clearTarget(self) if UI.linkTarget == self then UI.linkTarget = nil end end

UI.sr.box1:SetScript("OnMouseDown", function(self)
  self:SetFocus()
  self:VRML_ClearHintIfNeeded()
  setTarget(self)
end)
UI.sr.box1:SetScript("OnEditFocusGained", function(self)
  self:VRML_ClearHintIfNeeded()
  setTarget(self)
end)
UI.sr.box1:SetScript("OnEditFocusLost", function(self)
  self:VRML_RestoreHintIfEmpty()
  clearTarget(self)
end)

UI.sr.submit = MakeButton(UI.sr, "Submit SRs", 20, -160, function()
  local links = {}
  local ids = {}

  local text = UI.sr.box1:GetText() or ""
  if UI.sr.box1._vrml_hint and text == UI.sr.box1._vrml_hint then
    text = ""
  end

  local itemID = tonumber(string.match(text, "item:(%d+):"))
if itemID then
  row:Show()

  local name, link = GetItemInfo(itemID)
  row._itemID = itemID
  row._itemLink = link

  local display
  if link then
    display = link
  else
    display = "ItemID " .. tostring(itemID)
  end

  local prefix = (itemID == UI.sr._selectedItemID) and "|cff00ff00> |r" or "  "
  row.text:SetText(prefix .. display)
else
  row:Hide()
  row._itemID = nil
  row._itemLink = nil
end


  M.SR.SubmitMySR(ids, links)
end)

UI.sr.browse = MakeButton(UI.sr, "Browse Loot", 200, -160, function()
  EnsureLootContext()
  local ctx = VRML_DB.lootContext

-- Normalize difficulty to a number (saved vars can be strings)
if ctx.difficultyID then
  ctx.difficultyID = tonumber(ctx.difficultyID)
end

-- Fallback if missing
if not ctx.difficultyID and GetRaidDifficultyID then
  ctx.difficultyID = GetRaidDifficultyID()
end

-- Force EJ difficulty right before scanning (EJ can be sticky)
if EJ_SetDifficulty and ctx.difficultyID then
  EJ_SetDifficulty(ctx.difficultyID)
end


  if not ctx.raidEJID then
    U.Print("Browse Loot: Set Raid first (Setup window).")
    return
  end
  if not ctx.difficultyID then
    U.Print("Browse Loot: Set Difficulty first (Setup window).")
    return
  end
  if not (M.EJ and M.EJ.ScanRaidLoot) then
    U.Print("Browse Loot: EJ module not available.")
    return
  end

-- Tooltip behavior: hover = info, shift+hover = compare
if C_CVar and C_CVar.SetCVar then
  C_CVar.SetCVar("alwaysCompareItems", "0")
  C_CVar.SetCVar("compareItems", "1")
else
  SetCVar("alwaysCompareItems", 0)
  SetCVar("compareItems", 1)
end

  -- Build data
U.Print(("Browse Loot: raidEJID=%s diff=%s"):format(tostring(ctx.raidEJID), tostring(ctx.difficultyID)))
UI.sr._bosses = M.EJ.ScanRaidLoot(ctx.raidEJID, ctx.difficultyID) or {}
UI.sr._selectedBoss = 1
UI.sr._selectedItemID = nil

-- Show panel + resize SR window
if UI.sr.lootBrowser then
  UI.sr.lootBrowser:Show()
end

-- Expand SR window to fit loot browser
if UI.sr._origHeight == nil then
  UI.sr._origHeight = UI.sr:GetHeight()
end
UI.sr:SetHeight(UI.sr._origHeight + 230)

UI.RefreshLootBossList()
UI.RefreshLootItemList()


U.Print("Browse Loot: bosses loaded = " .. tostring(#UI.sr._bosses))

end)


UI.sr.snapshotLabel = MakeLabel(UI.sr, 20, -210, "Snapshot: none")

-- ============================================================
-- Loot Browser (Step 1: simple panel, no lists yet)
-- ============================================================

UI.sr.lootBrowser = CreateFrame("Frame", nil, UI.sr, "BackdropTemplate")
UI.sr.lootBrowser:SetPoint("TOPLEFT", 20, -240)
UI.sr.lootBrowser:SetSize(640, 190)
UI.sr.lootBrowser:SetBackdrop({
  bgFile = "Interface/Tooltips/UI-Tooltip-Background",
  edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 }
})
UI.sr.lootBrowser:SetBackdropColor(0, 0, 0, 0.6)
UI.sr.lootBrowser:Hide()

UI.sr.lootBrowser.title = UI.sr.lootBrowser:CreateFontString(nil, "OVERLAY", "GameFontNormal")
UI.sr.lootBrowser.title:SetPoint("TOPLEFT", 10, -10)
UI.sr.lootBrowser.title:SetText("Loot Browser (WIP)")

UI.sr.lootBrowser.hint = UI.sr.lootBrowser:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
UI.sr.lootBrowser.hint:SetPoint("TOPLEFT", 10, -30)
UI.sr.lootBrowser.hint:SetText("Step 1: panel opens + EJ scan runs. Next: boss list + item list.")

-- Layout constants
local BOSS_ROW_H = 18
local ITEM_ROW_H = 18
local VISIBLE_ROWS = 5
local SCROLL_GUTTER = 18  -- reserved width for scrollbar + arrows


UI.sr._bosses = UI.sr._bosses or {}
UI.sr._selectedBoss = UI.sr._selectedBoss or 1
UI.sr._selectedItemID = UI.sr._selectedItemID or nil

-- Boss list label
UI.sr.lootBrowser.bossLabel = UI.sr.lootBrowser:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
UI.sr.lootBrowser.bossLabel:SetPoint("TOPLEFT", 10, -52)
UI.sr.lootBrowser.bossLabel:SetText("Bosses")

-- Item list label
UI.sr.lootBrowser.itemLabel = UI.sr.lootBrowser:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
UI.sr.lootBrowser.itemLabel:SetPoint("TOPLEFT", 320, -52)
UI.sr.lootBrowser.itemLabel:SetText("Items")

-- ----------------------------
-- Boss ScrollFrame
-- ----------------------------
-- Boss clipping container (so rows can't render outside the panel)

-- Boss list border box (visual container)


UI.sr.lootBrowser.bossClip = CreateFrame("Frame", nil, UI.sr.lootBrowser)
UI.sr.lootBrowser.bossClip:SetPoint("TOPLEFT", 10, -70)
UI.sr.lootBrowser.bossClip:SetSize(290 - SCROLL_GUTTER, VISIBLE_ROWS * BOSS_ROW_H)
UI.sr.lootBrowser.bossClip:SetClipsChildren(true)

-- Boss list border box (SAFE: bossClip exists now)
UI.sr.lootBrowser.bossBox = CreateFrame("Frame", nil, UI.sr.lootBrowser, "BackdropTemplate")
UI.sr.lootBrowser.bossBox:SetPoint("TOPLEFT", UI.sr.lootBrowser.bossClip, "TOPLEFT", -6, 6)
UI.sr.lootBrowser.bossBox:SetPoint("BOTTOMRIGHT", UI.sr.lootBrowser.bossClip, "BOTTOMRIGHT", SCROLL_GUTTER + 6, -6)
UI.sr.lootBrowser.bossBox:SetBackdrop({
  bgFile = "Interface/Tooltips/UI-Tooltip-Background",
  edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 3, right = 3, top = 3, bottom = 3 }
})
UI.sr.lootBrowser.bossBox:SetBackdropColor(0, 0, 0, 0.20)

-- Ensure it sits BEHIND the rows
UI.sr.lootBrowser.bossBox:SetFrameLevel(UI.sr.lootBrowser.bossClip:GetFrameLevel() - 1)


UI.sr.lootBrowser.bossRows = UI.sr.lootBrowser.bossRows or {}
for r = 1, VISIBLE_ROWS do
  local btn = CreateFrame("Button", nil, UI.sr.lootBrowser.bossClip)
  btn:SetPoint("TOPLEFT", 0, -(r - 1) * BOSS_ROW_H)
  btn:SetSize(290, BOSS_ROW_H)

  btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  btn.text:SetPoint("LEFT", 4, 0)
  btn.text:SetJustifyH("LEFT")


btn:SetScript("OnClick", function(self)
  if not self._bossIndex then return end
  UI.sr._selectedBoss = self._bossIndex

  local b = UI.sr._bosses and UI.sr._bosses[self._bossIndex]
  local n = (b and b.items and #b.items) or 0
  U.Print(("Boss click: idx=%s name=%s items=%d"):format(
    tostring(self._bossIndex),
    tostring(b and b.name),
    n
  ))

  UI.RefreshLootItemList()
  UI.RefreshLootBossList()
end)


  UI.sr.lootBrowser.bossRows[r] = btn
end

UI.sr.lootBrowser.bossScroll = CreateFrame("ScrollFrame", nil, UI.sr.lootBrowser, "FauxScrollFrameTemplate")
UI.sr.lootBrowser.bossScroll:SetPoint("TOPLEFT", UI.sr.lootBrowser.bossClip, "TOPLEFT", 0, 0)
UI.sr.lootBrowser.bossScroll:SetSize(290, VISIBLE_ROWS * BOSS_ROW_H)


local bsb = UI.sr.lootBrowser.bossScroll.ScrollBar
if bsb then
  bsb:ClearAllPoints()
  bsb:SetPoint("TOPLEFT", UI.sr.lootBrowser.bossClip, "TOPRIGHT", 2, -16)
  bsb:SetPoint("BOTTOMLEFT", UI.sr.lootBrowser.bossClip, "BOTTOMRIGHT", 2, 16)
  bsb:SetWidth(SCROLL_GUTTER)
  bsb:Show()
  if bsb.ScrollUpButton then bsb.ScrollUpButton:Show(); bsb.ScrollUpButton:SetAlpha(1) end
  if bsb.ScrollDownButton then bsb.ScrollDownButton:Show(); bsb.ScrollDownButton:SetAlpha(1) end
end



-- ----------------------------
-- Item ScrollFrame
-- ----------------------------
-- Item clipping container
-- Item list border box (visual container)


UI.sr.lootBrowser.itemClip = CreateFrame("Frame", nil, UI.sr.lootBrowser)
UI.sr.lootBrowser.itemClip:SetPoint("TOPLEFT", 320, -70)
UI.sr.lootBrowser.itemClip:SetSize(310 - SCROLL_GUTTER, VISIBLE_ROWS * ITEM_ROW_H)
UI.sr.lootBrowser.itemClip:SetClipsChildren(true)

-- Item list border box (SAFE: itemClip exists now)
UI.sr.lootBrowser.itemBox = CreateFrame("Frame", nil, UI.sr.lootBrowser, "BackdropTemplate")
UI.sr.lootBrowser.itemBox:SetPoint("TOPLEFT", UI.sr.lootBrowser.itemClip, "TOPLEFT", -6, 6)
UI.sr.lootBrowser.itemBox:SetPoint("BOTTOMRIGHT", UI.sr.lootBrowser.itemClip, "BOTTOMRIGHT", SCROLL_GUTTER + 6, -6)
UI.sr.lootBrowser.itemBox:SetBackdrop({
  bgFile = "Interface/Tooltips/UI-Tooltip-Background",
  edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 3, right = 3, top = 3, bottom = 3 }
})
UI.sr.lootBrowser.itemBox:SetBackdropColor(0, 0, 0, 0.20)

-- Ensure it sits BEHIND the rows
UI.sr.lootBrowser.itemBox:SetFrameLevel(UI.sr.lootBrowser.itemClip:GetFrameLevel() - 1)


UI.sr.lootBrowser.itemRows = UI.sr.lootBrowser.itemRows or {}
for r = 1, VISIBLE_ROWS do
  local btn = CreateFrame("Button", nil, UI.sr.lootBrowser.itemClip)
  btn:SetPoint("TOPLEFT", 0, -(r - 1) * ITEM_ROW_H)
  btn:SetSize(310, ITEM_ROW_H)

  btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  btn.text:SetPoint("LEFT", 4, 0)
  btn.text:SetJustifyH("LEFT")

btn:EnableMouse(true)

btn:SetScript("OnEnter", function(self)
  if not (self._itemLink or self._itemID) then return end

  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if self._itemLink then
    GameTooltip:SetHyperlink(self._itemLink)
  else
    GameTooltip:SetItemByID(self._itemID)
  end

  -- Start tracking shift state while hovering
  self._lastShiftDown = IsShiftKeyDown()

  if self._lastShiftDown then
    GameTooltip_ShowCompareItem()
  else
    if GameTooltip_HideShoppingTooltips then
      GameTooltip_HideShoppingTooltips(GameTooltip)
    end
  end

  GameTooltip:Show()

  -- Live toggle compare tooltips without moving the mouse
  self:SetScript("OnUpdate", function(me)
    local now = IsShiftKeyDown()
    if now == me._lastShiftDown then return end
    me._lastShiftDown = now

    -- Toggle compare tooltips based on shift state
    if now then
      GameTooltip_ShowCompareItem()
    else
      if GameTooltip_HideShoppingTooltips then
        GameTooltip_HideShoppingTooltips(GameTooltip)
      end
    end
  end)
end)

btn:SetScript("OnLeave", function(self)
  self:SetScript("OnUpdate", nil)
  GameTooltip:Hide()
end)



  btn:SetScript("OnClick", function(self)
    local itemID = self._itemID
    if not itemID then return end
    UI.sr._selectedItemID = itemID

    -- Populate SR #1 with item link (if cached), else fallback to itemID text

local link = self._itemLink or select(2, GetItemInfo(itemID))
if link then
  UI.sr.box1:SetText(link)
  UI.sr.box1:SetTextColor(1, 1, 1)
else
  UI.sr.box1:SetText(tostring(itemID))
  UI.sr.box1:SetTextColor(1, 1, 1)
end


    UI.RefreshLootItemList()
  end)

  UI.sr.lootBrowser.itemRows[r] = btn
end


UI.sr.lootBrowser.itemScroll = CreateFrame("ScrollFrame", nil, UI.sr.lootBrowser, "FauxScrollFrameTemplate")
UI.sr.lootBrowser.itemScroll:SetPoint("TOPLEFT", UI.sr.lootBrowser.itemClip, "TOPLEFT", 0, 0)
UI.sr.lootBrowser.itemScroll:SetSize(290, VISIBLE_ROWS * ITEM_ROW_H)

-- Show/position the FauxScrollFrame scrollbar + arrows (Items)
local isb = UI.sr.lootBrowser.itemScroll.ScrollBar
if isb then
  isb:ClearAllPoints()
  isb:SetPoint("TOPLEFT", UI.sr.lootBrowser.itemClip, "TOPRIGHT", 2, -16)
  isb:SetPoint("BOTTOMLEFT", UI.sr.lootBrowser.itemClip, "BOTTOMRIGHT", 2, 16)
  isb:SetWidth(SCROLL_GUTTER)
  isb:Show()
  if isb.ScrollUpButton then isb.ScrollUpButton:Show(); isb.ScrollUpButton:SetAlpha(1) end
  if isb.ScrollDownButton then isb.ScrollDownButton:Show(); isb.ScrollDownButton:SetAlpha(1) end
end








-- ============================================================
-- Loot Browser refresh functions
-- ============================================================

function UI.RefreshLootBossList()
  if not (UI.sr and UI.sr.lootBrowser and UI.sr.lootBrowser:IsShown()) then return end
  local bosses = UI.sr._bosses or {}
  local n = #bosses

  FauxScrollFrame_Update(UI.sr.lootBrowser.bossScroll, n, VISIBLE_ROWS, BOSS_ROW_H)
  local offset = FauxScrollFrame_GetOffset(UI.sr.lootBrowser.bossScroll)

  for r = 1, VISIBLE_ROWS do
    local idx = r + offset
    local row = UI.sr.lootBrowser.bossRows[r]
    local b = bosses[idx]
    if b then
      row:Show()
      row._bossIndex = idx
      local prefix = (idx == UI.sr._selectedBoss) and "|cff00ff00> |r" or "  "
      row.text:SetText(prefix .. b.name .. " |cff888888(" .. tostring(b.lootCount or 0) .. ")|r")
    else
      row:Hide()
      row._bossIndex = nil
    end
  end
end

function UI.RefreshLootItemList()
  if not (UI.sr and UI.sr.lootBrowser and UI.sr.lootBrowser:IsShown()) then return end
  local bosses = UI.sr._bosses or {}
  local b = bosses[UI.sr._selectedBoss or 1]
  local items = (b and b.items) or {}
  local n = #items

  FauxScrollFrame_Update(UI.sr.lootBrowser.itemScroll, n, VISIBLE_ROWS, ITEM_ROW_H)
  local offset = FauxScrollFrame_GetOffset(UI.sr.lootBrowser.itemScroll)

for r = 1, VISIBLE_ROWS do
  local idx = r + offset
  local row = UI.sr.lootBrowser.itemRows[r]

  local entry = items[idx]
  local itemID, ejLink, ejName

  if type(entry) == "table" then
    itemID = entry.itemID
    ejLink = entry.link
    ejName = entry.name
  else
    itemID = entry
  end

  if itemID then
    row:Show()

    row._itemID = itemID
    row._itemLink = ejLink

    local display
    if ejLink then
      display = ejLink
    else
      local name, link = GetItemInfo(itemID)
      row._itemLink = link
      display = link or name or ejName or ("ItemID " .. tostring(itemID))
    end

    local prefix = (itemID == UI.sr._selectedItemID) and "|cff00ff00> |r" or "  "
    row.text:SetText(prefix .. display)
  else
    row:Hide()
    row._itemID = nil
    row._itemLink = nil
  end
end

end  -- closes function UI.RefreshLootItemList (or whichever function started at ~723)

UI.sr.lootBrowser.bossScroll:SetScript("OnVerticalScroll", function(self, delta)
  FauxScrollFrame_OnVerticalScroll(self, delta, BOSS_ROW_H, UI.RefreshLootBossList)
end)

UI.sr.lootBrowser.itemScroll:SetScript("OnVerticalScroll", function(self, delta)
  FauxScrollFrame_OnVerticalScroll(self, delta, ITEM_ROW_H, UI.RefreshLootItemList)
end)



-- ============================================================
-- LEDGER FRAME
-- ============================================================

UI.ledger = MakeFrame("VRML_LedgerFrame", "VRML - +1 Ledger", 560, 420)

UI.ledger.info = MakeLabel(UI.ledger, 20, -50, "Simple +1 ledger (v1).")

UI.ledger.nameBox = MakeEditBox(UI.ledger, 20, -90, 260, 28, "Player-Name")
UI.ledger.deltaBox = MakeEditBox(UI.ledger, 300, -90, 80, 28, "1")

MakeButton(UI.ledger, "+ Add", 400, -90, function()
  local name = UI.ledger.nameBox:GetText()
  local delta = tonumber(UI.ledger.deltaBox:GetText()) or 1
  if not name or name == "" or name == "Player-Name" then
    U.Print("Enter a player name.")
    return
  end
  M.Ledger.Add(name, delta)
  UI.RefreshLedger()
end)

MakeButton(UI.ledger, "Set 0", 400, -120, function()
  local name = UI.ledger.nameBox:GetText()
  if not name or name == "" or name == "Player-Name" then
    U.Print("Enter a player name.")
    return
  end
  M.Ledger.Set(name, 0)
  UI.RefreshLedger()
end)

UI.ledger.list = CreateFrame("ScrollFrame", nil, UI.ledger, "UIPanelScrollFrameTemplate")
UI.ledger.list:SetPoint("TOPLEFT", 20, -160)
UI.ledger.list:SetSize(500, 220)

UI.ledger.content = CreateFrame("Frame", nil, UI.ledger.list)
UI.ledger.content:SetSize(500, 220)
UI.ledger.list:SetScrollChild(UI.ledger.content)

UI.ledger.rows = {}

-- ============================================================
-- Refresh / Show
-- ============================================================

function UI.RefreshSetup()
  UI.setup.status:SetText("Status: " .. (IsInRaid() and "In Raid" or "Not in Raid"))
  UI.setup.addonSeen:SetText("Addon seen: " .. tostring(M.Roster.GetAddonCount()))
  UI.setup.srStatus:SetText("SR: windowOpen=" .. tostring(VRML_DB and VRML_DB.sr and VRML_DB.sr.windowOpen) ..
    " locked=" .. tostring(VRML_DB and VRML_DB.sr and VRML_DB.sr.locked))

  EnsureLootContext()
  if not VRML_DB or not VRML_DB.lootContext then return end

  local raidEJID = VRML_DB.lootContext.raidEJID
  if raidEJID then
    UI.setup.raidValue:SetText(tostring(raidEJID))
  else
    UI.setup.raidValue:SetText("(not set)")
  end

  local diffID = VRML_DB.lootContext.difficultyID
  local diffName = "(not set)"
  if M.EJ and M.EJ.DIFFICULTIES then
    for _, d in ipairs(M.EJ.DIFFICULTIES) do
      if d.id == diffID then diffName = d.name .. " (" .. d.id .. ")" break end
    end
  else
    diffName = tostring(diffID or "(not set)")
  end
  UI.setup.diffValue:SetText(diffName)
  -- Sync dropdown display (if present)
  if UI.setup.raidDropdown then
    local raidText = "(not set)"
    if raidEJID then
      raidText = tostring(raidEJID)
      local raids = M.EJ and M.EJ.GetRaidList and M.EJ.GetRaidList() or nil
      if raids then
        local cur = tonumber(raidEJID) or raidEJID
        for _, r in ipairs(raids) do
          local rid = tonumber(r.id) or r.id
          if rid == cur then
            raidText = tostring(r.name)
            break
          end
        end
      elseif EJ_GetInstanceInfo then
        local n = EJ_GetInstanceInfo(raidEJID)
        if n then raidText = n end
      end
    end
    UIDropDownMenu_SetText(UI.setup.raidDropdown, raidText)
    UIDropDownMenu_SetSelectedValue(UI.setup.raidDropdown, raidEJID)
  end

  if UI.setup.diffDropdown then
    local diffText = "(not set)"
    if diffID then
      diffText = tostring(diffID)
      local diffs = (M.EJ and M.EJ.DIFFICULTIES) or nil
      if diffs then
        for _, d in ipairs(diffs) do
          if d.id == diffID then diffText = d.name break end
        end
      end
    end
    UIDropDownMenu_SetText(UI.setup.diffDropdown, diffText)
    UIDropDownMenu_SetSelectedValue(UI.setup.diffDropdown, diffID)
  end

end

function UI.RefreshSR()
  local snap = VRML_DB and VRML_DB.sr and VRML_DB.sr.snapshot
  if snap and snap.id then
    UI.sr.snapshotLabel:SetText("Snapshot: " .. tostring(snap.id) .. " lockedBy=" .. tostring(snap.lockedBy))
  else
    UI.sr.snapshotLabel:SetText("Snapshot: none")
  end
end

function UI.RefreshLedger()
  for _, r in ipairs(UI.ledger.rows) do r:Hide() end
  UI.ledger.rows = {}

  local ledger = (VRML_DB and VRML_DB.ledger) or {}
  local names = {}
  for n in pairs(ledger) do table.insert(names, n) end
  table.sort(names)

  local y = -10
  for i, name in ipairs(names) do
    local row = UI.ledger.rows[i]
    if not row then
      row = UI.ledger.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      UI.ledger.rows[i] = row
    end
    row:SetPoint("TOPLEFT", 10, y)
    row:SetText(name .. " : " .. tostring(ledger[name]))
    row:Show()
    y = y - 18
  end
end

function UI.ShowSetup()
  UI.setup:Show()
  UI.RefreshSetup()
end

function UI.ShowSR()
  UI.sr:Show()
  UI.RefreshSR()

  if UI.sr.lootBrowser then
    UI.sr.lootBrowser:Hide()
  end

  -- Restore original height if it was expanded
  if UI.sr._origHeight then
    UI.sr:SetHeight(UI.sr._origHeight)
  end
end



function UI.ShowLedger()
  UI.ledger:Show()
  UI.RefreshLedger()
end
