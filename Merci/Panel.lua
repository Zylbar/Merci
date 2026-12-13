-- Merci, Panel.lua: the "Merci" popup with the nearby players who lack your buff.
--
-- Each row is a SECURE button: only secure buttons may cast a spell from a click.
-- Proven on Forever (Dec 8): a nameplate token as the button's unit never casts, but a
-- macro that targets the player by full name does. So every row runs:
--   /stopmacro [combat]
--   /targetexact First Last
--   /cast [@target,help,nodead] <Buff>
--   /targetlasttarget      (or /cleartarget when you had no target before)
-- The last line is chosen in PreClick, just before the click acts, because only then
-- do we know whether you have a target. Secure attributes can only change out of combat.
local _, ns = ...
if ns.off then return end

local try, isTrue = ns.try, ns.isTrue
local ROW_H, HEAD_H, FOOT_H, WIDTH = 24, 56, 30, 280   -- HEAD_H 56 (v0.4.2): header row, buff name line, status line
local panel, rows, status, platesBtn, quietBtn, minus, plus, ticker = nil, {}, nil, nil, nil, nil, nil, nil
local moverPlaced = false   -- Daylight UI's mover owns the panel's position

-- Merci v0.4.5: the Shift-click buff is NOT chosen inside the macro any more.
-- On Forever, a Shift-click or a right-click on a row only dimmed the list and cast
-- nothing, even on people without the main buff. The row set
-- type1/type2 + macrotext1/macrotext2 and put [mod:shift] inside the macro text. The
-- secure button looks up the action for the click's button AND modifiers, so a modified
-- click looks for "shift-type1" first; and a [mod:...] condition inside a macro run from
-- a click is not dependable. Now each kind of click has its own attribute:
--   type1 / macrotext1              plain left-click: the main buff
--   shift-type1 / shift-macrotext1  Shift + left-click: the alternate (or the main buff
--                                   when no alternate is set, so Shift never kills a click)
-- No right-click attributes at all: a right-click on a row does nothing.
-- MacroFor(full, spellName): the by-name macro for one spell, no conditions.
function ns.MacroFor(full, spellName)
  local hadTarget = isTrue(try(UnitExists, "target"))
  return "/stopmacro [combat]\n/targetexact " .. full .. "\n/cast [@target,help,nodead] " .. spellName
    .. "\n" .. (hadTarget and "/targetlasttarget" or "/cleartarget")
end

local RIGHT_ATTRS = { "type2", "macrotext2", "shift-type2", "shift-macrotext2" }

-- ArmMacro(button, full, plainSpell, shiftSpell): out of combat only.
--   full = nil            -> clear every click attribute (the click does nothing)
--   plainSpell = nil      -> plain left-click does nothing (only Shift-click casts)
--   shiftSpell = nil      -> Shift-click does nothing
function ns.ArmMacro(b, full, plainSpell, shiftSpell)
  if InCombatLockdown() then return nil end
  -- shiftSpell == false: Shift + left does nothing (v0.4.6: the person already has the
  -- alternate). nil with a plain spell (Buff Back): Shift + left does the same as plain.
  if shiftSpell == false then shiftSpell = nil
  elseif shiftSpell == nil and plainSpell ~= nil then shiftSpell = plainSpell end
  local plain = (full and plainSpell) and ns.MacroFor(full, plainSpell) or nil
  local shift = (full and shiftSpell) and ns.MacroFor(full, shiftSpell) or nil
  local key = (plain or "-") .. "|" .. (shift or "-")
  if b._merciArmed == key and b._merciRightCleared then return plain or shift end
  b._merciArmed = key
  b._merciRightCleared = true
  b:SetAttribute("type1", plain and "macro" or nil); b:SetAttribute("macrotext1", plain)
  b:SetAttribute("shift-type1", shift and "macro" or nil); b:SetAttribute("shift-macrotext1", shift)
  for _, a in ipairs(RIGHT_ATTRS) do b:SetAttribute(a, nil) end
  return plain or shift
end

-- ArmedText(button): the macros a row would run, for the debug log.
function ns.ArmedText(b)
  local p, sh = b:GetAttribute("macrotext1"), b:GetAttribute("shift-macrotext1")
  return "left: " .. ((p or "none"):gsub("\n", " / ")) .. " | shift-left: " .. ((sh or "none"):gsub("\n", " / "))
end

-- ---------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------
-- flash(row): a quick red blink: "that click did nothing".
local function flash(r)
  if not r.flash then
    r.flash = r:CreateTexture(nil, "OVERLAY")
    r.flash:SetAllPoints()
  end
  local c = ns.Color("BAD")
  r.flash:SetColorTexture(c[1], c[2], c[3], 0.5)
  r.flash:Show()
  C_Timer.After(0.25, function() r.flash:Hide() end)
end

-- ---------------------------------------------------------------------
-- Row click lock (v0.4)
-- A second click while the first cast is still on the global cooldown makes the game say
-- "Spell is not ready yet". So after a row is clicked, the WHOLE list is locked for
-- ROW_LOCK seconds: every row's macro is cleared (out of combat, so allowed) and the rows
-- are dimmed. The lock ends by itself, or at once when the game answers the cast with an
-- error (see UI_ERROR_MESSAGE in Scan.lua), and then the list is painted again.
-- ---------------------------------------------------------------------
ns.ROW_LOCK = 1.5
local lockUntil = 0
local lockToken = 0

function ns.ListLocked() return lockUntil > ns.now() end

-- UnlockRows(): end the lock now (a cast error came back, or the time is up).
function ns.UnlockRows()
  if lockUntil == 0 then return end
  lockUntil = 0
  if ns.RefreshPanel then ns.RefreshPanel() end
end

-- LockRows(sec): lock the whole list. The row macros are cleared by the repaint below.
function ns.LockRows(sec)
  sec = sec or ns.ROW_LOCK
  lockUntil = ns.now() + sec
  lockToken = lockToken + 1
  local mine = lockToken
  for i = 1, 5 do
    local r = rows[i]
    if r then
      ns.ArmMacro(r, nil, nil)
      r:SetAlpha(0.4)
    end
  end
  ns.Log("List locked for", sec, "s after a click.")
  C_Timer.After(sec + 0.05, function()
    if mine == lockToken and lockUntil ~= 0 and lockUntil <= ns.now() then
      lockUntil = 0
      ns.RefreshPanel()
    end
  end)
end

-- castable(s, b): can a plain click on this row cast the main buff now? Returns true, or
-- false and a reason that reads well after the name ("<name> <reason>: not casting.").
-- Looks at the person's live range (the list may be up to 2 s old).
local function castable(s, b)
  if s.has == true then return false, "already has " .. b.name end
  local u = ns.FindUnit(s)
  if not u then return false, "is not nearby any more" end
  if ns.RangeOf(u, b) == false then return false, "is out of range" end
  return true
end

-- shiftCastable(s, alt): can a Shift-click cast the alternate? true, or false and a reason.
local function shiftCastable(s, alt)
  if s.hasAlt == true then return false, "already has " .. alt.name end
  local u = ns.FindUnit(s)
  if not u then return false, "is not nearby any more" end
  if ns.RangeOf(u, alt) == false then return false, "is out of range" end
  return true
end

-- altName(): the Shift-click buff's name, or nil when none is set / known.
local function altName()
  local a = ns.AltBuff and ns.AltBuff()
  return a and a.name or nil
end
ns.AltName = altName

-- RowSpells(s, b): which spell a plain left-click and a Shift + left-click run on this row.
--   plain: the main buff, unless the person has it
--   shift: the alternate when one is set and the person lacks it; with no alternate set,
--          the same as plain
local function rowSpells(s, b)
  local alt = ns.AltBuff and ns.AltBuff()
  local plain = (s.has ~= true) and b.name or nil
  local shift
  if alt then
    shift = (s.hasAlt ~= true) and alt.name or false
  else
    shift = plain
  end
  return plain, shift, alt
end
ns.RowSpells = rowSpells

local function shiftHeld()
  return IsShiftKeyDown ~= nil and isTrue(try(IsShiftKeyDown))
end

local function rowPreClick(self, button)
  -- Wrapped in pcall: an error here must never stop the secure click.
  local ok, err = pcall(function()
    -- v0.6.6: every click on a row gets an outcome line, at least in the debug log.
    local who = "row " .. tostring(self.index)
    if button ~= nil and button ~= "LeftButton" then
      ns.Debug("click on " .. who .. ", button " .. tostring(button) .. ": ignored (only a left-click casts)")
      return
    end
    local s = ns.slots[self.index]
    local b = ns.CurrentBuff()
    if s then who = who .. " (" .. tostring(s.full) .. ")" end
    if InCombatLockdown() then ns.Debug("click on " .. who .. ": ignored, you are in combat"); return end
    if not s then
      ns.Debug("click on " .. who .. ": row is stale (nobody on it any more), refreshing the list")
      if not InCombatLockdown() then ns.RefreshPanel() end
      return
    end
    if not b then ns.Debug("click on " .. who .. ": ignored, no buff to offer"); return end
    local shift = shiftHeld()
    -- v0.6.5: every click on a row is noted first (debug), so a "not casting" line below always
    -- has its trigger beside it. This is a real click on the row (or another addon or a macro
    -- clicking the button); nothing in Merci presses a row by itself.
    ns.Debug("click on row " .. tostring(self.index) .. " (" .. tostring(s.full) .. "), button " .. tostring(button) ..
      (shift and ", Shift held" or ""))
    local plain, shiftSpell, alt = rowSpells(s, b)
    local can, why
    local spell
    if shift and alt then
      can, why = shiftCastable(s, alt)
      spell = alt
    else
      can, why = castable(s, b)
      spell = b
    end
    if can then
      local need, have = ns.NeedMana(spell)
      if need then can, why = false, "needs " .. need .. " mana (you have " .. have .. ")" end
    end
    if not can then
      -- This kind of click has nothing to cast. Clear the macro BEFORE the secure click
      -- runs; the other kind of click keeps its own attribute until the next repaint...
      -- so clear only the attribute for THIS click.
      if shift then
        self:SetAttribute("shift-type1", nil); self:SetAttribute("shift-macrotext1", nil)
      else
        self:SetAttribute("type1", nil); self:SetAttribute("macrotext1", nil)
      end
      self._merciArmed = nil
      flash(self)
      -- one line per person per 10 s (clicking a dim row over and over)
      ns.clickNoted = ns.clickNoted or {}
      local nk = tostring(s.key) .. why
      if ns.now() - (ns.clickNoted[nk] or -99) >= 10 then
        ns.clickNoted[nk] = ns.now()
        ns.Log(s.full .. " " .. why .. ": not casting.")
      else
        -- v0.6.6: a repeat within 10 s is not written to the normal log, but the debug log
        -- still says what happened, so no click is silent.
        ns.Debug("click on " .. who .. ": " .. why .. ", not casting (repeat within 10 s)")
      end
      return
    end
    if ns.ListLocked() then
      -- Both kinds of click are locked for 1.5 s after a click.
      ns.ArmMacro(self, nil, nil)
      ns.Debug((shift and "Shift-click" or "click") .. " ignored: the list is locked after the last click")
      return
    end
    ns.ArmMacro(self, s.full, plain, shiftSpell)
    self._merciCast = true
    ns.pending = { key = s.key, guid = s.guid, full = s.full, name = s.name, t = ns.now(),
      shift = shift and alt ~= nil, spell = spell.name, altName = alt and alt.name or nil, mainName = b.name }
    ns.WatchResult(ns.pending)
    ns.Debug((shift and "Shift-click " or "click ") .. s.full, ns.ArmedText(self))
    if not (plain or shiftSpell) then ns.Debug("click on " .. who .. ": nothing armed for this click") end
  end)
  if not ok then ns.Debug("PreClick error:", err) end
end

local function makeRow(i)
  local b = CreateFrame("Button", "MerciRow" .. i, panel, "SecureActionButtonTemplate")
  b.index = i
  b:SetHeight(ROW_H)
  b:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -(HEAD_H + (i - 1) * ROW_H))   -- v0.6.2: layoutRows() places them
  b:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
  b:RegisterForClicks("LeftButtonUp")   -- v0.4.5: left only; right-click does nothing
  b:SetAttribute("useOnKeyDown", false)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.bg:SetColorTexture(1, 1, 1, 0.04)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(1, 1, 1, 0.08)
  b.dot = b:CreateTexture(nil, "OVERLAY")       -- range: green in range, red out, grey unknown
  b.dot:SetSize(8, 8)
  b.dot:SetPoint("LEFT", 6, 0)
  b.name = ns.Text(b, "body", "LEFT")
  b.name:SetPoint("LEFT", 20, 0)
  b.name:SetPoint("RIGHT", b, "RIGHT", -92, 0)
  b.name:SetWordWrap(false)
  b.tag = ns.Text(b, "small", "RIGHT")          -- check mark when buffed, "gone?" when missing
  b.tag:SetPoint("RIGHT", -56, 0)
  b.lvl = ns.Text(b, "small", "RIGHT")
  b.lvl:SetPoint("RIGHT", -6, 0)
  b.lvl:SetWidth(46)
  -- v0.6.2: the Look page's text settings reach these texts.
  ns.LookText("panel", b.name, "body"); ns.LookText("panel", b.tag, "small"); ns.LookText("panel", b.lvl, "small")
  b:SetScript("PreClick", rowPreClick)
  b:SetScript("PostClick", function(self, button)
    -- The secure click has run. If it was a real cast, lock the whole list for a moment.
    if button ~= nil and button ~= "LeftButton" then return end
    if self._merciCast then
      self._merciCast = nil
      pcall(ns.LockRows, ns.ROW_LOCK)
    end
    C_Timer.After(1.2, function() ns.RefreshPanel() end)
  end)
  b:SetScript("OnEnter", function(self)
    local s = ns.slots[self.index]
    if not (s and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(s.full)
    GameTooltip:AddLine("Level " .. ns.show(s.level) .. " " .. ns.ClassName(s.class), 1, 1, 1)
    GameTooltip:AddLine("Click to buff. Your target comes back afterwards. Greyed rows can't be cast.", 0.8, 0.8, 0.8, true)
    local alt = altName()
    if alt then GameTooltip:AddLine("Shift-click: " .. alt, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end; ns.PanelLeft() end)
  b:Hide()
  return b
end

-- ---------------------------------------------------------------------
-- The panel
-- ---------------------------------------------------------------------
-- Where the player put the list. With Daylight UI's mover we hand the new spot to DUI
-- (me.SaveMover, DUI 1.25+), so it is the SAME place the Unlock Frames handle uses. If that
-- call isn't there (older DUI), or there is no DUI mover, we keep our own copy in MerciDB.
local function savePos()
  if moverPlaced and ns.me and ns.me.SaveMover then
    if ns.try(ns.me.SaveMover, "panel") ~= false then ns.db().posOwn = nil; return end
  end
  local a, _, b, x, y = panel:GetPoint(1)
  if a then ns.db().pos.panel = { a, b, x, y }; ns.db().posOwn = true end
end

-- Hover: is the mouse over the list? (IsMouseOver is the modern call; MouseIsOver the old one.)
local function hovering()
  if not (panel and panel:IsShown()) then return false end
  if panel.IsMouseOver then return ns.isTrue(try(panel.IsMouseOver, panel)) end
  if MouseIsOver then return ns.isTrue(try(MouseIsOver, panel)) end
  return false
end
ns.Hovering = hovering

-- PanelLeft(): the mouse may have left the list: catch up at once (the list was frozen).
-- Moving from the panel onto one of its rows also fires OnLeave, so we check after a beat.
function ns.PanelLeft()
  C_Timer.After(0.05, function() if panel and not hovering() then ns.RefreshPanel() end end)
end

local function build()
  if panel then return end
  -- SecureHandlerStateTemplate lets the game itself hide the panel when combat starts
  -- (a frame holding secure buttons can't be hidden by addon code during combat).
  panel = CreateFrame("Frame", "MerciPanel", UIParent, "SecureHandlerStateTemplate,BackdropTemplate")
  panel:SetSize(WIDTH, HEAD_H + ROW_H + FOOT_H)
  panel:SetFrameStrata("MEDIUM")
  panel:SetClampedToScreen(true)
  ns.LookSkin("panel", panel, { window = true })    -- v0.6.2: background / border from the Look page

  panel:EnableMouse(true)
  panel:SetScript("OnLeave", function() ns.PanelLeft() end)

  -- Title bar: a plain left-drag moves the whole list, also when Daylight UI's mover owns it
  -- (v0.6.4; it used to need Ctrl). The drop is saved where the mover saves.
  local bar = CreateFrame("Frame", nil, panel)
  bar:SetHeight(24)
  bar:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
  bar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -92, 0)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function()
    if InCombatLockdown() then return end
    panel:SetMovable(true)
    panel:StartMoving()
    panel.dragging = true
  end)
  bar:SetScript("OnDragStop", function()
    if not panel.dragging then return end
    panel.dragging = nil
    panel:StopMovingOrSizing()
    savePos()
  end)
  bar:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Merci")
    if panel.buffName and panel.buffName._merciFull then
      GameTooltip:AddLine(panel.buffName._merciFull, 0.9, 0.9, 0.9)
    end
    GameTooltip:AddLine("Drag the title or the border to move this list.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine("Right-click for settings.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  -- v0.4.2: right-click on the title opens Merci's options. Left-drag (Ctrl+drag with the DUI
  -- mover) still moves the list: a drag is registered for the left button only.
  bar:SetScript("OnMouseUp", function(_, button)
    if button ~= "RightButton" then return end
    if InCombatLockdown() then ns.Print("settings can't be opened in combat.") return end
    if ns.OpenOptions then ns.OpenOptions() end
  end)
  bar:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  panel.bar = bar

  -- v0.6.4: the border strips (6 px) drag the list too, with a plain left-click.
  panel.dragHandles = ns.DragHandles(panel, {
    start = function(f)
      f:SetMovable(true)
      f:StartMoving()
      f.dragging = true
    end,
    stop = function(f)
      if not f.dragging then return end
      f.dragging = nil
      f:StopMovingOrSizing()
      savePos()
    end,
  })

  local title = ns.Text(panel, "head", "LEFT")
  title:SetPoint("TOPLEFT", 10, -8)
  title:SetPoint("RIGHT", panel, "RIGHT", -96, 0)
  title:SetWordWrap(false)
  title:SetText("Merci")
  title:SetTextColor(ns.Accent())
  panel.title = title
  ns.LookText("panel", title, "head")
  -- v0.4.2: the buff's name on its own line under the header row (the header has "Merci" on
  -- the left and Rescan on the right), so long names like "Power Word: Fortitude" fit.
  local buffName = ns.Text(panel, "small", "LEFT")
  buffName:SetPoint("TOPLEFT", 10, -25)
  buffName:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
  buffName:SetWordWrap(false)
  panel.buffName = buffName
  ns.LookText("panel", buffName, "small")

  status = ns.Text(panel, "small", "LEFT")
  status:SetPoint("TOPLEFT", 10, -40)
  status:SetPoint("RIGHT", panel, "RIGHT", -30, 0)
  status:SetWordWrap(false)
  ns.LookText("panel", status, "small")
  local close = ns.Close(panel, function() ns.ClosePanel() end)
  close:SetPoint("TOPRIGHT", -6, -6)

  -- Rescan: look again right now (the list also looks every 2 seconds and when a nameplate
  -- appears or goes). A click here always updates, even though the mouse is over the list.
  local rescan = ns.Button(panel, "Rescan", 18)
  rescan:SetWidth(52)
  rescan:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -34, -6)
  rescan:SetScript("OnClick", function() ns.RefreshPanel(true, true) end)
  panel.rescan = rescan

  for i = 1, 5 do rows[i] = makeRow(i) end

  -- Footer: Quiet for N minutes, with a - / + spinner.
  quietBtn = ns.Button(panel, "Be quiet for 5 minutes", 20)
  quietBtn:SetWidth(170)
  quietBtn:SetPoint("BOTTOMLEFT", 10, 6)
  quietBtn:SetScript("OnClick", function()
    -- pcall: an error here must be visible in the log, not swallowed
    local ok, err = pcall(function()
      if ns.IsQuiet() then ns.Wake() else ns.Quiet(ns.Get("quietMinutes")) end
    end)
    if not ok then ns.Log("Quiet button error:", err) end
  end)
  minus = ns.Button(panel, "-", 20); minus:SetWidth(22)
  minus:SetPoint("LEFT", quietBtn, "RIGHT", 4, 0)
  plus = ns.Button(panel, "+", 20); plus:SetWidth(22)
  plus:SetPoint("LEFT", minus, "RIGHT", 2, 0)
  local function spin(d)
    local m = math.max(1, math.min(60, (ns.Get("quietMinutes") or 5) + d))
    ns.Set("quietMinutes", m)
    ns.RefreshPanel()
  end
  minus:SetScript("OnClick", function() spin(-1) end)
  plus:SetScript("OnClick", function() spin(1) end)
  -- Shown instead of the rows while friendly nameplates are off.
  platesBtn = ns.Button(panel, "Turn them on", 20)
  platesBtn:SetWidth(110)
  platesBtn:SetPoint("TOPLEFT", 10, -HEAD_H)
  platesBtn:SetScript("OnClick", function()
    if InCombatLockdown() then return end
    try(SetCVar, "nameplateShowFriendlyPlayers", "1")
    ns.Log("Friendly player nameplates turned on.")
    ns.RefreshPanel()
  end)
  platesBtn:Hide()

  -- Placement: Daylight UI's movers (/dui unlock) when there, else drag it.
  local placed = false
  if ns.me and ns.me.RegisterMover then
    placed = ns.try(ns.me.RegisterMover, panel, "panel", "Merci: buff list",
      ns.PANEL_DEFAULT, { page = "Merci.look" }) == true
  end
  moverPlaced = placed
  ns.moverPlaced.panel = placed
  local own = ns.db().pos.panel
  if placed then
    -- Only when DUI can't save a Ctrl+drag (no me.SaveMover) do we put our own saved spot back.
    if own and ns.db().posOwn and not (ns.me and ns.me.SaveMover) then
      panel:ClearAllPoints(); panel:SetPoint(own[1], UIParent, own[2], own[3], own[4])
    end
  else
    if own then panel:SetPoint(own[1], UIParent, own[2], own[3], own[4])
    else
      local d = ns.PANEL_DEFAULT
      panel:SetPoint(d[1], d[2], d[3], d[4], d[5])
    end
    panel:SetMovable(true)
  end

  -- The game hides the panel in combat, and shows it again after; our next refresh
  -- then hides it again if Merci should be off.
  -- v0.3: no trailing "; show" (it would re-show a panel Merci hid on purpose). After combat,
  -- PLAYER_REGEN_ENABLED refreshes and decides.
  if RegisterStateDriver then pcall(RegisterStateDriver, panel, "visibility", "[combat] hide") end
  -- The footer buttons sit above the secure rows, so a row can never cover them. Done last,
  -- and inside pcall: a failure here must never stop the rest of the panel from being built
  -- (a half-built panel would leave the list empty).
  pcall(function()
    local base = panel.GetFrameLevel and panel:GetFrameLevel()
    if type(base) ~= "number" then return end
    for _, fb in ipairs({ quietBtn, minus, plus }) do
      if fb.SetFrameLevel then fb:SetFrameLevel(base + 10) end
    end
  end)

  panel:Hide()
  if ns.ApplyLook then pcall(ns.ApplyLook, "panel", false, true) end   -- v0.6.2: fonts, scale, background
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------
-- v0.6.2: layoutRows(used): where each row sits and which way round its pieces are.
--   Grow direction down: the first person is the top row. Up: the first person is the bottom
--   row (the rows in use are stacked against the footer).
--   Flip left/right: the range dot, name, check mark and level swap sides.
-- Rows are secure buttons: out of combat only (RefreshPanel never runs in combat).
local function layoutRows(used)
  if InCombatLockdown() or not panel then return end
  local up = ns.Get("panelGrow") == "up"
  local flip = ns.Get("panelFlip") == true
  used = math.max(1, used or 1)
  for i = 1, 5 do
    local r = rows[i]
    if r then
      local slot = (up and i <= used) and (used - i + 1) or i
      local sig = (flip and "f" or "n") .. slot
      if r._merciLay ~= sig then
        r._merciLay = sig
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -(HEAD_H + (slot - 1) * ROW_H))
        r:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
        r.dot:ClearAllPoints(); r.name:ClearAllPoints(); r.tag:ClearAllPoints(); r.lvl:ClearAllPoints()
        if flip then
          r.dot:SetPoint("RIGHT", -6, 0)
          r.name:SetPoint("RIGHT", -20, 0)
          r.name:SetPoint("LEFT", r, "LEFT", 92, 0)
          r.name:SetJustifyH("RIGHT")
          r.tag:SetPoint("LEFT", 56, 0); r.tag:SetJustifyH("LEFT")
          r.lvl:SetPoint("LEFT", 6, 0); r.lvl:SetJustifyH("LEFT")
        else
          r.dot:SetPoint("LEFT", 6, 0)
          r.name:SetPoint("LEFT", 20, 0)
          r.name:SetPoint("RIGHT", r, "RIGHT", -92, 0)
          r.name:SetJustifyH("LEFT")
          r.tag:SetPoint("RIGHT", -56, 0); r.tag:SetJustifyH("RIGHT")
          r.lvl:SetPoint("RIGHT", -6, 0); r.lvl:SetJustifyH("RIGHT")
        end
      end
    end
  end
end

-- v0.6.2: Preview (Look page). Sample people on the rows for a few seconds. The rows get no
-- macro (nothing can be cast from them) and the real list is not touched.
local previewUntil = 0
function ns.PanelPreviewing() return ns.now() < previewUntil end
local PREVIEW_PEOPLE = {
  { full = "Aelia Brightwater", class = "PRIEST", level = 42, inRange = true, has = false, key = "preview1" },
  { full = "Bram Stonefist", class = "WARRIOR", level = 38, inRange = true, has = false, key = "preview2" },
  { full = "Cora Windrunner", class = "HUNTER", level = 51, inRange = true, has = true, key = "preview3" },
  { full = "Dain Ironvale", class = "PALADIN", level = 33, inRange = false, has = false, key = "preview4" },
  { full = "Elia Moonwhisper", class = "DRUID", level = 29, inRange = true, has = false, key = "preview5" },
}
local function previewSlots()
  local out = {}
  for i, p in ipairs(PREVIEW_PEOPLE) do out[i] = p end
  return out
end

local function paintRows(b, size, preview)
  local GOOD, BAD, OFF = ns.Color("GOOD"), ns.Color("BAD"), ns.Color("OFF")
  local last = 0
  -- v0.6.5: not enough mana for the left-click buff: rows dim and a click does nothing.
  -- (Shift-click's own spell is checked on its own.)
  local needMain, haveMana
  local alt = ns.AltBuff and ns.AltBuff()
  local needAlt
  if not preview and b then
    needMain, haveMana = ns.NeedMana(b)
    needAlt = alt and ns.NeedMana(alt) or nil
  end
  ns.manaShort = needMain
  ns.manaShortHave = haveMana
  for i = 1, 5 do
    local r, s = rows[i], ns.slots[i]
    if s and i <= size then
      last = i
      r.name:SetText(s.full)
      r.name:SetTextColor(ns.NameColor("panel", s.class))
      r.lvl:SetText("L" .. ns.show(s.level))
      local c = (s.inRange == true and GOOD) or (s.inRange == false and BAD) or OFF
      r.dot:SetColorTexture(c[1], c[2], c[3], 1)
      if (s.miss or 0) > 0 then r.tag:SetText("gone?")
      elseif s.has == true then r.tag:SetText("|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t")
      else r.tag:SetText("") end
      r:SetAlpha((ns.RowSpent(s) or ns.ListLocked() or needMain) and 0.4 or 1)
      -- Only a row that can be cast now gets its macros. Out of range or missing: no macro,
      -- so a click does nothing (PreClick then flashes the row and logs). Already has the
      -- main buff but not the Shift-click buff (v0.4.5): dimmed, plain left does nothing,
      -- Shift + left casts the alternate.
      if preview then
        ns.ArmMacro(r, nil, nil)          -- a sample: nothing to cast
      elseif s.inRange ~= false and (s.miss or 0) == 0 and not ns.ListLocked() then
        local plain, shiftSpell = rowSpells(s, b)
        if needMain then plain = nil end
        if alt then
          if needAlt and shiftSpell == alt.name then shiftSpell = false end
        elseif needMain then
          shiftSpell = nil                       -- no alternate: Shift + left runs the main buff
        end
        if plain or shiftSpell then ns.ArmMacro(r, s.full, plain, shiftSpell) else ns.ArmMacro(r, nil, nil) end
      else
        ns.ArmMacro(r, nil, nil)
      end
      if not r:IsShown() then r:Show() end
    else
      ns.ArmMacro(r, nil, nil)
      if r:IsShown() then r:Hide() end
    end
  end
  return last
end

-- ---------------------------------------------------------------------
-- Quiet (v0.3 rework). While quiet: no rows, "Quiet — m:ss" with a live countdown and a
-- Wake button; thanks prompts and Automatic sends are suspended. It ends by itself.
-- ---------------------------------------------------------------------
function ns.IsQuiet() return (ns.quietUntil or 0) > ns.now() end

local quietTicker
local function stopQuietTicker() if quietTicker then quietTicker:Cancel(); quietTicker = nil end end

local function countdownText()
  local left = math.max(0, math.ceil(ns.quietUntil - ns.now()))
  return string.format("Quiet \226\128\148 %d:%02d", math.floor(left / 60), left % 60)
end


-- RefreshPanel(force): redraw. While the mouse is over the list it only refreshes the facts
-- (range dot, check mark) and keeps every row where it is; force = true (the Rescan button)
-- does a full update anyway.
-- manual = true: the Rescan button was clicked; the scan summary goes to the log.
-- setStatus(text, color): only touch the status line when something changed, so the
-- window doesn't visibly flicker every refresh.
-- setBuffName(name): the buff's name on its own line. If it is wider than the line (a very
-- long name, or a large font), it is shortened with "..." and the full name is kept for the
-- title tooltip.
local function setBuffName(name)
  local fs = panel.buffName
  if not fs then return end
  if fs._merciFull == name then return end
  fs._merciFull = name
  fs:SetText(name)
  local avail = WIDTH - 20
  local w = fs.GetStringWidth and fs:GetStringWidth()
  if type(w) == "number" and w > avail and #name > 3 then
    local cut = name
    while #cut > 1 do
      cut = cut:sub(1, -2)
      fs:SetText(cut .. "...")
      w = fs:GetStringWidth()
      if type(w) ~= "number" or w <= avail then break end
    end
  end
end

local function setStatus(text, color)
  if status._merciText ~= text then status._merciText = text; status:SetText(text) end
  if color and status._merciColor ~= color then status._merciColor = color; status:SetTextColor(color[1], color[2], color[3]) end
end

local lastPanelError
-- PaintedRows(): what the list shows right now, one entry per row frame: shown?, name, whether
-- a click would cast (its macro is armed), and the dimming. Used by /merci why.
function ns.PaintedRows()
  local out = {}
  for i = 1, 5 do
    local r = rows[i]
    if r and r:IsShown() then
      out[#out + 1] = { index = i, name = (ns.slots[i] and ns.slots[i].full) or "?",
        armed = (r:GetAttribute("macrotext1") or r:GetAttribute("shift-macrotext1")) ~= nil, grey = ns.slots[i] and ns.RowSpent(ns.slots[i]) or false }
    end
  end
  return out
end
function ns.LastPanelError() return lastPanelError end
ns.PanelFrame = function() return panel end   -- v0.6.0: for the fade (Fade.lua)

-- v0.6.0: "something changed" for the fade = a person who wasn't in the list a moment ago.
-- v0.6.5: ... or a listed person who has just become someone you can buff (came into range),
-- and the window coming back after it was away (a group, instance, combat, dead, Quiet...).
-- Before, only a brand new name counted, so someone listed out of range who walked up never
-- woke the faded window, and a window that came back after a gate stayed faded.
ns.LIST_WAKE_SECONDS = 3
local listedKeys = {}            -- key -> true: could be buffed at the last scan
local awayFromList = false       -- the list was not being built (a gate, a hide) since the last scan
local function offerable(s)
  return s.has ~= true and s.inRange ~= false and (s.miss or 0) == 0
end
-- v0.6.6: "Wake when someone buffable comes in range" (panelWakeRange, default on).
function ns.WakeRangeOn() return ns.Get("panelWakeRange") ~= false end
-- v0.6.6: "Show buff list at login" off: the list is "not opened yet this session" until a bare
-- /merci (or /merci reset) opens it. Not saved, and not the saved hidden flag: a reload is a login.
local sessionNotOpened = false
function ns.SetSessionNotOpened(v) sessionNotOpened = v == true end
function ns.SessionNotOpened() return sessionNotOpened and ns.CurrentBuff() ~= nil end
local function noticeNewPeople()
  local now, fresh = {}, false
  for i = 1, 5 do
    local s = ns.slots[i]
    if s and s.key and offerable(s) then
      now[s.key] = true
      if not listedKeys[s.key] then fresh = true end
    end
  end
  listedKeys = now
  local back = false
  if awayFromList then
    awayFromList = false
    back = true                                           -- back from a gate: show it for a moment
  end
  -- v0.6.6: with the range wake off, newcomers and new names do not wake it; a return from a
  -- gate still does (a restore, like leaving a city).
  if back then fresh = true elseif not ns.WakeRangeOn() then fresh = false end
  if fresh and ns.FadeWake then ns.FadeWake("panel", ns.LIST_WAKE_SECONDS) end
end
function ns.ListAway() awayFromList = true; listedKeys = {} end
-- ---------------------------------------------------------------------
-- "Show with friendly target" (setting panelTargetShow, default OFF). Reworked in v0.6.6.
--
-- Off: nothing here runs; the window is the nearby list.
-- On: an ADDITIVE trigger, not a filter. With no target the window follows the normal rules
-- (open, faded, or closed by the X, /merci hide, Quiet, a gate...), exactly as with the setting
-- off. When you target a friendly player the list would offer (a player, not you, friendly,
-- alive, passes the level / class / PvP filters, lacks your buff, is in range):
--   * that player is pinned as the TOP row, the other people nearby follow (up to Max shown);
--   * if the window would otherwise be closed (the X or /merci hide, a city or inn with the quiet
--     option on), it OPENS for the target, even if Merci was never opened this session;
--   * when the target is dropped, changes to someone who is not eligible, or gets your buff, the
--     window goes back to the state it would have had anyway: if it was open (faded or not) it
--     stays open, if only the target opened it, it closes again. Nothing is remembered; each
--     refresh works out "would it be open without the target?". Switching from one eligible
--     friendly to another keeps whatever state it was in.
-- Rules that still apply:
--   * Hard gates win (combat, group or raid, instance, dead, Merci off).
--   * Quiet wins: a target does not open the window while Quiet is running.
--   * A city or inn is a soft gate: targeting a friendly there counts as intent and opens it.
--   * The saved hidden flag (MerciDB.hidden) is NEVER written by target mode.
--   * The X on a window that only the target opened closes it for that target (no hidden flag);
--     it opens again for the next target. The X on a window that was open anyway is the normal X
--     (it sets the hidden flag) and also dismisses the current target.
--   * "Visible" (Daylight UI's fade) still decides how solid a shown window is; a new pinned
--     target wakes the fade for a moment.
-- ---------------------------------------------------------------------
ns.TARGET_OOR_SECONDS = 6
local targetState = { key = nil, oorSince = nil, dismissed = nil }
function ns.TargetModeOn() return ns.Get("panelTargetShow") == true end
function ns.TargetKey() return targetState.key end

-- TargetPick(b): the targeted friendly as a list candidate, or nil when the window should not
-- be open for it. Reads the target like a nameplate unit (Describe is secret-value safe).
function ns.TargetPick(b)
  local pick
  if b and isTrue(try(UnitExists, "target")) then
    local c = ns.Describe("target", b)
    if c and c.key ~= targetState.dismissed and c.has == false then
      local open = targetState.key == c.key
      if c.inRange == true then
        targetState.oorSince = nil
        pick = c
      elseif open and c.inRange ~= true then
        -- open already: a target that steps out of range (or whose range can't be read for a
        -- moment) stays; only a long stretch out of range closes it
        if c.inRange == false then targetState.oorSince = targetState.oorSince or ns.now()
        else targetState.oorSince = nil end
        if not targetState.oorSince or ns.now() - targetState.oorSince < ns.TARGET_OOR_SECONDS then pick = c end
      end
    end
  end
  if pick then
    if targetState.key ~= pick.key and ns.FadeWake then ns.FadeWake("panel", ns.LIST_WAKE_SECONDS or 3) end   -- seen for a moment, then Visible / Delay
    targetState.key = pick.key
  else
    targetState.key, targetState.oorSince = nil, nil
  end
  return pick
end

-- PinTarget(c, size): put the target in row 1 and the rest of the list after it.
local function pinTarget(c, size)
  local out = { c }
  for i = 1, 5 do
    local s = ns.slots[i]
    if s and s.key ~= c.key and #out < size then out[#out + 1] = s end
  end
  c.miss, c.oor, c.done = 0, 0, 0
  for i = 1, 5 do ns.slots[i] = out[i] end
end

-- ClosePanel(): the X on the window.
-- v0.6.6: the window is "target only" when it is open just because a friendly is targeted
-- (it would be closed without the target). The X then only dismisses it for that target. In every
-- other case it is the ordinary X (saved hidden flag, ends a manual session); with target mode on
-- it also dismisses the current target so the window does not pop straight back open.
local targetOnly = false
function ns.TargetOnly() return targetOnly end
function ns.ClosePanel()
  if ns.SoftCancelRestore then ns.SoftCancelRestore() end
  if ns.TargetModeOn() and targetState.key then
    targetState.dismissed = targetState.key
  end
  if ns.TargetModeOn() and targetOnly then
    ns.RefreshPanel(true)
    return
  end
  ns.SetShown(false)
end

function ns.TargetChanged()
  targetState.dismissed = nil
  if ns.TargetModeOn() then C_Timer.After(0, function() ns.RefreshPanel() end) end
end

function ns.RefreshPanel(force, manual)
  if not panel or InCombatLockdown() then return end
  local hold = (force ~= true) and hovering()
  local ok, err = pcall(function()
    -- v0.6.2: the Look page's Preview: samples on the rows for a few seconds.
    if ns.PanelPreviewing() then
      local b = ns.CurrentBuff()
      panel.title:SetText("Merci")
      setBuffName(b and b.name or "Your buff")
      platesBtn:SetShown(false)
      local saved = ns.slots
      ns.slots = previewSlots()
      local size = math.max(1, math.min(5, ns.Get("listSize") or 4))
      local pok, used = pcall(paintRows, b or {}, size, true)
      ns.slots = saved
      if not pok then error(used) end
      setStatus("Preview: samples, nothing here casts.", ns.Color("WARN"))
      ns.SetButtonText(quietBtn, "Be quiet for " .. (ns.Get("quietMinutes") or 5) .. " minutes")
      layoutRows(used)
      local ph = HEAD_H + math.max(used, 1) * ROW_H + FOOT_H
      if panel._merciHeight ~= ph then panel._merciHeight = ph; panel:SetHeight(ph) end
      if not panel:IsShown() then panel:Show() end
      return
    end
    local on, why = ns.Gate()
    local b = ns.CurrentBuff()
    -- v0.6.6: autostart off: closed until a bare /merci this session, like the saved hidden flag
    -- for the normal rules (a friendly target still opens it, for that target only).
    local userWants = not ns.db().hidden and not ns.SessionNotOpened()
    -- v0.6.4: Quiet hides the buff window completely (it used to show "Quiet — m:ss").
    local quiet = false
    local plates = why == "friendly nameplates are off"
    -- v0.6.3: target mode. The pinned target (nil when the setting is off).
    local targetMode = ns.TargetModeOn()
    -- v0.6.6: the target is looked at whenever the gate is open or soft (a city or inn). Hard
    -- gates and Quiet are never overridden. The saved hidden flag does not stop it either: a
    -- friendly target opens a closed window.
    local softGate = why == "in a city" or why == "at an inn"
    local pinned = (targetMode and b and (on or softGate)) and ns.TargetPick(b) or nil
    if targetMode and not pinned and targetState.key then targetState.key = nil end
    -- v0.6.4: a manually opened window (bare /merci) stays: target mode and the soft city / inn
    -- quiet gates do not hide it. A hard gate ends the manual session.
    local manualSession = ns.ManualOpen and ns.ManualOpen() or false
    local soft = softGate
    if manualSession and not on and not soft and why ~= "friendly nameplates are off" and why ~= "quiet" then
      if ns.EndManualOpen then ns.EndManualOpen() end
      if ns.QuietHardGate then ns.QuietHardGate() end
      manualSession = false
    end
    if ns.SoftFading and ns.SoftFading() and soft and userWants then
      return                                   -- v0.6.4: fading out on entering a city: leave it be
    end
    -- Without the target: would the window be open? (the normal rules, unchanged by target mode)
    local baseShow = userWants and (on or plates or (manualSession and soft))
    targetOnly = (not baseShow) and pinned ~= nil
    if not baseShow and not pinned then
      paintRows(b or {}, 0)
      panel:Hide()
      awayFromList = true; listedKeys = {}
      if manual then ns.GateSummary(userWants and why or "you hid the Merci window (/merci shows it)", true) end
      return
    end
    panel.title:SetText("Merci")
    setBuffName(b and b.name or "")
    local used = 0
    platesBtn:SetShown(plates)
    if on or (soft and (manualSession or pinned)) then
      local st = {}
      ns.UpdateModel(hold, st)
      local sizeNow = math.max(1, math.min(5, ns.Get("listSize") or 4))
      if pinned and not (hold and ns.slots[1] and ns.slots[1].key == pinned.key) then pinTarget(pinned, sizeNow) end
      noticeNewPeople()
      -- The summary: always on Rescan, and whenever nothing was listed while plates are visible.
      local rowsShown = 0
      for i = 1, 5 do if ns.slots[i] then rowsShown = rowsShown + 1 end end
      st.rows = rowsShown
      ns.panelRowCount = rowsShown
      if manual or ((st.listed or 0) == 0 and (st.plates or 0) > 0) then ns.LogSummary(st, manual) end
      local size = math.max(1, math.min(5, ns.Get("listSize") or 4))
      used = paintRows(b, size)
      local low, pct = ns.LowMana()
      if ns.manaShort and used > 0 then
        setStatus("Low mana: " .. ns.manaShort .. " needed, " .. tostring(ns.manaShortHave) .. " left", ns.Color("BAD"))
      elseif low then
        local c = ns.Color("BAD")
        setStatus("Low mana (" .. pct .. "%)", c)
      elseif used == 0 then
        -- v0.6.2: an empty list says so plainly.
        setStatus("No eligible players nearby", ns.Color("LABEL"))
      else
        setStatus("Click a name to buff.", ns.Color("LABEL"))
      end
    else
      paintRows(b or {}, 0)
      ns.panelRowCount = 0
      awayFromList = true; listedKeys = {}
      if manual then ns.GateSummary(why, true) end
      local c = ns.Color("WARN")
      if quiet then
        setStatus(countdownText(), c)
      else
        setStatus("Friendly nameplates are off.", c)
        used = 2
      end
    end
    ns.SetButtonText(quietBtn, "Be quiet for " .. (ns.Get("quietMinutes") or 5) .. " minutes")
    layoutRows(used)
    local h = HEAD_H + math.max(used, 1) * ROW_H + FOOT_H
    if panel._merciHeight ~= h then panel._merciHeight = h; panel:SetHeight(h) end
    if not panel:IsShown() then panel:Show() end
  end)
  if not ok and err ~= lastPanelError then
    lastPanelError = err
    ns.Log("panel error:", err)   -- always in the log (v0.3): a silent error here leaves the list empty
  end
end

-- PreviewPanel(seconds): the Look page's Preview button.
function ns.PreviewPanel(seconds)
  seconds = tonumber(seconds) or 8
  if InCombatLockdown() then ns.Print("can't preview in combat."); return false end
  previewUntil = ns.now() + seconds
  if ns.FadeWake then ns.FadeWake("panel", seconds + 1) end       -- shown, even if its fade would hide it
  ns.RefreshPanel(true)
  C_Timer.After(seconds + 0.2, function() ns.RefreshPanel(true) end)
  return true
end

local quietSaved = nil           -- v0.6.6: { manual, shown } from before Quiet (not saved across a reload)
-- After Quiet: put back the manual session and wake the window if it was up before.
local function restoreAfterQuiet()
  local s = quietSaved
  quietSaved = nil
  -- a hard gate that happened during Quiet (combat, death) ended the session: leave it ended
  if s and s.manual and not s.hardEnded and ns.StartManualOpen then ns.StartManualOpen() end
  local on, why = ns.Gate()
  local up = ns.db().hidden ~= true and (on or why == "friendly nameplates are off"
    or ((why == "in a city" or why == "at an inn") and ns.ManualOpen and ns.ManualOpen()))
  if s and s.shown and up and ns.FadeWake then ns.FadeWake("panel", ns.LIST_WAKE_SECONDS or 3) end
  local note
  if ns.db().hidden == true then note = "the window stays hidden (you hid it)"
  elseif not up then note = "the window stays hidden for now: " .. tostring(why)
  elseif s and not s.shown then note = "the window was not up before Quiet"
  else note = "buff window back as it was before Quiet" .. (s and s.manual and " (manual session)" or "") end
  return note
end
ns.QuietSaved = function() return quietSaved end
-- called when a hard gate ends the manual session
function ns.QuietHardGate() if quietSaved then quietSaved.hardEnded = true end end

function ns.Quiet(minutes)
  minutes = tonumber(minutes) or tonumber(ns.Get("quietMinutes")) or 5
  minutes = math.max(1, math.min(60, minutes))
  ns.quietUntil = ns.now() + minutes * 60
  -- v0.6.6: Quiet only pauses the window. Remember whether a manual (/merci) session was running
  -- and whether the window was up, and put that back when Quiet ends. Quiet no longer cancels the
  -- city restore either: the state from before Quiet is what should come back.
  quietSaved = { manual = ns.ManualOpen and ns.ManualOpen() or false,
                 shown = panel ~= nil and panel:IsShown() == true }
  ns.Log("Quiet for", minutes, "min.")
  stopQuietTicker()
  -- one tick a second only while quiet, for the countdown; it also ends quiet on time
  quietTicker = C_Timer.NewTicker(1, function()
    if not ns.IsQuiet() then
      stopQuietTicker()
      ns.quietUntil = 0
      local note = restoreAfterQuiet()
      ns.Log("Awake:", note .. ".")
      ns.RefreshPanel()
      if ns.ResumeThanks then ns.ResumeThanks() end
    elseif not InCombatLockdown() then
      ns.RefreshPanel()
    end
  end)
  if ns.SuspendThanks then ns.SuspendThanks() end
  ns.RefreshPanel()
end

function ns.Wake()
  local was = ns.IsQuiet()
  stopQuietTicker()
  ns.quietUntil = 0
  if was then ns.Log("Awake:", restoreAfterQuiet() .. ".") end
  ns.RefreshPanel()
  if was and ns.ResumeThanks then ns.ResumeThanks() end
end

-- SetShown(on): the player's own show/hide (/merci, the close X). Remembered.
function ns.SetShown(on)
  if not on and ns.TargetModeOn() and targetState.key then targetState.dismissed = targetState.key end
  if not on and ns.EndManualOpen then ns.EndManualOpen() end
  if not on and ns.SoftCancelRestore then ns.SoftCancelRestore() end
  ns.db().hidden = not on
  if InCombatLockdown() then ns.Print("will update after combat.") return end
  ns.RefreshPanel()
end
function ns.TogglePanel() ns.SetShown(ns.db().hidden == true) end

-- Start: build the panel and tick every 2 seconds (the tick does nothing in combat).
ns.On("PLAYER_LOGIN", function()
  local built, berr = pcall(build)
  if not built then ns.Log("The buff list window could not be built:", berr) end
  if ns.Get("autoPlates") and not ns.PlatesOn() and not InCombatLockdown() then
    try(SetCVar, "nameplateShowFriendlyPlayers", "1")
  end
  if not ns.PlatesOn() then
    ns.Print("is paused: friendly player nameplates are off. The Merci window has a button to turn them on.")
  end
  -- A wrapper: the game passes the ticker object to the callback, which must not count as "force".
  ticker = C_Timer.NewTicker(ns.TICK, function() ns.RefreshPanel() end)
  -- v0.6.6: autostart off (buff classes): closed from the first frame, until a bare /merci.
  if ns.CurrentBuff() and ns.Get("panelLoginShow") == false then ns.SetSessionNotOpened(true) end
  ns.RefreshPanel()
  -- v0.6.6: autostart. A moment later, so the panel is built and joined to Daylight UI's fade
  -- (Fade.lua registers it in its own PLAYER_LOGIN handler): show the list woken, so it is seen
  -- and then fades after the Delay. No manual session: the normal gates (city / inn quiet,
  -- combat, group...) and the saved hidden flag decide as usual.
  C_Timer.After(1, function() if ns.LoginShow then ns.LoginShow() end end)
end)

-- LoginShow(): "Show buff list at login". Buff classes only.
function ns.LoginShow()
  if not ns.CurrentBuff() then return end
  if ns.Get("panelLoginShow") == false then
    ns.SetSessionNotOpened(true)
    ns.RefreshPanel()
    ns.Log("Login: show buff list at login is off: the list stays closed until you type /merci.")
    return
  end
  if ns.db().hidden == true then ns.Log("Login: the buff list stays closed, it was closed with the X or /merci hide."); return end
  ns.RefreshPanel()
  if panel and panel:IsShown() then
    if ns.FadeWake then ns.FadeWake("panel", ns.LIST_WAKE_SECONDS or 3) end
    ns.Log("Login: the buff list opened at login and will fade after the Delay.")
  else
    local _, why = ns.Gate()
    ns.Log("Login: the buff list did not open at login: " .. tostring(why) .. ".")
  end
end
local function soon()
  C_Timer.After(0.2, function()
    -- v0.3: don't Show() here first. The refresh below shows the panel itself when Merci
    -- should be on, so a panel that stays hidden (combat just ended while Merci is off,
    -- quiet in a city...) doesn't flash for a moment.
    ns.RefreshPanel()
  end)
end

-- A nameplate appeared or went: look again soon, but at most about every 0.3 s however many
-- plates change at once (a busy city fires a lot of these).
local scanQueued = false
local function plateChanged()
  if scanQueued then return end
  scanQueued = true
  C_Timer.After(0.3, function() scanQueued = false; ns.RefreshPanel() end)
end
ns.On("PLAYER_TARGET_CHANGED", function() ns.TargetChanged() end)
-- the target gained or lost an aura (it got the buff): look again soon (target mode only)
ns.On("UNIT_AURA", function(_, unit)
  if ns.plainStr(unit) == "target" and ns.TargetModeOn() then plateChanged() end
end)
ns.On("NAME_PLATE_UNIT_ADDED", plateChanged)
ns.On("NAME_PLATE_UNIT_REMOVED", plateChanged)
ns.On("PLAYER_REGEN_ENABLED", soon)
-- v0.6.5: mana changes redraw the rows only when "enough mana for the buff" flips, at most twice a second.
local lastPowerCheck, lastShort = 0, nil
ns.On("UNIT_POWER_UPDATE", function(_, unit)
  if unit ~= "player" then return end
  local t = ns.now()
  if t - lastPowerCheck < 0.5 then return end
  lastPowerCheck = t
  local b = ns.CurrentBuff()
  if not b or not panel or not panel:IsShown() then return end
  local short = ns.NeedMana(b) ~= nil
  if short ~= lastShort then
    lastShort = short
    if not InCombatLockdown() then ns.RefreshPanel() end
  end
end)
ns.On("PLAYER_REGEN_DISABLED", function() awayFromList = true; listedKeys = {} end)
ns.On("GROUP_ROSTER_UPDATE", soon)
ns.On("PLAYER_ENTERING_WORLD", soon)
ns.On("ZONE_CHANGED_NEW_AREA", soon)
ns.On("PLAYER_UPDATE_RESTING", soon)
ns.On("CVAR_UPDATE", soon)
