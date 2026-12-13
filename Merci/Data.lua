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
-- v0.6.0 ("1.1"): line tags for class, race and faction.
-- A line may carry class = "druid", race = "tauren", faction = "horde" (one word or several,
-- separated by commas or spaces). Within one kind any word may match (druid OR paladin);
-- across kinds all must match (druid AND alliance), together with the sex tag. A kind left
-- out = everyone. Tags live in their own fields, never in the text, so they don't count
-- toward the 200-character limit.
-- Tags are kept in a template as plain lower-case words: class = "druid paladin".
-- ---------------------------------------------------------------------
ns.CLASS_WORDS, ns.RACE_WORDS, ns.FACTION_WORDS = {}, {}, { alliance = "alliance", horde = "horde" }
for _, c in ipairs(ns.CLASSES) do
  local w = c:lower()
  ns.CLASS_WORDS[w] = w
  ns.CLASS_WORDS[w .. "s"] = w                  -- "druids" works too
end
-- Races by the game's English race name (UnitRace's 2nd value), lower case, spaces removed.
-- Forever adds races of its own (Skyborne), so a word Merci doesn't know is still kept as a
-- race; the editor and the login report only point it out in case it is a typo.
ns.RACES = { "human", "dwarf", "nightelf", "gnome", "orc", "undead", "tauren", "troll", "skyborne" }
for _, r in ipairs(ns.RACES) do ns.RACE_WORDS[r] = r; ns.RACE_WORDS[r .. "s"] = r end
for word, r in pairs({ dwarves = "dwarf", nightelves = "nightelf", nelf = "nightelf", nelves = "nightelf",
    forsaken = "undead", scourge = "undead", taurens = "tauren", bloodelf = "bloodelf", draenei = "draenei",
    goblin = "goblin", worgen = "worgen", pandaren = "pandaren" }) do
  ns.RACE_WORDS[word] = r
end
ns.TAG_KINDS = { "class", "race", "faction" }

-- ParseTags(value) -> { class = {..}, race = {..}, faction = {..} }, unknown words.
-- value: a string ("druid, alliance") or a list of strings. Every word goes to its kind by
-- itself (class, race and faction words never clash), so one box can hold them all.
function ns.ParseTags(value)
  local out, unknown = { class = {}, race = {}, faction = {} }, {}
  local text = value
  if type(value) == "table" then
    local parts = {}
    for _, v in ipairs(value) do if type(v) == "string" then parts[#parts + 1] = v end end
    text = table.concat(parts, ",")
  end
  if type(text) ~= "string" then return out, unknown end
  text = text:lower():gsub("night%s+elv", "nightelv"):gsub("night%s+elf", "nightelf"):gsub("blood%s+elf", "bloodelf")
  for word in text:gmatch("%a+") do
    if ns.CLASS_WORDS[word] then out.class[ns.CLASS_WORDS[word]] = true
    elseif ns.FACTION_WORDS[word] then out.faction[word] = true
    elseif ns.RACE_WORDS[word] then out.race[ns.RACE_WORDS[word]] = true
    elseif #word >= 3 then
      out.race[word] = true                       -- a race Merci doesn't know (yet)
      unknown[#unknown + 1] = word
    end
  end
  return out, unknown
end

-- tagString(set): the words of one kind as a stable string ("druid paladin"), or nil.
local function tagString(set)
  local list = {}
  for w in pairs(set) do list[#list + 1] = w end
  if #list == 0 then return nil end
  table.sort(list)
  return table.concat(list, " ")
end

-- NormTag(value, kind): one tag field of a template, cleaned. Words of another kind are
-- dropped (class = "horde" means nothing). nil = untagged.
function ns.NormTag(value, kind)
  if value == nil then return nil end
  local parsed = ns.ParseTags(value)
  return tagString(parsed[kind])
end

-- SetTagsFromText(t, text): the editor's "Only for:" box. Fills t.class / t.race / t.faction.
function ns.SetTagsFromText(t, text)
  local parsed, unknown = ns.ParseTags(text)
  for _, kind in ipairs(ns.TAG_KINDS) do t[kind] = tagString(parsed[kind]) end
  return unknown
end

-- TagText(t): "druid, alliance" (what the "Only for:" box shows), or "" when untagged.
function ns.TagText(t)
  local words = {}
  for _, kind in ipairs(ns.TAG_KINDS) do
    if type(t[kind]) == "string" then
      for w in t[kind]:gmatch("%S+") do words[#words + 1] = w end
    end
  end
  return table.concat(words, ", ")
end

function ns.IsTagged(t)
  return t ~= nil and (t.class ~= nil or t.race ~= nil or t.faction ~= nil)
end

-- RaceWord(englishRaceName): the giver's race as a tag word ("NightElf" -> "nightelf",
-- "Scourge" -> "undead").
function ns.RaceWord(name)
  if type(name) ~= "string" then return nil end
  local w = name:lower():gsub("[^%a]", "")
  if w == "" then return nil end
  return ns.RACE_WORDS[w] or w
end

-- TagsMatch(t, giver): may this line be said to this giver? A kind the line doesn't tag
-- always matches. A tagged kind needs the giver's value, so when the game doesn't tell us
-- (unknown or secret) the tagged line is left out and the untagged lines are used.
local function inList(list, word)
  if type(word) ~= "string" then return false end
  for w in list:gmatch("%S+") do if w == word then return true end end
  return false
end
function ns.TagsMatch(t, giver)
  giver = giver or {}
  if t.class and not inList(t.class, giver.class and giver.class:lower()) then return false end
  if t.race and not inList(t.race, giver.race) then return false end
  if t.faction and not inList(t.faction, giver.faction) then return false end
  return true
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
--   class, race, faction (v0.6.0) lower-case tag words, nil = everyone (see ParseTags)
-- Tokens: {name} first name, {fullname} "First Last", {buff} the buff, {class}, {level}
-- Gender switch (v0.6.0): {bulls/cows} = the first word for a male giver, the second for a
-- female one (the first when the game doesn't say).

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
        local text, sex, join, tags
        if type(l) == "string" then text = l
        elseif type(l) == "table" and type(l.text) == "string" then text, sex, join, tags = l.text, l.sex, l.join, l end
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
            local t = { text = cleaned, sex = (sex == "female" or sex == "male") and sex or "any", join = join == true }
            if tags then
              for _, kind in ipairs(ns.TAG_KINDS) do
                if tags[kind] ~= nil then
                  local _, unknown = ns.ParseTags(tags[kind])
                  t[kind] = ns.NormTag(tags[kind], kind)
                  if kind == "race" and #unknown > 0 then
                    problem("line " .. j .. " of \"" .. set.name .. "\": \"" .. table.concat(unknown, ", ") .. "\" is not a race Merci knows (kept as a race tag; check the spelling).")
                  end
                  if t[kind] == nil then
                    problem("line " .. j .. " of \"" .. set.name .. "\": " .. kind .. " = \"" .. tostring(tags[kind]) .. "\" has no " .. kind .. " Merci knows, so it was ignored.")
                  end
                end
              end
            end
            set.templates[#set.templates + 1] = t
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

-- v0.6.2: Daylight UI's own "look" settings for a window (Use Daylight UI global style, border,
-- border glow, background opacity...). They exist only with a Daylight UI that has the
-- Style.LookDefaults and Options.LookRows helpers its own windows use (they are not part of
-- the promised plugin API, so every use is guarded). Without them Merci uses plain settings.
local function lookDefaults()
  local D = ns.DUI
  if not (D and type(D.Style) == "table" and type(D.Style.LookDefaults) == "function"
      and type(D.Style.LookOf) == "function" and type(D.Options) == "table" and type(D.Options.LookRows) == "function") then
    return nil
  end
  local ok, t = pcall(D.Style.LookDefaults)
  if ok and type(t) == "table" then return t end
end
local PANEL_LOOK, THANKS_LOOK = lookDefaults(), lookDefaults()
ns.HAS_LOOK = PANEL_LOOK ~= nil and THANKS_LOOK ~= nil

ns.DEFAULTS = {
  enabled = true,
  buff = "auto",            -- "auto" = the first buff of your class that you know
  listSize = 4,             -- 1..5 rows in the popup (v0.6.2: "Max shown", on the Look page)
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
  thankInGroups = false,    -- v0.6.4: thank people who buff you while you are in a party or raid
  thanksMode = "automatic", -- "automatic" (whisper/guild/party go out with no popup; v0.3 default) | "approved" (you click Send)
  channel = "WHISPER",
  msgMode = "random",       -- "random" (never the same line twice in a row) | "cycle" | "fixed"
  chaos = false,            -- true = draw from ALL mood sets, ticked or not
  cooldown = 10,            -- minutes between thanks to the same person
  ignoreListSkip = true,    -- also skip people on my Blizzard Ignore list
  dntClass = dnt,           -- thanks: classes never to thank
  promptTimeout = 10,       -- v0.6.0: seconds a thanks waits in the approval box (0 = never)
  -- v0.6.0: Daylight UI's fade choices for the buff list and the thanks prompt (DUI's own
  -- fields and defaults). mode "never" = Always shown, so nothing changes until you pick a fade.
  -- Without Daylight UI only `opacity` is used. (v0.6.6: Faded opacity default 20%, was 0%)
  fadePanel  = { opacity = 1, mode = "never", alpha = 0.2, mouseover = true, target = false, targetEnemy = false, delay = 4.5 },
  fadeThanks = { opacity = 1, mode = "never", alpha = 0.2, mouseover = true, target = false, targetEnemy = false, delay = 4.5 },
  -- v0.6.3: the Look & Feel page. panel* = the buff window, thanks* = the thanks window; each
  -- has its OWN look settings (Daylight UI's fade choices are fadePanel / fadeThanks above).
  panelScale = 1,            -- 0.5..2
  panelGrow = "down",        -- "down": first person at the top | "up": first person at the bottom
  panelFlip = false,         -- mirror the rows left/right
  panelFont = "general",     -- a Daylight UI font key; "general" follows the player's font
  panelTextSize = 13,        -- body text size; the other texts move with it
  panelNameColor = "class",  -- "class" | "white"
  panelBg = true,            -- background on / off
  panelBgAlpha = 0.9,        -- background opacity (used without Daylight UI's look settings)
  panelLook = PANEL_LOOK,    -- Daylight UI's look table (nil without it); .global = "Use Daylight UI global style"
  panelTargetShow = false,   -- v0.6.3: "Show with friendly target" (Panel.lua). Off = the normal rules. On (v0.6.6): a friendly target is pinned on top and opens a closed window; see Panel.lua.
  panelLoginShow = true,   -- v0.6.6: "Show buff list at login" (autostart). Buff classes only: opens the list at login, woken, so it fades after the Delay. A saved hidden flag (X, /merci hide) wins.
                           -- Off (v0.6.6): the list stays closed until a bare /merci this session (ns.SessionNotOpened, not the saved hidden flag).
  panelWakeRange = true,   -- v0.6.6: "Wake when someone buffable comes in range". Off: newcomers, new names and a returning list do not wake a faded list; the mouse still does.
  thanksScale = 1,
  thanksFont = "general",
  thanksTextSize = 13,
  thanksNameColor = "class",
  thanksBg = true,
  thanksBgAlpha = 0.9,
  thanksLook = THANKS_LOOK,
  -- v0.6.2 had one look for both windows (the values below). They are no longer used; v0.6.3
  -- copies them into the per-window settings once (Look.lua, MigrateLook) and then ignores them.
  lookFont = "general",
  lookTextSize = 13,
  lookNameColor = "class",
  lookBg = true,
  lookBgAlpha = 0.9,
  lookStyle = lookDefaults(),
  lookShared = false,        -- 0.6.2: the first per-window values were copied into the shared ones
  lookSplit = false,         -- 0.6.3: the shared values were copied back into the per-window ones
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
