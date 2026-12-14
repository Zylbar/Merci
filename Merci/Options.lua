-- Merci, Options.lua: the options panel.
--
-- With Daylight UI: our module and two pages ("Buffing", "Thanks") under Plugins >
-- Merci in DUI's options window, built from row tables (toggle, slider, dropdown,
-- button, text, custom). DUI saves each row in the player's profile.
-- Without it (or if registering fails): the same rows drawn on a Blizzard Settings
-- page (Esc > Options > AddOns > Merci), saved in MerciDB.
local _, ns = ...
if ns.off then return end

-- ---------------------------------------------------------------------
-- Choices that depend on your class
-- ---------------------------------------------------------------------
local buffValues, buffOrder = { auto = "Best one I know" }, { "auto" }
for _, b in ipairs(ns.BUFFS[ns.myClass or ""] or {}) do
  buffValues[b.key] = b.name
  buffOrder[#buffOrder + 1] = b.key
end

-- ---------------------------------------------------------------------
-- Shift-click buff (v0.4.2): a per-character choice. A button that steps through
-- "None" and the class's other known buffs. (A custom row, so the value can live in
-- MerciDB per character instead of in DUI's profile.)
-- ---------------------------------------------------------------------
local function altList()
  local list = { { key = "none", name = "None" } }
  for _, b in ipairs(ns.AltChoices()) do list[#list + 1] = b end
  return list
end
local function altLabel()
  local want = ns.AltChoice()
  for _, b in ipairs(altList()) do if b.key == want then return b.name end end
  return "None"
end
local function buildAltRow(r)
  local label = ns.Text(r, "body", "LEFT")
  label:SetPoint("LEFT", 4, 0)
  label:SetText("Shift-click buff")
  local b = ns.Button(r, "", 22); b:SetWidth(220); b:SetPoint("LEFT", 270, 0)
  r.merciAltBtn = b
  local function refresh()
    ns.SetButtonText(b, altLabel())
    local known = ns.AltBuff()
    local chosen = ns.AltChoice()
    b:SetAlpha((chosen ~= "none" and not known) and 0.5 or 1)
  end
  b:SetScript("OnClick", function()
    local list = altList()
    local at = 1
    for i, e in ipairs(list) do if e.key == ns.AltChoice() then at = i end end
    ns.SetAltChoice(list[(at % #list) + 1].key)
    refresh()
    if ns.RefreshPanel then ns.RefreshPanel(true) end
  end)
  r.merciAltRefresh = refresh
  refresh()
end

local channelValues = {}
for _, c in ipairs(ns.CHANNELS) do channelValues[c] = ns.CHANNEL_LABEL[c] end

local function classToggles(prefix, what)
  local items = {}
  for _, c in ipairs(ns.CLASSES) do
    items[#items + 1] = { type = "toggle", key = prefix .. "." .. c, label = ns.ClassName(c),
      desc = what .. " " .. ns.ClassName(c) .. "s." }
  end
  return items
end

-- Custom rows: the list editors. DUI calls build once, update on each refresh,
-- and height to size the row. We keep the editor on the row frame.
local function editorRow(label, builder)
  return { type = "custom", label = label,
    build = function(row) row.merciEd = builder(row) end,
    update = function(row) if row.merciEd then row.merciEd.Update() end end,
    height = function(row) return row.merciEd and row.merciEd.Height() or 200 end }
end

local function notThanking(get) return not get("thanks") end

ns.OPTIONS = { pages = {
  -- v0.6.3: Look & Feel is the first page, then Buffing, then Thanks (the order the pages show
  -- in Daylight UI's Plugins > Merci rail and on the game's AddOns options page). Two group boxes
  -- side by side, one per window (Look.lua).
  { id = "look", label = "Look & Feel", desc = "How the buff window and the thanks window look and behave: style, opacity and fade, text, size and position, side by side.",
    groups = ns.LookGroups() },
  { id = "buffing", label = "Buffing", desc = "Offer your buff to the strangers you pass. Click a name in the Merci window to buff.",
    groups = {
      { label = "General", items = {
        { type = "toggle", key = "enabled", label = "Enable Merci", desc = "Show the Merci window with nearby players who lack your buff." },
        { type = "dropdown", key = "buff", label = "Buff to offer", values = buffValues, order = buffOrder,
          desc = "Which of your class buffs to offer. Best one I know picks the first you have learned." },
        { type = "custom", label = "Shift-click buff", build = buildAltRow,
          update = function(r) if r.merciAltRefresh then r.merciAltRefresh() end end,
          height = function() return 26 end,
          desc = "A second buff for Shift-click on a name in the list. Saved per character. Druids start with Thorns." },
        { type = "toggle", key = "debug", label = "Debug log", desc = "Write extra details to the Merci log (/merci log)." },
        { type = "button", label = "Session log", text = "Open the log", func = function() ns.ToggleLog() end,
          desc = "Who buffed you, whom you buffed, and what failed." },
      } },
      { label = "Who to offer it to", items = {
        { type = "slider", key = "minLevel", label = "Minimum level", min = 1, max = 60, step = 1,
          desc = "Skip players below this level. Below 10, real players are still in their starting zones." },
        { type = "slider", key = "maxAbove", label = "Levels above me", min = 0, max = 60, step = 1,
          desc = "Skip players more than this many levels above you. 60 = no limit (the default)." },
        { type = "slider", key = "maxBelow", label = "Levels below me", min = 0, max = 60, step = 1,
          desc = "Skip players more than this many levels below you (60 = no limit)." },
        { type = "toggle", key = "skipPvP", label = "Skip PvP-flagged players",
          desc = "Buffing a flagged player can flag you too." },
      } },
      { label = "When to stay quiet", items = {
        { type = "toggle", key = "offInInstances", label = "Off inside instances" },
        { type = "toggle", key = "quietInCities", label = "Quiet in cities" },
        { type = "toggle", key = "quietAtInns", label = "Quiet at inns" },
        { type = "slider", key = "quietMinutes", label = "Quiet button (minutes)", min = 1, max = 60, step = 1,
          desc = "How long the Quiet button silences Merci." },
        { type = "toggle", key = "autoPlates", label = "Turn friendly nameplates on at login",
          desc = "Merci finds players through friendly player nameplates." },
      } },
      { label = "Mana", items = {
        { type = "slider", key = "lowMana", label = "Low-mana warning (%)", min = 0, max = 100, step = 5,
          desc = "Warn in the Merci window when your mana is below this. 0 turns it off." },
      } },
      { label = "Skip these classes when buffing", items = classToggles("skipClass", "Never offer your buff to") },
    } },
  { id = "thanks", label = "Thanks", desc = "Thank the people who buff you, with random messages of your own.",
    groups = {
      { label = "Thanks", items = {
        { type = "toggle", key = "thanks", label = "Thank people who buff me" },
        { type = "toggle", key = "thankInGroups", label = "Thank players while in a group",
          desc = "Off (the default): while you are in a party or raid, Merci doesn't thank anyone who buffs you. On: in a group, thanks are sent automatically by whisper only, with no approval window and no Say or emote. Outside a group, thanks work as you set them.",
          disabled = notThanking },
        { type = "dropdown", key = "thanksMode", label = "Thanks mode",
          values = { approved = "Approved (I click Send)", automatic = "Automatic" }, order = { "approved", "automatic" },
          desc = "Automatic (the default) sends whisper, guild and party thanks at once, with no popup. Approved shows the approval box, with arrows to look at other lines. Say and emote always wait for your click. Merci waits 2 seconds after a person's first buff, so several buffs from that person get one thanks.",
          disabled = notThanking },
        { type = "slider", key = "promptTimeout", label = "Timeout (seconds)", min = 0, max = 15, step = 1,
          desc = "How long a thanks waits in the approval box for your click before it goes away unsent, 1 to 15 seconds. 0 = never time out. The countdown starts when that thanks is shown, and pauses in combat and while your mouse is over the box. When the last waiting thanks goes, the box closes.", disabled = notThanking },
        { type = "dropdown", key = "channel", label = "Thanks channel", values = channelValues, order = ns.CHANNELS,
          desc = "Where thanks go. The prompt can switch it for one thanks.", disabled = notThanking },
        { type = "dropdown", key = "msgMode", label = "Message choice",
          values = { random = "Random (never the same twice)", cycle = "In order", fixed = "Always the first" },
          order = { "random", "cycle", "fixed" }, disabled = notThanking },
        { type = "slider", key = "cooldown", label = "Cooldown per person (minutes)", min = 0, max = 60, step = 1,
          desc = "Thank the same person at most once in this many minutes. The time starts when a thanks is actually sent: one that times out or that you skip doesn't count.", disabled = notThanking },
      } },
      { label = "What to say (mood sets)", items = {
        { type = "text", label = "Tick the sets you want the random lines to come from. Each thanks picks one line at random from all the lines of the ticked sets (never the same line twice in a row). If nothing is ticked, or the ticked sets have no line that fits, no thanks is sent." },
        { type = "toggle", key = "chaos", label = "Chaos (all sets, but Vulgar is enabled separately)",
          desc = "Draw from every set, ticked or not, except Feeling Vulgar. Feeling Vulgar is only used if you tick it yourself and confirm.", disabled = notThanking },
        { type = "text", label = "Up to 30 lines per set; each line up to 4 text lines of 200 characters, sent one after another (about 1.5 s apart) unless joined. For: Female / Male uses a line only for givers of that sex. Zylbar's Blessings is locked: switch it on or off, but it can't be changed." },
        editorRow("Mood sets", ns.BuildSetsEditor),
      } },
      { label = "Do not thank", items = {
        { type = "toggle", key = "ignoreListSkip", label = "Also skip anyone on my Blizzard Ignore list",
          desc = "Read from your Ignore list at login and whenever it changes." },
        editorRow("Do-not-thank names", ns.BuildNamesEditor),
      } },
      { label = "Never thank these classes", items = classToggles("dntClass", "Never send thanks to") },
    } },
} }

-- What happens when a setting changes (from DUI or the fallback page).
function ns.OnSettingChanged(path)
  if path == "chaos" then C_Timer.After(0, ns.RelayoutOptions) end   -- the set rows dim / undim
  -- v0.6.6: the tips under "Show buff list at login" and "Wake when someone buffable comes in range"
  if path == "panelLoginShow" or path == "panelWakeRange" then C_Timer.After(0, ns.RelayoutOptions) end
  if ns.RefreshPanel then C_Timer.After(0, ns.RefreshPanel) end
  if ns.RefreshPrompt then C_Timer.After(0, ns.RefreshPrompt) end
  if ns.ApplyOpacity and type(path) == "string" and path:match("^fade") then ns.ApplyOpacity() end
  -- v0.6.0: the Timeout slider changed: the thanks on show gets a fresh countdown.
  if path == "promptTimeout" and ns.TimeoutChanged then ns.TimeoutChanged() end
  -- v0.6.2: the Look & Feel page (scale, text, background, border, grow, flip, max shown).
  if ns.LookSettingChanged then ns.LookSettingChanged(path) end
end

-- ---------------------------------------------------------------------
-- Register with Daylight UI
-- ---------------------------------------------------------------------
if ns.DUI and type(ns.DUI.RegisterModule) == "function" then
  local ok, err = pcall(ns.DUI.RegisterModule, ns.DUI, ns.NAME, {
    plugin = ns.NAME,
    label = "Merci",
    defaults = ns.DEFAULTS,
    options = ns.OPTIONS,
    OnEnable = function() ns.moduleReady = true end,
    OnSettingChanged = function(_, path) ns.OnSettingChanged(path) end,
    OnStyleChanged = function()
      if ns.RefreshPanel then ns.RefreshPanel() end
      if ns.LookStyleChanged then ns.LookStyleChanged() end    -- v0.6.2: put our fonts back after Daylight UI's repaint
    end,
  })
  if ok then
    -- me.Get works before login too (it reads the saved profile), so use DUI right away.
    ns.moduleReady = true
  else
    ns.Print("couldn't add its options to Daylight UI; using its own page.", err)
  end
end

-- OpenOptions(): /merci options.
function ns.OpenOptions()
  if ns.moduleReady and ns.API and ns.API.OpenOptions then
    if ns.try(ns.API.OpenOptions, "Merci.buffing") ~= false then return end
    if ns.try(ns.API.OpenOptions, "plugin:" .. ns.NAME) ~= false then return end
  end
  if ns.OpenFallbackOptions then ns.OpenFallbackOptions() end
end

-- ---------------------------------------------------------------------
-- Fallback: the same rows on a Blizzard Settings page
-- ---------------------------------------------------------------------
local fb                       -- the canvas
local fbRows = {}              -- drawn rows, for relayout

local function readKey(key) return ns.Get(key) end

local function drawRow(parent, item)
  local r = CreateFrame("Frame", nil, parent)
  r:SetHeight(26)
  r.item = item
  local label = ns.Text(r, "body", "LEFT")
  label:SetPoint("LEFT", 4, 0)
  label:SetWidth(260)
  label:SetText(item.label or "")
  -- v0.6.7: a long label (e.g. "Chaos (all sets, but Vulgar is enabled separately)") wraps to two lines
  -- in a taller row instead of running into the control or being cut off.
  r.longLabel = item.type ~= "text" and item.type ~= "custom" and ns.ulen(item.label or "") > 34
  if r.longLabel then
    label:SetWordWrap(true); label:SetJustifyV("MIDDLE"); label:SetHeight(36)
    r:SetHeight(40)
  end
  if item.desc then
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT"); GameTooltip:AddLine(item.label or "")
      GameTooltip:AddLine(item.desc, 1, 1, 1, true); GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  end
  local t = item.type
  if t == "toggle" then
    local cb = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    cb:SetPoint("LEFT", 270, 0)
    cb:SetScript("OnClick", function(self) ns.Set(item.key, self:GetChecked() and true or false) end)
    r.Refresh = function() cb:SetChecked(readKey(item.key) == true) end
  elseif t == "slider" then
    local val = ns.Text(r, "body", "CENTER")
    local minus = ns.Button(r, "-", 20); minus:SetWidth(24); minus:SetPoint("LEFT", 270, 0)
    val:SetPoint("LEFT", minus, "RIGHT", 4, 0); val:SetWidth(40)
    local plus = ns.Button(r, "+", 20); plus:SetWidth(24); plus:SetPoint("LEFT", val, "RIGHT", 4, 0)
    local function step(d)
      local st = item.step or 1
      local v = (tonumber(readKey(item.key)) or item.min) + d * st
      v = math.floor(v / st + 0.5) * st                -- land on the step (0.05 steps drift otherwise)
      ns.Set(item.key, math.max(item.min, math.min(item.max, v))); r.Refresh()
    end
    minus:SetScript("OnClick", function() step(-1) end)
    plus:SetScript("OnClick", function() step(1) end)
    r.Refresh = function()
      local v = readKey(item.key)
      if item.unit == "%" and tonumber(v) then val:SetText(math.floor(tonumber(v) * 100 + 0.5) .. "%")
      else val:SetText(tostring(v)) end
    end
  elseif t == "dropdown" then
    -- A button that steps through the choices (simple and works on every client).
    local b = ns.Button(r, "", 22); b:SetWidth(220); b:SetPoint("LEFT", 270, 0)
    b:SetScript("OnClick", function()
      local order, cur, i = item.order, readKey(item.key), 1
      for k, v in ipairs(order) do if v == cur then i = k end end
      ns.Set(item.key, order[(i % #order) + 1]); r.Refresh()
    end)
    r.Refresh = function() ns.SetButtonText(b, item.values[readKey(item.key)] or "?") end
  elseif t == "button" then
    local b = ns.Button(r, item.text or item.label, 22); b:SetWidth(160); b:SetPoint("LEFT", 270, 0)
    b:SetScript("OnClick", function() item.func() end)
  elseif t == "text" then
    label:SetWidth(560); label:SetWordWrap(true)
    r:SetHeight(36)
  elseif t == "custom" then
    label:SetText("")
    item.build(r)
    r.Refresh = function() if item.update then item.update(r) end end
    r.Measure = function() r:SetHeight(item.height(r)) end
  end
  return r
end

function ns.FallbackRelayout()
  if not fb then return end
  local y = -40
  for _, r in ipairs(fbRows) do
    if r.Measure then r.Measure() end
    if r.Refresh then r.Refresh() end
    -- v0.6.6: a row hidden by its hidden(get) function takes no space (as in Daylight UI)
    local hide = r.item and type(r.item.hidden) == "function" and r.item.hidden(ns.Get) == true
    r:SetShown(not hide)
    if not hide then
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", fb.content, "TOPLEFT", 8, y)
      r:SetPoint("RIGHT", fb.content, "RIGHT", -8, 0)
      y = y - r:GetHeight() - 4
    end
  end
  fb.content:SetHeight(-y + 20)
end

local function buildFallback()
  if fb then return fb end
  local canvas = CreateFrame("Frame")
  local scroll = CreateFrame("ScrollFrame", "MerciOptionsScroll", canvas, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 4, -4)
  scroll:SetPoint("BOTTOMRIGHT", -28, 4)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(620, 2000)
  scroll:SetScrollChild(content)
  canvas.content = content
  local title = ns.Text(content, "title", "LEFT")
  title:SetPoint("TOPLEFT", 8, -8)
  title:SetText("Merci " .. ns.VERSION)
  for _, page in ipairs(ns.OPTIONS.pages) do
    local h = drawRow(content, { type = "text", label = "|cffe6b86a" .. page.label .. "|r" })
    fbRows[#fbRows + 1] = h
    for _, g in ipairs(page.groups) do
      fbRows[#fbRows + 1] = drawRow(content, { type = "text", label = g.tab and (g.tab .. ": " .. g.label) or g.label })
      -- v0.6.0: rows that need Daylight UI's fade engine are left out here (Opacity stays).
      -- v0.6.2: so are the rows only Daylight UI can draw (its font list, border, glow, colors).
      for _, item in ipairs(g.items) do
        local drawable = not item.fadeOnly and not item.duiOnly and item.type ~= "color" and item.type ~= "gradient"
        if drawable then fbRows[#fbRows + 1] = drawRow(content, item) end
      end
    end
  end
  canvas:SetScript("OnShow", ns.FallbackRelayout)
  fb = canvas
  return canvas
end

-- Register the fallback page only when Daylight UI didn't take our options.
ns.On("PLAYER_LOGIN", function()
  if ns.moduleReady then return end
  local canvas = buildFallback()
  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, canvas, "Merci")
    if ok and cat then
      pcall(Settings.RegisterAddOnCategory, cat)
      ns.settingsCategory = cat
    end
  end
end)

function ns.OpenFallbackOptions()
  buildFallback()
  if ns.settingsCategory and Settings and Settings.OpenToCategory then
    local id = ns.settingsCategory.GetID and ns.settingsCategory:GetID() or ns.settingsCategory
    if pcall(Settings.OpenToCategory, id) then return end
  end
  -- Last resort: show the page as its own window.
  if not fb.window then
    local w = CreateFrame("Frame", "MerciOptionsWindow", UIParent, "BackdropTemplate")
    w:SetSize(680, 560); w:SetPoint("CENTER"); w:SetFrameStrata("DIALOG")
    w:SetMovable(true); w:EnableMouse(true); w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving); w:SetScript("OnDragStop", w.StopMovingOrSizing)
    ns.Skin(w, { window = true })
    local close = ns.Close(w, function() w:Hide() end)
    close:SetPoint("TOPRIGHT", -6, -6)
    fb:SetParent(w); fb:ClearAllPoints()
    fb:SetPoint("TOPLEFT", 8, -30); fb:SetPoint("BOTTOMRIGHT", -8, 8)
    fb.window = w
  end
  fb.window:Show(); fb:Show(); ns.FallbackRelayout()
end
