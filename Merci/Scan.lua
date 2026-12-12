-- Merci, Scan.lua: when Merci is on (the gate), who nearby can be buffed
-- (the scan), and the stable, debounced list the popup shows (the model).
local _, ns = ...
if ns.off then return end

local try, plainStr, plainNum, plainBool, isTrue = ns.try, ns.plainStr, ns.plainNum, ns.plainBool, ns.isTrue

ns.slots = {}            -- slots[i] = the candidate shown in row i (stable between ticks)
ns.quietUntil = 0        -- "Quiet for X min" ends at this GetTime()
ns.backoff = {}          -- backoff[key] = GetTime() until which we leave that person alone
ns.skipSession = {}      -- skipSession[guid or key] = reason, for the rest of the session
ns.pending = nil         -- the last row clicked: { key, guid, full, name, t }

-- ---------------------------------------------------------------------
-- The gate: is Merci allowed to offer buffs right now? Returns ok, reason.
-- ---------------------------------------------------------------------
function ns.PlatesOn()
  local v = plainStr(try(GetCVar, "nameplateShowFriendlyPlayers"))
  return v == nil or v == "1"     -- unknown counts as on (don't nag)
end

function ns.Gate()
  if not ns.Get("enabled") then return false, "off" end
  if not ns.CurrentBuff() then return false, "no buff to offer" end
  if InCombatLockdown() then return false, "combat" end
  if isTrue(try(UnitIsDeadOrGhost, "player")) then return false, "dead" end
  -- v0.6.4: the buff list is always off in a group or raid (no option any more).
  if isTrue(try(IsInRaid)) or isTrue(try(IsInGroup)) then return false, "in a group" end
  if ns.Get("offInInstances") then
    local inside = try(IsInInstance)
    if isTrue(inside) then return false, "in an instance" end
  end
  if ns.quietUntil > ns.now() then return false, "quiet" end
  local resting = isTrue(try(IsResting))
  if resting and (ns.Get("quietInCities") or ns.Get("quietAtInns")) then
    local map = plainNum(try(C_Map and C_Map.GetBestMapForUnit, "player"))
    local city = map and ns.CITY_MAPS[map]
    if city and ns.Get("quietInCities") then return false, "in a city" end
    -- v0.6.2: on Forever a campfire (Welcoming Campfire / Camp Benefits) also makes you
    -- rested, so "resting outside a city" is not the same as "at an inn". A campfire rest is
    -- never an inn. Otherwise only a real inn (the innkeeper's subzone, or your hearthstone
    -- is bound there) counts.
    if not city and ns.Get("quietAtInns") and not ns.AtCampfire() and ns.AtInn() then return false, "at an inn" end
  end
  if not ns.PlatesOn() then return false, "friendly nameplates are off" end
  return true
end

-- ---------------------------------------------------------------------
-- v0.6.2: campfire rest vs inn rest.
-- ---------------------------------------------------------------------
-- Spell ids on Forever 1.60.1 (from Daylight UI's Campfire.lua): Welcoming Campfire and
-- Camp Benefits. Names are a fallback.
ns.CAMPFIRE_SPELLS = { [1229739] = true, [1289723] = true, [1229741] = true }
ns.CAMPFIRE_NAMES = { ["welcoming campfire"] = true, ["camp benefits"] = true, ["campfire nearby"] = true }

local function auraSpellId(data)
  return data and plainNum(data.spellId) or nil
end

-- AtCampfire(): true when a campfire aura is on you. Read from the player's buff list,
-- secret-safely: an aura whose data is secret is skipped. Also true while Daylight UI's own
-- campfire scene says you are sitting (Open.lua's ns.CampfireState).
function ns.AtCampfire()
  local list = ns.PlayerBuffList and ns.PlayerBuffList()
  if list then
    for _, e in ipairs(list) do
      local data = e.data
      if not data and e.get and e.id then data = ns.plainTable(try(e.get, "player", e.id)) end
      data = ns.plainTable(data)
      if data then
        local sid = auraSpellId(data)
        if sid and ns.CAMPFIRE_SPELLS[sid] then return true end
        local name = plainStr(data.name)
        if not name and sid then name = plainStr(try(C_Spell and C_Spell.GetSpellName, sid)) end
        if name and ns.CAMPFIRE_NAMES[name:lower()] then return true end
      end
    end
  end
  if ns.CampfireState then
    local st = ns.CampfireState()
    if st == "sitting" or st == "resting" then return true end
  end
  return false
end

-- AtInn(): you are in an inn. Two independent signs, either is enough:
--   * the subzone / minimap text says inn or tavern;
--   * your hearthstone is bound to this subzone (an innkeeper binds it).
-- If neither can be read, it is NOT an inn (so an unknown place never silences Merci).
local function mentionsInn(t)
  t = plainStr(t)
  if not t then return false end
  t = t:lower()
  return t:find("inn", 1, true) ~= nil or t:find("tavern", 1, true) ~= nil
end
function ns.AtInn()
  local sub = plainStr(try(GetSubZoneText))
  local mini = plainStr(try(GetMinimapZoneText))
  local zone = plainStr(try(GetZoneText))
  if mentionsInn(sub) or mentionsInn(mini) then return true end
  local home = plainStr(try(GetBindLocation))
  if home and home ~= "" then
    local h = home:lower()
    -- the subzone only: a hearthstone bound in a whole zone (a city) says nothing about an inn
    if (sub and sub ~= "" and sub:lower() == h) or (mini and mini ~= "" and mini:lower() == h) then
      return true
    end
  end
  return false
end

-- ---------------------------------------------------------------------
-- Reading one nameplate unit
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- The full "First Last" name. Proven: UnitName gives only the first name for strangers,
-- the nameplate text has the full name, and /targetexact needs the whole name.
-- v0.3: Merci also keeps a cache of GUID -> full name, filled whenever a plate text is
-- read, so a person whose plate text can't be read right now is still known.
-- ---------------------------------------------------------------------
local fullByGuid = {}

local function usableName(t)
  t = ns.plainStr(t)
  if not t then return nil end
  t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  t = t:gsub("|T.-|t", "")                                  -- inline icons a skin may add
  t = t:gsub("|A.-|a", "")
  t = t:gsub("|[Hh].-|[Hh]", "")                            -- hyperlinks: keep the visible text only
  t = t:match("^%s*(.-)%s*$")
  if t == "" or t:find("[%c|/;\\]") then return nil end   -- refuse anything that could break a macro
  return t
end

-- RememberFull(guid, full): only a two-word "First Last" is worth remembering.
function ns.RememberFull(guid, full)
  if guid and full and full:find("%s") then fullByGuid[guid] = full end
end

-- GuidFull(guid): the full name the game gives for a GUID, or nil (GetPlayerInfoByGUID
-- returns localizedClass, englishClass, localizedRace, englishRace, sex, name).
function ns.GuidFull(guid)
  if not (guid and GetPlayerInfoByGUID) then return nil end
  local _, _, _, _, _, name = try(GetPlayerInfoByGUID, guid)
  return usableName(name)
end

-- PlateFull(u): full name, and where it came from: "plate", "plate field", "cache", "guid".
function ns.PlateFull(u)
  local plate = ns.plainTable(try(C_NamePlate.GetNamePlateForUnit, u))
  local guid = plainStr(try(UnitGUID, u))
  if plate then
    local uf = ns.plainTable(plate.UnitFrame)
    local tries = {
      { uf and uf.name, "plate" },
      { uf and uf.nameText, "plate field" },
      { plate.name, "plate field" },
    }
    for _, pair in ipairs(tries) do
      local fs = pair[1]
      if type(fs) == "table" and fs.GetText then
        local t = usableName(try(fs.GetText, fs))
        if t then ns.RememberFull(guid, t); return t, pair[2] end
      end
    end
  end
  if guid and fullByGuid[guid] then return fullByGuid[guid], "cache" end
  local g = ns.GuidFull(guid)
  if g and g:find("%s") then ns.RememberFull(guid, g); return g, "guid" end
  return nil
end

-- HasBuff(u, b): true / false / nil (unknown). The buff by name (any rank) or its
-- group version counts.
function ns.HasBuff(u, b)
  local names = { b.name }
  for _, g in ipairs(b.group or {}) do names[#names + 1] = g end
  local unknown = false
  for _, n in ipairs(names) do
    local aura = try(C_UnitAuras.GetAuraDataBySpellName, u, n, "HELPFUL")
    if ns.issecret(aura) or ns.issecrettbl(aura) then unknown = true
    elseif type(aura) == "table" then return true end
  end
  if unknown then return nil end
  return false
end

-- near(u): within ~28 yards by the follow/inspect distance checks, true/false/nil.
local function near(u)
  if not CheckInteractDistance then return nil end
  local a = plainBool(try(CheckInteractDistance, u, 4))
  local b = plainBool(try(CheckInteractDistance, u, 1))
  if a or b then return true end
  if a == false or b == false then return false end
  return nil
end

-- RangeOf(u, b): is this unit in range of the buff? true / false / nil (unknown).
function ns.RangeOf(u, b)
  local r = plainBool(try(C_Spell.IsSpellInRange, b.name, u))
  if r == nil then r = near(u) end
  return r
end

-- Describe(u, b, st): a plain table about this unit, or nil when it can't be a candidate
-- at all (not a player, an enemy, yourself, dead, unknown name, filtered out).
-- st (optional): a table of counters for the scan summary (v0.3). Every plate that isn't
-- listed is counted under the FIRST reason that removed it.
local function bump(st, key) if st then st[key] = (st[key] or 0) + 1 end end

-- note(st, u, name, level, reason): one line per plate for "/merci why".
local function note(st, u, name, level, reason)
  if st and st.details then
    st.details[#st.details + 1] = { unit = u, name = name or "?", level = level, reason = reason }
  end
end

function ns.Describe(u, b, st)
  if not isTrue(try(UnitExists, u)) then return nil end
  bump(st, "plates")
  if not isTrue(try(UnitIsPlayer, u)) then bump(st, "notPlayer"); note(st, u, nil, nil, "not a player (NPC)"); return nil end
  bump(st, "players")
  local plateName = plainStr(try(UnitName, u))
  local plateLevel = plainNum(try(UnitLevel, u))
  if isTrue(try(UnitIsUnit, u, "player")) then bump(st, "self"); note(st, u, plateName, plateLevel, "yourself"); return nil end
  if not isTrue(try(UnitCanAssist, "player", u)) then bump(st, "notAssist"); note(st, u, plateName, plateLevel, "not friendly"); return nil end
  if isTrue(try(UnitIsDeadOrGhost, u)) then bump(st, "dead"); note(st, u, plateName, plateLevel, "dead"); return nil end
  local c = { unit = u }
  local source
  c.full, source = ns.PlateFull(u)
  if source and source ~= "plate" then bump(st, "nameVia." .. source) end
  if not c.full then bump(st, "noFullName"); note(st, u, plateName, plateLevel, "no full name (plate text unreadable)"); return nil end
  c.name = plainStr(try(UnitName, u)) or c.full:match("^(%S+)")
  c.guid = plainStr(try(UnitGUID, u))
  c.key = c.guid or c.full
  ns.RememberFull(c.guid, c.full)
  c.level = plainNum(try(UnitLevel, u))
  local _, cls = try(UnitClass, u)
  c.class = plainStr(cls)
  -- Filters (these remove the person from the list entirely).
  -- v0.6.1: your own level can be unreadable (secret). It used to count as level 1, which made
  -- everybody look "too far above you". Now the above / below checks are skipped then.
  local my = plainNum(try(UnitLevel, "player"))
  if not c.level or c.level < 1 then bump(st, "levelUnknown"); note(st, u, c.full, c.level, "level unknown"); return nil end   -- -1 = "??" (far above you)
  if c.level < (ns.Get("minLevel") or 10) then bump(st, "belowMin"); note(st, u, c.full, c.level, "below minimum level " .. (ns.Get("minLevel") or 10)); return nil end
  if my then
    local up, down = ns.LevelLimit("maxAbove"), ns.LevelLimit("maxBelow")
    if st then st.myLevel, st.upLimit, st.downLimit = my, up, down end
    if c.level > my + up then bump(st, "tooFarAbove"); note(st, u, c.full, c.level, "more than " .. up .. " levels above you (you are " .. my .. ")"); return nil end
    if c.level < my - down then bump(st, "tooFarBelow"); note(st, u, c.full, c.level, "more than " .. down .. " levels below you (you are " .. my .. ")"); return nil end
  end
  if c.class and ns.Get("skipClass." .. c.class) == true then bump(st, "classSkip"); note(st, u, c.full, c.level, "class skipped (" .. ns.ClassName(c.class) .. ")"); return nil end
  if ns.Get("skipPvP") and isTrue(try(UnitIsPVP, u)) then bump(st, "pvp"); note(st, u, c.full, c.level, "PvP-flagged"); return nil end
  if ns.skipSession[c.key] then bump(st, "sessionSkip"); note(st, u, c.full, c.level, "skipped this session: " .. tostring(ns.skipSession[c.key])); return nil end
  -- Live facts (these grey a row; they don't remove it).
  c.has = ns.HasBuff(u, b)
  -- The Shift-click buff on this person: only used by the Shift-click guard (v0.4.6: it
  -- never changes whether the person is listed, dimmed or removed).
  local alt = ns.AltBuff and ns.AltBuff()
  if alt then c.alt = alt.name; c.hasAlt = ns.HasBuff(u, alt) end
  c.inRange = ns.RangeOf(u, b)
  if c.has == nil then bump(st, "auraUnknown"); note(st, u, c.full, c.level, "buff state unknown/secret"); return nil end  -- never cry wolf on a hidden aura
  bump(st, "listed")
  local why = "LISTED"
  if c.has == true then why = "listed, already buffed (check mark)"
  elseif c.inRange == false then why = "listed, out of range (grey)"
  elseif (ns.backoff[c.key] or 0) > ns.now() then why = "listed, waiting after a cast or error"
  end
  note(st, u, c.full, c.level, why)
  if c.has == true then bump(st, "alreadyBuffed") end
  if c.inRange == false then bump(st, "outOfRange") end
  if c.inRange == nil then bump(st, "rangeUnknown") end
  if (ns.backoff[c.key] or 0) > ns.now() then bump(st, "backoff") end
  return c
end

-- LevelLimit(key): the "levels above / below me" setting. 60 or more = no limit
-- (v0.3: above-me is unlimited by default; at level 60 nobody is more than 60 above you).
function ns.LevelLimit(key)
  local v = tonumber(ns.Get(key))
  if not v or v ~= v then v = 60 end              -- missing, text or NaN: the default (no limit)
  if v >= 60 then return 999 end
  if v < 0 then v = 0 end                         -- a saved negative number counts as 0
  return math.floor(v)
end

local function good(c) return c.inRange == true and c.has == false and (ns.backoff[c.key] or 0) <= ns.now() end
local function rank(c)
  return (c.inRange == true and 0 or 1), (c.has == false and 0 or 1), c.level or 0
end
local function better(a, b)
  local a1, a2 = rank(a)
  local b1, b2 = rank(b)
  if a1 ~= b1 then return a1 < b1 end
  if a2 ~= b2 then return a2 < b2 end
  return a.key < b.key
end

function ns.ScanNearby(b, st)
  local list, byKey, byFull = {}, {}, {}
  for i = 1, 40 do
    local c = ns.Describe("nameplate" .. i, b, st)
    if c and not byKey[c.key] then
      byKey[c.key] = c; byFull[c.full] = c
      list[#list + 1] = c
    end
  end
  table.sort(list, better)
  return list, byKey, byFull
end

-- ---------------------------------------------------------------------
-- Scan summary (v0.3): why is the list empty? Written to the Merci log so an empty
-- list explains itself. Always written when a scan finds 0 candidates while friendly
-- plates are visible; on a Rescan click it is always written.
-- ---------------------------------------------------------------------
local REASONS = {
  { "notPlayer", "not a player (NPC)" }, { "self", "yourself" }, { "notAssist", "not friendly" }, { "dead", "dead" },
  { "noFullName", "no full name" }, { "levelUnknown", "level unknown" }, { "belowMin", "below min level" },
  { "tooFarAbove", "too far above you" }, { "tooFarBelow", "too far below you" }, { "classSkip", "class skipped" },
  { "pvp", "PvP-flagged" }, { "sessionSkip", "skipped this session" }, { "auraUnknown", "buff state unknown/secret" },
}
local LIVE = {
  { "alreadyBuffed", "already buffed" }, { "outOfRange", "out of range" }, { "rangeUnknown", "range unknown" },
  { "backoff", "waiting after a cast/error" },
}

-- SummaryText(st): one readable line.
function ns.SummaryText(st)
  local parts = { string.format("%d nameplate%s visible, %d player plate%s", st.plates or 0, (st.plates or 0) == 1 and "" or "s",
    st.players or 0, (st.players or 0) == 1 and "" or "s") }
  local skipped = {}
  for _, r in ipairs(REASONS) do
    if (st[r[1]] or 0) > 0 then
      local text = r[2] .. " " .. st[r[1]]
      -- v0.6.1: say which levels were compared, so "too far above you" can be checked at a glance.
      if r[1] == "tooFarAbove" and st.myLevel then text = text .. " (you are level " .. st.myLevel .. ", limit " .. st.upLimit .. " above)"
      elseif r[1] == "tooFarBelow" and st.myLevel then text = text .. " (you are level " .. st.myLevel .. ", limit " .. st.downLimit .. " below)" end
      skipped[#skipped + 1] = text
    end
  end
  parts[#parts + 1] = "listed " .. (st.listed or 0)
  if #skipped > 0 then parts[#parts + 1] = "skipped: " .. table.concat(skipped, ", ") end
  local live = {}
  for _, r in ipairs(LIVE) do if (st[r[1]] or 0) > 0 then live[#live + 1] = r[2] .. " " .. st[r[1]] end end
  if #live > 0 then parts[#parts + 1] = "of the listed: " .. table.concat(live, ", ") end
  local via = {}
  for k, v in pairs(st) do local src = k:match("^nameVia%.(.+)$"); if src then via[#via + 1] = src .. " " .. v end end
  if #via > 0 then table.sort(via); parts[#parts + 1] = "full name taken from: " .. table.concat(via, ", ") end
  -- v0.6.1: the window keeps a row for a few ticks after its person leaves the scan (so rows
  -- don't flicker), so "listed 0" next to "rows shown 3" is normal: say so.
  if st.rows then
    parts[#parts + 1] = "rows shown " .. st.rows .. ((st.listed or 0) == 0 and st.rows > 0 and " (kept a few seconds from earlier scans)" or "")
  end
  return table.concat(parts, "; ")
end

-- v0.6.6: a summary is "the same" when it names the same reasons. Numbers (counts, your level,
-- limits), plurals ("1 nameplate" / "2 nameplates"), "full name taken from: guid/cache" and the
-- "kept a few seconds" suffix are ignored. In 0.6.5 only digits were replaced, so "nameplate"
-- and "nameplates" were different keys and alternating counts printed every few seconds.
-- Each key prints at most once a minute (a Rescan always prints), remembered per key, so two
-- alternating reasons are held back too. A "List:" gate line and a "List empty:" line are
-- different keys.
ns.SUMMARY_REPEAT = 60
local summaryPrinted = {}          -- key -> time it was last printed
local function summaryKey(prefix, st, text)
  if st then
    local r = {}
    for _, x in ipairs(REASONS) do if (st[x[1]] or 0) > 0 then r[#r + 1] = x[2] end end
    for _, x in ipairs(LIVE) do if (st[x[1]] or 0) > 0 then r[#r + 1] = x[2] end end
    return prefix .. "|reasons:" .. table.concat(r, ",")
  end
  return prefix .. "|" .. (text:gsub("%d+", "#"):gsub("nameplates", "nameplate"):gsub("plates", "plate"))
end
local function heldBack(key, manual)
  local now = ns.now()
  if not manual and summaryPrinted[key] and now - summaryPrinted[key] < ns.SUMMARY_REPEAT then return true end
  summaryPrinted[key] = now
  return false
end
-- LogSummary(st, manual): writes the summary; repeats held back (see above).
function ns.LogSummary(st, manual)
  local text = ns.SummaryText(st)
  local prefix = manual and "Rescan: " or "List empty: "
  if heldBack(summaryKey(prefix, st, text), manual) then return end
  ns.Log(prefix .. text)
end

-- GateSummary(why, manual): the list is not scanning at all; say why.
function ns.GateSummary(why, manual)
  local text = "not scanning: " .. tostring(why)
  local prefix = manual and "Rescan: " or "List: "
  if heldBack(summaryKey(prefix, nil, text), manual) then return end
  ns.Log(prefix .. text)
end

-- FindUnit(c): the nameplate token showing this person right now (numbers shuffle).
function ns.FindUnit(c)
  for i = 1, 40 do
    local u = "nameplate" .. i
    if c.guid and plainStr(try(UnitGUID, u)) == c.guid then return u end
  end
  for i = 1, 40 do
    local u = "nameplate" .. i
    if isTrue(try(UnitExists, u)) and ns.PlateFull(u) == c.full then return u end
  end
  -- v0.6.4: a friendly player you have targeted, moused over, or who is in your group can be
  -- cast on by name (/targetexact) even when no nameplate is showing for them (nameplates can
  -- be hidden for group members, fade, or lag a moment after the window opens). Those units
  -- count as "nearby" too, so the first click on a row is not refused falsely.
  for _, u in ipairs(ns.EXTRA_UNITS) do
    if isTrue(try(UnitExists, u)) then
      if (c.guid and plainStr(try(UnitGUID, u)) == c.guid) or ns.UnitFull(u) == c.full then return u end
    end
  end
end

ns.EXTRA_UNITS = { "target", "mouseover", "focus", "party1", "party2", "party3", "party4" }
for i = 1, 40 do ns.EXTRA_UNITS[#ns.EXTRA_UNITS + 1] = "raid" .. i end

-- UnitFull(u): the full name Merci uses for this unit (the remembered or GUID name, else
-- UnitName), or nil.
function ns.UnitFull(u)
  local guid = plainStr(try(UnitGUID, u))
  if guid and fullByGuid[guid] then return fullByGuid[guid] end
  local g = ns.GuidFull(guid)
  if g then return g end
  return plainStr(try(UnitName, u))
end

-- ---------------------------------------------------------------------
-- The model: stable rows with a miss-counter debounce (proven need, Dec 8).
-- Each row keeps three counters that go up by one per tick while their condition
-- holds and drop to 0 when it doesn't:
--   miss  not seen at all     -> row given up after MISS_LIMIT ticks
--   oor   seen, out of range  -> replaced after MISS_LIMIT ticks if someone better waits
--   done  has the buff        -> check mark, row reused after DONE_LIMIT ticks
-- ---------------------------------------------------------------------
local letGo = {}         -- letGo[key] = true: given up on purpose; not re-added until good again
local lastAdvance = -100 -- when the counters last moved on

-- The panel is also redrawn between ticks (after a click, an event). Counters must move
-- once per 2-second tick only, or a burst of redraws would drop a row too early.

local function spent(s)
  return (s.miss or 0) > 0 or s.inRange == false or s.has == true or (ns.backoff[s.key] or 0) > ns.now()
end
ns.RowSpent = spent

-- UpdateModel(hold): refresh the model. hold = true (the mouse is over the list) keeps every
-- row exactly where it is: the facts about each person are still refreshed (range dot, check
-- mark), but nobody is replaced, removed or added, and the counters do not move. Leaving the
-- list does a normal update, which catches up.
-- stats (v0.3): a table of counters for the scan summary, filled in by Describe.
function ns.UpdateModel(hold, stats)
  local b = ns.CurrentBuff()
  if not b then wipe(ns.slots); return 0 end
  local list, byKey, byFull = ns.ScanNearby(b, stats)
  local size = math.max(1, math.min(5, ns.Get("listSize") or 4))
  local used = {}
  local advance = not hold and (ns.now() - lastAdvance >= ns.TICK - 0.1)
  if advance then lastAdvance = ns.now() end
  local step = advance and 1 or 0
  for key in pairs(letGo) do
    local c = byKey[key]
    if not c or good(c) then letGo[key] = nil end
  end
  -- 1. Refresh each row with fresh facts about the same person.
  for i = 1, 5 do
    local s = ns.slots[i]
    if s and i > size and not hold then ns.slots[i] = nil; s = nil end
    if s then
      local f = byKey[s.key] or byFull[s.full]
      if f then
        f.miss = 0
        f.oor = (f.inRange == false) and ((s.oor or 0) + step) or 0
        f.done = (f.has == true) and math.max(1, (s.done or 0) + step) or 0
        ns.slots[i] = f
      else
        s.miss = math.max(1, (s.miss or 0) + step)
      end
      used[ns.slots[i].key] = true
    end
  end
  if hold then
    -- Frozen: nothing is removed or replaced. But an EMPTY slot is not "a row that would
    -- move": filling it changes nobody's place, so new people may still appear (v0.3, so a
    -- list can't stay empty just because the mouse is over it).
    for i = 1, size do
      if not ns.slots[i] then
        for _, c in ipairs(list) do
          if not used[c.key] and not letGo[c.key] and c.has == false then
            c.miss, c.oor, c.done = 0, 0, 0
            ns.slots[i] = c; used[c.key] = true
            break
          end
        end
      end
    end
    return #list
  end
  -- 2. Rows that waited long enough.
  for i = 1, size do
    local s = ns.slots[i]
    if s then
      local gone = (s.miss or 0) >= ns.MISS_LIMIT
      local done = (s.done or 0) >= ns.DONE_LIMIT
      local far = (s.oor or 0) >= ns.MISS_LIMIT
      if gone or done or far then
        local repl
        for _, c in ipairs(list) do
          if not used[c.key] and not letGo[c.key] and good(c) then repl = c; break end
        end
        if repl then
          used[s.key] = nil
          if not gone then letGo[s.key] = true end
          repl.miss, repl.oor, repl.done = 0, 0, 0
          ns.slots[i] = repl; used[repl.key] = true
        elseif gone or done then
          used[s.key] = nil
          if not gone then letGo[s.key] = true end
          ns.slots[i] = nil
        end
      end
    end
  end
  -- 3. Fill empty rows with the best candidates who still need the buff.
  for i = 1, size do
    if not ns.slots[i] then
      for _, c in ipairs(list) do
        if not used[c.key] and not letGo[c.key] and c.has == false then
          c.miss, c.oor, c.done = 0, 0, 0
          ns.slots[i] = c; used[c.key] = true
          break
        end
      end
    end
  end
  -- No compacting: a row never jumps to another place under the mouse.
  return #list
end

-- ---------------------------------------------------------------------
-- Results of a click: success, or the error the game printed.
-- ---------------------------------------------------------------------
local function pendingFresh()
  local p = ns.pending
  if p and ns.now() - p.t <= 3 then return p end
end

local function msgHas(msg, global, words)
  if global and msg == global then return true end
  return msg:lower():find(words, 1, true) ~= nil
end

ns.On("UI_ERROR_MESSAGE", function(_, _, message)
  local msg = plainStr(message)
  local p = pendingFresh()
  if not (msg and p) then return end
  if msgHas(msg, SPELL_FAILED_AURA_BOUNCED, "more powerful spell") then
    if p.shift then
      ns.Log("Shift-click on", p.full .. ":", "a more powerful spell is already active.")
    else
      ns.skipSession[p.key] = "has a stronger buff"
      ns.Log("Skipping", p.full, "for this session: a more powerful spell is already active.")
    end
    p.answered = true
  elseif msgHas(msg, SPELL_FAILED_LINE_OF_SIGHT, "line of sight") then
    if p.shift then
      ns.Log("Shift-click:", p.full, "is out of line of sight.")
    else
      ns.backoff[p.key] = ns.now() + ns.LOS_BACKOFF
      ns.Log(p.full, "is out of line of sight; trying again in", ns.LOS_BACKOFF, "s.")
    end
    p.answered = true
  elseif msgHas(msg, SPELL_FAILED_LOWLEVEL, "too low level") then
    if p.shift then
      ns.Log("Shift-click on", p.full .. ":", "too low level.")
    else
      -- v0.6.5: skipped for the session only when their level is known (it's in the line);
      -- an unresolved level is never a reason to skip someone for good.
      local u = ns.FindUnit and ns.FindUnit(p)
      local lv = u and plainNum(try(UnitLevel, u)) or nil
      if lv and lv >= 1 then
        ns.skipSession[p.key] = "too low level"
        ns.Log("Skipping", p.full, "(level " .. lv .. ") for this session: too low level.")
      else
        ns.backoff[p.key] = ns.now() + ns.LOS_BACKOFF
        ns.Log(p.full, "was refused as too low level, but their level isn't known yet; not skipping, trying again in", ns.LOS_BACKOFF, "s.")
      end
    end
    p.answered = true
  elseif msgHas(msg, SPELL_FAILED_OUT_OF_RANGE, "out of range") then
    if p.shift then
      ns.Log("Shift-click:", p.full, "is out of range.")
    else
      ns.backoff[p.key] = ns.now() + ns.RANGE_BACKOFF
      ns.Log(p.full, "is out of range.")
    end
    p.answered = true
  elseif msgHas(msg, ERR_OUT_OF_MANA, "not enough mana") then
    -- v0.6.5: the rows dim when mana is short, so this is rare; still one line per 10 s at most.
    if ns.now() - (ns.lastManaLog or -99) >= 10 then
      ns.lastManaLog = ns.now()
      ns.Log("Not enough mana to buff", p.full .. ".")
    end
    p.answered = true
  else
    -- v0.4.5: an error Merci doesn't know still counts as the answer to the click.
    p.answered = true
    ns.Log("The game answered the click on", p.full .. ":", msg)
    if ns.pending == p then ns.pending = nil end
  end
  if ns.UnlockRows then ns.UnlockRows() end   -- v0.4: the cast has been answered (with an error)
  if ns.RefreshPanel then ns.RefreshPanel() end
end)

-- SpellMatches(id, name, b): is this cast the buff b? By id first (any rank Merci knows),
-- then by the name the client gives.
local function spellMatches(id, name, b)
  if not b then return false end
  if id and b.id and id == b.id then return true end
  if id and b.ids then for _, x in ipairs(b.ids) do if x == id then return true end end end
  return name ~= nil and name == b.name
end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
  if plainStr(unit) ~= "player" then return end
  local id = plainNum(spellID)
  if not id or ns.LOGIN_NOISE[id] then return end
  local b = ns.CurrentBuff()
  local alt = ns.AltBuff and ns.AltBuff()
  local name = plainStr(try(C_Spell.GetSpellName, id))
  local p = pendingFresh()
  if not p then return end
  local hit
  if spellMatches(id, name, b) then hit = b.name
  elseif spellMatches(id, name, alt) then hit = alt.name end
  if hit then
    -- v0.4.6: a Shift-click (alternate) cast changes nothing about the row: no backoff.
    if not (p.shift and alt and hit == alt.name) then
      ns.backoff[p.key] = ns.now() + ns.CAST_BACKOFF
    end
    ns.Log("You buffed", p.full, "with", hit .. ".")
    p.answered = true
    ns.pending = nil
    C_Timer.After(1, function() if ns.RefreshPanel then ns.RefreshPanel() end end)
  end
end)

-- WatchResult(p): v0.4.5. Every click that was allowed to cast ends in a result line:
-- success ("You buffed ..."), an error, or, if the game said nothing within
-- RESULT_WAIT seconds, "no result seen".
ns.RESULT_WAIT = 3
function ns.WatchResult(p)
  if not p or not C_Timer then return end
  C_Timer.After(ns.RESULT_WAIT + 0.1, function()
    if p.answered then return end
    p.answered = true
    local what = p.spell or "the buff"
    ns.Log("Click on", p.full .. ":", "no result seen for", what, "within", ns.RESULT_WAIT, "s.")
    if ns.pending == p then ns.pending = nil end
  end)
end

-- v0.6.5: what a spell costs in mana (nil when the game won't say), and whether you have less
-- than that right now. Used to dim the rows when a click could only answer "Not enough mana".
function ns.SpellManaCost(sp)
  if not sp then return nil end
  local fn = C_Spell and C_Spell.GetSpellPowerCost
  if not fn then return nil end
  local mana = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
  local t = ns.plainTable(try(fn, sp.name))
  if not (t and next(t)) and sp.id then t = ns.plainTable(try(fn, sp.id)) end
  if not t then return nil end
  for _, e in ipairs(t) do
    local e2 = ns.plainTable(e)
    if e2 and plainNum(e2.type) == mana then
      local c = plainNum(e2.cost) or plainNum(e2.minCost)
      if c and c > 0 then return c end
    end
  end
  return nil
end

-- NeedMana(sp): cost, have when the player has less mana than sp costs; nil otherwise or unknown.
function ns.NeedMana(sp)
  local cost = ns.SpellManaCost(sp)
  if not cost then return nil end
  local mana = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
  local cur = plainNum(try(UnitPower, "player", mana))
  if cur and cur < cost then return cost, cur end
  return nil
end

-- Low mana: true and the percent when below the threshold.
function ns.LowMana()
  local limit = ns.Get("lowMana") or 0
  if limit <= 0 then return false end
  local mana = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
  local cur = plainNum(try(UnitPower, "player", mana))
  local max = plainNum(try(UnitPowerMax, "player", mana))
  if not (cur and max and max > 0) then return false end
  local pct = math.floor(cur / max * 100 + 0.5)
  return pct < limit, pct
end

-- ---------------------------------------------------------------------
-- /merci why (v0.3): one line per visible plate with its name, level and the exact
-- reason it is listed or skipped, plus the gate and the settings that filter.
-- ---------------------------------------------------------------------
function ns.WhyReport()
  local out = {}
  local function add(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = ns.show((select(i, ...))) end out[#out + 1] = table.concat(t, " ") end
  local on, why = ns.Gate()
  local b = ns.CurrentBuff()
  add("Merci", ns.VERSION, "why:")
  add("  gate:", on and "scanning" or ("NOT scanning: " .. tostring(why)))
  add("  buff:", b and b.name or "none known", "| your level:", plainNum(try(UnitLevel, "player")))
  if not b then add("  no buff to offer on this class; thanks still active") end
  -- v0.4.1: the thanks side, whatever the class
  local sets = {}
  for _, set in ipairs(ns.ChosenSets and ns.ChosenSets() or {}) do sets[#sets + 1] = set.name end
  add("  thanks:", ns.Get("thanks") and "on" or "OFF", "| mode:", ns.Get("thanksMode"), "| channel:", ns.Get("channel"),
    "| sets:", #sets > 0 and table.concat(sets, ", ") or "NONE ticked")
  add("  settings: min level", ns.Get("minLevel"), "| list size", ns.Get("listSize"),
    "| skip PvP", tostring(ns.Get("skipPvP")), "| friendly plates CVar", plainStr(try(GetCVar, "nameplateShowFriendlyPlayers")))
  -- v0.4: the level limits as saved AND as used. A target is skipped when it is more than
  -- "above" levels over you or more than "below" levels under you (60 = no limit).
  local function limitText(key)
    local raw = ns.Get(key)
    local used = ns.LevelLimit(key)
    return tostring(raw) .. (used >= 999 and " (no limit)" or (" (skip if more than " .. used .. ")"))
  end
  add("  levels above me:", limitText("maxAbove"), "| levels below me:", limitText("maxBelow"))
  local st = { details = {} }
  if b then ns.ScanNearby(b, st) end
  if #st.details == 0 then add("  no nameplates visible (nameplate1..40 all empty)") end
  for _, d in ipairs(st.details) do
    add("  " .. d.unit .. ":", d.name, "| level", d.level ~= nil and d.level or "?", "|", d.reason)
  end
  -- v0.4: the LIVE rows. "model" = the list's data, "painted" = the row frames you can see.
  local function rowsText()
    local model = {}
    for i = 1, 5 do model[i] = ns.slots[i] and ns.slots[i].full or "-" end
    local painted = {}
    for _, r in ipairs(ns.PaintedRows and ns.PaintedRows() or {}) do
      painted[#painted + 1] = r.index .. " " .. r.name .. (r.armed and "" or " (greyed/locked: no cast)")
    end
    return table.concat(model, ", "), (#painted > 0 and table.concat(painted, "; ") or "none")
  end
  local m, pnt = rowsText()
  add("  rows (model):", m)
  add("  rows (shown):", pnt)
  if ns.ListLocked and ns.ListLocked() then add("  the list is locked for a moment after your last click") end
  if (st.listed or 0) > 0 and pnt == "none" then
    -- Listed people but no visible row: show why, then catch up like a Rescan would.
    add("  NOTE: people are listed but no row is shown. Last panel error:", tostring(ns.LastPanelError and ns.LastPanelError() or "none"))
    if ns.RefreshPanel then ns.RefreshPanel(true) end
    m, pnt = rowsText()
    add("  rows after a Rescan (model):", m)
    add("  rows after a Rescan (shown):", pnt)
  end
  for _, line in ipairs(out) do ns.Print(line); ns.Log(line) end
  return out
end

-- ---------------------------------------------------------------------
-- v0.6.4: world and rest effects on you (not cast by a player).
-- A known list of spell ids (the campfire ones, see CAMPFIRE_SPELLS) plus the names, because
-- Forever has more than one id for the same effect. Only the log uses it: it decides nothing
-- about thanks (a buff with no player giver is never thanked anyway).
-- ---------------------------------------------------------------------
ns.WORLD_EFFECT_SPELLS = { [1229739] = true, [1289723] = true, [1229741] = true }
ns.WORLD_EFFECT_NAMES = {
  ["resting"] = true, ["well-rested"] = true, ["well rested"] = true, ["camp benefits"] = true,
  ["welcoming campfire"] = true, ["campfire nearby"] = true,
  ["honorless target"] = true, ["might of stormwind"] = true,
}
function ns.IsWorldEffect(spellId, name)
  if spellId and ns.WORLD_EFFECT_SPELLS[spellId] then return true end
  name = plainStr(name)
  return name ~= nil and ns.WORLD_EFFECT_NAMES[name:lower()] == true
end
