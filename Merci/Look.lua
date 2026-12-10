-- Merci, Look.lua (v0.6.2): the Look page. Text, size, background and border for the buff list
-- ("panel") and the thanks window ("thanks"), in the style of Daylight UI's own pages.
--
-- With Daylight UI the page is built from DUI's own row types, so it looks like its pages:
-- cards in columns, tabs along the top (one per window), a Reset page button, pill switches and
-- gradient sliders, and the font list is DUI's (API.FontRow). The background and border rows are
-- the ones DUI's own windows use (Options.LookRows: Use Daylight UI global style, border,
-- border glow, background opacity...). Those helpers are Daylight UI internals, not the
-- promised plugin API, so each use is guarded: when one is missing Merci falls back to plain
-- rows (a Background switch and a Background opacity slider) and the page still works.
-- Without Daylight UI: the same rows on Merci's own Blizzard Settings page, minus the font
-- list, the border rows and the border glow (they need Daylight UI).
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

-- FontFileFor(area, fallback): the font file the area's Font row picked, else fallback.
function ns.FontFileFor(area, fallback)
  local key = ns.Get(area .. "Font")
  if type(key) == "string" and key ~= "general" and ns.API and type(ns.API.FontFile) == "function" then
    local f = try(ns.API.FontFile, key)
    if type(f) == "string" and f ~= "" then return f end
  end
  return fallback
end

function ns.ApplyText(area)
  local delta = clamp(ns.Get(area .. "TextSize"), 8, 20, BASE_SIZE) - BASE_SIZE
  for _, e in ipairs(texts[area] or {}) do
    local file, size, flags = probe(e.role)
    pcall(e.fs.SetFont, e.fs, ns.FontFileFor(area, file), math.max(6, size + delta), flags)
  end
end

-- NameColor(area, class): r, g, b for a player's name: class color or white.
function ns.NameColor(area, class)
  if ns.Get(area .. "NameColor") == "white" then return 1, 1, 1 end
  return ns.ClassColor(class)
end

-- ---------------------------------------------------------------------
-- Background and border
-- ---------------------------------------------------------------------
-- SkinOptions(area, base): the options handed to Daylight UI's skin (or to the plain backdrop).
function ns.SkinOptions(area, base)
  local o = {}
  for k, v in pairs(base or {}) do o[k] = v end
  if ns.HAS_LOOK then o.look = { ns.NAME, area .. "Look" } end   -- the section's own look, or General's
  if ns.Get(area .. "Bg") == false then o.noBackground = true; o.noBevel = true end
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
local SUFFIX = { "Scale", "Grow", "Flip", "Font", "TextSize", "NameColor", "BgAlpha", "Bg", "Look" }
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
-- The page: cards in two tabs (Merci window / Thanks window)
-- ---------------------------------------------------------------------
function ns.LookGroups()
  local groups = {}
  local hasFontRow = ns.API and type(ns.API.FontRow) == "function"
  local lookRows = ns.DUI and ns.DUI.Options and ns.DUI.Options.LookRows
  for _, area in ipairs(AREAS) do
    local isPanel = area == "panel"
    local tab = isPanel and "Merci window" or "Thanks window"
    local what = isPanel and "the Merci window" or "the thanks window"
    local function card(label, desc, items) groups[#groups + 1] = { label = label, tab = tab, desc = desc, items = items } end

    card(tab, isPanel and "The list of nearby players you can buff." or "The box that offers a thanks to someone who buffed you.", {
      { type = "button", label = "Preview", text = "Show a sample",
        func = isPanel and function() ns.PreviewPanel() end or function() ns.PreviewPrompt() end,
        desc = isPanel and "Shows sample people in the Merci window for a few seconds, so you can see your changes. Nothing in it can be clicked to cast."
          or "Shows a sample thanks in the box so you can see your changes. Nothing is sent from it, and it starts no cooldown." },
    })

    local timing = ns.FadeItems(area)
    if not isPanel then
      timing[#timing + 1] = { type = "text",
        label = "How long a thanks waits for your click is the Timeout on the Thanks page." }
    end
    card("Timing", nil, timing)

    local size = {
      { type = "slider", key = area .. "Scale", label = "Scale", min = 0.5, max = 2, step = 0.05, unit = "x",
        desc = "How big " .. what .. " is. With Daylight UI this is the same size its mover's mouse wheel sets in unlock mode." },
    }
    if isPanel then
      size[#size + 1] = { type = "slider", key = "listSize", label = "Max shown", min = 1, max = 5, step = 1,
        desc = "How many nearby players the Merci window shows at most." }
      size[#size + 1] = { type = "dropdown", key = "panelGrow", label = "Grow direction",
        values = { down = "Down: first player at the top", up = "Up: first player at the bottom" }, order = { "down", "up" },
        desc = "Which way the list fills: the first player on the top row, or on the bottom row with the rest above." }
      size[#size + 1] = { type = "toggle", key = "panelFlip", label = "Flip left/right",
        desc = "Mirrors every row: the range dot, name, check mark and level change sides." }
    end
    card("Size", nil, size)

    local text = {}
    if hasFontRow then
      local row = ns.try(ns.API.FontRow, area .. "Font", "Font", "The font of the text in " .. what .. ". General uses the font on Daylight UI's General > Appearance.")
      if type(row) == "table" then row.duiOnly = true; text[#text + 1] = row end
    end
    text[#text + 1] = { type = "slider", key = area .. "TextSize", label = "Text size", min = 8, max = 20, step = 1, unit = "px",
      desc = "The size of the main text in " .. what .. ". The smaller and larger texts move with it." }
    text[#text + 1] = { type = "dropdown", key = area .. "NameColor", label = "Name color",
      values = { class = "Class color", white = "White" }, order = { "class", "white" },
      desc = "Names in " .. what .. " in the player's class color, or in white." }
    card("Text", nil, text)

    local back = {
      { type = "toggle", key = area .. "Bg", label = "Background",
        desc = "The dark background behind " .. what .. ". Off leaves just the text and buttons." },
    }
    local rows
    if ns.HAS_LOOK and type(lookRows) == "function" then
      local ok, r = pcall(lookRows, area .. "Look", nil)
      if ok and type(r) == "table" then rows = r end
    end
    if rows then
      for _, row in ipairs(rows) do row.duiOnly = true; back[#back + 1] = row end
    else
      ns.HAS_LOOK = false
      back[#back + 1] = { type = "slider", key = area .. "BgAlpha", label = "Background opacity", min = 0, max = 1, step = 0.05, unit = "%",
        desc = "How solid the background is.", disabled = function(get) return get(area .. "Bg") == false end }
    end
    card("Background and border", nil, back)
  end
  return groups
end
