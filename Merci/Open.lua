-- Merci, Open.lua (v0.6.2): "/merci" always says what it did, and "/merci reset".
--
-- "/merci" intermittently did nothing: no window, no chat line, and the log only showed a
-- normal load. "/reload" and logout did not help; a full game exit did once. Two things could
-- make the window "shown" but invisible, and both survive /reload:
--   * Daylight UI's fade. Merci asked to go away with Daylight UI's campfire scene
--     (me.HushWithCampfire), and Daylight UI then sets the list's alpha to 0 while you sit by
--     the campfire (the log of that session shows "Welcoming Campfire"). Merci's wake only
--     lasted a second.
--   * The saved hidden flag (MerciDB.hidden) or a gate (a group, an instance, quiet...):
--     "/merci" was a toggle and said nothing, so a window that is "hidden" looked broken.
-- Now every "/merci" writes one log line with what happened and the window's state (shown,
-- visible, alpha, scale, point, flags), prints a chat line when the window can't show or
-- couldn't be made visible, and on an explicit open forces the window visible: the hidden
-- flag is cleared, and while you are by a campfire the fade is kept awake
-- (ns.FORCE_VISIBLE_SECONDS) so the list shows.
local _, ns = ...
if ns.off then return end
local try, plainNum = ns.try, ns.plainNum

ns.FORCE_VISIBLE_SECONDS = 30
local forceUntil = 0

-- ---------------------------------------------------------------------
-- The campfire scene (Daylight UI). Its state: "idle", "sitting", "resting".
-- DaylightUI_QoL is a separate addon, so it is looked up by name, guarded.
-- ---------------------------------------------------------------------
function ns.CampfireState()
  if type(GetAddOnGlobal) ~= "function" then return nil end
  local q = try(GetAddOnGlobal, "DaylightUI_QoL", "Campfire")
  if type(q) ~= "table" then return nil end
  local s = q.state
  if type(s) == "string" and not ns.issecret(s) then return s end
  return nil
end
local function sitting() return ns.CampfireState() == "sitting" end

-- v0.6.4: a "manually opened" session. Bare /merci starts it; it lasts until the X, /merci hide
-- or a hard gate (combat, group or raid, instance, dead, off) ends it. There is no timer any
-- more. While it lasts, target mode does not hide the window and the city / inn quiet gates
-- give way, so the list works.
local manualOpen = false
function ns.ManualOpen() return manualOpen end
function ns.StartManualOpen() manualOpen = true end
function ns.EndManualOpen() manualOpen = false; forceUntil = 0 end

function ns.PanelForced() return manualOpen end
function ns.ForceClear() ns.EndManualOpen() end         -- the X in target mode ends an explicit open

-- The wake function handed to Daylight UI's fade: true for a moment after something changed,
-- or while an explicit open keeps the window visible by the campfire.
function ns.PanelWake()
  if ns.FadeAwake and ns.FadeAwake("panel") then return true end
  return ns.now() < forceUntil      -- only the short pop-up after an explicit open
end

-- ---------------------------------------------------------------------
-- State of a window, for the log
-- ---------------------------------------------------------------------
local function num(v) return plainNum(v) end

-- FrameState(f): "shown=yes visible=yes alpha=1.00 scale=1.00 point=RIGHT,UIParent,RIGHT,-130,-30"
function ns.FrameState(f)
  if not f then return "not built" end
  local out = {}
  local function yn(v) if v == nil then return "?" end return v and "yes" or "no" end
  local shown = f.IsShown and try(f.IsShown, f)
  local visible = f.IsVisible and try(f.IsVisible, f)
  out[#out + 1] = "shown=" .. yn(ns.plainBool(shown))
  out[#out + 1] = "visible=" .. yn(ns.plainBool(visible))
  out[#out + 1] = "alpha=" .. (num(f.GetAlpha and try(f.GetAlpha, f)) and string.format("%.2f", num(try(f.GetAlpha, f))) or "?")
  local sc = num(f.GetScale and try(f.GetScale, f))
  out[#out + 1] = "scale=" .. (sc and string.format("%.2f", sc) or "?")
  local ok, a, rel, b, x, y = pcall(f.GetPoint, f, 1)
  if ok and type(a) == "string" then
    local relName = "UIParent"
    if rel and rel ~= UIParent and rel.GetName then relName = tostring(try(rel.GetName, rel) or "frame") end
    out[#out + 1] = string.format("point=%s,%s,%s,%s,%s", a, relName, tostring(b), tostring(num(x) or "?"), tostring(num(y) or "?"))
  else
    out[#out + 1] = "point=?"
  end
  return table.concat(out, " ")
end

local function panelFrame() return ns.PanelFrame and ns.PanelFrame() end
local function thanksFrame() return ns.PromptFrame and ns.PromptFrame() end

-- ---------------------------------------------------------------------
-- Why the list can't show (nil: it can)
-- ---------------------------------------------------------------------
-- open = true: an explicit "/merci". A saved "Merci is off" (the /merci off command, or the
-- options switch) is then lifted: the player just asked for the window.
function ns.OpenBlocker(open)
  if not panelFrame() then return "the Merci window could not be built (see the log above)" end
  if InCombatLockdown() then return "you are in combat: the game hides Merci's buttons in a fight, it comes back after" end
  if not ns.CurrentBuff() then return nil end       -- a class with no buff: status instead
  if open and ns.Get("enabled") == false then ns.Set("enabled", true); ns.Log("/merci: Merci was switched off (saved); switched it on.") end
  local on, why = ns.Gate()
  if on then return nil end
  if why == "quiet" then return "Quiet is on: the Quiet button is running. /merci wake ends it" end
  if why == "friendly nameplates are off" then return nil end   -- the window shows a button to turn them on
  -- v0.6.4: the city / inn quiet gates are soft: a typed /merci opens the window anyway.
  if why == "in a city" or why == "at an inn" then return nil end
  local text = {
    ["at an inn"] = "Merci is quiet: you're resting at an inn. Turn off 'Quiet at inns' in the options to see the list here",
    ["in a city"] = "Merci is quiet: you're resting in a city. Turn off 'Quiet in cities' in the options to see the list here",
    ["in a group"] = "Merci's buff list is off in a group or raid",
    ["in an instance"] = "Merci is off inside instances. Turn off 'Off inside instances' in the options to see the list here",
    ["dead"] = "you are dead or a ghost",
  }
  return text[why] or ("Merci is " .. tostring(why))
end

-- ---------------------------------------------------------------------
-- Force visible
-- ---------------------------------------------------------------------
-- ForceVisible(): an explicit open. Keeps Daylight UI's fade awake for a while (so a campfire
-- or a fade mode can't keep the list at 0), and brings an Opacity of 0% back to 100%.
function ns.ForceVisible()
  local f = panelFrame()
  if not f then return false end
  local fixed = {}
  forceUntil = ns.now() + ns.FORCE_VISIBLE_SECONDS
  if ns.FadeWake then ns.FadeWake("panel", ns.FORCE_VISIBLE_SECONDS) end
  if ns.Opacity and ns.Opacity("panel") < 0.05 then
    ns.Set(ns.FADE_PATH.panel .. ".opacity", 1)
    fixed[#fixed + 1] = "Its opacity was 0%, so it was set to 100%."
  end
  local a = num(f.GetAlpha and try(f.GetAlpha, f))          -- read before Merci touches it
  local op = ns.Opacity and ns.Opacity("panel") or 1
  if not ns.fadeJoined and f.SetAlpha and not InCombatLockdown() then f:SetAlpha(op) end
  if a and a < 0.05 and f.SetAlpha and not InCombatLockdown() then
    -- v0.6.5: bring it back to the Opacity setting (it used to jump to 100%), and say WHY it was
    -- at 0: usually Daylight UI's fade resting where Visible says (Only when something changes, or
    -- Fade until mouseover, rests at Faded opacity, 20% by default since 0.6.6; a campfire hushes it to 0).
    f:SetAlpha(op > 0.05 and op or 1)
    local mode = ns.Get(ns.FADE_PATH.panel .. ".mode")
    local why
    if ns.fadeJoined and (mode == "float" or mode == "always") then
      why = "Visible is '" .. (mode == "float" and "Only when something changes" or "Fade until mouseover") ..
        "' and it rests faded at " .. string.format("%d%%", (tonumber(ns.Get(ns.FADE_PATH.panel .. ".alpha")) or 0) * 100)
    elseif ns.fadeJoined then
      why = "Daylight UI's fade had it hidden, for example by a campfire"
    else
      why = "something else left it invisible"
    end
    fixed[#fixed + 1] = "It was at alpha " .. string.format("%.2f", a) .. " because " .. why .. ", so it was brought back."
  end
  return true, fixed
end

-- SavedValues(): the saved values that decide whether the list can show, for the log.
function ns.SavedValues()
  local function v(x) return tostring(x) end
  local out = {
    "hidden flag=" .. v(ns.db().hidden == true),
    "enabled=" .. v(ns.Get("enabled")),
    "opacity=" .. v(ns.Opacity and ns.Opacity("panel")),
    "fade mode=" .. v(ns.Get(ns.FADE_PATH.panel .. ".mode")),
    "scale setting=" .. v(ns.Get("panelScale")),
    "faded opacity=" .. v(ns.Get(ns.FADE_PATH.panel .. ".alpha")),
    "friendly-target trigger=" .. ((ns.TargetModeOn and ns.TargetModeOn()) and
      ("on (target pinned: " .. ((ns.TargetKey and ns.TargetKey()) and "yes" or "no") ..
       ", window open only because of the target: " .. ((ns.TargetOnly and ns.TargetOnly()) and "yes" or "no") .. ")") or "off"),
  }
  out[#out + 1] = "show at login=" .. v(ns.Get("panelLoginShow") ~= false)
  out[#out + 1] = "wake on range=" .. v(not ns.WakeRangeOn or ns.WakeRangeOn())
  if ns.SessionNotOpened and ns.SessionNotOpened() then out[#out + 1] = "not opened yet this session (autostart off; /merci opens it)" end
  local gon, gwhy = ns.Gate()
  out[#out + 1] = "gate=" .. (gon and "open" or ("closed (" .. v(gwhy) .. ")"))
  local camp = ns.CampfireState()
  if camp then out[#out + 1] = "campfire=" .. camp end
  return table.concat(out, ", ")
end

-- ---------------------------------------------------------------------
-- /merci (no word): open or hide the list, and say what happened
-- ---------------------------------------------------------------------
local function say(text) ns.Print(text) end

local function centerFrame(area, f, y)
  if not f then return false end
  if ns.moverPlaced and ns.moverPlaced[area] and ns.me and type(ns.me.ResetMover) == "function" then
    try(ns.me.ResetMover, area)
  end
  if InCombatLockdown() then return false end
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "CENTER", 0, y)
  return true
end

-- CheckPosition(f): is the window's place on the screen? A saved spot can put it outside the
-- screen (a different resolution, a mover). Returns true, or false and a reason.
function ns.CheckPosition(f)
  if not f then return false, "not built" end
  local l = f.GetLeft and num(try(f.GetLeft, f))
  local b = f.GetBottom and num(try(f.GetBottom, f))
  local w = num(f.GetWidth and try(f.GetWidth, f))
  local h = num(f.GetHeight and try(f.GetHeight, f))
  local sw = UIParent and UIParent.GetWidth and num(try(UIParent.GetWidth, UIParent))
  local sh = UIParent and UIParent.GetHeight and num(try(UIParent.GetHeight, UIParent))
  if not (l and b and w and h and sw and sh) then return true end     -- can't tell: leave it
  local r, t = l + w, b + h
  if r < 20 or l > sw - 20 or t < 20 or b > sh - 20 then return false, "off the screen" end
  return true
end

-- OpenFromCommand(): bare "/merci". It always OPENS the list (it never hides it: Merci cannot
-- tell whether the window is really visible, e.g. when Daylight UI's fade has it at alpha 0).
-- Hide it with its X or /merci hide.
function ns.OpenFromCommand()
  local f = panelFrame()
  local before = ns.FrameState(f)
  local savedBefore = ns.SavedValues()
  if not ns.CurrentBuff() then
    ns.Status()
    ns.Log("/merci: no buff to offer on this class, status printed.")
    return
  end
  local blocker = ns.OpenBlocker(true)      -- lifts a saved "Merci is off"
  if blocker and blocker:find("^Quiet is on") and not InCombatLockdown() then
    blocker = nil                           -- v0.6.4: bare /merci ends Quiet early (below)
  end
  if blocker then
    ns.Log("/merci: did not open: " .. blocker .. ". Window: " .. before .. " | saved before: " .. savedBefore)
    if blocker == "Merci's buff list is off in a group or raid" then say(blocker .. ".")
    else say("Merci window not shown: " .. blocker .. ".") end
    return
  end
  -- v0.6.4: while Quiet is running, bare /merci ends it early and brings the window back (only
  -- when nothing else stops the window, so a group, for example, still refuses as before).
  local endedQuiet = false
  if ns.IsQuiet and ns.IsQuiet() and ns.Wake then
    ns.Wake()                               -- v0.6.6: puts back the manual session from before Quiet
    endedQuiet = true
    ns.Log("/merci: Quiet ended early.")
  end
  local clearedHidden = ns.db().hidden == true
  ns.db().hidden = false
  if ns.SetSessionNotOpened then ns.SetSessionNotOpened(false) end   -- v0.6.6: opened for this session
  ns.StartManualOpen()
  local _, fixed = ns.ForceVisible()
  fixed = fixed or {}
  if clearedHidden then fixed[#fixed + 1] = "It was hidden from before." end
  local posOk, posWhy = ns.CheckPosition(f)
  if not posOk and not InCombatLockdown() then
    centerFrame("panel", f, 0)
    ns.db().pos.panel = nil
    fixed[#fixed + 1] = "It was " .. tostring(posWhy) .. ", so it was centered."
  end
  ns.RefreshPanel(true)
  local after = ns.FrameState(panelFrame())
  local camp = ns.CampfireState()
  if camp and camp ~= "idle" then fixed[#fixed + 1] = "Daylight UI's campfire scene is " .. camp .. "." end
  local note = (#fixed > 0) and (" " .. table.concat(fixed, " ")) or ""
  if endedQuiet then fixed[#fixed + 1] = "Quiet was on; it is off now." end
  ns.Log("/merci: opened the Merci window." .. note .. " Before: " .. before .. " | after: " .. after .. " | saved before: " .. savedBefore)
  local pf = panelFrame()
  local a2 = num(pf and pf.GetAlpha and try(pf.GetAlpha, pf))
  local shown2 = pf and ns.plainBool(try(pf.IsShown, pf))
  if not shown2 or (a2 and a2 < 0.05) then
    say("Merci tried to open its window but it is still not visible (" .. after .. "). Try /merci reset.")
  else
    local rows = ns.panelRowCount or 0
    local on, why = ns.Gate()
    local tail = ""
    if on and rows == 0 then tail = " No eligible players nearby."
    elseif not on and why == "friendly nameplates are off" then tail = " Friendly nameplates are off, so no players can be listed." end
    say("Merci window opened." .. note .. tail .. " (/merci hide hides it.)")
  end
end

-- HideFromCommand(): "/merci hide".
function ns.HideFromCommand()
  local before = ns.FrameState(panelFrame())
  ns.EndManualOpen()
  if ns.SoftCancelRestore then ns.SoftCancelRestore() end
  ns.SetShown(false)
  ns.Log("/merci hide: hid the Merci window. Before: " .. before)
  say("Merci window hidden. /merci shows it again.")
end

-- ---------------------------------------------------------------------
-- /merci reset
-- ---------------------------------------------------------------------
-- ResetWindow(area): one window back to its default place, 100% scale and opacity, shown
-- normally. area = "panel" or "thanks". Returns false in combat (the windows hold secure buttons).
-- The Look & Feel page's "Reset position" button calls it for its own window; /merci reset
-- does the same for both and also switches Merci back on.
function ns.ResetWindow(area)
  if InCombatLockdown() then
    ns.Log("reset " .. area .. ": not done, you are in combat.")
    say("can't reset the window in combat.")
    return false
  end
  local f = area == "panel" and panelFrame() or thanksFrame()
  local before = ns.FrameState(f)
  ns.Set(area .. "Scale", 1)
  ns.Set(ns.FADE_PATH[area] .. ".opacity", 1)
  local mode = ns.Get(ns.FADE_PATH[area] .. ".mode")
  if mode ~= nil and mode ~= "never" then ns.Set(ns.FADE_PATH[area] .. ".mode", "never") end
  if ns.ApplyLook then ns.ApplyLook(area, true, true) end
  centerFrame(area, f, area == "panel" and 0 or 200)
  ns.db().pos[area] = nil
  if area == "panel" then ns.db().posOwn = nil; ns.db().hidden = false; if ns.SetSessionNotOpened then ns.SetSessionNotOpened(false) end end
  if f and f.SetScale then f:SetScale(1) end
  if area == "panel" then ns.ForceVisible() end
  if f and f.SetAlpha then f:SetAlpha(1) end
  if area == "panel" then ns.RefreshPanel(true) elseif ns.RefreshPrompt then ns.RefreshPrompt() end
  ns.Log("reset " .. area .. ": centered, scale and opacity 100%. Before: " .. before .. " | after: " .. ns.FrameState(f))
  return true
end

function ns.ResetWindows()
  if InCombatLockdown() then
    ns.Log("/merci reset: not done, you are in combat.")
    say("can't reset the windows in combat.")
    return false
  end
  local before = ns.FrameState(panelFrame())
  if ns.Get("enabled") == false then ns.Set("enabled", true) end
  ns.ResetWindow("panel")
  ns.ResetWindow("thanks")
  ns.Log("/merci reset: windows centered, scale and opacity 100%. Before: " .. before .. " | after: " .. ns.FrameState(panelFrame()))
  say("windows reset: centered, scale and opacity 100%.")
  return true
end

-- ---------------------------------------------------------------------
-- v0.6.4: "Show on mouseover" for a faded window.
--
-- What the 0.6.3 log showed: with Visible = "Only when something changes" the buff window was
-- "shown=no" (hidden), not just at alpha 0. Daylight UI's fade only looks for the mouse on a
-- frame that is SHOWN (its overAny skips hidden frames), so a hidden window can never be woken
-- by the mouse. Merci's own hover test has the same rule.
-- Merci therefore watches the cursor itself, ten times a second, by geometry (the cursor
-- against the window's rectangle) and does not ask IsShown / IsMouseOver. If the mouse is over
-- a window that is out of sight, the window is shown again and Daylight UI's fade is woken
-- (through the `wake` we hand to RegisterFade). It stays up while the mouse is over it and fades
-- again, after the Delay, when the mouse leaves. A window that is not under the mouse is never
-- touched, and a window Merci wants hidden for a real reason stays hidden: combat, a gate (off,
-- dead, group, instance, inn, city), Quiet, "/merci hide" and the X (the saved hidden flag), and
-- (v0.6.6: target mode no longer hides it).
-- Merci does not switch the mouse off on a faded window, so clicks on it still land on it: the
-- rows are its secure buttons and turning them off would be a protected change. The window is
-- only as big as itself, so nothing outside it is affected.
-- ---------------------------------------------------------------------
local function cursorIn(f)
  if not f or not f.GetLeft or not GetCursorPosition then return false end
  local l = num(try(f.GetLeft, f)); local b = num(try(f.GetBottom, f))
  local w = num(try(f.GetWidth, f)); local h = num(try(f.GetHeight, f))
  local ok, cx, cy = pcall(GetCursorPosition)
  local x, y = ok and num(cx) or nil, ok and num(cy) or nil
  local s = num(f.GetEffectiveScale and try(f.GetEffectiveScale, f)) or 1
  if not (l and b and w and h and x and y) or s == 0 then return false end
  x, y = x / s, y / s
  return x >= l and x <= l + w and y >= b and y <= b + h
end
ns.CursorInFrame = cursorIn

-- HoverAllowed(area): may the mouse bring this window back / keep it up?
function ns.HoverAllowed(area)
  if InCombatLockdown() then return false end
  if ns.Get(ns.FADE_PATH[area] .. ".mouseover") == false then return false end
  if area == "panel" then
    if ns.db().hidden then return false end                              -- /merci hide, the X
    -- v0.6.6: autostart off and not opened yet: the mouse does not open it (unless a friendly
    -- target has opened it for now)
    if ns.SessionNotOpened and ns.SessionNotOpened() and not (ns.TargetOnly and ns.TargetOnly()) then return false end
    if ns.IsQuiet and ns.IsQuiet() then return false end
    local on, why = ns.Gate()
    local softOpen = ns.ManualOpen() and (why == "in a city" or why == "at an inn")
    if not on and why ~= "friendly nameplates are off" and not softOpen then return false end
    return true
  end
  return ns.PromptShown ~= nil and ns.PromptShown() == true                -- a thanks is waiting in the box
end

local hoverLogged = {}
local hoverFaded = {}       -- area -> seconds the cursor has been over a window that is still faded
function ns.MouseOverTick(dt)
  dt = tonumber(dt) or 0.1
  for _, area in ipairs({ "panel", "thanks" }) do
    local f = area == "panel" and panelFrame() or thanksFrame()
    if f and cursorIn(f) and ns.HoverAllowed(area) then
      if ns.plainBool(try(f.IsShown, f)) == false and not InCombatLockdown() then
        f:Show()
        if not hoverLogged[area] then
          hoverLogged[area] = true
          ns.Log("mouseover: the " .. (area == "panel" and "buff" or "thanks") .. " window was hidden; shown again because the mouse is over it.")
        end
      end
      if ns.FadeWake then ns.FadeWake(area, 0.6) end
      -- v0.6.5: Daylight UI's fade is asked to bring it back (the wake above). If after a moment
      -- the window is STILL invisible with the mouse on it, set its alpha ourselves so the mouse
      -- always works; the fade repaints it its own way when the mouse leaves.
      local a = num(f.GetAlpha and try(f.GetAlpha, f))
      if a and a < 0.05 then
        hoverFaded[area] = (hoverFaded[area] or 0) + dt
        if hoverFaded[area] >= 0.5 and f.SetAlpha and not InCombatLockdown() then
          local op = ns.Opacity and ns.Opacity(area) or 1
          f:SetAlpha(op > 0.05 and op or 1)
          ns.Debug("mouseover: the " .. area .. " window was still invisible with the mouse on it; its alpha was set directly.")
          hoverFaded[area] = 0
        end
      else
        hoverFaded[area] = 0
      end
    else
      hoverFaded[area] = 0
    end
  end
end

local watcher = CreateFrame("Frame")
local acc = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
  acc = acc + (tonumber(elapsed) or 0)
  if acc < 0.1 then return end
  local dt = acc
  acc = 0
  pcall(ns.MouseOverTick, dt)
end)

-- v0.6.4: combat is a hard gate. The refresh can't run in combat, so the combat-start event
-- ends the manual-open session.
ns.On("PLAYER_REGEN_DISABLED", function() if ns.ManualOpen() then ns.EndManualOpen() end; if ns.QuietHardGate then ns.QuietHardGate() end end)
ns.On("PLAYER_DEAD", function() if ns.ManualOpen() then ns.EndManualOpen(); if ns.RefreshPanel then ns.RefreshPanel() end end; if ns.QuietHardGate then ns.QuietHardGate() end end)

-- ---------------------------------------------------------------------
-- v0.6.4: entering / leaving a city or inn with "Quiet in cities" / "Quiet at inns".
--
-- If the window was open and you run into a city, it goes inactive there (it fades
-- out smoothly, it is not hidden abruptly), and when you leave the city it comes back if it was
-- there before. A typed /merci while already in the city opens it (manual session) as before.
--
--   * The "soft place" is: resting in a city / at an inn with the matching option on.
--   * A change of that state counts only when it has lasted SOFT_DEBOUNCE seconds, so a
--     hearth, a flight landing, a loading screen or a flickering resting flag does nothing.
--   * On entering: remember whether the window was up and whether it was a manual session,
--     end the manual session (a session started outside does not survive), fade the window
--     out over SOFT_FADE seconds, then hide it. MerciDB.hidden is not touched.
--   * On leaving: if the window was up before and he did not close it (X), use /merci hide or
--     start Quiet meanwhile, bring it back in its prior state (manual or normal), and wake
--     the fade so it appears.
-- ---------------------------------------------------------------------
ns.SOFT_DEBOUNCE = 2
ns.SOFT_FADE = 1.0

local function softPlace()
  local _, why = ns.Gate()
  return why == "in a city" or why == "at an inn"
end
ns.SoftPlace = softPlace

local inside = false          -- the settled state
local pending, pendingSince = nil, 0
local saved = nil             -- { shown = , manual = } remembered when entering
local fading = nil            -- { t = , from = }

local function panelUp()
  local f = panelFrame()
  return f ~= nil and ns.plainBool(try(f.IsShown, f)) == true
end

local function enterSoft()
  -- v0.6.6: a window that is only up because a friendly is targeted was not "up" before
  saved = { shown = panelUp() and not (ns.TargetOnly and ns.TargetOnly()), manual = ns.ManualOpen() }
  if ns.ManualOpen() then ns.EndManualOpen() end
  local f = panelFrame()
  if saved.shown and f and f.SetAlpha and not InCombatLockdown() then
    fading = { t = 0, from = num(try(f.GetAlpha, f)) or 1 }
  elseif ns.RefreshPanel then
    ns.RefreshPanel()
  end
  ns.Debug("entered a city or inn: buff window " .. (saved.shown and "fades out" or "was not up"))
end

local function leaveSoft()
  local s = saved
  saved = nil
  fading = nil
  local f = panelFrame()
  if f and f.SetAlpha and not InCombatLockdown() then f:SetAlpha(ns.Opacity and ns.Opacity("panel") or 1) end
  if s and s.shown and not ns.db().hidden and not (ns.IsQuiet and ns.IsQuiet()) then
    if s.manual then ns.StartManualOpen() end
    if ns.FadeWake then ns.FadeWake("panel") end
    ns.Debug("left the city or inn: buff window back" .. (s.manual and " (manual session)" or ""))
  end
  if ns.RefreshPanel then ns.RefreshPanel() end
end

-- SoftTick(dt): called from the watcher ten times a second.
function ns.SoftTick(dt)
  local now = softPlace()
  if now ~= inside then
    if pending ~= now then pending, pendingSince = now, ns.now()
    elseif ns.now() - pendingSince >= ns.SOFT_DEBOUNCE then
      inside = now
      pending = nil
      if inside then enterSoft() else leaveSoft() end
    end
  else
    pending = nil
  end
  if fading then
    local f = panelFrame()
    fading.t = fading.t + dt
    local k = math.min(1, fading.t / ns.SOFT_FADE)
    if f and f.SetAlpha then f:SetAlpha(fading.from * (1 - k)) end
    if k >= 1 then
      fading = nil
      if ns.RefreshPanel then ns.RefreshPanel() end
      if f and f.SetAlpha then f:SetAlpha(ns.Opacity and ns.Opacity("panel") or 1) end   -- ready for next time
    end
  end
end

-- While inside the soft place, a typed /merci is the manual session (already). Closing it with
-- the X or /merci hide, or starting Quiet, cancels the restore.
function ns.SoftCancelRestore() if saved then saved.shown = false end end
function ns.SoftInside() return inside end
function ns.SoftFading() return fading ~= nil end

local softWatcher = CreateFrame("Frame")
local softAcc = 0
softWatcher:SetScript("OnUpdate", function(_, elapsed)
  softAcc = softAcc + (tonumber(elapsed) or 0)
  if softAcc < 0.1 then return end
  local dt = softAcc
  softAcc = 0
  pcall(ns.SoftTick, dt)
end)
