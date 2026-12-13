-- Merci, Look.lua (v0.6.2, reworked in v0.6.3): the "Look & Feel" page. Look and behavior of the
-- buff window ("panel") and the thanks window ("thanks"), each in its own group box, side by
-- side, with the same rows and its OWN independent settings (v0.6.3; in 0.6.2 the text and
-- background were shared, on a General tab).
--
-- With Daylight UI the page is built from DUI's own row types, so it looks like its pages:
-- cards in columns, a Reset page button, pill switches and gradient sliders, and the font list
-- is DUI's (API.FontRow). "Use Daylight UI global style" is the row DUI's own windows use
-- (Options.LookRows); on, the window wears DUI's border, glow, background, font and text size,
-- so the Font, Text size, Name color and Background rows are greyed out and ignored; off, they
-- are Merci's own. Those helpers are Daylight UI internals, not the promised plugin API, so each
-- use is guarded: when one is missing Merci falls back to plain rows (no global-style switch;
-- a Background switch and a Background opacity slider) and the page still works.
-- Without Daylight UI: the same rows on Merci's own Blizzard Settings page, minus the font
-- list, the global style switch and the fade rows (they need Daylight UI).
local _, ns = ...
if ns.off then return end
local try = ns.try

ns.moverPlaced = {}        -- ns.moverPlaced.panel / .thanks: Daylight UI's mover owns the position
local AREAS = { "panel", "thanks" }
local BASE_SIZE = 13       -- "Text size" is the body text's size; the other texts move with it
local ROLE_SIZE = { tiny = 10, small = 12, body = 13, head = 15, title = 18 }
local texts = { panel = {}, thanks = {} }
local skins = {}
local probes = {}
local holder

local function clamp(v, lo, hi, d)
  v = tonumber(v)
  if not v or v ~= v then return d end
  return math.max(lo, math.min(hi, v))
end

-- ---------------------------------------------------------------------
-- Text
-- ---------------------------------------------------------------------
-- LookText(area, fs, role): this text follows the Look page's font and size. role is the
-- text's kind ("small", "body", "head"), which sets how far it sits from the body size.
function ns.LookText(area, fs, role)
  if fs and texts[area] then table.insert(texts[area], { fs = fs, role = role or "body" }) end
  return fs
end

-- probe(role): what a text of this kind looks like with Daylight UI's own settings (its font,
-- size and outline), read from a text of ours that Merci never changes. Without Daylight UI:
-- the game's own font.
local function probe(role)
  local p = probes[role]
  if p == nil then
    holder = holder or CreateFrame("Frame", nil, UIParent)
    local ok, fs = pcall(ns.Text, holder, role, "LEFT")
    p = (ok and fs) or false
    probes[role] = p
  end
  local file, size, flags
  if p and p.GetFont then file, size, flags = p:GetFont() end
  if type(file) ~= "string" then
    file = GameFontHighlight and GameFontHighlight.GetFont and GameFontHighlight:GetFont() or "Fonts\\FRIZQT__.TTF"
  end
  if type(size) ~= "number" then size = ROLE_SIZE[role] or BASE_SIZE end
  return file, size, type(flags) == "string" and flags or ""
end

-- StyleOn(area): the window wears Daylight UI's global style (v0.6.3). Then Daylight UI decides
-- its font, text size, background and border, and Merci's own Font / Text size / Name color /
-- Background rows are greyed out and not used. Never true without Daylight UI's look helpers.
function ns.StyleOn(area)
  return ns.HAS_LOOK == true and ns.Get(area .. "Look.global") == true
end

-- FontFileFor(area, fallback): the font file the area's Font row picked, else fallback.
function ns.FontFileFor(area, fallback)
  if ns.StyleOn(area) then return fallback end
  local key = ns.Get(area .. "Font")
  if type(key) == "string" and key ~= "general" and ns.API and type(ns.API.FontFile) == "function" then
    local f = try(ns.API.FontFile, key)
    if type(f) == "string" and f ~= "" then return f end
  end
  return fallback
end

function ns.ApplyText(area)
  local delta = ns.StyleOn(area) and 0 or (clamp(ns.Get(area .. "TextSize"), 8, 20, BASE_SIZE) - BASE_SIZE)
  for _, e in ipairs(texts[area] or {}) do
    local file, size, flags = probe(e.role)
    pcall(e.fs.SetFont, e.fs, ns.FontFileFor(area, file), math.max(6, size + delta), flags)
  end
end

-- NameColor(area, class): r, g, b for a player's name: class color or white.
function ns.NameColor(area, class)
  if not ns.StyleOn(area) and ns.Get(area .. "NameColor") == "white" then return 1, 1, 1 end
  return ns.ClassColor(class)
end

-- ---------------------------------------------------------------------
-- Background and border
-- ---------------------------------------------------------------------
-- SkinOptions(area, base): the options handed to Daylight UI's skin (or to the plain backdrop).
function ns.SkinOptions(area, base)
  local o = {}
  for k, v in pairs(base or {}) do o[k] = v end
  if ns.HAS_LOOK then o.look = { ns.NAME, area .. "Look" } end   -- the window's own look table
  if not ns.StyleOn(area) and ns.Get(area .. "Bg") == false then o.noBackground = true; o.noBevel = true end
  o.bgAlpha = clamp(ns.Get(area .. "BgAlpha"), 0, 1, 0.9)       -- the plain backdrop's opacity
  return o
end

function ns.LookSkin(area, frame, base)
  skins[area] = { frame = frame, base = base }
  return ns.Skin(frame, ns.SkinOptions(area, base))
end

function ns.ApplySkin(area)
  local s = skins[area]
  if s then ns.Skin(s.frame, ns.SkinOptions(area, s.base)) end
end

-- ---------------------------------------------------------------------
-- Size
-- ---------------------------------------------------------------------
local function frameOf(area)
  if area == "panel" then return ns.PanelFrame and ns.PanelFrame() end
  return ns.PromptFrame and ns.PromptFrame()
end

-- ApplyScale(area, force): Daylight UI's own mover size when the mover owns the frame
-- (me.SetMoverScale, the same size its mouse wheel sets), else the frame's scale. At login a
-- Scale of 100% is left alone (force = false), so a size set with the mouse wheel on the mover
-- handle in an earlier version is not undone.
function ns.ApplyScale(area, force)
  local f = frameOf(area)
  if not f then return end
  local v = clamp(ns.Get(area .. "Scale"), 0.5, 2, 1)
  if not force and v == 1 then return end
  if ns.moverPlaced[area] and ns.me and type(ns.me.SetMoverScale) == "function" then
    if try(ns.me.SetMoverScale, area, v) == true then return end
  end
  if f.SetScale then f:SetScale(v) end
end

-- ---------------------------------------------------------------------
-- Apply everything
-- ---------------------------------------------------------------------
-- ApplyLook(area, force, noRefresh): area nil = both windows. Waits for the end of a fight
-- (the windows hold secure buttons).
function ns.ApplyLook(area, force, noRefresh)
  if InCombatLockdown() then ns.lookPending = true; return end
  ns.lookPending = nil
  for _, a in ipairs(AREAS) do
    if area == nil or area == a then
      ns.ApplySkin(a)
      ns.ApplyText(a)
      ns.ApplyScale(a, force)
    end
  end
  if not noRefresh then
    if (area == nil or area == "panel") and ns.RefreshPanel then ns.RefreshPanel(true) end
    if (area == nil or area == "thanks") and ns.RefreshPrompt then ns.RefreshPrompt() end
  end
end

-- LookAreaOf(path): which window a changed setting belongs to (nil: none).
local SUFFIX = { "Scale", "Grow", "Flip", "Font", "TextSize", "NameColor", "BgAlpha", "Bg", "Look", "TargetShow" }
function ns.LookAreaOf(path)
  if type(path) ~= "string" then return nil end
  if path == "listSize" then return "panel" end
  for _, a in ipairs(AREAS) do
    for _, suf in ipairs(SUFFIX) do
      local key = a .. suf
      if path == key or path:sub(1, #key + 1) == key .. "." then return a, suf end
    end
  end
end

-- SettingChanged(path): called from Options.lua's ns.OnSettingChanged.
function ns.LookSettingChanged(path)
  local area, suffix = ns.LookAreaOf(path)
  if not area then return end
  ns.ApplyLook(area, suffix == "Scale")
  if suffix == "TargetShow" and ns.TargetChanged then ns.TargetChanged() end   -- v0.6.3: switched on / off
end

ns.On("PLAYER_ENTERING_WORLD", function() ns.ApplyLook() end)
ns.On("PLAYER_REGEN_ENABLED", function()
  if ns.lookPending then C_Timer.After(0.4, function() ns.ApplyLook(nil, true) end) end
end)
-- Daylight UI repainted (font, accent, theme): our own fonts are put back after its pass.
function ns.LookStyleChanged()
  C_Timer.After(0, function() ns.ApplyLook() end)
end

-- ---------------------------------------------------------------------
-- The page: two group boxes side by side, one per window. No tabs: Daylight UI puts two
-- cards next to each other when the page is wide enough (one under the other when not).
-- ---------------------------------------------------------------------
local function windowBox(area)
  local isPanel = area == "panel"
  local who = isPanel and "buff window" or "thanks window"
  local hasFontRow = ns.API and type(ns.API.FontRow) == "function"
  local lookRows = ns.DUI and ns.DUI.Options and ns.DUI.Options.LookRows
  local function styled(get) return ns.HAS_LOOK == true and get(area .. "Look.global") == true end
  local items = {}
  local function add(it) items[#items + 1] = it; return it end

  -- 1. Use Daylight UI global style (also brings DUI's border and glow)
  local alphaRow
  if ns.HAS_LOOK and type(lookRows) == "function" then
    local ok, rows = pcall(lookRows, area .. "Look", nil)
    if ok and type(rows) == "table" then
      for _, row in ipairs(rows) do
        if row.key == area .. "Look.global" then
          row.duiOnly = true
          row.desc = "On: the " .. who .. " wears Daylight UI's global style, with its border, glow, background, font and text size. Off: it has its own font, text size, name color and background (the rows below)."
          add(row)
        elseif row.key == area .. "Look.windowAlpha" then alphaRow = row end
      end
    end
  end
  if not (alphaRow or #items > 0) then ns.HAS_LOOK = false end

  -- 2-5. Opacity, Visible, Faded opacity, Show on mouseover (Daylight UI's fade rows), then
  -- the buff window's "Show with friendly target"; Delay last.
  local fade = ns.FadeItems(area)
  local delay
  for _, row in ipairs(fade) do
    if row.key and row.key:match("%.delay$") then delay = row else add(row) end
  end
  if isPanel then
    -- v0.6.6: autostart
    add({ type = "toggle", key = "panelLoginShow", label = "Show buff list at login",
      desc = "On (the default): after you log in or reload, the buff list opens and shows itself for a moment, then fades to the Faded opacity, ready for a mouseover. The usual rules still apply: it stays away in a city or inn with the quiet option on, in combat, in a group, and when you closed it with the X or /merci hide last time. Off: the list stays closed until you type /merci. A change applies from the next login or reload. Classes with no buff to offer never show the list." })
    -- v0.6.6: the tip under the checkbox, shown while it is off
    add({ type = "text", label = "Off: the list stays closed until you type /merci.",
      hidden = function(get) return get("panelLoginShow") ~= false end })
    add({ type = "toggle", key = "panelWakeRange", label = "Wake when someone buffable comes in range",
      desc = "On (the default): a faded buff list brightens for a moment when someone you can buff comes in range or a new player appears in it. Off: a faded list stays faded until you mouse over it. Coming back after a fight, a group or a city still brightens it." })
    add({ type = "text", label = "Off: a faded list stays faded until you mouse over it.",
      hidden = function(get) return get("panelWakeRange") ~= false end })
    add({ type = "toggle", key = "panelTargetShow", label = "Show with friendly target",
      desc = "Off (the default): the buff window follows its normal rules. On: targeting a friendly player you could buff (missing your buff, in range) puts them on the top row of the list, and opens the window if it was closed (even in a city or inn, but not during Quiet, in combat, in a group or when Merci is off). When you drop the target, switch to someone who can't be buffed, or buff them, the window goes back to how it was: still open if it was open, closed again if only the target opened it. With no target it never hides the window. The X on a window the target opened closes it for that target only." })
  end
  if delay then add(delay) end

  -- 6. Font, Text size, Name color, Background: grey while the global style is on
  if hasFontRow then
    local row = ns.try(ns.API.FontRow, area .. "Font", "Font", "The font of the text in the " .. who .. ".")
    if type(row) == "table" then row.duiOnly = true; row.disabled = styled; add(row) end
  end
  add({ type = "slider", key = area .. "TextSize", label = "Text size", min = 8, max = 20, step = 1, unit = "px", disabled = styled,
    desc = "The size of the main text in the " .. who .. ". The smaller and larger texts move with it. Greyed out while Daylight UI's global style is on." })
  add({ type = "dropdown", key = area .. "NameColor", label = "Name color", disabled = styled,
    values = { class = "Class color", white = "White" }, order = { "class", "white" },
    desc = "Player names in the player's class color, or in white. Greyed out while Daylight UI's global style is on." })
  add({ type = "toggle", key = area .. "Bg", label = "Background", disabled = styled,
    desc = "The dark background behind the " .. who .. ". Off leaves just the text and buttons. Greyed out while Daylight UI's global style is on." })
  if ns.HAS_LOOK and alphaRow then
    alphaRow.duiOnly = true
    add(alphaRow)
  elseif not ns.HAS_LOOK then
    add({ type = "slider", key = area .. "BgAlpha", label = "Background opacity", min = 0, max = 1, step = 0.05, unit = "%",
      desc = "How solid the background is.", disabled = function(get) return get(area .. "Bg") == false end })
  end

  -- 7. Scale, Preview, Reset position
  add({ type = "slider", key = area .. "Scale", label = "Scale", min = 0.5, max = 2, step = 0.05, unit = "x",
    desc = "How big the " .. who .. " is. With Daylight UI this is the same size its mover's mouse wheel sets in unlock mode." })
  add({ type = "button", label = "Preview", text = "Show a sample",
    func = function() if isPanel then ns.PreviewPanel() else ns.PreviewPrompt() end end,
    desc = isPanel and "Shows sample people in the buff window for a few seconds, so you can see your changes. Nothing in it can be clicked to cast."
      or "Shows a sample thanks in the box so you can see your changes. Nothing is sent from it, and it starts no cooldown." })
  add({ type = "button", label = "Reset position", text = "Reset",
    func = function() if ns.ResetWindow and ns.ResetWindow(area) then ns.Print("the " .. who .. " is back in its default place at 100% scale and opacity.") end end,
    desc = "Puts the " .. who .. " back in its default place at 100% scale and opacity (/merci reset does this for both windows)." })

  -- 8. Extras
  if isPanel then
    add({ type = "slider", key = "listSize", label = "Max shown", min = 1, max = 5, step = 1,
      desc = "How many nearby players the buff window shows at most." })
    add({ type = "dropdown", key = "panelGrow", label = "Grow direction",
      values = { down = "Down: first player at the top", up = "Up: first player at the bottom" }, order = { "down", "up" },
      desc = "Which way the list fills: the first player on the top row, or on the bottom row with the rest above." })
    add({ type = "toggle", key = "panelFlip", label = "Flip left/right",
      desc = "Mirrors every row: the range dot, name, check mark and level change sides." })
  else
    add({ type = "slider", key = "promptTimeout", label = "Timeout (seconds)", min = 0, max = 15, step = 1,
      desc = "How long a thanks waits in the approval box for your click before it goes away unsent, 1 to 15 seconds. 0 = never time out. The same setting as on the Thanks page." })
  end
  return { label = isPanel and "Buff window" or "Thanks window",
    desc = isPanel and "The list of nearby players you can buff." or "The box that offers a thanks to someone who buffed you.",
    items = items }
end

function ns.LookGroups()
  return { windowBox("panel"), windowBox("thanks") }
end

-- ---------------------------------------------------------------------
-- Migration (v0.6.3): the look settings are per window now.
--
-- 0.6.2 had ONE look for both windows (lookFont, lookTextSize, lookNameColor, lookBg,
-- lookBgAlpha, lookStyle), copied in from the first per-window values; the panel* / thanks*
-- values were left behind. Now each window has its own, so once (setting lookSplit) both are
-- seeded from the 0.6.2 shared values: the shared value when 0.6.2's migration ran (setting
-- lookShared), else whatever the window already had. A window whose seeded text or background
-- differs from the defaults also gets "Use Daylight UI global style" switched off, so the look
-- the player chose is not hidden behind the global style.
--
-- Safe in both storages (the Daylight UI profile and MerciDB): it only goes through ns.Get /
-- ns.Set, and it records itself as done in the profile and, when the profile didn't take the
-- write, in MerciDB.lookSplit. Running it twice does nothing.
-- ---------------------------------------------------------------------
local function same(a, b)
  if type(a) == "table" and type(b) == "table" then
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
  end
  return a == b
end
local function copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copy(x) end
  return t
end

function ns.LookMigrated() return ns.Get("lookSplit") == true or ns.db().lookSplit == true end

function ns.MigrateLook()
  if ns.LookMigrated() then return false end
  local fromShared = ns.Get("lookShared") == true
  local SEED = { { "Font", "lookFont" }, { "TextSize", "lookTextSize" }, { "NameColor", "lookNameColor" },
                 { "Bg", "lookBg" }, { "BgAlpha", "lookBgAlpha" } }
  for _, area in ipairs(AREAS) do
    local custom = false
    for _, pair in ipairs(SEED) do
      local key = area .. pair[1]
      if fromShared then
        local v = ns.Get(pair[2])
        if v ~= nil then ns.Set(key, copy(v)) end
      end
      local v, def = ns.Get(key), ns.DEFAULTS[key]
      if pair[1] ~= "BgAlpha" and v ~= nil and not same(v, def) then custom = true end
    end
    if ns.HAS_LOOK then
      local look = ns.Get(area .. "Look")
      if fromShared then
        local shared = ns.Get("lookStyle")
        if type(shared) == "table" then look = copy(shared) end
      end
      if type(look) == "table" then
        look = copy(look)
        if custom then look.global = false end
        if fromShared or custom then ns.Set(area .. "Look", look) end
      end
    end
  end
  ns.Set("lookSplit", true)
  if ns.Get("lookSplit") ~= true then ns.db().lookSplit = true end      -- the profile didn't take it
  return true
end

ns.On("PLAYER_LOGIN", function() ns.MigrateLook() end)
