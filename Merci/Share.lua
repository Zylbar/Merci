-- Merci, Share.lua (v0.6.7): share thanks lines and sets as text.
--
-- Export turns one line, one set, or all your own sets into a string to copy; Import reads such a
-- string back in. It is laid out the way Daylight UI shares a profile (/dui export, /dui import):
-- a short prefix, then the data as Base64 broken into 64-character lines, shown in a box with the
-- text already selected for Ctrl+C. Reading ignores spaces and line breaks, so it survives chat,
-- Discord and forum posts.
--
--   !MERCI1_<Base64 of the data, in lines of 64 characters>
--
-- The data is plain tab-separated text records (no code, nothing is ever run):
--   M1                                   format marker
--   K <line|set|all>                     what was exported
--   S <name> <count>                     a set, then its lines:
--   L <sex> <join 0|1> <class> <race> <faction> <text; line breaks as \1>
--   P <key> <value>                      one setting (a "setup" string only; see SETTINGS below)
--   T <1|0> <set name>                   a set's tick (a "setup" string only)
--   E <sets> <lines> <check>             the end: counts and an Adler-32 check of everything before it
-- The end record is how a cut-off or edited string is noticed. "!MERCI2_" would be a later format.
--
-- Reading is strict: a fixed record schema, size and count limits, every text cleaned the same way
-- the editor cleans it, and nothing in the string can name a set id, switch a set on, or touch the
-- Vulgar confirmation. Imported sets always start unticked, unless you also import a shared
-- setup's ticks (your choice in the import window; an import never ticks Vulgar).
local _, ns = ...
if ns.off then return end

ns.SHARE_PREFIX = "!MERCI1_"
ns.SHARE_MAX_CHARS = 200000                       -- packed characters, spaces and line breaks left out
ns.SHARE_MAX_LINES = ns.MAX_SETS * ns.MAX_TEMPLATES
local WRAP = 64                                   -- characters per line in the box
ns.SHARE_WRAP = WRAP

-- ---------------------------------------------------------------------
-- Base64 and the check code
-- ---------------------------------------------------------------------
local ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local ENC, DEC = {}, {}
for i = 1, 64 do
  local c = ALPHA:sub(i, i)
  ENC[i - 1] = c
  DEC[c:byte()] = i - 1
end

function ns.B64Encode(s)
  local out, n = {}, 0
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local v = a * 65536 + (b or 0) * 256 + (c or 0)
    local c1, c2 = math.floor(v / 262144), math.floor(v / 4096) % 64
    local c3, c4 = math.floor(v / 64) % 64, v % 64
    n = n + 1
    if c then out[n] = ENC[c1] .. ENC[c2] .. ENC[c3] .. ENC[c4]
    elseif b then out[n] = ENC[c1] .. ENC[c2] .. ENC[c3]
    else out[n] = ENC[c1] .. ENC[c2] end
  end
  return table.concat(out)
end

-- B64Decode(text): the bytes, or nil when the text isn't Base64.
function ns.B64Decode(s)
  s = s:gsub("=+$", "")
  if s:find("[^A-Za-z0-9+/]") or #s % 4 == 1 then return nil end
  local out, n = {}, 0
  for i = 1, #s, 4 do
    local a, b, c, d = s:byte(i, i + 3)
    local v = DEC[a] * 262144 + DEC[b] * 4096 + (c and DEC[c] * 64 or 0) + (d and DEC[d] or 0)
    local x, y, z = math.floor(v / 65536), math.floor(v / 256) % 256, v % 256
    n = n + 1
    if d then out[n] = string.char(x, y, z)
    elseif c then out[n] = string.char(x, y)
    else out[n] = string.char(x) end
  end
  return table.concat(out)
end

-- Adler32(s): eight hex digits, a short check code for a string.
function ns.Adler32(s)
  local a, b = 1, 0
  for i = 1, #s do
    a = (a + s:byte(i)) % 65521
    b = (b + a) % 65521
  end
  return string.format("%04x%04x", b, a)
end

-- ShareWrap(text): lines of 64 characters, so it fits the box (a string has no spaces to wrap at).
function ns.ShareWrap(s)
  s = (s or ""):gsub("%s", "")
  local out = {}
  for i = 1, #s, WRAP do out[#out + 1] = s:sub(i, i + WRAP - 1) end
  return table.concat(out, "\n")
end

local function validUtf8(s)
  local i, n = 1, #s
  while i <= n do
    local c = s:byte(i)
    if c < 0x80 then
      i = i + 1
    else
      local len
      if c >= 0xC2 and c <= 0xDF then len = 2
      elseif c >= 0xE0 and c <= 0xEF then len = 3
      elseif c >= 0xF0 and c <= 0xF4 then len = 4
      else return false end
      if i + len - 1 > n then return false end
      for j = i + 1, i + len - 1 do
        local x = s:byte(j)
        if x < 0x80 or x > 0xBF then return false end
      end
      i = i + len
    end
  end
  return true
end

local function split(s, sep)
  local out, pos = {}, 1
  while true do
    local a = s:find(sep, pos, true)
    if not a then out[#out + 1] = s:sub(pos); break end
    out[#out + 1] = s:sub(pos, a - 1)
    pos = a + 1
  end
  return out
end

-- ---------------------------------------------------------------------
-- SETTINGS: the only settings a string can carry (a whitelist; any other key is ignored).
-- Left out on purpose: window positions and sizes (scale), fonts, anything per character or for
-- your own class (the buff to offer, the Shift-click buff), the on/off master switch, the debug
-- flag, the do-not-thank names, window hidden / Quiet state, migration flags, and every secret.
-- Each entry: key, t = "bool" | "int" | "num" | "enum", a / b = the range or the allowed words,
-- need = "look" (Daylight UI's look table) or "fade" (Daylight UI's fade engine).
-- ---------------------------------------------------------------------
local specs, specByKey
local function buildSpecs()
  local list = {}
  local function add(key, t, a, b, need) list[#list + 1] = { key = key, t = t, a = a, b = b, need = need } end
  local function words(...) local w = {} for _, x in ipairs({ ... }) do w[x] = true end return w end
  local function wordsOf(t) local w = {} for _, x in ipairs(t) do w[x] = true end return w end
  -- thanks
  add("thanks", "bool"); add("thankInGroups", "bool")
  add("thanksMode", "enum", words("approved", "automatic"))
  add("promptTimeout", "int", 0, 15)
  add("channel", "enum", wordsOf(ns.CHANNELS))
  add("msgMode", "enum", words("random", "cycle", "fixed"))
  add("cooldown", "int", 0, 60)
  add("chaos", "bool"); add("ignoreListSkip", "bool")
  for _, c in ipairs(ns.CLASSES) do add("dntClass." .. c, "bool") end
  -- buffing
  add("minLevel", "int", 1, 60); add("maxAbove", "int", 0, 60); add("maxBelow", "int", 0, 60)
  add("skipPvP", "bool"); add("offInInstances", "bool"); add("quietInCities", "bool"); add("quietAtInns", "bool")
  add("quietMinutes", "int", 1, 60); add("autoPlates", "bool"); add("lowMana", "int", 0, 100)
  for _, c in ipairs(ns.CLASSES) do add("skipClass." .. c, "bool") end
  -- look and visibility (both windows)
  add("listSize", "int", 1, 5)
  add("panelGrow", "enum", words("down", "up")); add("panelFlip", "bool")
  add("panelLoginShow", "bool"); add("panelWakeRange", "bool"); add("panelTargetShow", "bool")
  for _, area in ipairs({ "panel", "thanks" }) do
    add(area .. "NameColor", "enum", words("class", "white"))
    add(area .. "Bg", "bool"); add(area .. "BgAlpha", "num", 0, 1); add(area .. "TextSize", "int", 8, 20)
  end
  -- fade
  for _, path in ipairs({ ns.FADE_PATH.panel, ns.FADE_PATH.thanks }) do
    add(path .. ".opacity", "num", 0, 1)
    add(path .. ".mode", "enum", wordsOf(ns.PANEL_FADE_MODE_ORDER), nil, "fade")
    add(path .. ".alpha", "num", 0, 0.9, "fade")
    add(path .. ".mouseover", "bool", nil, nil, "fade")
    add(path .. ".delay", "num", 0, 30, "fade")
  end
  -- Daylight UI's own look table
  for _, area in ipairs({ "panel", "thanks" }) do
    add(area .. "Look.global", "bool", nil, nil, "look")
    add(area .. "Look.windowAlpha", "num", 0, 1, "look")
    add(area .. "Look.borderPx", "int", 1, 16, "look")
  end
  local byKey = {}
  for _, sp in ipairs(list) do byKey[sp.key] = sp end
  return list, byKey
end
local function getSpecs()
  if not specs then specs, specByKey = buildSpecs() end
  return specs, specByKey
end
function ns.ShareSpecs() return getSpecs() end

-- Can this setting be used here? (The look table and the fade engine are Daylight UI's.)
local function available(sp)
  if sp.need == "look" then return ns.HAS_LOOK == true end
  if sp.need == "fade" then return ns.CanFade ~= nil and ns.CanFade() == true end
  return true
end

-- decodeValue(spec, text): the value, or nil when the text isn't a good value for this setting.
local function decodeValue(sp, v)
  if type(v) ~= "string" or #v > 24 then return nil end
  if sp.t == "bool" then
    if v == "1" then return true elseif v == "0" then return false end
    return nil
  elseif sp.t == "enum" then
    return sp.a[v] and v or nil
  end
  local pattern = sp.t == "int" and "^%-?%d+$" or "^%-?%d+%.?%d*$"
  if not v:match(pattern) then return nil end
  local n = tonumber(v)
  if not n or n < sp.a or n > sp.b then return nil end
  return n
end

-- encodeValue(spec, value): the text for a value, or nil when it isn't a good value.
local function encodeValue(sp, v)
  local text
  if sp.t == "bool" then
    if type(v) ~= "boolean" then return nil end
    text = v and "1" or "0"
  elseif sp.t == "enum" then
    text = v
  elseif type(v) == "number" then
    if sp.t == "int" then
      text = string.format("%d", math.floor(v + 0.5))
    else
      text = string.format("%.4f", v):gsub("0+$", ""):gsub("%.$", "")
    end
  end
  if type(text) ~= "string" or decodeValue(sp, text) == nil then return nil end
  return text
end

local function sameValue(a, b)
  if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 1e-6 end
  return a == b
end

-- ---------------------------------------------------------------------
-- Building a string
-- ---------------------------------------------------------------------
local function field(s, max)
  s = (tostring(s or ""):gsub("[%c|]", ""))
  if max and #s > max then s = s:sub(1, max) end
  return s
end

-- ShareEncode(kind, sets): sets = { { name = , lines = { templates } } }. The string, or nil and why.
function ns.ShareEncode(kind, sets, extra)
  local rows = { "M1", "K\t" .. kind }
  local nlines = 0
  if extra then
    for _, p in ipairs(extra.settings or {}) do rows[#rows + 1] = "P\t" .. p[1] .. "\t" .. p[2] end
    for _, t in ipairs(extra.ticks or {}) do rows[#rows + 1] = "T\t" .. (t.on and "1" or "0") .. "\t" .. field(t.name) end
  end
  for _, s in ipairs(sets) do
    rows[#rows + 1] = "S\t" .. field(s.name) .. "\t" .. #s.lines
    for _, t in ipairs(s.lines) do
      local text = tostring(t.text or ""):gsub("[%z\1-\9\11-\31\127|]", ""):gsub("\n", "\1")
      rows[#rows + 1] = table.concat({ "L", t.sex or "any", t.join and "1" or "0", field(t.class), field(t.race),
        field(t.faction), text }, "\t")
      nlines = nlines + 1
    end
  end
  local body = table.concat(rows, "\n") .. "\n"
  local payload = body .. "E\t" .. #sets .. "\t" .. nlines .. "\t" .. ns.Adler32(body) .. "\n"
  local str = ns.SHARE_PREFIX .. ns.B64Encode(payload)
  if #str > ns.SHARE_MAX_CHARS then return nil, "that is more text than Merci shares at once" end
  return str
end

-- ShareExportable(set): true, or false and why. The locked set and Vulgar are never shared.
function ns.ShareExportable(set)
  if not set then return false, "no such set" end
  if set.locked then return false, set.name .. " is locked and can't be exported" end
  if ns.IsVulgar(set) then return false, set.name .. " can't be exported (it needs its own confirmation)" end
  return true
end

local function snapshot(set)
  local lines = {}
  for i, t in ipairs(ns.SetLines(set)) do lines[i] = t end
  return { name = set.name, lines = lines }
end

-- ShareExport(kind, setId, index): the string and { what, sets, lines }, or nil and why.
--   kind "line": line number index of set setId.   kind "set": the whole set.   kind "all": your own sets.
function ns.ShareExport(kind, setId, index)
  local sets = {}
  local what, extra
  if kind == "setup" then
    for _, set in ipairs(ns.AllSets()) do
      if not set.builtin and ns.ShareExportable(set) and #ns.SetLines(set) > 0 then sets[#sets + 1] = snapshot(set) end
    end
    extra = { settings = {}, ticks = {} }
    for _, sp in ipairs((getSpecs())) do
      if available(sp) then
        local text = encodeValue(sp, ns.Get(sp.key))
        if text then extra.settings[#extra.settings + 1] = { sp.key, text } end
      end
    end
    for _, set in ipairs(ns.AllSets()) do
      if not ns.IsVulgar(set) then extra.ticks[#extra.ticks + 1] = { on = ns.SetSelected(set) and true or false, name = set.name } end
    end
    what = "Your Merci setup"
  elseif kind == "all" then
    for _, set in ipairs(ns.AllSets()) do
      if not set.builtin and ns.ShareExportable(set) and #ns.SetLines(set) > 0 then sets[#sets + 1] = snapshot(set) end
    end
    if #sets == 0 then return nil, "you have no sets of your own with lines in them yet" end
    what = "All your own sets"
  else
    local set = setId and ns.GetSet(setId)
    local ok, why = ns.ShareExportable(set)
    if not ok then return nil, why end
    local s = snapshot(set)
    if #s.lines == 0 then return nil, set.name .. " has no lines to export" end
    if kind == "line" then
      local t = s.lines[index or 0]
      if not t then return nil, "that line doesn't exist" end
      s.lines = { t }
      what = "One line from " .. set.name
    elseif kind == "set" then
      what = set.name
    else
      return nil, "nothing to export"
    end
    sets[1] = s
  end
  local str, why = ns.ShareEncode(kind, sets, extra)
  if not str then return nil, why end
  local n = 0
  for _, s in ipairs(sets) do n = n + #s.lines end
  local ticked = 0
  if extra then for _, t in ipairs(extra.ticks) do if t.on then ticked = ticked + 1 end end end
  return str, { what = what, sets = #sets, lines = n, settings = extra and #extra.settings or 0,
    ticks = extra and #extra.ticks or 0, ticked = ticked }
end

-- ---------------------------------------------------------------------
-- Reading a string (nothing here runs code or touches your sets)
-- ---------------------------------------------------------------------
local function cleanName(name)
  name = field(name):gsub("^%s+", ""):gsub("%s+$", "")
  if ns.ulen(name) > ns.MAX_SET_NAME then name = ns.usub(name, ns.MAX_SET_NAME) end
  if name == "" or not validUtf8(name) then name = "Imported" end
  return name
end

local function parsePayload(payload)
  local rows = split(payload, "\n")
  if rows[1] ~= "M1" then return nil, "that isn't a Merci export" end
  if payload:sub(-1) ~= "\n" then return nil, "the text is cut off (was all of it copied?)" end
  local r = { sets = {}, dropped = 0, pipes = 0, long = 0, nlines = 0, settings = {}, ticks = {}, ignored = 0, invalid = 0, dupes = 0 }
  local _, byKey = getSpecs()
  local seenKey, rowsP, rowsT = {}, 0, 0
  local cur, ended, rawTotal = nil, false, 0
  local body = { rows[1] }
  for i = 2, #rows do
    local row = rows[i]
    if ended then
      if row ~= "" then return nil, "the text is damaged (anything after the end)" end
    elseif row ~= "" then
      local f = split(row, "\t")
      local kind = f[1]
      if kind == "K" then
        if f[2] ~= "line" and f[2] ~= "set" and f[2] ~= "all" and f[2] ~= "setup" or #f ~= 2 then return nil, "the text is damaged" end
        r.kind = f[2]
      elseif kind == "S" then
        if #f ~= 3 or not tonumber(f[3]) then return nil, "the text is damaged" end
        if #r.sets >= ns.MAX_SETS then return nil, "it holds more than " .. ns.MAX_SETS .. " sets" end
        cur = { name = cleanName(f[2]), lines = {}, declared = tonumber(f[3]), raw = 0 }
        r.sets[#r.sets + 1] = cur
      elseif kind == "L" then
        if not cur or #f ~= 7 then return nil, "the text is damaged" end
        if cur.raw >= ns.MAX_TEMPLATES then return nil, "a set in it has more than " .. ns.MAX_TEMPLATES .. " lines" end
        cur.raw = cur.raw + 1
        rawTotal = rawTotal + 1
        local text = f[7]:gsub("\1", "\n")
        if text:find("|", 1, true) then r.pipes = r.pipes + 1 end
        text = text:gsub("[%z\2-\9\11-\31\127|]", "")
        local t
        if validUtf8(text) and #text <= ns.MAX_LINES * (ns.MAX_TEMPLATE_LEN * 4 + 1) and #f[4] < 80 and #f[5] < 80 and #f[6] < 80 then
          t = ns.CopyTemplate({ text = text, sex = f[2], join = f[3] == "1",
            class = f[4] ~= "" and f[4] or nil, race = f[5] ~= "" and f[5] or nil, faction = f[6] ~= "" and f[6] or nil })
        end
        if t and t.text ~= "" then
          cur.lines[#cur.lines + 1] = t
          r.nlines = r.nlines + 1
          if ns.EstimateLength(t.text, t.join) > ns.MAX_CHAT_LEN then r.long = r.long + 1 end
        else
          r.dropped = r.dropped + 1
        end
      elseif kind == "P" then
        -- a setting: only keys on the whitelist, only good values; anything else is ignored and counted
        if r.kind ~= "setup" or #f ~= 3 then return nil, "the text is damaged" end
        rowsP = rowsP + 1
        if rowsP > 300 then return nil, "it holds more settings than any real one" end
        local sp = #f[2] <= 64 and byKey[f[2]] or nil
        if not sp then
          r.ignored = r.ignored + 1
        elseif seenKey[sp.key] then
          r.dupes = r.dupes + 1
        else
          seenKey[sp.key] = true
          local v = decodeValue(sp, f[3])
          if v == nil then r.invalid = r.invalid + 1
          else r.settings[#r.settings + 1] = { key = sp.key, value = v, spec = sp } end
        end
      elseif kind == "T" then
        if r.kind ~= "setup" or #f ~= 3 or (f[2] ~= "0" and f[2] ~= "1") then return nil, "the text is damaged" end
        rowsT = rowsT + 1
        if rowsT > 60 then return nil, "it holds more ticks than any real one" end
        r.ticks[#r.ticks + 1] = { on = f[2] == "1", name = cleanName(f[3]) }
      elseif kind == "E" then
        if #f ~= 4 then return nil, "the text is damaged" end
        local want = table.concat(body, "\n") .. "\n"
        if ns.Adler32(want) ~= f[4]:lower() then return nil, "the text is damaged or cut off (the check code doesn't match)" end
        if tonumber(f[2]) ~= #r.sets or tonumber(f[3]) ~= rawTotal then return nil, "the text is damaged (the counts don't match)" end
        ended = true
      else
        return nil, "the text is damaged"
      end
      if kind ~= "E" then body[#body + 1] = row end
    end
  end
  if not ended then return nil, "the text is cut off (was all of it copied?)" end
  for _, s in ipairs(r.sets) do
    if s.declared ~= s.raw then return nil, "the text is damaged (the counts don't match)" end
  end
  if not r.kind then return nil, "the text is damaged" end
  if r.nlines == 0 and #r.settings == 0 and #r.ticks == 0 then
    return nil, r.kind == "setup" and "it has nothing usable" or "it has no usable lines"
  end
  -- empty sets are left out
  local keep = {}
  for _, s in ipairs(r.sets) do if #s.lines > 0 then keep[#keep + 1] = s end end
  r.sets = keep
  r.nsets = #keep
  r.hasLines = #keep > 0
  r.hasSettings = #r.settings > 0 or #r.ticks > 0
  return r
end

-- ShareParse(text): the pasted text read and checked. Returns a table
--   { kind, sets = { { name, lines } }, nsets, nlines, long, dropped, pipes }
-- or nil and the reason (a short phrase for "Can't import: ...").
function ns.ShareParse(text)
  if type(text) ~= "string" then return nil, "nothing pasted" end
  -- Spaces and line breaks can't be more than the text the box wraps.
  if #text > ns.SHARE_MAX_CHARS * 2 then return nil, "it's far bigger than any real one" end
  local s = text:gsub("%s", "")
  s = s:gsub("\239\187\191", ""):gsub("\194\160", ""):gsub("\226\128[\139-\141]", "")
  s = s:gsub("^`+", ""):gsub("`+$", "")
  if s == "" then return nil, "nothing pasted" end
  if #s > ns.SHARE_MAX_CHARS then return nil, "it's far bigger than any real one" end
  local ver, rest = s:match("^!MERCI(%d+)_(.*)$")
  if not ver then return nil, "that isn't a Merci export" end
  if tonumber(ver) ~= 1 then return nil, "it's from a newer Merci; update to import it" end
  local payload = ns.B64Decode(rest)
  if not payload or payload == "" then return nil, "the text is damaged (was all of it copied?)" end
  return parsePayload(payload)
end

-- ---------------------------------------------------------------------
-- Putting it in
-- ---------------------------------------------------------------------
local function findSetByName(name)
  local low = name:lower()
  for _, set in ipairs(ns.AllSets()) do
    if set.name:lower() == low then return set end
  end
end

local function uniqueName(base)
  base = ns.usub(base, ns.MAX_SET_NAME)
  if not findSetByName(base) then return base end
  for n = 2, 99 do
    local suffix = " (" .. n .. ")"
    local cand = ns.usub(base, ns.MAX_SET_NAME - #suffix) .. suffix
    if not findSetByName(cand) then return cand end
  end
end

local function lineKey(t)
  return table.concat({ t.text, t.sex or "any", t.join and "1" or "0", t.class or "", t.race or "", t.faction or "" }, "\1")
end

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

local function addNew(rec, sum)
  local d = ns.db()
  if #d.custom >= ns.MAX_SETS then sum.noRoom = sum.noRoom + 1; return end
  local name = uniqueName(rec.name)
  local id = name and ns.CreateSet(name)
  if not id then sum.noRoom = sum.noRoom + 1; return end
  d.setsOn[id] = false                              -- ns.CreateSet ticks a new set; an import never does
  local set = ns.GetSet(id)
  for _, t in ipairs(rec.lines) do ns.AddLine(set, t) end
  sum.newSets = sum.newSets + 1
  sum.newLines = sum.newLines + #ns.SetLines(set)
  if name ~= rec.name then sum.renamed[#sum.renamed + 1] = { rec.name, name } end
  sum.ids[#sum.ids + 1] = id
  sum.map[rec.name:lower()] = id
end

local function mergeInto(rec, sum)
  local target = findSetByName(rec.name)
  -- The locked set and Vulgar never take lines: those come in as a new set of their own.
  if target and (target.locked or ns.IsVulgar(target)) then target = nil end
  if not target then return addNew(rec, sum) end
  sum.map[rec.name:lower()] = target.id
  local list = ns.SetLines(target)
  local seen = {}
  for _, t in ipairs(list) do seen[lineKey(t)] = true end
  local added = 0
  for _, t in ipairs(rec.lines) do
    local c = ns.CopyTemplate(t)
    local key = lineKey(c)
    if seen[key] then sum.dups = sum.dups + 1
    elseif #list >= ns.MAX_TEMPLATES then sum.full = sum.full + 1
    else list[#list + 1] = c; seen[key] = true; added = added + 1 end
  end
  if added > 0 then sum.mergedSets = sum.mergedSets + 1; sum.mergedLines = sum.mergedLines + added end
end

-- Ticks: where a shared tick lands. Returns the set, or nil and why. A tick can never reach Vulgar.
-- map: set name (lower case) -> id of the set this import just made or merged into.
local function tickTarget(t, map)
  local low = t.name:lower()
  local vulgar = ns.GetSet(ns.VULGAR_ID)
  if vulgar and low == vulgar.name:lower() then return nil, "Vulgar is never ticked by an import" end
  local set = map and map[low] and ns.GetSet(map[low]) or findSetByName(t.name)
  if not set then return nil, "no set named " .. t.name end
  if ns.IsVulgar(set) then return nil, "Vulgar is never ticked by an import" end
  return set
end

-- ShareSettingsPlan(parsed, withLines): what the settings part would do here (for the preview).
--   settings = how many can be used here, unavailable = how many need Daylight UI,
--   ticks = how many ticks have a set to land on, lost = the ticks that don't.
function ns.ShareSettingsPlan(parsed, withLines)
  local plan = { settings = 0, unavailable = 0, ticks = 0, lost = {} }
  for _, s in ipairs(parsed.settings or {}) do
    if available(s.spec) then plan.settings = plan.settings + 1 else plan.unavailable = plan.unavailable + 1 end
  end
  local incoming = {}
  if withLines then for _, rec in ipairs(parsed.sets) do incoming[rec.name:lower()] = "incoming" end end
  for _, t in ipairs(parsed.ticks or {}) do
    local ok, why
    if incoming[t.name:lower()] then
      local vulgar = ns.GetSet(ns.VULGAR_ID)
      ok = not (vulgar and t.name:lower() == vulgar.name:lower())
      why = "Vulgar is never ticked by an import"
    else
      local set
      set, why = tickTarget(t, nil)
      ok = set ~= nil
    end
    if ok then plan.ticks = plan.ticks + 1 else plan.lost[#plan.lost + 1] = t.name end
  end
  return plan
end

local function applySettings(parsed, sum)
  for _, s in ipairs(parsed.settings or {}) do
    if available(s.spec) then
      local cur = ns.Get(s.key)
      if not sameValue(cur, s.value) then sum.settingsChanged = sum.settingsChanged + 1 end
      ns.Set(s.key, s.value)
      sum.settingsApplied = sum.settingsApplied + 1
    else
      sum.settingsUnavailable = sum.settingsUnavailable + 1
    end
  end
  local d = ns.db()
  for _, t in ipairs(parsed.ticks or {}) do
    local set, why = tickTarget(t, sum.map)
    if set then
      if ns.SetSelected(set) ~= t.on then sum.ticksChanged = sum.ticksChanged + 1 end
      d.setsOn[set.id] = t.on
      sum.ticksSet = sum.ticksSet + 1
    else
      sum.ticksLost[#sum.ticksLost + 1] = { t.name, why }
    end
  end
end

-- ShareApply(parsed, mode, parts): mode "add" (new sets) or "merge" (into sets with the same name),
-- for the lines part. parts = "lines" (default), "settings" or "all".
-- Returns a summary table; sum.message is the sentence to show.
function ns.ShareApply(parsed, mode, parts)
  parts = parts or "lines"
  local doLines = parts == "lines" or parts == "all"
  local doSettings = parts == "settings" or parts == "all"
  local sum = { mode = mode, parts = parts, ok = false, newSets = 0, newLines = 0, mergedSets = 0, mergedLines = 0,
    dups = 0, full = 0, noRoom = 0, renamed = {}, ids = {}, map = {},
    settingsApplied = 0, settingsChanged = 0, settingsUnavailable = 0, ticksSet = 0, ticksChanged = 0, ticksLost = {} }
  if type(parsed) ~= "table" or type(parsed.sets) ~= "table" then sum.message = "nothing to import"; return sum end
  if doLines then
    for _, rec in ipairs(parsed.sets) do
      if mode == "merge" then mergeInto(rec, sum) else addNew(rec, sum) end
    end
  end
  if doSettings then applySettings(parsed, sum) end

  local parts_ = {}
  if sum.newSets > 0 then
    parts_[#parts_ + 1] = "Added " .. plural(sum.newSets, "set", "sets") .. " (" .. plural(sum.newLines, "line", "lines") .. ")"
  end
  if sum.mergedLines > 0 then
    parts_[#parts_ + 1] = "Merged " .. plural(sum.mergedLines, "line", "lines") .. " into " .. plural(sum.mergedSets, "set", "sets")
  end
  if sum.dups > 0 then parts_[#parts_ + 1] = "skipped " .. plural(sum.dups, "duplicate", "duplicates") end
  if sum.full > 0 then parts_[#parts_ + 1] = "left out " .. plural(sum.full, "line", "lines") .. " that didn't fit (" .. ns.MAX_TEMPLATES .. " per set)" end
  if sum.noRoom > 0 then parts_[#parts_ + 1] = "left out " .. plural(sum.noRoom, "set", "sets") .. " (the most is " .. ns.MAX_SETS .. " sets of your own)" end
  local linesAdded = sum.newSets + sum.mergedLines
  local settingsDone = sum.settingsApplied > 0 or sum.ticksSet > 0
  local msg = ""
  if linesAdded > 0 or settingsDone then
    sum.ok = true
    msg = table.concat(parts_, ", ")
    if msg ~= "" then msg = msg .. "." end
    if settingsDone then
      local bits = {}
      if sum.settingsApplied > 0 then
        bits[#bits + 1] = plural(sum.settingsApplied, "setting", "settings") .. " (" .. sum.settingsChanged .. " changed)"
      end
      if sum.ticksSet > 0 then bits[#bits + 1] = "ticks on " .. plural(sum.ticksSet, "set", "sets") end
      msg = msg .. (msg ~= "" and " " or "") .. "Applied " .. table.concat(bits, " and ") .. "."
    end
    for i, r in ipairs(sum.renamed) do
      if i > 2 then break end
      msg = msg .. " \"" .. r[1] .. "\" is now \"" .. r[2] .. "\"."
    end
    if sum.newSets > 0 and sum.ticksSet == 0 then msg = msg .. " New sets start unticked: tick the ones you want in the thanks options." end
    if ns.Get and ns.Get("chaos") == true and sum.newSets > 0 then
      msg = msg .. " Chaos is on, so their lines can come up anyway."
    end
  elseif (sum.dups > 0 and sum.noRoom == 0) or (doSettings and not doLines and #(parsed.settings or {}) + #(parsed.ticks or {}) > 0) then
    sum.ok = true
    msg = doSettings and not doLines and "Nothing to change: no setting here could be used." or "Nothing new: every line is already there."
  elseif not doLines and not doSettings then
    msg = "Can't import: nothing chosen."
  else
    msg = "Can't import: " .. (sum.noRoom > 0 and ("you already have the most sets of your own (" .. ns.MAX_SETS .. "); delete one first.") or "nothing fitted.")
  end
  if sum.settingsUnavailable > 0 then
    msg = msg .. " " .. plural(sum.settingsUnavailable, "setting needs", "settings need") .. " Daylight UI and " .. (sum.settingsUnavailable == 1 and "was" or "were") .. " skipped."
  end
  if #sum.ticksLost > 0 then
    local names = {}
    for i, l in ipairs(sum.ticksLost) do
      if i > 3 then names[#names + 1] = "..."; break end
      names[#names + 1] = l[1]
    end
    msg = msg .. " Skipped " .. plural(#sum.ticksLost, "tick", "ticks") .. " (" .. table.concat(names, ", ") .. "): no such set here, or Vulgar, which an import never ticks."
  end
  sum.message = msg
  if ns.Log then ns.Log("Import (" .. tostring(mode) .. ", " .. parts .. "): " .. sum.message) end
  return sum
end

-- Redraw the sets editor (and the options page around it) after a change.
local function refresh()
  if ns.setsEditor and ns.setsEditor.Update then ns.setsEditor.Update() end
  if ns.RelayoutOptions then ns.RelayoutOptions() end
end

-- ---------------------------------------------------------------------
-- The window: a string to copy, or a place to paste one. Daylight UI's look when it is loaded.
-- ---------------------------------------------------------------------
local BOX_W, BOX_H, EDGE = 520, 340, 16
local win

local function pop(text)
  local r, g, b = ns.Accent()
  local function h(x) return math.floor(math.min(1, math.max(0, x)) * 255 + 0.5) end
  return string.format("|cff%02x%02x%02x%s|r", h(r), h(g), h(b), text)
end

local function setColor(fs, name)
  local c = ns.Color(name)
  fs:SetTextColor(c[1], c[2], c[3])
end

local function makeChip(parent, text)
  if ns.API and ns.API.Chip then
    local ok, c = pcall(ns.API.Chip, parent, text)
    if ok and c then return c end
  end
  local b = ns.Button(parent, text, 22)
  b:SetWidth(170)
  function b.SetOn(on) b:SetAlpha(on and 1 or 0.55); ns.SetButtonText(b, (on and "(x) " or "( ) ") .. text) end
  function b.FitWidth() end
  return b
end

local function build()
  if win then return win end
  local f = CreateFrame("Frame", "MerciShareWindow", UIParent, "BackdropTemplate")
  f:SetSize(BOX_W, BOX_H)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  ns.Skin(f, { window = true })
  if _G.UISpecialFrames then table.insert(_G.UISpecialFrames, "MerciShareWindow") end   -- Escape closes it

  f.title = ns.Text(f, "head", "LEFT")
  f.title:SetPoint("TOPLEFT", EDGE, -14)
  f.x = ns.Close(f, function() f:Hide() end)
  f.x:SetPoint("TOPRIGHT", -8, -8)
  f.hint = ns.Text(f, "small", "LEFT")
  f.hint:SetPoint("TOPLEFT", EDGE, -42)
  f.hint:SetPoint("RIGHT", f, "RIGHT", -EDGE, 0)
  f.hint:SetWordWrap(true); f.hint:SetJustifyV("TOP"); f.hint:SetHeight(30)

  -- buttons, the mode chips and the status line (bottom up)
  f.close = ns.Button(f, "Close", 26); f.close:SetWidth(100)
  f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -EDGE, 12)
  f.close:SetScript("OnClick", function() f:Hide() end)
  f.go = ns.Button(f, "Import", 26); f.go:SetWidth(120)
  f.go:SetPoint("RIGHT", f.close, "LEFT", -8, 0)
  if ns.API and ns.API.MainButton then pcall(ns.API.MainButton, f.go, true) end
  f.chips = CreateFrame("Frame", nil, f)
  f.chips:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", EDGE, 46)
  f.chips:SetPoint("RIGHT", f, "RIGHT", -EDGE, 0)
  f.chips:SetHeight(22)
  f.chipAdd = makeChip(f.chips, "Add as new sets")
  f.chipAdd:SetPoint("LEFT", f.chips, "LEFT", 0, 0)
  f.chipMerge = makeChip(f.chips, "Merge into existing sets")
  f.chipMerge:SetPoint("LEFT", f.chipAdd, "RIGHT", 8, 0)
  f.chipAdd.FitWidth(); f.chipMerge.FitWidth()
  -- what to take from a setup string: its lines and sets, its settings, or both
  f.partChips = CreateFrame("Frame", nil, f)
  f.partChips:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", EDGE, 46)
  f.partChips:SetPoint("RIGHT", f, "RIGHT", -EDGE, 0)
  f.partChips:SetHeight(22)
  f.chipLines = makeChip(f.partChips, "Lines and sets only")
  f.chipLines:SetPoint("LEFT", f.partChips, "LEFT", 0, 0)
  f.chipSettings = makeChip(f.partChips, "Merci settings only")
  f.chipSettings:SetPoint("LEFT", f.chipLines, "RIGHT", 8, 0)
  f.chipAll = makeChip(f.partChips, "Everything")
  f.chipAll:SetPoint("LEFT", f.chipSettings, "RIGHT", 8, 0)
  f.chipLines.FitWidth(); f.chipSettings.FitWidth(); f.chipAll.FitWidth()
  f.status = ns.Text(f, "small", "LEFT")
  f.status:SetPoint("RIGHT", f, "RIGHT", -EDGE, 0)
  f.status:SetWordWrap(true); f.status:SetJustifyV("TOP"); f.status:SetHeight(44)

  -- the scrolling text
  local thin = ns.API and ns.API.Scroll
  f.scroll = CreateFrame("ScrollFrame", nil, f, (not thin) and "UIPanelScrollFrameTemplate" or nil)
  f.scroll:SetPoint("TOPLEFT", f.hint, "BOTTOMLEFT", 0, -12)
  f.scroll:SetPoint("BOTTOMRIGHT", f.status, "TOPRIGHT", thin and 0 or -22, 8)
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetColorTexture(0, 0, 0, 0.35)
  f.bg:SetPoint("TOPLEFT", f.scroll, "TOPLEFT", -6, 6)
  f.bg:SetPoint("BOTTOMRIGHT", f.scroll, "BOTTOMRIGHT", 6, -6)
  local e = CreateFrame("EditBox", nil, f.scroll)
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  local fok, font = false, nil
  if ns.API and ns.API.Font then fok, font = pcall(ns.API.Font) end
  if fok and type(font) == "string" then e:SetFont(font, 12, "") else e:SetFontObject(ChatFontNormal or "ChatFontNormal") end
  e:SetWidth(BOX_W - 2 * EDGE - (thin and 0 or 22))
  e:SetMaxLetters(0)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
  f.scroll:SetScrollChild(e)
  f.scroll:EnableMouse(true)
  f.scroll:SetScript("OnMouseDown", function() e:SetFocus() end)
  if thin then pcall(ns.API.Scroll, f.scroll, {}) end
  -- keep the cursor in view
  e:SetScript("OnCursorChanged", function(_, _, y, _, h)
    if type(y) ~= "number" or type(h) ~= "number" then return end
    local at, view = f.scroll:GetVerticalScroll() or 0, f.scroll:GetHeight() or 0
    if view <= 0 then return end
    local top, bottom = -y, -y + h
    if top < at then f.scroll:SetVerticalScroll(top)
    elseif bottom > at + view then f.scroll:SetVerticalScroll(bottom - view) end
  end)
  f.edit = e
  f:Hide()
  win = f
  return f
end

-- Typing can't change the text of an export: put it back, selected.
local function lock(text, select)
  win.edit:SetScript("OnTextChanged", function(self, user)
    if user then
      self:SetText(text)
      if select then self:HighlightText() end
    end
  end)
end

-- Lay the window out for an export (no chips, no Import) or an import. A string with settings
-- in it gets a second row of chips (what to take) and a taller window.
local function place(importing, withSettings)
  withSettings = importing and withSettings
  local lift = importing and (withSettings and 60 or 30) or 0
  win:SetHeight(BOX_H + (withSettings and 50 or 0))
  win.status:SetHeight(withSettings and 64 or 44)
  win.status:ClearAllPoints()
  win.status:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", EDGE, 46 + lift)
  win.status:SetPoint("RIGHT", win, "RIGHT", -EDGE, 0)
  win.partChips:ClearAllPoints()
  win.partChips:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", EDGE, 46)
  win.partChips:SetPoint("RIGHT", win, "RIGHT", -EDGE, 0)
  win.chips:ClearAllPoints()
  win.chips:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", EDGE, withSettings and 76 or 46)
  win.chips:SetPoint("RIGHT", win, "RIGHT", -EDGE, 0)
  win.chips:SetShown(importing)
  win.partChips:SetShown(withSettings)
  win.withSettings = withSettings
  win.go:SetShown(importing)
end

local function show(title, hint, importing, withSettings)
  build()
  win.title:SetText(title)
  win.hint:SetText(hint)
  win.status:SetText("")
  win.importing = importing
  place(importing, withSettings)
  win:Show()
  win:Raise()
  return win
end

-- ShareWindow(): the window (for the tests).
function ns.ShareWindow() return win end

-- ShareShowExport(kind, setId, index): open the window with the string selected. Returns true, or false and why.
function ns.ShareShowExport(kind, setId, index)
  local str, info = ns.ShareExport(kind, setId, index)
  if not str then return false, info end
  local w = show(kind == "setup" and "Export Merci setup" or "Export thanks lines",
    info.what .. ". Ctrl+C to copy, then share it.", false)
  local text = ns.ShareWrap(str)
  w.edit:SetText(text)
  local said = "Shares " .. pop(plural(info.sets, "set", "sets")) .. ", " .. pop(plural(info.lines, "line", "lines"))
  if kind == "setup" then
    said = said .. ", " .. pop(plural(info.settings, "setting", "settings")) .. ", ticks on " .. pop(plural(info.ticked, "set", "sets"))
  end
  w.status:SetText(said .. ".")
  setColor(w.status, "TEXT")
  lock(text, true)
  w.edit:SetFocus()
  w.edit:HighlightText()
  w.exported = str
  return true
end

-- The preview sentence for what the string would do with the chosen parts.
local function describe(p, mode, parts)
  local doLines = parts == "lines" or parts == "all"
  local doSettings = parts == "settings" or parts == "all"
  local bits = {}
  if doLines then
    bits[#bits + 1] = pop(plural(p.nsets, "set", "sets"))
    bits[#bits + 1] = pop(plural(p.nlines, "line", "lines"))
  end
  local plan = doSettings and ns.ShareSettingsPlan(p, doLines)
  if plan then
    bits[#bits + 1] = pop(plural(plan.settings, "setting", "settings"))
    if plan.ticks > 0 then bits[#bits + 1] = "ticks on " .. pop(plural(plan.ticks, "set", "sets")) end
  end
  local msg = "Takes " .. table.concat(bits, ", ")
  if doLines then
    local names = {}
    for i, s in ipairs(p.sets) do
      if i > 4 then names[#names + 1] = "..."; break end
      names[#names + 1] = s.name .. " (" .. #s.lines .. ")"
    end
    msg = msg .. ": " .. table.concat(names, ", ")
  end
  msg = msg .. "."
  if doLines then
    if mode == "merge" then
      msg = msg .. " Lines go into your sets of the same name (duplicates skipped); the rest become new sets."
    elseif doSettings and plan.ticks > 0 then
      msg = msg .. " New sets are ticked as the setup has them."
    else
      msg = msg .. " New sets start unticked."
    end
    if p.long > 0 then msg = msg .. " " .. plural(p.long, "line", "lines") .. " may be cut at 255 characters." end
    if p.dropped > 0 then msg = msg .. " " .. plural(p.dropped, "unreadable line is", "unreadable lines are") .. " skipped." end
  end
  if plan then
    msg = msg .. " Settings apply at once (Show buff list at login from your next login); window positions and sizes stay yours."
    if plan.unavailable > 0 then msg = msg .. " " .. plural(plan.unavailable, "setting needs", "settings need") .. " Daylight UI and will be skipped." end
    if #plan.lost > 0 then msg = msg .. " " .. plural(#plan.lost, "tick has", "ticks have") .. " no set here (or is Vulgar) and will be skipped." end
  end
  if p.ignored > 0 or p.invalid > 0 then
    msg = msg .. " " .. (p.ignored + p.invalid) .. " unknown or bad settings in the string are ignored."
  end
  return msg
end

-- The three ways to take a setup, and whether this string can give each one.
local function partsOk(p, parts)
  if parts == "lines" then return p.hasLines end
  if parts == "settings" then return p.hasSettings end
  return p.hasLines and p.hasSettings
end

-- ShareShowImport(): open the paste window.
function ns.ShareShowImport()
  local w = show("Import thanks lines",
    "Paste a Merci export (Ctrl+V). Add it as new sets, or merge its lines into sets you already have. New sets start unticked.", true, false)
  w.edit:SetText("")
  w.mode, w.parts, w.pending, w.ready, w.shownText = "add", "lines", nil, false, nil
  local function ready()
    w.ready = w.pending ~= nil and partsOk(w.pending, w.parts)
    w.go:SetAlpha(w.ready and 1 or 0.4)
  end
  local function said()
    if w.pending and partsOk(w.pending, w.parts) then
      w.status:SetText(describe(w.pending, w.mode, w.parts)); setColor(w.status, "TEXT")
    end
  end
  local function paint()
    w.chipAdd.SetOn(w.mode == "add"); w.chipMerge.SetOn(w.mode == "merge")
    w.chipLines.SetOn(w.parts == "lines"); w.chipSettings.SetOn(w.parts == "settings"); w.chipAll.SetOn(w.parts == "all")
    local linesOn = w.parts ~= "settings"
    w.chipAdd:SetAlpha(linesOn and 1 or 0.4); w.chipMerge:SetAlpha(linesOn and 1 or 0.4)
    for parts, chip in pairs({ lines = w.chipLines, settings = w.chipSettings, all = w.chipAll }) do
      chip:SetAlpha((not w.pending or partsOk(w.pending, parts)) and 1 or 0.4)
    end
  end
  local function pickMode(mode)
    if w.parts == "settings" then return end            -- no lines taken: nothing to add or merge
    w.mode = mode
    paint(); said()
  end
  local function pickParts(parts)
    if w.pending and not partsOk(w.pending, parts) then return end     -- dimmed: this string can't give it
    w.parts = parts
    paint(); said(); ready()
  end
  w.chipAdd:SetScript("OnClick", function() pickMode("add") end)
  w.chipMerge:SetScript("OnClick", function() pickMode("merge") end)
  w.chipLines:SetScript("OnClick", function() pickParts("lines") end)
  w.chipSettings:SetScript("OnClick", function() pickParts("settings") end)
  w.chipAll:SetScript("OnClick", function() pickParts("all") end)
  w.edit:SetScript("OnTextChanged", function(self, user)
    local now = self:GetText() or ""
    -- Pasted as one long line: shown in lines so it fits the box.
    if user and #now > WRAP and not now:find("\n", 1, true) then
      now = ns.ShareWrap(now)
      self:SetText(now)
    end
    local p, why = ns.ShareParse(now)
    if p then
      -- a different string: lines and sets only when it has lines (the safest), else its settings;
      -- the same string pasted again keeps your choice
      if now ~= w.shownText then
        w.parts = p.hasLines and "lines" or "settings"
        w.shownText = now
      end
      w.pending = p
      place(true, p.hasSettings)
      paint(); said()
    else
      w.pending, w.shownText = nil, nil
      w.parts = "lines"
      place(true, false)
      paint()
      w.status:SetText(now == "" and "" or ("Can't import: " .. why .. "."))
      setColor(w.status, "WARN")
    end
    ready()
  end)
  w.go:SetScript("OnClick", function()
    if not w.pending or not partsOk(w.pending, w.parts) then return end
    local sum = ns.ShareApply(w.pending, w.mode, w.parts)
    if not sum.ok then
      w.status:SetText(sum.message); setColor(w.status, "WARN")
      return
    end
    w:Hide()
    ns.Print(sum.message)
    refresh()
  end)
  paint()
  ready()
  w.edit:SetFocus()
  return w
end

-- ShareByName(name): "/merci export <set name>" finds the set by name.
function ns.ShareFindSet(name)
  return findSetByName(name or "")
end
