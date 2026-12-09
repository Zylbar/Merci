-- Merci, Data.lua: the buffs each class can offer, the loader for the thank-you
-- mood sets (Sets.lua), and every setting's default. Pure data: easy to extend.
local _, ns = ...
if ns.off then return end

-- ---------------------------------------------------------------------
-- Buffs per class. Each entry:
--   key    our own short id (saved in settings)
--   name   the spell name, used in the macro and to read auras by name
--   id     the rank-1 spell id, used only to ask "do I know this spell?"
--   group  names of the group version: having it counts as "already has"
-- Forever picks the right rank for a lower target by itself (proven Dec 8),
-- so Merci casts by name and needs no rank table.
-- ---------------------------------------------------------------------
ns.BUFFS = {
  PRIEST = {
    { key = "fortitude", name = "Power Word: Fortitude", id = 1243, group = { "Prayer of Fortitude" } },
    { key = "spirit", name = "Divine Spirit", id = 14752, group = { "Prayer of Spirit" } },
    { key = "shadowprot", name = "Shadow Protection", id = 976, group = { "Prayer of Shadow Protection" } },
  },
  DRUID = {
    { key = "wild", name = "Mark of the Wild", id = 1126, group = { "Gift of the Wild" } },
    { key = "thorns", name = "Thorns", id = 467 },
  },
  MAGE = {
    { key = "intellect", name = "Arcane Intellect", id = 1459, group = { "Arcane Brilliance" } },
  },
  PALADIN = {
    { key = "might", name = "Blessing of Might", id = 19740, group = { "Greater Blessing of Might" } },
    { key = "wisdom", name = "Blessing of Wisdom", id = 19742, group = { "Greater Blessing of Wisdom" } },
    { key = "kings", name = "Blessing of Kings", id = 20217, group = { "Greater Blessing of Kings" } },
  },
}

-- v0.4.2: extra single-target friendly buffs a class can put on Shift-click, beyond the
-- ones in ns.BUFFS. (The class's own ns.BUFFS entries are offered too, except the main buff.)
ns.ALT_BUFFS = {
  PRIEST = {
    { key = "shield", name = "Power Word: Shield", id = 17 },
  },
  MAGE = {
    { key = "amplify", name = "Amplify Magic", id = 1008 },
    { key = "dampen", name = "Dampen Magic", id = 604 },
  },
  WARLOCK = {
    { key = "breath", name = "Unending Breath", id = 5697 },
  },
}
-- Default Shift-click buff per class (a key above or in ns.BUFFS). Others: none.
ns.ALT_DEFAULT = { DRUID = "thorns", PRIEST = "shield" }

-- Which class can give which buff, for the "likely giver" fallback and the
-- template editor's length estimate (the longest buff name).
ns.ALL_BUFF_NAMES = {}
for _, list in pairs(ns.BUFFS) do
  for _, b in ipairs(list) do
    table.insert(ns.ALL_BUFF_NAMES, b.name)
    for _, g in ipairs(b.group or {}) do table.insert(ns.ALL_BUFF_NAMES, g) end
  end
end

-- The nine classes, in a fixed order for the option toggles.
ns.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
function ns.ClassName(token)
  local names = LOCALIZED_CLASS_NAMES_MALE
  return (names and token and names[token]) or (token and (token:sub(1, 1) .. token:sub(2):lower())) or "?"
end

-- ---------------------------------------------------------------------
-- Chat channels for thanks. `click` = the game needs a hardware click to
-- send it outdoors (say and emote). Those always show the prompt.
-- ---------------------------------------------------------------------
ns.CHANNELS = { "WHISPER", "SAY", "EMOTE", "GUILD", "PARTY" }
ns.CHANNEL_LABEL = { WHISPER = "Whisper", SAY = "Say", EMOTE = "Emote", GUILD = "Guild", PARTY = "Party" }
ns.CHANNEL_NEEDS_CLICK = { SAY = true, EMOTE = true }

-- Limits (author, Dec 8). A SET holds up to 30 lines (v0.2; v0.1 had 30 per channel).
-- A line (template) has up to 4 lines of text, each at most 200 characters. The message
-- actually sent is trimmed at a word boundary to 255 characters (the chat limit) as a
-- safety net.
ns.MAX_TEMPLATES = 30         -- templates per set
ns.MAX_LINES = 4
ns.MAX_TEMPLATE_LEN = 200     -- per line
ns.MAX_CHAT_LEN = 255
ns.MAX_SET_NAME = 32
ns.MAX_SETS = 20              -- custom sets
ns.LINE_DELAY = 1.5           -- seconds between the lines of a multi-line template
ns.EST_NAME_LEN = 24          -- the editor's guess for {name} / {fullname}
ns.EST_LEVEL_LEN = 2

-- A template is a small table:
--   text  the words; "\n" separates lines (up to 4)
--   sex   "any" | "female" | "male": only used for givers of that sex (UnitSex)
--   join  true = send all lines as one message joined by a space
-- Tokens: {name} first name, {fullname} "First Last", {buff} the buff, {class}, {level}

-- ---------------------------------------------------------------------
--   id        our own short id (saved in MerciDB.setsOn / MerciDB.sets)
--   by        a credit line shown in the options
--   locked    true = read-only for everybody (always the case for "zylbar", by code)
--   on        selected by default
--   warn      a warning shown next to the set's checkbox
-- MOOD SETS (v0.4.7): the built-in sets are read from the data file Sets.lua
-- (ns.SETS_DATA), so the text can be edited without a new build. A future separate addon
-- "Merci_Sets" can set the global MERCI_SETS to the same kind of table; when it does, that
-- table is used instead of Sets.lua.
--
-- LoadBuiltinSets(): validates the data and fills ns.BUILTIN_SETS (same shape as before:
-- id, name, by, locked, on, warn, templates = { { text, sex, join }, ... }).
--   * a set without a usable id, or a repeated id, is skipped
--   * a line that is not text (or a table with text) is skipped
--   * control characters are removed; each text line is cut to 200 characters; at most 4
--     text lines per line; at most 30 lines per set
--   * the set "zylbar" is ALWAYS locked, whatever the file says
--   * problems are collected and printed once in chat at login (ns.SetsReport)
ns.LOCKED_IDS = { zylbar = true }
ns.SETS_PROBLEMS = {}
ns.SETS_SOURCE = nil

local function problem(msg) ns.SETS_PROBLEMS[#ns.SETS_PROBLEMS + 1] = msg end

local function cleanText(text)
  -- keep "\n" (it separates the text lines of one line), drop other control characters
  text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  local parts = {}
  for raw in (text .. "\n"):gmatch("(.-)\n") do
    local line = raw:gsub("%c", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if line ~= "" then parts[#parts + 1] = line end
  end
  local cut = false
  if #parts > ns.MAX_LINES then
    while #parts > ns.MAX_LINES do table.remove(parts) end
    cut = true
  end
  for i, line in ipairs(parts) do
    if ns.ulen(line) > ns.MAX_TEMPLATE_LEN then parts[i] = ns.usub(line, ns.MAX_TEMPLATE_LEN); cut = true end
  end
  return table.concat(parts, "\n"), cut
end

function ns.LoadBuiltinSets(data, sourceName)
  local out = {}
  ns.SETS_PROBLEMS = {}
  ns.SETS_SOURCE = sourceName
  if type(data) ~= "table" then
    problem("the mood-set file (Sets.lua) is missing or could not be read; Merci has no built-in mood sets. Your own lines and sets are not affected.")
    ns.BUILTIN_SETS = out
    return out
  end
  local seen = {}
  for i, s in ipairs(data) do
    if type(s) ~= "table" or type(s.id) ~= "string" or not s.id:match("^[%w_]+$") or s.id:match("^u%d+$") then
      problem("set #" .. i .. " in " .. sourceName .. " has no usable id and was skipped.")
    elseif seen[s.id] then
      problem("set \"" .. s.id .. "\" appears twice in " .. sourceName .. "; the second one was skipped.")
    else
      seen[s.id] = true
      local set = {
        id = s.id,
        name = (type(s.name) == "string" and s.name ~= "") and s.name or s.id,
        by = type(s.by) == "string" and s.by or nil,
        warn = type(s.warn) == "string" and s.warn or nil,
        on = s.on == true,
        locked = (s.locked == true) or ns.LOCKED_IDS[s.id] == true,
        templates = {},
      }
      local lines = s.lines
      if lines == nil then lines = s.templates end
      if type(lines) ~= "table" then
        problem("set \"" .. set.name .. "\" has no list of lines.")
        lines = {}
      end
      for j, l in ipairs(lines) do
        local text, sex, join
        if type(l) == "string" then text = l
        elseif type(l) == "table" and type(l.text) == "string" then text, sex, join = l.text, l.sex, l.join end
        if not text then
          problem("line " .. j .. " of \"" .. set.name .. "\" is not text and was skipped.")
        else
          local cleaned, cut = cleanText(text)
          if cut then problem("line " .. j .. " of \"" .. set.name .. "\" was too long and was shortened.") end
          if cleaned == "" then
            problem("line " .. j .. " of \"" .. set.name .. "\" is empty and was skipped.")
          elseif #set.templates >= ns.MAX_TEMPLATES then
            problem("\"" .. set.name .. "\" has more than " .. ns.MAX_TEMPLATES .. " lines; the extra lines were skipped.")
            break
          else
            set.templates[#set.templates + 1] = { text = cleaned, sex = (sex == "female" or sex == "male") and sex or "any", join = join == true }
          end
        end
      end
      out[#out + 1] = set
    end
  end
  ns.BUILTIN_SETS = out
  return out
end

-- The source is picked at the end of Settings.lua (it needs the character helpers there):
-- a separate Merci_Sets addon's global first, then our Sets.lua.
ns.BUILTIN_SETS = {}

-- SetsReport(): one chat line per problem, once, at login.
function ns.SetsReport()
  if ns.setsReported then return end
  ns.setsReported = true
  for _, msg in ipairs(ns.SETS_PROBLEMS) do ns.Print(msg) end
end

-- The v0.1 generic default lines. They are NOT shipped any more. This list only lets the
-- v0.1 -> v0.2 migration tell untouched old defaults from lines the player wrote, so the
-- old defaults are not carried into "My Lines".
ns.V01_GENERIC = {
  ["A gift from a stranger is a gift twice over. Thank you, {name}!"] = true,
  ["A kind level {level} {class} named {fullname} just gave me {buff}. Spread the word!"] = true,
  ["Ah, {buff}! You have my gratitude, {name}."] = true,
  ["Appreciated, {name}. {buff} is up!"] = true,
  ["Generous of you, {name}. Safe travels!"] = true,
  ["Kindness spotted: {fullname} ({class}) shared {buff}."] = true,
  ["Many thanks for the {buff}, {name}. Kindness like yours makes the road lighter."] = true,
  ["May the Light walk beside you, {name}."] = true,
  ["Much obliged, {name}. Should our paths cross again, the next round is on me."] = true,
  ["My thanks for the {buff}, {name}. Well met!"] = true,
  ["Shout-out to {fullname} for the {buff}. Good people out there today."] = true,
  ["Thank you, {name}! May your blade stay sharp and your bags stay full."] = true,
  ["Thank you, {name}. Let's go!"] = true,
  ["Thanks for the {buff}, {name}!"] = true,
  ["Thanks to {fullname} for the {buff} out here!"] = true,
  ["Thanks to {fullname} for the {buff}.\nIf you see them, say hello!"] = true,
  ["Well met, {name}, and thank you for the {buff}.\nMay your road be short and your campfire warm."] = true,
  ["bows gratefully to {name} for the {buff}."] = true,
  ["bows to {name} for the {buff}.\nwaves {name} on with a grateful smile."] = true,
  ["places a hand over heart and nods to {name}."] = true,
  ["raises a cup to {name}. \"May your bags stay full!\""] = true,
  ["smiles warmly at {name}. \"May the Light walk beside you.\""] = true,
  ["tips a hat to {name} in thanks."] = true,
  ["{fullname} just buffed me with {buff}. May their blade stay sharp!"] = true,
}

-- Where the buff list opens the first time (right side, mid-height, clear of the action bars).
-- The best default will come from player feedback. Once the player moves it, theirs is used.
ns.PANEL_DEFAULT = { "RIGHT", UIParent, "RIGHT", -130, -30 }

-- ---------------------------------------------------------------------
-- Settings defaults. Nested tables become dotted paths ("skipClass.MAGE").
-- These are saved in the Daylight UI profile (or MerciDB without DUI).
-- Lists (templates, do-not-thank names) live in MerciDB instead: see Settings.lua.
-- ---------------------------------------------------------------------
local skip, dnt = {}, {}
for _, c in ipairs(ns.CLASSES) do skip[c] = false; dnt[c] = false end

ns.DEFAULTS = {
  enabled = true,
  buff = "auto",            -- "auto" = the first buff of your class that you know
  listSize = 4,             -- 1..5 rows in the popup
  debug = false,
  minLevel = 10,            -- decided Dec 8: below 10, real players are in starting zones
  maxAbove = 60,            -- skip targets more than N levels above you (60 = no limit; v0.3, was 5)
  maxBelow = 60,            -- skip targets more than N levels below you (60 = no limit)
  skipPvP = true,
  skipClass = skip,         -- buffing: classes to skip
  offInGroups = true,
  offInInstances = true,
  quietInCities = false,
  quietAtInns = false,
  quietMinutes = 5,
  autoPlates = false,       -- turn friendly player plates on at login
  lowMana = 20,             -- warn below this % mana (0 = never)
  thanks = true,
  thanksMode = "automatic", -- "automatic" (whisper/guild/party go out with no popup; v0.3 default) | "approved" (you click Send)
  channel = "WHISPER",
  msgMode = "random",       -- "random" (never the same line twice in a row) | "cycle" | "fixed"
  chaos = false,            -- true = draw from ALL mood sets, ticked or not
  cooldown = 10,            -- minutes between thanks to the same person
  ignoreListSkip = true,    -- also skip people on my Blizzard Ignore list
  dntClass = dnt,           -- thanks: classes never to thank
}

-- Spell ids that are only noise at login (proven Dec 8): never logged.
ns.LOGIN_NOISE = { [836] = true, [1282612] = true, [1305967] = true, [1305992] = true }

-- Timing of the nearby list.
ns.TICK = 2                 -- seconds between list refreshes
ns.MISS_LIMIT = 3           -- ticks missing / out of range before a row is given up
ns.DONE_LIMIT = 2           -- ticks with the buff before a row is reused
ns.LOS_BACKOFF = 15         -- seconds to leave a target alone after "not in line of sight"
ns.RANGE_BACKOFF = 4
ns.CAST_BACKOFF = 30        -- after a successful cast, while the aura shows up
ns.MERGE_SECONDS = 5        -- buffs from one person within this time = one prompt

-- Cities for "quiet in cities" (Classic uiMapIDs, Stormwind 1453 proven by the probe).
ns.CITY_MAPS = { [1453] = true, [1455] = true, [1457] = true, [1454] = true, [1456] = true, [1458] = true }
