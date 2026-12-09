-- Merci, Settings.lua: reading and saving settings, and Merci's own saved lists.
--
-- Scalar settings (switches, numbers, choices) are saved in the Daylight UI profile
-- through me.Get / me.Set, so they follow DUI's profiles. Without DUI (or before our
-- module exists) they go to MerciDB.settings instead.
-- Lists (thank-you templates, the do-not-thank names, the session log) always live
-- in MerciDB, our own SavedVariables table declared in Merci.toc.
local ADDON, ns = ...
if ns.off then return end

-- getPath(t, "a.b"): t.a.b, or nil. Used to read nested defaults.
local function getPath(t, path)
  for part in string.gmatch(path, "[^%.]+") do
    if type(t) ~= "table" then return nil end
    t = t[part]
  end
  return t
end
ns.getPath = getPath

-- db(): MerciDB, made on first use. SavedVariables are loaded before ADDON_LOADED
-- fires; before that, MerciDB may still be nil, so we create it lazily.
function ns.db()
  MerciDB = MerciDB or {}
  local d = MerciDB
  d.settings = d.settings or {}       -- fallback settings (no DUI)
  -- v0.1 kept templates[channel]. v0.2 keeps MOOD SETS instead (see "Mood sets" below):
  d.sets = d.sets or {}               -- sets[id] = { templates } for the EDITABLE built-in sets
  d.custom = d.custom or {}           -- the player's own sets: { { id, name, lines = {templates} }, ... }
  d.setsOn = d.setsOn or {}           -- setsOn[id] = true/false: which sets thanks are drawn from
  d.dntNames = d.dntNames or {}       -- do-not-thank player names (as typed)
  d.log = d.log or {}                 -- session log lines (kept across sessions, last 300)
  d.pos = d.pos or {}                 -- window positions when DUI movers aren't there
  return d
end

-- ns.moduleReady is set by Options.lua once RegisterModule succeeded.
function ns.Get(key)
  local v
  if ns.moduleReady and ns.me and ns.me.Get then
    v = ns.try(ns.me.Get, ns.NAME, key)
  else
    v = ns.db().settings[key]
  end
  if v == nil then v = getPath(ns.DEFAULTS, key) end
  return v
end

function ns.Set(key, value)
  local ok = false
  if ns.moduleReady and ns.me and ns.me.Set then ok = ns.try(ns.me.Set, ns.NAME, key, value) == true end
  if not ok then ns.db().settings[key] = value end
  -- DUI tells our module through OnSettingChanged; without DUI we call it ourselves.
  if not ok and ns.OnSettingChanged then ns.OnSettingChanged(key) end
end

-- ---------------------------------------------------------------------
-- Text helpers for templates
-- ---------------------------------------------------------------------

-- ulen(s): length in characters (not bytes). Names can hold accented letters,
-- and in UTF-8 those take 2+ bytes. strlenutf8 is the game's helper.
function ns.ulen(s)
  if strlenutf8 then return strlenutf8(s) end
  local _, n = string.gsub(s, "[^\128-\191]", "")   -- count bytes that start a character
  return n
end

-- usub(s, n): the first n characters of s, never cutting a character in half.
function ns.usub(s, n)
  local count, i = 0, 1
  while i <= #s do
    local c = s:byte(i)
    local w = (c >= 240 and 4) or (c >= 224 and 3) or (c >= 192 and 2) or 1
    if count + 1 > n then break end
    count = count + 1
    i = i + w
  end
  return s:sub(1, i - 1)
end

-- CleanLine(text): printable characters only (author's rule, Dec 8). Control
-- characters and tabs are removed; nothing else is filtered. Cut to 200 characters.
function ns.CleanLine(text)
  text = ns.plainStr(text) or ""
  text = text:gsub("%c", "")              -- %c = control characters (tab, newline, ...)
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  if ns.ulen(text) > ns.MAX_TEMPLATE_LEN then text = ns.usub(text, ns.MAX_TEMPLATE_LEN) end
  return text
end

-- SplitLines(text): the lines of a template (a newline separates them), cleaned,
-- empty lines dropped, at most 4.
function ns.SplitLines(text)
  local out = {}
  text = (ns.plainStr(text) or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
  for raw in (text .. "\n"):gmatch("(.-)\n") do
    local line = ns.CleanLine(raw)
    if line ~= "" and #out < ns.MAX_LINES then out[#out + 1] = line end
  end
  return out
end

-- CleanTemplate(text): the template text as it is saved: clean lines joined by "\n".
function ns.CleanTemplate(text) return table.concat(ns.SplitLines(text), "\n") end

-- copyTemplate(t): our own copy, so editing never changes the shipped defaults.
-- An old plain-string template becomes a table.
local function copyTemplate(t)
  if type(t) == "string" then return { text = ns.CleanTemplate(t), sex = "any", join = false } end
  if type(t) ~= "table" then return nil end
  local sex = (t.sex == "female" or t.sex == "male") and t.sex or "any"
  local c = { text = ns.CleanTemplate(t.text), sex = sex, join = t.join == true }
  -- v0.6.0: the class / race / faction tags (nil = everyone) are kept, cleaned.
  for _, kind in ipairs(ns.TAG_KINDS) do c[kind] = ns.NormTag(t[kind], kind) end
  return c
end
ns.CopyTemplate = copyTemplate

-- ---------------------------------------------------------------------
-- Mood sets (v0.2)
--
-- A set = a name + a list of templates. Three kinds:
--   * the LOCKED built-in set ("Zylbar's Blessings"): read-only for everybody. Its lines
--     are used straight from Data.lua and NEVER from MerciDB, so edited saved data can't
--     change them. The player can only tick it on or off.
--   * the other built-in sets: ship from Data.lua; the player's edits are saved in
--     MerciDB.sets[id] (a copy made the first time the set is read), and "Restore defaults"
--     throws that copy away.
--   * custom sets the player made: MerciDB.custom, ids "u1", "u2", ...
-- A set descriptor (what ns.AllSets returns) is a small table:
--   { id, name, by, warn, locked, builtin, custom (the saved record, for custom sets) }
-- ---------------------------------------------------------------------

-- Repairs a saved list in place: tables only, cleaned, at most 30. Returns the list.
local function repairList(list)
  for i = #list, 1, -1 do
    local c = copyTemplate(list[i])
    if c then list[i] = c else table.remove(list, i) end
  end
  while #list > ns.MAX_TEMPLATES do table.remove(list) end
  return list
end

-- AllSets(): every set, built-ins first (in the shipped order), then the player's own.
function ns.AllSets()
  local out = {}
  for _, b in ipairs(ns.BUILTIN_SETS) do
    out[#out + 1] = { id = b.id, name = b.name, by = b.by, warn = b.warn, locked = b.locked == true, builtin = true, ship = b }
  end
  for _, c in ipairs(ns.db().custom) do
    -- Our own ids are "u1", "u2", ... Anything else in saved data (for example a record
    -- pretending to be a built-in set) is ignored, so saved data can't impersonate a built-in set.
    if type(c) == "table" and type(c.id) == "string" and c.id:match("^u%d+$") then
      out[#out + 1] = { id = c.id, name = c.name or c.id, builtin = false, locked = false, custom = c }
    end
  end
  return out
end

function ns.GetSet(id)
  for _, set in ipairs(ns.AllSets()) do if set.id == id then return set end end
end

-- SetLines(set): the live list of templates for a set.
function ns.SetLines(set)
  if set.locked then return set.ship.templates end          -- always the shipped table
  if set.builtin then
    local d = ns.db()
    local list = d.sets[set.id]
    if type(list) ~= "table" then
      list = {}
      for _, t in ipairs(set.ship.templates) do list[#list + 1] = copyTemplate(t) end
      d.sets[set.id] = list
    else
      repairList(list)
    end
    return list
  end
  if type(set.custom.lines) ~= "table" then set.custom.lines = {} end
  return repairList(set.custom.lines)
end

-- ---------------------------------------------------------------------
-- v0.4.8: the Vulgar set (id "vulgar") is opt-in with its own confirmation.
-- It is on only when the player ticked it AND confirmed the dialog. The confirmation is
-- kept in MerciDB.vulgarConfirmed. Anything else (fresh install, a saved "on" from before
-- v0.4.8, a file or MERCI_SETS that says on = true, Chaos) never turns it on.
-- ---------------------------------------------------------------------
ns.VULGAR_ID = "vulgar"
function ns.IsVulgar(set) return set ~= nil and set.id == ns.VULGAR_ID end
function ns.VulgarConfirmed() return ns.db().vulgarConfirmed == true end

-- Is the set ticked? (For Vulgar: ticked AND confirmed.)
function ns.SetSelected(set)
  if ns.IsVulgar(set) then
    return ns.db().setsOn[set.id] == true and ns.VulgarConfirmed()
  end
  local v = ns.db().setsOn[set.id]
  if v == nil then
    if set.builtin then return set.ship.on == true end
    return true                                            -- a set you made is on until you untick it
  end
  return v == true
end
function ns.SelectSet(set, on)
  local d = ns.db()
  if ns.IsVulgar(set) and on and not ns.VulgarConfirmed() then return false end   -- needs the dialog
  d.setsOn[set.id] = on and true or false
  if ns.IsVulgar(set) and not on then d.vulgarConfirmed = nil end   -- unticking: confirm again next time
  return true
end

-- ConfirmVulgar(): the player pressed "Enable" in the confirmation dialog.
function ns.ConfirmVulgar()
  local d = ns.db()
  d.vulgarConfirmed = true
  d.setsOn[ns.VULGAR_ID] = true
  ns.Log("Feeling Vulgar enabled after confirmation.")
end

-- AskVulgar(onDone): show the confirmation dialog. onDone() runs after Enable or Cancel.
function ns.AskVulgar(onDone)
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs["MERCI_VULGAR"] = StaticPopupDialogs["MERCI_VULGAR"] or {
      text = "Enable the mood set \"Feeling Vulgar\"?\n\nIt contains insulting language. Insulting language sent to strangers can get your account reported and banned. Most players also see it as **** with the profanity filter.",
      button1 = "Enable",
      button2 = "Cancel",
      OnAccept = function() ns.ConfirmVulgar(); if ns.vulgarDone then ns.vulgarDone() end end,
      OnCancel = function() if ns.vulgarDone then ns.vulgarDone() end end,
      timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    ns.vulgarDone = onDone
    StaticPopup_Show("MERCI_VULGAR")
    return true
  end
  -- No dialog available: stay off.
  ns.Print("Feeling Vulgar stays off: the confirmation dialog is not available.")
  return false
end

-- ChosenSets(): the sets thanks are drawn from now. Chaos = every set EXCEPT Vulgar;
-- Vulgar is only added when it was ticked and confirmed.
function ns.ChosenSets()
  local out, chaos = {}, ns.Get("chaos") == true
  for _, set in ipairs(ns.AllSets()) do
    if ns.IsVulgar(set) then
      if ns.SetSelected(set) then out[#out + 1] = set end
    elseif chaos or ns.SetSelected(set) then
      out[#out + 1] = set
    end
  end
  return out
end

-- Set names: printable, trimmed, at most 32 characters, no duplicates (ignoring case).
local function cleanName(name, exceptId)
  name = ns.plainStr(name) or ""
  name = name:gsub("%c", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if ns.ulen(name) > ns.MAX_SET_NAME then name = ns.usub(name, ns.MAX_SET_NAME) end
  if name == "" then return nil, "type a name first" end
  for _, set in ipairs(ns.AllSets()) do
    if set.id ~= exceptId and set.name:lower() == name:lower() then return nil, "there is already a set with that name" end
  end
  return name
end

-- CreateSet(name) -> id, or nil and the reason.
function ns.CreateSet(name)
  local d = ns.db()
  if #d.custom >= ns.MAX_SETS then return nil, "that's the most sets (" .. ns.MAX_SETS .. ")" end
  local clean, why = cleanName(name)
  if not clean then return nil, why end
  d.nextSet = (d.nextSet or 0) + 1
  local id = "u" .. d.nextSet
  d.custom[#d.custom + 1] = { id = id, name = clean, lines = {} }
  d.setsOn[id] = true
  return id
end

-- RenameSet(id, name): custom sets only.
function ns.RenameSet(id, name)
  local set = ns.GetSet(id)
  if not set or set.builtin then return false, "only your own sets can be renamed" end
  local clean, why = cleanName(name, id)
  if not clean then return false, why end
  set.custom.name = clean
  return true
end

-- DeleteSet(id): custom sets only (a built-in set can only be switched off).
function ns.DeleteSet(id)
  local d = ns.db()
  for i, c in ipairs(d.custom) do
    if c.id == id then table.remove(d.custom, i); d.setsOn[id] = nil; return true end
  end
  return false
end

-- RestoreSet(id): an editable built-in set goes back to the shipped lines. Never the locked one.
function ns.RestoreSet(id)
  local set = ns.GetSet(id)
  if not set or not set.builtin or set.locked then return false end
  ns.db().sets[id] = nil
  return true
end

-- AddLine / DeleteLine / the sets' edit calls all refuse a locked set here too, so no
-- caller (an editor, a slash command, a future feature) can change Zylbar's Blessings.
function ns.AddLine(set, t)
  if set.locked then return nil end
  local list = ns.SetLines(set)
  if #list >= ns.MAX_TEMPLATES then return nil end
  list[#list + 1] = copyTemplate(t or { text = "" }) or { text = "", sex = "any", join = false }
  return #list
end
function ns.DeleteLine(set, index)
  if set.locked then return false end
  local list = ns.SetLines(set)
  if not list[index] then return false end
  table.remove(list, index)
  return true
end

-- Migration v0.1 -> v0.2: the per-channel lists become ONE custom set, "My Lines".
-- Untouched v0.1 generic defaults are dropped (they no longer ship). Runs once.
function ns.MigrateV01()
  local d = ns.db()
  if d.migrated02 then return end
  d.migrated02 = true
  if type(d.templates) ~= "table" then return end
  local keep, seen = {}, {}
  for _, channel in ipairs({ "WHISPER", "SAY", "EMOTE", "GUILD", "PARTY" }) do
    local list = d.templates[channel]
    if type(list) == "table" then
      for _, raw in ipairs(list) do
        local t = copyTemplate(raw)
        local text = t and t.text or ""
        if text ~= "" and not ns.V01_GENERIC[text] then
          local key = text .. "\1" .. t.sex .. "\1" .. tostring(t.join)
          if not seen[key] and #keep < ns.MAX_TEMPLATES then seen[key] = true; keep[#keep + 1] = t end
        end
      end
    end
  end
  d.templatesV01 = d.templates       -- kept for safety; not used any more
  d.templates = nil
  if #keep > 0 then
    d.nextSet = (d.nextSet or 0) + 1
    local id = "u" .. d.nextSet
    d.custom[#d.custom + 1] = { id = id, name = "My Lines", lines = keep }
    d.setsOn[id] = true
    ns.Log("Moved your " .. #keep .. " thank-you lines into the set \"My Lines\".")
  end
end

-- ---------------------------------------------------------------------
-- Names: the do-not-thank list and the Blizzard Ignore list
-- ---------------------------------------------------------------------

-- normName("Timmy Blisters-SomeRealm") -> "timmy blisters". Lower case, no realm,
-- single spaces. Matching is done on these forms, so case and realm never matter.
function ns.NormName(name)
  name = ns.plainStr(name)
  if not name then return nil end
  name = name:gsub("%-.*$", "")                -- drop "-Realm" (Forever names have none, but be safe)
  name = name:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if name == "" then return nil end
  return name:lower()
end

-- matchesName(entry, full, first): an entry with a space must equal the full name;
-- an entry of one word may also equal the first name.
local function matchesName(entry, full, first)
  if not entry then return false end
  if full and entry == full then return true end
  if first and not entry:find(" ") and entry == first then return true end
  return false
end

-- The Ignore list cache. Read at login and on IGNORELIST_UPDATE.
-- C_FriendList.GetNumIgnores / GetIgnoreName exist on the modern client; Forever
-- needs an in-game check, so every call is guarded (exists? then pcall).
ns.ignoreCache = {}
function ns.RefreshIgnoreList()
  local cache = {}
  local FL = C_FriendList
  local num = FL and FL.GetNumIgnores and ns.plainNum(ns.try(FL.GetNumIgnores))
  if num and FL.GetIgnoreName then
    for i = 1, math.min(num, 200) do
      local n = ns.NormName(ns.try(FL.GetIgnoreName, i))
      if n then cache[#cache + 1] = n end
    end
  end
  ns.ignoreCache = cache
  ns.ignoreCount = num
  if ns.Debug then ns.Debug("Ignore list read:", num and (#cache .. " names") or "not available on this client") end
end
ns.On("PLAYER_LOGIN", function() ns.RefreshIgnoreList() end)
ns.On("IGNORELIST_UPDATE", function() ns.RefreshIgnoreList() end)

-- DoNotThank(giver): true and a reason when Merci must not thank this person.
-- giver = { full = "First Last", name = "First", class = "MAGE" }
function ns.DoNotThank(giver)
  local full, first = ns.NormName(giver.full), ns.NormName(giver.name)
  if giver.class and ns.Get("dntClass." .. giver.class) == true then return true, "class on do-not-thank list" end
  for _, n in ipairs(ns.db().dntNames) do
    if matchesName(ns.NormName(n), full, first) then return true, "on do-not-thank list" end
  end
  if ns.Get("ignoreListSkip") then
    for _, n in ipairs(ns.ignoreCache) do
      if matchesName(n, full, first) then return true, "on your Ignore list" end
    end
  end
  return false
end

-- ---------------------------------------------------------------------
-- Buffs: which ones this character can offer, and which is chosen
-- ---------------------------------------------------------------------
local _, myClass = UnitClass("player")
ns.myClass = myClass

-- knows(spell): does the player know this spell? Tries the modern calls first,
-- then older ones. If none exists, assume yes (the game will refuse a bad cast).
function ns.Knows(b)
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    local v = ns.plainBool(ns.try(C_SpellBook.IsSpellKnown, b.id))
    if v ~= nil then if v then return true end end
  end
  if IsPlayerSpell then
    local v = ns.plainBool(ns.try(IsPlayerSpell, b.id))
    if v then return true end
  end
  if C_Spell and C_Spell.GetSpellInfo then
    -- By name, the client only resolves spells you have in your spellbook.
    local info = ns.plainTable(ns.try(C_Spell.GetSpellInfo, b.name))
    if info then return true end
  end
  if not (C_SpellBook and C_SpellBook.IsSpellKnown) and not IsPlayerSpell then return true end
  return false
end

-- CurrentBuff(): the buff entry to offer now, or nil (no class buff known).
function ns.CurrentBuff()
  local list = ns.BUFFS[ns.myClass or ""]
  if not list then return nil end
  local want = ns.Get("buff")
  if want ~= "auto" then
    for _, b in ipairs(list) do if b.key == want and ns.Knows(b) then return b end end
  end
  for _, b in ipairs(list) do if ns.Knows(b) then return b end end
  return nil
end

-- ---------------------------------------------------------------------
-- Per-character settings (v0.4.2): MerciDB is shared by all characters of the account,
-- so a setting that must differ per character (the Shift-click buff) is kept under
-- MerciDB.chars[<character GUID>].
-- ---------------------------------------------------------------------
local function charKey()
  local g = ns.plainStr(ns.try(UnitGUID, "player"))
  if g then return g end
  -- no readable GUID: fall back to "Name-Realm"
  local name, realm = ns.try(UnitName, "player")
  name = ns.plainStr(name)
  if not name then return nil end
  realm = ns.plainStr(realm) or (GetRealmName and ns.plainStr(GetRealmName())) or ""
  return name .. "-" .. realm
end
local function charTable()
  local d = ns.db()
  d.chars = d.chars or {}
  local k = charKey() or "unknown"
  d.chars[k] = d.chars[k] or {}
  return d.chars[k]
end

-- AltChoices(): the Shift-click buffs this character can pick: its class's buffs (ns.BUFFS)
-- plus the extras (ns.ALT_BUFFS), minus the main buff. Returns a list of buff entries.
function ns.AltChoices()
  local out, seen = {}, {}
  local main = ns.CurrentBuff()
  for _, list in ipairs({ ns.BUFFS[ns.myClass or ""] or {}, ns.ALT_BUFFS[ns.myClass or ""] or {} }) do
    for _, b in ipairs(list) do
      if not seen[b.key] and not (main and b.key == main.key) then
        seen[b.key] = true
        out[#out + 1] = b
      end
    end
  end
  return out
end

-- AltChoice(): the saved choice key for this character ("none" or a buff key), defaulted.
function ns.AltChoice()
  local v = charTable().shiftBuff
  if v == nil then v = ns.ALT_DEFAULT[ns.myClass or ""] or "none" end
  return v
end
function ns.SetAltChoice(v) charTable().shiftBuff = v or "none" end

-- AltBuff(): the Shift-click buff entry to use now, or nil (none chosen, unknown, or it is
-- the main buff).
function ns.AltBuff()
  local want = ns.AltChoice()
  if want == "none" then return nil end
  for _, b in ipairs(ns.AltChoices()) do
    if b.key == want then
      if ns.Knows(b) then return b end
      return nil
    end
  end
  return nil
end

-- ---------------------------------------------------------------------
-- v0.3 migration of two DEFAULTS that changed. Merci can only see the value of a setting,
-- not whether the player chose it, so a saved value is "never changed" when it still
-- equals the OLD default:
--   thanksMode  "approved" -> "automatic"   (no popup unless you choose to approve)
--   maxAbove    5          -> 60           (60 = no limit; 5 quietly hid players above you)
-- Runs once. Anything else the player picked is kept.
-- ---------------------------------------------------------------------
function ns.MigrateV03()
  local d = ns.db()
  if d.migrated03 then return end
  d.migrated03 = true
  if ns.Get("thanksMode") == "approved" then
    ns.Set("thanksMode", "automatic")
    ns.Log("Thanks mode is now Automatic by default (it sends without a popup). Choose Approved in the options to approve each thanks.")
  end
  if tonumber(ns.Get("maxAbove")) == 5 then
    ns.Set("maxAbove", 60)
    ns.Log("\"Levels above me\" is now unlimited by default (was 5).")
  end
end

-- ---------------------------------------------------------------------
-- v0.6.0: new shipped lines reach players who already have their own copy of a built-in set.
-- An editable built-in set is copied into MerciDB.sets the first time it is read, so lines
-- added to Sets.lua later would only show after "Restore defaults". Once, at login, each line
-- listed in ns.NEW_LINES_V06 that the shipped set has is added to the saved copy, unless the
-- copy already has that text or is full. The player's own edits are kept.
-- ---------------------------------------------------------------------
ns.NEW_LINES_V06 = {
  silly = {
    "Frickin' droods. Think you own Darnassus.  Well gl anyway and thanks for the buff buddy.",
    "Frickin' {bulls/cows} buncha smelly tree huggers. Thanks for the buff anyway.",
  },
}
function ns.MigrateV06()
  local d = ns.db()
  if d.migrated06 then return end
  d.migrated06 = true
  for id, texts in pairs(ns.NEW_LINES_V06) do
    local saved = d.sets[id]
    local set = ns.GetSet(id)
    if type(saved) == "table" and set and set.builtin and not set.locked then
      for _, text in ipairs(texts) do
        local ship
        for _, t in ipairs(set.ship.templates) do if t.text == text then ship = t end end
        local have = false
        for _, t in ipairs(saved) do if type(t) == "table" and t.text == text then have = true end end
        if ship and not have and #saved < ns.MAX_TEMPLATES then
          saved[#saved + 1] = copyTemplate(ship)
          ns.Log("Added a new line to \"" .. set.name .. "\".")
        end
      end
    end
  end
end

-- Saved data moves to the new layout once, at login (before anything draws from it).
ns.On("PLAYER_LOGIN", function()
  ns.MigrateV01()
  ns.MigrateV03()
  ns.MigrateV06()
end)

-- v0.4.7: load the built-in mood sets now that the character helpers above exist.
-- A separate addon "Merci_Sets" can set the global MERCI_SETS; it wins over our Sets.lua.
if type(MERCI_SETS) == "table" then
  ns.LoadBuiltinSets(MERCI_SETS, "Merci_Sets")
else
  ns.LoadBuiltinSets(ns.SETS_DATA, "Sets.lua")
end
