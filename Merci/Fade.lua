-- Merci, Fade.lua (v0.6.0, the "1.1" fade): the buff list fades like the rest of Daylight UI.
--
-- The thanks window (v0.6.3): it joins the fade too, as the area "thanks", so its Look & Feel
-- box has the same Opacity / Visible / Faded opacity / Show on mouseover rows as the buff
-- window. Its "something changes" is a NEW THANKS appearing in the box (ns.FadeWake("thanks")).
-- The window is only on screen while a thanks waits, and the thanks has its own Timeout
-- (Thanks.lua) which keeps counting while the window is faded. The default (Always) changes
-- nothing. Without Daylight UI's fade the window only has Opacity, applied by Merci.
--
-- With Daylight UI (its API has me.RegisterFade): the buff list joins Daylight UI's own fade
-- engine as the area "panel", with its choices saved in Merci's settings at
-- fadePanel: { opacity, mode, alpha, mouseover, target, targetEnemy, delay }.
-- Daylight UI then owns their alpha: Opacity, Visible (Always, Fade out of combat, Fade in
-- combat, Fade until mouseover, Only when something changes), Faded opacity, Show on
-- mouseover, Show with a target / Only enemies, Delay, fade groups, the campfire and flight
-- paths all work as for its own frames. Default mode "never" (Always): no change.
--
-- "Something changes" is told through the `wake` function we hand to RegisterFade (never the
-- internal DUI.Fade.Wake). It returns true for WAKE_SECONDS after a new person appears in the
-- list, or a thanks was sent automatically. Daylight UI keeps the area shown while wake is
-- true and fades it its Delay later.
--
-- Combat: both windows keep their "[combat] hide" visibility driver (they hold secure
-- buttons), so in a fight they are hidden whatever the fade says. "Only when something
-- changes" therefore means, for Merci: mouseover plus changes, out of combat.
--
-- Without Daylight UI, with a Daylight UI that has no RegisterFade, or when Merci's options
-- could not be added to Daylight UI: no fading. Only the Opacity slider of each window is
-- used, applied here with SetAlpha (100% = fully shown, the default).
local _, ns = ...
if ns.off then return end

ns.FADE_PATH = { panel = "fadePanel", thanks = "fadeThanks" }
ns.WAKE_SECONDS = 1
local wakeUntil = { panel = 0, thanks = 0 }
ns.fadeJoined = false           -- the buff window is in Daylight UI's fade
ns.fadeJoinedThanks = false     -- v0.6.3: the thanks window too

-- FadeWake(area): something in that window changed; show it for a moment.
function ns.FadeWake(area, seconds)
  if wakeUntil[area] == nil then return end
  wakeUntil[area] = math.max(wakeUntil[area], ns.now() + (seconds or ns.WAKE_SECONDS))   -- v0.6.2: optional length (Preview)
end
function ns.FadeAwake(area) return ns.now() < (wakeUntil[area] or 0) end

-- CanFade(): Daylight UI's fade engine is there for plugins.
function ns.CanFade() return ns.me ~= nil and type(ns.me.RegisterFade) == "function" end

local function frameOf(area)
  if area == "panel" then return ns.PanelFrame and ns.PanelFrame() end
  return ns.PromptFrame and ns.PromptFrame()
end

-- The frames list handed to Daylight UI: one reused table.
local lists = { panel = {}, thanks = {} }
local function framesFn(area)
  return function()
    local list = lists[area]
    local f = frameOf(area)
    list[1] = f or nil
    return list
  end
end

-- JoinFade(): register the buff list with Daylight UI (once, at login).
function ns.JoinFade()
  if ns.fadeJoined or not (ns.CanFade() and ns.moduleReady) then return false end
  local okPanel = ns.try(ns.me.RegisterFade, { key = "panel", scope = ns.NAME, path = ns.FADE_PATH.panel,
    frames = framesFn("panel"), wake = function() return ns.PanelWake and ns.PanelWake() or ns.FadeAwake("panel") end,
    -- v0.6.4: Merci's own mouse test (geometry, works on a hidden window, honors the real hides)
    over = function() return ns.CursorInFrame ~= nil and ns.HoverAllowed ~= nil and ns.HoverAllowed("panel") and ns.CursorInFrame(frameOf("panel")) end }) == true
  ns.fadeJoined = okPanel
  if ns.fadeJoined then
    ns.fadeJoinedThanks = ns.try(ns.me.RegisterFade, { key = "thanks", scope = ns.NAME, path = ns.FADE_PATH.thanks,
      frames = framesFn("thanks"), wake = function() return ns.FadeAwake("thanks") end,
      over = function() return ns.CursorInFrame ~= nil and ns.HoverAllowed ~= nil and ns.HoverAllowed("thanks") and ns.CursorInFrame(frameOf("thanks")) end }) == true
  end
  if ns.fadeJoined and type(ns.me.HushWithCampfire) == "function" then
    ns.try(ns.me.HushWithCampfire, true)          -- away with the campfire, like DUI's own frames
  end
  ns.Debug("Daylight UI fade:", ns.fadeJoined and "joined" or "not available", "thanks:", ns.fadeJoinedThanks and "joined" or "no")
  if not ns.fadeJoined or not ns.fadeJoinedThanks then ns.ApplyOpacity() end
  return ns.fadeJoined
end

-- Opacity(area): the saved Opacity, 0..1 (100% when missing or broken).
function ns.Opacity(area)
  local v = tonumber(ns.Get(ns.FADE_PATH[area] .. ".opacity"))
  if not v then return 1 end
  return math.max(0, math.min(1, v))
end

-- ApplyPromptOpacity(): without Daylight UI's fade for the thanks window, Merci sets its alpha
-- to its Opacity (the outer window: its inside follows it).
function ns.ApplyPromptOpacity()
  if ns.fadeJoinedThanks then return end
  local f = frameOf("thanks")
  if f and f.SetAlpha then f:SetAlpha(ns.Opacity("thanks")) end
end

-- ApplyOpacity(): each window's only when Daylight UI's fade doesn't own its alpha.
function ns.ApplyOpacity()
  ns.ApplyPromptOpacity()
  if ns.fadeJoined then return end
  local f = frameOf("panel")
  if f and f.SetAlpha then f:SetAlpha(ns.Opacity("panel")) end
end

-- ---------------------------------------------------------------------
-- Option rows, with Daylight UI's own wording ("Opacity & fade" card).
-- fadeOnly rows only make sense with Daylight UI's fade; the fallback page skips them.
-- ---------------------------------------------------------------------
ns.FADE_MODES = { never = "Always", ooc = "Fade out of combat", combat = "Fade in combat",
  always = "Fade until mouseover", float = "Only when something changes" }
ns.FADE_MODE_ORDER = { "never", "ooc", "combat", "always", "float" }
ns.PANEL_FADE_MODES = { never = "Always", always = "Fade until mouseover", float = "Only when something changes" }
ns.PANEL_FADE_MODE_ORDER = { "never", "always", "float" }

-- MigratePanelFadeMode(): v0.6.4: a saved Visible of "Fade out of combat" (ooc) or "Fade in
-- combat" (combat) becomes "Always" (never), for the buff window and the thanks window.
function ns.MigratePanelFadeMode()
  local changed = false
  for _, area in ipairs({ "panel", "thanks" }) do
    local key = ns.FADE_PATH[area] .. ".mode"
    local m = ns.Get(key)
    if m == "ooc" or m == "combat" then
      ns.Set(key, "never")
      changed = true
    end
  end
  return changed
end

function ns.FadeItems(area, extraOff)
  local prefix = ns.FADE_PATH[area] .. "."
  local what = area == "panel" and "the buff window" or "the thanks window"
  local change = area == "panel" and "someone new appears in the list, or a thanks was sent automatically" or "a new thanks appears"
  local function pageOff(get) return extraOff ~= nil and extraOff(get) == true end
  local function off(get) return pageOff(get) or (get(prefix .. "mode") or "never") == "never" end
  local items = {
    { type = "slider", key = prefix .. "opacity", label = "Opacity", min = 0, max = 1, step = 0.05, unit = "%",
      desc = "How solid " .. what .. " is while shown, whatever the fade does. At 0 it never shows, even under the mouse.",
      disabled = pageOff },
  }
  if not ns.CanFade() then return items end
  -- v0.6.4: the buff window is always hidden in combat and in a group, so its Visible dropdown
  -- leaves out the two combat-based choices, and so does the thanks window (both hide in combat).
  local modes, order
  modes, order = ns.PANEL_FADE_MODES, ns.PANEL_FADE_MODE_ORDER   -- v0.6.4: both boxes
  local more = {
    { type = "dropdown", key = prefix .. "mode", label = "Visible", values = modes, order = order,
      fallback = "never", fadeOnly = true, disabled = pageOff,
      desc = "Fade out of combat: fades a while after a fight. Fade in combat: fades a while into a fight (Merci hides in a fight anyway, so this works like Always). Fade until mouseover: stays faded until your mouse is over it. Only when something changes: gone until your mouse is over it or " .. change .. ". In a fight Merci is always hidden, because the game protects its buttons." .. (area == "thanks" and " A thanks keeps counting down its Timeout while the window is faded." or "") },
    { type = "slider", key = prefix .. "alpha", label = "Faded opacity", min = 0, max = 0.9, step = 0.05, unit = "%",
      fadeOnly = true, disabled = off, desc = "How far it fades. At 0 it disappears fully. Never more than Opacity." },
    { type = "toggle", key = prefix .. "mouseover", label = "Show on mouseover", fadeOnly = true, disabled = off,
      desc = "Comes back while your mouse is over it." },
    { type = "slider", key = prefix .. "delay", label = "Delay", min = 0, max = 30, step = 0.5, fadeOnly = true, disabled = off,
      desc = "How long it waits before it fades, in seconds: after your mouse leaves it, or after " .. change .. "." },
  }
  for _, it in ipairs(more) do items[#items + 1] = it end
  return items
end

ns.On("PLAYER_LOGIN", function()
  -- Panel.lua builds the list at PLAYER_LOGIN first (it registered earlier).
  if not ns.JoinFade() then ns.ApplyOpacity() end
  ns.MigratePanelFadeMode()
end)
