-- Merci (DaylightUI Plugin), Core.lua
-- The shared namespace, the link to Daylight UI, and small "safe" helpers.
--
-- Every file of an addon gets the same two values from the game: the addon's folder
-- name and a private table. `local ADDON, ns = ...` catches them. We put everything
-- Merci shares between its files into `ns` (the namespace), so nothing leaks into the
-- global space where another addon could clash with it.
local ADDON, ns = ...

ns.ADDON = ADDON
ns.NAME = "Merci"                -- our plugin and module name inside Daylight UI
ns.VERSION = "0.6.3"

-- ---------------------------------------------------------------------
-- Daylight UI. Merci is a DUI plugin, but if DUI's API is missing or a
-- different major version, Merci still runs: plain frames, a Blizzard
-- Settings page and its own saved settings (MerciDB). ns.DUI is nil then.
-- ---------------------------------------------------------------------
local DUI = DaylightUI
local API = DUI and DUI.API
if API and API.major == 1 and type(DUI.RegisterPlugin) == "function" then
  -- pcall: a "protected call". If RegisterPlugin errors, we get false + the message
  -- instead of a Lua error popup, and simply run without Daylight UI.
  local ok, plugin = pcall(DUI.RegisterPlugin, DUI, ns.NAME, {
    addon = ADDON,
    needs = { 1, 23 },           -- 1.23: me.Get / me.Set, custom rows (1.22), movers with settings buttons
    color = "e6b86a",
    short = "Merci",
    blurb = "Buff strangers with a click, and thank the people who buff you.",
  })
  if ok and plugin and plugin.off then
    -- The player switched Merci off in General > Plugins (or DUI is too old): stay off.
    ns.off = true
    return
  end
  if ok then
    ns.DUI, ns.API = DUI, API
    ns.me = type(API.For) == "function" and API.For(ns.NAME) or nil
  end
end

-- ---------------------------------------------------------------------
-- Secret-safe helpers. Forever (modern client rules) can hand an addon a
-- "secret" value: we may pass it to SetText, but never compare it, join it
-- with .. or do math on it. These helpers turn anything into either a plain
-- value or nil, so the rest of Merci never touches a secret by accident.
-- ---------------------------------------------------------------------
local issecret = issecretvalue or function() return false end
local issecrettbl = issecrettable or function() return false end
ns.issecret, ns.issecrettbl = issecret, issecrettbl

-- try(fn, ...): call fn under pcall; on error return nil (and never raise).
function ns.try(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c, d, e, f = pcall(fn, ...)
  if not ok then return nil end
  return a, b, c, d, e, f
end

function ns.plainStr(v)
  if type(v) == "string" and not issecret(v) then return v end
  return nil
end
function ns.plainNum(v)
  if type(v) == "number" and not issecret(v) then return v end
  return nil
end
function ns.plainBool(v)
  if type(v) == "boolean" and not issecret(v) then return v end
  return nil
end
-- isTrue(v): true only for a real, non-secret true.
function ns.isTrue(v) return ns.plainBool(v) == true end
-- plainTable(v): a real table we may index (not secret).
function ns.plainTable(v)
  if type(v) == "table" and not issecrettbl(v) then return v end
  return nil
end
-- show(v): text for the log, never touching a secret's contents.
function ns.show(v)
  if issecret(v) then return "<secret>" end
  return tostring(v)
end

-- now(): seconds since the client started (for timers and cooldowns).
function ns.now() return (GetTime and GetTime()) or 0 end

-- Print one line to the chat window, tagged "Merci".
function ns.Print(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = ns.show((select(i, ...))) end
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffe6b86aMerci|r " .. table.concat(parts, " "))
  end
end

-- ---------------------------------------------------------------------
-- A tiny event hub. Each file can listen with ns.On(event, fn) without
-- making its own frame. fn(event, ...) gets the event's arguments.
-- ---------------------------------------------------------------------
local hub = CreateFrame("Frame")
local listeners = {}
function ns.On(event, fn)
  if not listeners[event] then
    listeners[event] = {}
    -- Some events don't exist on every client; registering them could error, so pcall.
    pcall(hub.RegisterEvent, hub, event)
  end
  table.insert(listeners[event], fn)
end
hub:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(listeners[event] or {}) do
    -- One listener failing must never stop the others, so each runs under pcall.
    local ok, err = pcall(fn, event, ...)
    if not ok and ns.Debug then ns.Debug("error in", event, err) end
  end
end)

-- ---------------------------------------------------------------------
-- Look helpers: Daylight UI's look when it's there, plain frames when not.
-- ---------------------------------------------------------------------
function ns.Skin(frame, opts)
  if ns.API and ns.API.Skin then
    if pcall(ns.API.Skin, frame, opts or {}) then return true end
    -- v0.6.2: a Daylight UI that can't take our own look table still skins the frame.
    if opts and opts.look then
      local plain = {}
      for k, v in pairs(opts) do if k ~= "look" then plain[k] = v end end
      if pcall(ns.API.Skin, frame, plain) then return true end
    end
  end
  -- Fallback: a dark backdrop. BackdropTemplate frames have SetBackdrop.
  if frame.SetBackdrop then
    local alpha = 0.9
    if opts and type(opts.bgAlpha) == "number" then alpha = opts.bgAlpha end    -- v0.6.2: Background opacity
    if opts and opts.noBackground then alpha = 0 end                             -- v0.6.2: Background off
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetBackdropColor(0.06, 0.06, 0.09, alpha)
    frame:SetBackdropBorderColor(0.35, 0.35, 0.42, 1)
  end
  return false
end

local SIZES = { tiny = 10, small = 12, body = 13, head = 15, title = 18 }
function ns.Text(parent, size, justify)
  if ns.API and ns.API.Text then
    local ok, fs = pcall(ns.API.Text, parent, size, justify)
    if ok and fs then return fs end
  end
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local font = GameFontHighlight and GameFontHighlight:GetFont()
  if font then fs:SetFont(font, SIZES[size] or 13, "") end
  if justify then fs:SetJustifyH(justify) end
  return fs
end

function ns.Button(parent, text, height)
  if ns.API and ns.API.Button then
    local ok, b = pcall(ns.API.Button, parent, text, height)
    if ok and b then return b end
  end
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetHeight(height or 22)
  b:SetText(text or "")
  return b
end

-- ns.SetButtonText(b, text): DUI buttons keep their label in a font string at b.text
-- (seen in Daylight UI's Widgets.lua). Blizzard's template buttons use b:SetText.
function ns.SetButtonText(b, text)
  if type(b.text) == "table" and b.text.SetText then b.text:SetText(text)
  elseif b.SetText then b:SetText(text) end
end

function ns.Close(parent, onClick)
  if ns.API and ns.API.Close then
    local ok, b = pcall(ns.API.Close, parent, onClick)
    if ok and b then return b end
  end
  local b = CreateFrame("Button", nil, parent, "UIPanelCloseButton")
  b:SetScript("OnClick", onClick)
  return b
end

function ns.Input(parent, opts)
  if ns.API and ns.API.Input then
    local ok, e = pcall(ns.API.Input, parent, opts)
    if ok and e then return e end
  end
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetAutoFocus(false)
  e:SetHeight(opts and opts.height or 22)
  if opts and opts.maxLetters then e:SetMaxLetters(opts.maxLetters) end
  return e
end

-- Colors: DUI's text colors when present, else gentle defaults. Each is { r, g, b }.
local FALLBACK_COLORS = {
  TITLE = { 1, 0.82, 0 }, VALUE = { 1, 1, 1 }, TEXT = { 0.9, 0.9, 0.9 }, LABEL = { 0.85, 0.75, 0.6 },
  OFF = { 0.5, 0.5, 0.5 }, GOOD = { 0.4, 0.9, 0.4 }, WARN = { 1, 0.75, 0.2 }, BAD = { 1, 0.35, 0.35 },
}
function ns.Color(name)
  if ns.API and ns.API.Colors then
    local ok, c = pcall(ns.API.Colors)
    if ok and type(c) == "table" and type(c[name]) == "table" then return c[name] end
  end
  return FALLBACK_COLORS[name] or FALLBACK_COLORS.TEXT
end
function ns.Accent()
  if ns.API and ns.API.Accent then
    local ok, r, g, b = pcall(ns.API.Accent)
    if ok and type(r) == "number" then return r, g, b end
  end
  return 0.9, 0.72, 0.42
end
function ns.ClassColor(token)
  if token and ns.API and ns.API.ClassColor then
    local ok, r, g, b = pcall(ns.API.ClassColor, token)
    if ok and type(r) == "number" then return r, g, b end
  end
  local c = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
  if c then return c.r, c.g, c.b end
  return 0.85, 0.85, 0.85
end

-- ---------------------------------------------------------------------
-- v0.6.4: drag a window by its border with a plain left-click (no Ctrl).
-- DragHandles(f, spec): thin invisible strips along the four borders of f, sharing f's drag.
-- They sit above the window's own pieces (buttons, rows) but are only a few pixels wide, so a
-- click on a row or a button is not a drag.
--   spec.start(f)  begin the move
--   spec.stop(f)   end it and save the spot
-- Returns the list of strips (for tests).
-- ---------------------------------------------------------------------
ns.DRAG_EDGE = 6
function ns.DragHandles(f, spec)
  local e = ns.DRAG_EDGE
  local list = {}
  local function strip(name, points)
    local h = CreateFrame("Frame", nil, f)
    for _, p in ipairs(points) do h:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart", function() if not InCombatLockdown() then spec.start(f) end end)
    h:SetScript("OnDragStop", function() spec.stop(f) end)
    local base = f.GetFrameLevel and f:GetFrameLevel()
    if type(base) == "number" and h.SetFrameLevel then h:SetFrameLevel(base + 20) end
    h._merciDrag = name
    list[#list + 1] = h
    return h
  end
  strip("top", { { "TOPLEFT", f, "TOPLEFT", 0, 0 }, { "TOPRIGHT", f, "TOPRIGHT", 0, 0 } })
  list[1]:SetHeight(e)
  strip("bottom", { { "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0 }, { "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0 } })
  list[2]:SetHeight(e)
  strip("left", { { "TOPLEFT", f, "TOPLEFT", 0, 0 }, { "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0 } })
  list[3]:SetWidth(e)
  strip("right", { { "TOPRIGHT", f, "TOPRIGHT", 0, 0 }, { "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0 } })
  list[4]:SetWidth(e)
  return list
end
