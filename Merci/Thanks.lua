-- Merci, Thanks.lua: noticing who buffed you, choosing a thank-you message, and
-- the thanks prompt (Send Thanks, arrows through the templates, Buff Back).
--
-- Proven Dec 8: when a player buffs you, UNIT_AURA's aura.sourceUnit is a nameplate
-- token ("nameplate7") if the giver has a visible nameplate. From it we read the
-- full name (plate text), GUID, class, level and sex. World buffs come with no
-- source (or isFromPlayerOrPlayerPet = false) and are ignored.
local _, ns = ...
if ns.off then return end

local try, plainStr, plainNum, plainBool, isTrue = ns.try, ns.plainStr, ns.plainNum, ns.plainBool, ns.isTrue

local queue = {}          -- givers waiting for a prompt: { giver..., buffs = { "Arcane Intellect" }, t }
local lastThanked = {}    -- lastThanked[alias] = GetTime() when this person was actually SENT a thanks (v0.6.2)
local aliasOwner = {}     -- aliasOwner[alias] = the set of aliases that mean the same person
local handled = {}        -- handled[item] = true once the prompt for it was sent or dismissed
local lastPick            -- the template table used last (random never repeats it)
local cycleAt = 0         -- position for "cycle" mode
local quietUntil = 0      -- no thanks for buffs present at login / zone change
local prompt              -- the prompt window, built on first use
local stopTimer           -- v0.6.0: Timeout ticker off (defined with the Timeout code)

-- ---------------------------------------------------------------------
-- Who is the giver?
-- ---------------------------------------------------------------------
local SEX = { [2] = "male", [3] = "female" }   -- UnitSex: 1 = unknown, 2 = male, 3 = female

-- isFull(name): a "First Last" name (has a space), not just a first name.
local function isFull(name) return type(name) == "string" and name:find("%s") ~= nil end

-- ResolveFull(g, unit): make g.full the full "First Last" name. Sources, in order:
--   1. the plate text of the source unit, or of a nameplate of the same GUID (ns.PlateFull)
--   2. Merci's cache of GUID -> full name (filled by the list scans)
--   3. the name the game gives for the GUID (GetPlayerInfoByGUID)
-- If none gives a two-word name, g.full stays the first name (and a whisper may bounce;
-- the retry then tries the others). v0.2 whispered "Grace" first and bounced.
local function resolveFull(g, unit)
  if isFull(g.full) then return end
  -- (candidates are checked one by one, never put in a list: a nil would cut ipairs short)
  local c = ns.PlateFull(unit)
  if isFull(c) then g.full = c; ns.RememberFull(g.guid, c); return end
  if g.guid then
    for i = 1, 40 do
      local u = "nameplate" .. i
      if u ~= unit and plainStr(try(UnitGUID, u)) == g.guid then
        c = ns.PlateFull(u)
        if isFull(c) then g.full = c; ns.RememberFull(g.guid, c); return end
        break
      end
    end
  end
  local byGuid = ns.GuidFull(g.guid)
  if isFull(byGuid) then g.full = byGuid; ns.RememberFull(g.guid, byGuid) end
end

local function giverFrom(unit)
  if not (unit and isTrue(try(UnitExists, unit)) and isTrue(try(UnitIsPlayer, unit))) then return nil end
  if isTrue(try(UnitIsUnit, unit, "player")) then return nil end
  local g = {}
  g.guid = plainStr(try(UnitGUID, unit))
  g.name = plainStr(try(UnitName, unit))
  g.full = nil
  resolveFull(g, unit)
  g.full = g.full or g.name
  if not g.full then return nil end
  g.name = g.name or g.full:match("^(%S+)")
  local _, cls = try(UnitClass, unit)
  g.class = plainStr(cls)
  g.level = plainNum(try(UnitLevel, unit))
  g.sex = SEX[plainNum(try(UnitSex, unit)) or 1]      -- nil when unknown
  -- v0.6.0, for the class / race / faction line tags. UnitRace's 2nd value is the English
  -- race name ("NightElf", "Scourge"); it can be secret, then race stays nil.
  local _, raceEn = try(UnitRace, unit)
  g.race = ns.RaceWord(plainStr(raceEn))
  -- Buffs only come from your own faction, so your own faction stands in when the giver's
  -- can't be read.
  local fac = plainStr((try(UnitFactionGroup, unit))) or plainStr((try(UnitFactionGroup, "player")))
  g.faction = fac and fac:lower() or nil
  g.key = g.guid or g.full
  return g
end

-- ---------------------------------------------------------------------
-- Templates: pick, fill in tokens, make chat-safe
-- ---------------------------------------------------------------------

-- Pool(giver): every line the ticked sets (or all sets, with Chaos) can say to this giver,
-- as { t = template, set = set name }. A template tagged Female or Male is only used when
-- the giver's sex is known and matches. Empty lines are skipped. The random pick is uniform
-- over this pool, so a set with more lines is drawn more often. An empty pool = no thanks.
-- v0.6.0: a line tagged by class / race / faction joins only when the giver fits all its
-- tags (ns.TagsMatch). Untagged lines are always in. So when no tagged line fits (or the
-- game doesn't say the giver's race), the set falls back to its untagged lines. A set with
-- only tagged lines that don't fit adds nothing, and if the whole pool is empty no thanks
-- is sent: never an empty message.
function ns.Pool(giver)
  local out = {}
  for _, set in ipairs(ns.ChosenSets()) do
    for _, t in ipairs(ns.SetLines(set)) do
      if t.text ~= "" and (t.sex == "any" or (giver and giver.sex == t.sex)) and ns.TagsMatch(t, giver) then
        out[#out + 1] = { t = t, set = set.name, setId = set.id }
      end
    end
  end
  return out
end

-- pickIndex(list): which entry to show first, by the message mode.
local function pickIndex(list)
  if #list == 0 then return nil end
  local mode = ns.Get("msgMode")
  if mode == "fixed" then return 1 end
  if mode == "cycle" then
    cycleAt = (cycleAt % #list) + 1
    return cycleAt
  end
  -- random, never the same line twice in a row (unless it's the only one)
  local choices = {}
  for i, e in ipairs(list) do if e.t ~= lastPick or #list == 1 then choices[#choices + 1] = i end end
  return choices[math.random(#choices)]
end
ns.PickIndex = pickIndex
function ns._testSetLast(t) lastPick = t end   -- for the simulation tests: "this line was just sent"

-- safe(v): a token's value with no pipe or control characters.
local function safe(v) return (tostring(v or ""):gsub("[%c|]", "")) end

-- Expand(text, giver, buff): fill in {name}, {fullname}, {buff} ({spell}), {class}, {level}.
function ns.Expand(text, giver, buff)
  giver = giver or {}
  local values = {
    name = giver.name or "friend",
    fullname = giver.full or giver.name or "friend",
    buff = buff or "the buff",
    class = giver.class and ns.ClassName(giver.class) or "",
    level = giver.level and tostring(giver.level) or "",
  }
  values.spell = values.buff
  -- v0.6.0 gender switch: {bulls/cows} -> the first word for a male giver, the second for a
  -- female one; the first when the game doesn't say.
  text = text:gsub("{([^{}/]+)/([^{}/]+)}", function(m, f)
    return safe(giver.sex == "female" and f or m)
  end)
  return (text:gsub("{(%a+)}", function(word)
    local v = values[word:lower()]
    if v == nil then return "{" .. word .. "}" end      -- not a token: leave it as typed
    return safe(v)
  end))
end

-- escape(s): chat reserves "|" for its codes, so a typed "|" is sent as "||".
local function escape(s) return (s:gsub("|", "||")) end

-- Fit(s): trim so the escaped text is at most 255 bytes, at the last word boundary.
function ns.Fit(s)
  s = s:gsub("%s+$", "")
  if #escape(s) <= ns.MAX_CHAT_LEN then return escape(s) end
  local cut = s
  while #escape(cut) > ns.MAX_CHAT_LEN do
    local shorter = cut:match("^(.*)%s+%S*$")             -- drop the last word
    if not shorter or shorter == "" then
      cut = ns.usub(cut, math.max(1, ns.ulen(cut) - 1))  -- one very long word: cut letters
    else
      cut = shorter
    end
  end
  return escape(cut)
end

-- Lines(t, giver, buff): the chat lines this template sends, filled in and chat-safe.
function ns.Lines(t, giver, buff)
  local lines = ns.SplitLines(ns.Expand(t.text, giver, buff))
  if t.join and #lines > 1 then lines = { table.concat(lines, " ") } end
  for i, l in ipairs(lines) do lines[i] = ns.Fit(l) end
  return lines
end

-- EstimateLength(text): the longest a filled-in line could be, for the editor's warning.
-- {name}/{fullname} count 24, {level} 2, {buff} and {class} the longest real names.
local longestBuff, longestClass = 0, 0
local function measureLongest()
  if longestBuff > 0 then return end
  for _, n in ipairs(ns.ALL_BUFF_NAMES) do longestBuff = math.max(longestBuff, ns.ulen(n)) end
  for _, c in ipairs(ns.CLASSES) do longestClass = math.max(longestClass, ns.ulen(ns.ClassName(c))) end
end
function ns.EstimateLength(text, join)
  measureLongest()
  local fake = {
    name = string.rep("x", ns.EST_NAME_LEN), fullname = string.rep("x", ns.EST_NAME_LEN),
    buff = string.rep("x", longestBuff), spell = string.rep("x", longestBuff),
    class = string.rep("x", longestClass), level = string.rep("x", ns.EST_LEVEL_LEN),
  }
  local worst, joined = 0, {}
  for _, line in ipairs(ns.SplitLines(text)) do
    -- a gender switch counts as its longer word
    line = line:gsub("{([^{}/]+)/([^{}/]+)}", function(m, f) return ns.ulen(f) > ns.ulen(m) and f or m end)
    local filled = line:gsub("{(%a+)}", function(w) return fake[w:lower()] end)
    local n = ns.ulen(filled) + select(2, filled:gsub("|", ""))   -- each "|" is sent as "||"
    worst = math.max(worst, n)
    joined[#joined + 1] = n
  end
  if join and #joined > 1 then
    local sum = #joined - 1
    for _, n in ipairs(joined) do sum = sum + n end
    worst = sum
  end
  return worst
end

-- ---------------------------------------------------------------------
-- Sending
-- ---------------------------------------------------------------------
local lastWhisper     -- { target, giver, lines = {...}, t, tried } to retry with another name form
local knownName = {}  -- knownName[guid] = the name form that worked after a bounce

local function send(channel, line, target)
  local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if not fn then return false end
  local ok, err = pcall(fn, line, channel, nil, target)
  if not ok then ns.Log("Couldn't send on", channel .. ":", err) end
  return ok
end

-- whisperTarget(giver): the name to whisper. Forever names are "First Last"; which
-- form /whisper accepts needs an in-game check, so we start with the full name and
-- retry once with another form if the game says no such player (see CHAT_MSG_SYSTEM).
local function whisperTarget(giver)
  local known = giver.guid and knownName[giver.guid]
  if known and not (isFull(giver.full) and not isFull(known)) then return known end
  return giver.full or giver.name
end

-- CanSend(channel): false and a reason when the channel can't be used now.
function ns.CanSend(channel, giver)
  if channel == "WHISPER" and not (giver and whisperTarget(giver)) then return false, "no name to whisper" end
  if channel == "PARTY" and not isTrue(try(IsInGroup)) then return false, "you're not in a group" end
  if channel == "GUILD" and not isTrue(try(IsInGuild)) then return false, "you're not in a guild" end
  return true
end

-- SendLine(channel, giver, line)
function ns.SendLine(channel, giver, line)
  local target = channel == "WHISPER" and whisperTarget(giver) or nil
  if channel == "WHISPER" then
    -- Remember what went to this name, in order: each bounce message stands for one
    -- line, so a bounce re-sends the oldest line that has not been retried yet.
    local w = lastWhisper
    if w and w.target == target and ns.now() - w.t < 10 then
      table.insert(w.lines, line); w.t = ns.now()
    else
      lastWhisper = { target = target, giver = giver, lines = { line }, t = ns.now(), tried = { [target] = true } }
    end
  end
  return send(channel, line, target)
end

-- SendAll(channel, giver, lines): whisper, guild and party may send every line without a
-- click; the lines go out 1.5 s apart. Empty lines are never sent (v0.6.0 safety net).
-- Returns true when the first line went out (v0.6.2), false when nothing could be sent.
function ns.SendAll(channel, giver, lines)
  local keep = {}
  for _, line in ipairs(lines or {}) do if type(line) == "string" and line:find("%S") then keep[#keep + 1] = line end end
  lines = keep
  local first = true
  for i, line in ipairs(lines) do
    if i == 1 then first = ns.SendLine(channel, giver, line) ~= false
    else C_Timer.After((i - 1) * ns.LINE_DELAY, function() ns.SendLine(channel, giver, line) end) end
  end
  return #lines > 0 and first      -- v0.6.2: false = nothing went out
end

-- ---------------------------------------------------------------------
-- Whisper bounces (v0.3)
--
-- A whisper to a name the game doesn't know prints the yellow system line
-- "No player named 'X' is currently playing.". Merci then re-sends that line to another
-- form of the name. Merci whispers the full "First Last" first (resolveFull above), so a
-- bounce should be rare; the retry is a safety net. While a retry is possible, that one
-- system line is hidden from the chat window (a narrow, time-limited message filter that
-- only matches the exact name Merci just whispered).
-- ---------------------------------------------------------------------
local RETRY_WINDOW = 6      -- seconds after a whisper in which a bounce is Merci's
local SUPPRESS_MAX = 4      -- never hide more system lines than this for one whisper

local function notFoundText(name)
  local fmt = plainStr(ERR_CHAT_PLAYER_NOT_FOUND_S)
  if fmt then
    local ok, t = pcall(string.format, fmt, name)
    if ok then return t end
  end
  return "No player named '" .. name .. "' is currently playing."
end

-- The filter: hide the bounce line only for the exact name Merci just whispered, only
-- while a retry is possible, and only a few times.
local function systemFilter(_, _, text)
  text = plainStr(text)
  local w = lastWhisper
  if not (text and w and w.suppress) then return false end
  if ns.now() - w.t > RETRY_WINDOW then return false end
  if (w.hidden or 0) >= SUPPRESS_MAX then return false end
  if text ~= notFoundText(w.suppress) then return false end
  w.hidden = (w.hidden or 0) + 1
  return true
end
if ChatFrame_AddMessageEventFilter then
  pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_SYSTEM", systemFilter)
end
ns._systemFilter = systemFilter   -- for the simulation tests

-- nextAlt(w): another form of the giver's name that we have not tried yet, full names first.
local function nextAlt(w)
  local g = w.giver
  local cands = {}
  local function add(n) if n and n ~= "" then cands[#cands + 1] = n end end
  add(g.full)
  if g.guid then add(ns.GuidFull(g.guid)) end
  add(g.name)
  -- full ("First Last") names before single-word ones
  table.sort(cands, function(x, y) return (x:find("%s") and 1 or 0) > (y:find("%s") and 1 or 0) end)
  for _, n in ipairs(cands) do
    if not w.tried[n] then return n end
  end
  return nil
end

ns.On("CHAT_MSG_SYSTEM", function(_, text)
  text = plainStr(text)
  local w = lastWhisper
  if not (text and w and ns.now() - w.t < RETRY_WINDOW and #w.lines > 0) then return end
  if text ~= notFoundText(w.target) then return end
  -- A later bounce of a line that was already re-sent under the alternative name.
  if w.alt then
    local line = table.remove(w.lines, 1)
    w.altBounced = true
    ns.Log("Whisper retry to " .. w.alt .. " failed too: no player by that name.")
    return
  end
  local alt = nextAlt(w)
  if not alt then
    w.suppress = nil                      -- nothing to retry: let the game's message be seen
    return ns.Log("Whisper to", w.target, "failed: no other form of the name is known.")
  end
  w.suppress = w.target                   -- hide this bounce (and the ones of the other lines)
  ns.Log("Whisper to", w.target, "failed; retrying as", alt)
  w.tried[alt] = true
  w.alt = alt
  local line = table.remove(w.lines, 1)
  send("WHISPER", line, alt)
  -- Outcome: if no bounce for the new name arrives within 3 s, the retry went through.
  C_Timer.After(3, function()
    if w.alt == alt and not w.altBounced then
      if w.giver.guid then knownName[w.giver.guid] = alt end   -- remember only a name that worked
      ns.Log("Whisper retry to " .. alt .. ": no error came back, so it went through.")
    end
    w.suppress = nil
  end)
end)

-- ---------------------------------------------------------------------
-- Noticing buffs
-- ---------------------------------------------------------------------
-- ---------------------------------------------------------------------
-- One person, several names (v0.3)
-- A giver can be seen with a GUID, a full "First Last" name or only a first name, and the
-- source token can change. The cooldown and the "already handled" memory are keyed by ALL
-- the aliases of a person, so the same buff reported again can't slip past them.
-- ---------------------------------------------------------------------
local function aliases(g)
  local out = {}
  if g.guid then out[#out + 1] = "g:" .. g.guid end
  if g.full then out[#out + 1] = "n:" .. g.full:lower() end
  return out
end

-- MarkThanked(g): remember now for every alias of this person.
local function markThanked(g)
  local t = ns.now()
  local group = {}
  for _, a in ipairs(aliases(g)) do
    group[a] = true
    for b in pairs(aliasOwner[a] or {}) do group[b] = true end
  end
  for a in pairs(group) do
    lastThanked[a] = t
    aliasOwner[a] = group
  end
end

-- ThankedAgo(g): seconds since this person was last thanked (a thanks actually SENT), or nil.
local function thankedAgo(g)
  local best
  for _, a in ipairs(aliases(g)) do
    local t = lastThanked[a]
    if t and (not best or t > best) then best = t end
  end
  if best then return ns.now() - best end
end

-- v0.6.2: a thanks that was NOT sent (timed out, Skip, X, Escape) never starts the per-person
-- cooldown. It only sets a short "just dismissed" guard (DISMISS_GUARD seconds), so the very
-- same buff reported again a moment later by the game (an aura refresh, a rescan) can't bring
-- the box straight back. A real new buff after that is offered again.
ns.DISMISS_GUARD = 5
local dismissedAt = {}
local function markDismissed(g)
  local t = ns.now()
  for _, a in ipairs(aliases(g)) do dismissedAt[a] = t end
end
local function dismissedAgo(g)
  local best
  for _, a in ipairs(aliases(g)) do
    local t = dismissedAt[a]
    if t and (not best or t > best) then best = t end
  end
  if best then return ns.now() - best end
end

local function samePerson(a, b)
  if a.guid and b.guid then return a.guid == b.guid end
  if a.full and b.full and a.full:lower() == b.full:lower() then return true end
  -- one of them only has a first name: compare first names
  if a.name and b.name and a.name:lower() == b.name:lower() then
    local aShort = not (a.full and a.full:find("%s"))
    local bShort = not (b.full and b.full:find("%s"))
    return aShort or bShort
  end
  return false
end

-- joinBuffs(list): "A", "A and B", "A, B and C".
local function joinBuffs(list)
  if #list == 1 then return list[1] end
  return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

-- enqueue(g, buffs): this person already has a thanks waiting (prompt on screen or queued, not
-- sent yet): the new buffs join that thanks instead of stacking a second prompt (req 32).
-- v0.6.2: no time limit any more. The queue only holds thanks that are still waiting, and a
-- thanks that timed out or was dismissed has left it.
local function enqueue(g, buffs)
  for _, q in ipairs(queue) do
    if not handled[q] and samePerson(q.giver, g) then
      local added = false
      for _, buff in ipairs(buffs) do
        local seen = false
        for _, have in ipairs(q.buffs) do if have == buff then seen = true end end
        if not seen then table.insert(q.buffs, buff); added = true end
      end
      if added then
        q.dirty = true      -- the prompt re-fills {buff} if no line was sent yet
        if ns.RefreshPrompt then ns.RefreshPrompt() end
      end
      return true
    end
  end
  return false
end

-- thank(g, buffs): one thanks event for one giver; buffs = every buff that giver cast on you in
-- the 2 s window (see collect below). Chooses and sends (or queues) ONE message.
local function thank(g, buffs)
  if not ns.Get("thanks") then return end
  if ns.ThanksOffInGroup() then return auraWhy("group", "in a party or raid, and 'Thank players while in a group' is off.") end
  if ns.Get("offInInstances") and isTrue(try(IsInInstance)) then return end
  local no, why = ns.DoNotThank(g)
  if no then return ns.Log("Not thanking", g.full .. ":", why .. ".") end
  -- Nothing to say? (no set ticked, empty sets, or only lines for the other sex): stay silent.
  local pool = ns.Pool(g)
  if #pool == 0 then
    return ns.Log("No thanks sent to", g.full .. ": the chosen sets have no line for them.")
  end
  if ns.IsQuiet and ns.IsQuiet() then
    return auraWhy("quiet", "Quiet is on.")
  end
  if not ns.InAnyGroup() and enqueue(g, buffs) then return end
  local cd = (ns.Get("cooldown") or 10) * 60
  local ago = thankedAgo(g)
  if ago and ago < cd then
    return ns.Debug("Thanks cooldown for", g.full)
  end
  -- v0.6.2: the cooldown starts only when a thanks is actually SENT (below, or from the prompt).
  local dago = dismissedAgo(g)
  if dago and dago < ns.DISMISS_GUARD then
    return ns.Debug("Thanks for", g.full, "was just dismissed: not offering it again at once.")
  end
  -- v0.6.4 (t347): in a party or raid with "Thank players while in a group" on, thanks go out
  -- only as an automatic whisper: no approval window, no Say or emote. The saved mode and
  -- channel are not changed.
  local groupWhisper = ns.InAnyGroup() and ns.Get("thankInGroups") == true
  local item = { key = g.key, giver = g, buffs = buffs, t = ns.now(), channel = groupWhisper and "WHISPER" or ns.Get("channel") }
  -- Automatic mode: whisper, guild and party go out at once. Say and emote need a click.
  local channel = item.channel
  if groupWhisper then
    if not ns.CanSend("WHISPER", g) then
      return ns.Log("Couldn't whisper the thanks to", g.full .. ": not sent, no cooldown.")
    end
    local i = pickIndex(pool)
    if not i then return end
    lastPick = pool[i].t
    if ns.SendAll("WHISPER", g, ns.Lines(pool[i].t, g, joinBuffs(buffs))) == false then
      return ns.Log("Couldn't send the thanks to", g.full .. ": not sent, no cooldown.")
    end
    markThanked(g)
    ns.Log("Thanked", g.full, "automatically (Whisper, " .. pool[i].set .. ").")
    return
  end
  if ns.Get("thanksMode") == "automatic" and not ns.CHANNEL_NEEDS_CLICK[channel] and ns.CanSend(channel, g) then
    local i = pickIndex(pool)
    if i then
      lastPick = pool[i].t
      if ns.SendAll(channel, g, ns.Lines(pool[i].t, g, joinBuffs(buffs))) == false then
        return ns.Log("Couldn't send the thanks to", g.full .. ": not sent, no cooldown.")
      end
      markThanked(g)                                  -- v0.6.2: sent, so the cooldown starts now
      ns.Log("Thanked", g.full, "automatically (" .. ns.CHANNEL_LABEL[channel] .. ", " .. pool[i].set .. ").")
      if ns.FadeWake then ns.FadeWake("panel") end    -- v0.6.0: the list shows for a moment
      return
    end
  end
  table.insert(queue, item)
  if ns.ShowPrompt then ns.ShowPrompt() end
end

-- ---------------------------------------------------------------------
-- The 2-second wait (v0.4)
-- A person often casts several buffs on you one after another. Merci waits THANKS_WAIT
-- seconds after the FIRST buff from a giver, collects every buff that same giver casts in
-- that window, and then makes ONE thanks (one line chosen, one message sent or one prompt),
-- naming all the buffs ({buff} = "Fortitude and Spirit"). The 10-minute per-person cooldown,
-- the Automatic/Approved modes and the prompt work exactly as before; they just see one event.
-- ---------------------------------------------------------------------
ns.THANKS_WAIT = 2
local waiting = {}     -- waiting[i] = { giver, buffs = { "A", "B" }, dead = false }

local auraWhy

local function collect(g, buff)
  if ns.ThanksOffInGroup() then
    -- nothing is sent, shown, queued or put on the cooldown; one debug note per zone
    return auraWhy("group", "in a party or raid, and 'Thank players while in a group' is off.")
  end
  if ns.IsQuiet and ns.IsQuiet() then
    -- v0.6.4: Quiet stops thanks too, handled like the group-off case
    return auraWhy("quiet", "Quiet is on.")
  end
  ns.Log(g.full, "buffed you with", buff .. ".")
  for _, w in ipairs(waiting) do
    if not w.dead and samePerson(w.giver, g) then
      local seen = false
      for _, b in ipairs(w.buffs) do if b == buff then seen = true end end
      if not seen then table.insert(w.buffs, buff) end
      -- a better name for the same person (full name instead of first name only)
      if not isFull(w.giver.full) and isFull(g.full) then w.giver = g end
      return
    end
  end
  local entry = { giver = g, buffs = { buff }, dead = false }
  table.insert(waiting, entry)
  C_Timer.After(ns.THANKS_WAIT, function()
    for i, w in ipairs(waiting) do if w == entry then table.remove(waiting, i); break end end
    if entry.dead then return end
    local ok, err = pcall(thank, entry.giver, entry.buffs)
    if not ok then ns.Log("Thanks error:", err) end
  end)
end

-- AuraWhy(...): one log line per refused aura. v0.6.4: these "why no thanks" notes are
-- DEBUG-ONLY (the "Debug log" option), and each distinct reason is written at most once per
-- zone or session: a busy dungeon used to write "Blood Pact: lasts under 2 minutes" and
-- "your buffs can't be listed right now" about every minute for the whole run. The reasons
-- that matter to the player (a thanks sent, a cooldown, the ignore list...) are logged
-- normally elsewhere.
local whySeen = {}
-- v0.6.5: "own buff, not thanked: X" (debug only): each name at most once in 10 minutes (v0.6.6: once per session). Drink,
-- Food and weapon effects flicker on and off and used to fill the log.
local ownSeen = {}
-- v0.6.7: a rogue's own crowd control (Sap and the like) can show up in the aura update with the
-- player as its source, so it was logged as "own buff, not thanked: Sap". It is never a buff to
-- thank for: ignored silently, whatever the source says.
ns.SELF_ACTIONS = { ["sap"] = true, ["gouge"] = true, ["blind"] = true, ["cheap shot"] = true, ["kidney shot"] = true }
local function isSelfAction(buff)
  return type(buff) == "string" and ns.SELF_ACTIONS[buff:lower()] == true
end

local function ownNote(buff)
  -- v0.6.6: once per name per session (a reload starts again).
  if ownSeen[buff] then return end
  ownSeen[buff] = true
  ns.Debug("own buff, not thanked:", buff)
end
function ns.OwnNoteReset() wipe(ownSeen) end
function ns.ResetAuraWhy() wipe(whySeen) end
function auraWhy(key, ...)
  if not (ns.Get and ns.Get("debug")) then return end
  if whySeen[key] then return end
  whySeen[key] = true
  ns.Debug("Buff on you not thanked:", ...)
end

-- v0.6.4: in a party or raid, thanks are off unless "Thank players while in a group" is on.
function ns.InAnyGroup()
  return isTrue(try(IsInGroup)) or isTrue(try(IsInRaid))
end
function ns.ThanksOffInGroup()
  return ns.InAnyGroup() and ns.Get("thankInGroups") ~= true
end


-- ---------------------------------------------------------------------
-- v0.6.1: UNIT_AURA under "secret values".
-- Forever hides parts of aura data from addon code (a secret boolean cannot even be tested
-- with `if`: that raised "attempt to perform boolean test on field 'isFullUpdate'" dozens
-- of times an hour in 0.6.0, so some buffs were never looked at). Rules now:
--   * every field of updateInfo / an aura is read through plainBool / plainNum / plainStr /
--     plainTable, never tested or compared raw; type() is the only thing used on a maybe-secret;
--   * when the update itself can't be read, Merci lists the player's buffs again
--     (C_UnitAuras) and looks at the ones whose auraInstanceID it has not seen yet;
--   * when the caster is hidden (sourceUnit nil or secret) it asks for the caster's GUID
--     (C_UnitAuras.GetAuraCasterGUID) and finds the person from the GUID.
-- The combat log is NOT an option: COMBAT_LOG_EVENT_UNFILTERED is restricted for addons on
-- Forever, and registering it raises ADDON_ACTION_BLOCKED, so Merci never registers it.
-- ---------------------------------------------------------------------
local function auraFn(name)
  local api = C_UnitAuras
  local fn = type(api) == "table" and api[name] or nil
  return type(fn) == "function" and fn or nil
end

local known = nil     -- known[auraInstanceID] = true for the player's buffs already seen; nil = no baseline yet

-- readHelpful(): the player's buffs now: set[id] = true, and a list of { id, data }. nil when
-- the game won't say (it raises, or hands back something secret).
local function readHelpful()
  local set, list = {}, {}
  local idsFn, byId = auraFn("GetUnitAuraInstanceIDs"), auraFn("GetAuraDataByAuraInstanceID")
  if idsFn then
    local ok, ids = pcall(idsFn, "player", "HELPFUL")
    ids = ok and ns.plainTable(ids) or nil
    if ids then
      for _, raw in ipairs(ids) do
        local id = plainNum(raw)
        if id then set[id] = true; list[#list + 1] = { id = id, get = byId } end
      end
      return set, list
    end
  end
  local byIndex = auraFn("GetAuraDataByIndex")
  if not byIndex then return nil end
  for i = 1, 80 do
    local ok, a = pcall(byIndex, "player", i, "HELPFUL")
    if not ok then return nil end
    if type(a) == "nil" then break end
    local data = ns.plainTable(a)
    local id = data and plainNum(data.auraInstanceID)
    if id then set[id] = true; list[#list + 1] = { id = id, data = data } end
  end
  return set, list
end

-- PlayerBuffList(): the player's buffs now as a list of { id = auraInstanceID, data or get }
-- (nil when the game won't say). Used by Scan.lua to spot campfire auras (v0.6.2).
function ns.PlayerBuffList()
  local _, list = readHelpful()
  return list
end

-- AuraBaseline(): "these are the buffs on me now"; whatever is added after this is new.
function ns.AuraBaseline() known = (readHelpful()) end

-- casterGuid(aura): the caster's GUID when the game says it (a plain string), else nil.
local function casterGuid(aura)
  local id, fn = plainNum(aura.auraInstanceID), auraFn("GetAuraCasterGUID")
  if not (id and fn) then return nil end
  return plainStr(try(fn, "player", id))
end

local function isOwnGuid(guid) return guid ~= nil and guid == plainStr(try(UnitGUID, "player")) end

local GUID_TOKENS = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
for i = 1, 40 do GUID_TOKENS[#GUID_TOKENS + 1] = "nameplate" .. i end

-- giverFromGuid(guid): the person behind a caster GUID. A unit token that shows the same GUID
-- gives everything (as giverFrom does); failing that the game's own record of the GUID
-- (GetPlayerInfoByGUID) gives name, class, race and sex.
local function giverFromGuid(guid)
  guid = plainStr(guid)
  if not guid or isOwnGuid(guid) then return nil end
  for _, tok in ipairs(GUID_TOKENS) do
    if plainStr(try(UnitGUID, tok)) == guid then
      local g = giverFrom(tok)
      if g then return g end
    end
  end
  if not guid:find("^Player%-") then return nil end
  local _, cls, _, raceEn, sexN = try(GetPlayerInfoByGUID, guid)
  local full = ns.GuidFull(guid)
  if not full then return nil end
  local fac = plainStr((try(UnitFactionGroup, "player")))
  return { guid = guid, key = guid, full = full, name = full:match("^(%S+)") or full, class = plainStr(cls),
    sex = SEX[plainNum(sexN) or 1], race = ns.RaceWord(plainStr(raceEn)), faction = fac and fac:lower() or nil }
end

-- processAura(raw): one new buff on the player: who cast it, is it worth a thanks.
local function processAura(raw)
  local aura = ns.plainTable(raw)
  if not aura then
    return auraWhy("secretaura", "a buff whose details the game hides from addons right now (secret).")
  end
  if plainBool(aura.isHelpful) == false then return end
  -- v0.4.1: NO test on isFromPlayerOrPlayerPet. That flag means "applied by ANY player or
  -- a player's pet" (documented), and world buffs carry it false with no source, but we
  -- no longer depend on it: what decides is the source (a player who is not you).
  local src = plainStr(aura.sourceUnit)
  local dur = plainNum(aura.duration)
  local id = plainNum(aura.spellId)
  local buff = plainStr(aura.name) or (id and plainStr(try(C_Spell.GetSpellName, id))) or "a buff"
  if isSelfAction(buff) then return end
  -- v0.6.4: world and rest effects (Resting, Well-Rested, Camp Benefits, Welcoming Campfire,
  -- Campfire Nearby...) are not a buff from anyone: never thanked, and logged only with Debug
  -- log on. Checked before the "own" test, because the game puts them on you as yours.
  if ns.IsWorldEffect(id, buff) then
    return auraWhy("world" .. buff, buff .. ": a world or rest effect, not a buff from a player.")
  end
  -- v0.6.1: your own buffs (Inner Fire, Well-Rested, Camp Benefits...) and your pet's are not
  -- "somebody else's": no thanks and no log noise (debug only).
  if src == "player" or src == "pet" or src == "vehicle" then
    return ownNote(buff)
  end
  local guid
  if not src then
    guid = casterGuid(aura)
    if isOwnGuid(guid) then return ownNote(buff) end
    if not guid then
      local hidden = ns.issecret(aura.sourceUnit)
      return auraWhy("nosrc" .. buff, buff .. (hidden and ": the game hides who cast it (secret)."
        or ": no source (a world buff, or the game didn't say who cast it)."))
    end
  end
  -- v0.6.4: a short effect is logged only with Debug log on (it used to be a normal log line).
  if dur and dur < 120 then
    return auraWhy("short" .. buff, buff .. ": lasts under 2 minutes (a short effect, not a buff to thank for).")
  end
  -- dur nil / unknown (secret): still thank; the caster decides.
  local g = src and giverFrom(src) or nil
  if not g then
    guid = guid or casterGuid(aura)
    if isOwnGuid(guid) then return ownNote(buff) end
    if guid then g = giverFromGuid(guid) end
  end
  if g then
    collect(g, buff)
  elseif guid and not guid:find("^Player%-") then
    -- v0.6.4: the giver is an NPC or an object (Creature-, Vehicle-, GameObject-...): a world
    -- effect, not a player buff. Debug-only, once per zone.
    auraWhy("world" .. buff, buff .. ": a world or NPC effect, not a buff from a player.")
  else
    auraWhy("giver" .. buff, buff .. ": the giver (" .. (src or "by GUID") .. ") could not be read as another player.")
  end
end

local function safeProcess(raw)
  local ok, err = pcall(processAura, raw)
  if not ok then ns.Debug("error reading a buff:", err) end
end

-- rescan(why): the update was unreadable: list the buffs now and look at the new ones.
local function rescan(why)
  local set, list = readHelpful()
  if not set then
    return auraWhy("noscan", "your buffs can't be listed right now (hidden by the game, usually in combat).")
  end
  local old = known
  known = set
  if not old then return end                      -- first look: it is the baseline
  for _, e in ipairs(list) do
    if not old[e.id] then
      local data = e.data
      if data == nil and e.get then
        local ok, d = pcall(e.get, "player", e.id)
        if ok then data = d end
      end
      ns.Debug("new buff found by a rescan (" .. why .. ")")
      -- A listing can run long after the buffs were put on (the baseline was missed): when the
      -- game says when this one started and that was a while ago, it is not a fresh buff.
      local a = ns.plainTable(data)
      local dur, exp = a and plainNum(a.duration), a and plainNum(a.expirationTime)
      if dur and exp and dur > 0 and exp > 0 and ns.now() - (exp - dur) > 15 then
        ns.Debug("not thanked: that buff is older than 15 s")
      else
        safeProcess(data)
      end
    end
  end
end

ns.On("PLAYER_ENTERING_WORLD", function()
  quietUntil = ns.now() + 5
  ns.AuraBaseline()
end)

ns.On("UNIT_AURA", function(_, unit, info)
  if plainStr(unit) ~= "player" then return end
  local t = ns.now()
  local tbl = ns.plainTable(info)
  if tbl and plainBool(tbl.isFullUpdate) == true then
    -- A full refresh after login / zoning: old buffs, not new ones (the 5 s login quiet
    -- covers this too). Not logged (v0.6.7): it used to fill the debug log.
    ns.AuraBaseline()
    return
  end
  if t < quietUntil then
    ns.AuraBaseline()
    return auraWhy("login", "ignored: within 5 s of login or a zone change.")
  end
  local added = tbl and ns.plainTable(tbl.addedAuras)
  local removed = tbl and ns.plainTable(tbl.removedAuraInstanceIDs)
  if removed and known then
    for _, raw in ipairs(removed) do local id = plainNum(raw); if id then known[id] = nil end end
  end
  if not added then
    -- addedAuras really absent: nothing new. Anything else (the whole update secret, or the
    -- list itself secret): look at the player's buffs again.
    if tbl and type(tbl.addedAuras) == "nil" then return end
    return rescan("update unreadable")
  end
  local needScan = false
  for _, raw in ipairs(added) do
    local aura = ns.plainTable(raw)
    local id = aura and plainNum(aura.auraInstanceID)
    if aura then
      safeProcess(aura)
      if id and known then known[id] = true else needScan = needScan or id == nil end
    else
      needScan = true
    end
  end
  if needScan or not known then
    -- an aura we couldn't number (or no baseline yet): the buff list is the ground truth
    if known then rescan("aura unreadable") else ns.AuraBaseline() end
  end
end)

-- ---------------------------------------------------------------------
-- The prompt
-- ---------------------------------------------------------------------
local P = {}   -- the prompt's parts and state: item, list, index, lines, lineAt

local function current() return queue[1] end

local function buffText(item) return joinBuffs(item.buffs) end

-- choose(item): (re)build the template list for the item's channel and pick one.
local function choose(item, step)
  local keep = step and P.index and P.list and P.list[P.index]
  P.list = ns.Pool(item.giver)
  if step and keep and #P.list > 0 then
    -- arrows: step from where we were (find the same template again; the pool may have changed)
    local at = 1
    for i, e in ipairs(P.list) do if e.t == keep.t then at = i end end
    P.index = ((at - 1 + step) % #P.list) + 1
  else
    P.index = pickIndex(P.list)
  end
  local e = P.index and P.list[P.index]
  P.lines = e and ns.Lines(e.t, item.giver, buffText(item)) or {}
  if item.preview and #P.lines == 0 then
    P.lines = { "This is how a thanks looks. Nothing is sent from a preview." }
  end
  P.lineAt = 1
end

local AUTO_ROW = 26     -- extra height for the "Always send automatically" row

local function build()
  if prompt then return end
  local f = CreateFrame("Frame", "MerciThanks", UIParent, "SecureHandlerStateTemplate,BackdropTemplate")
  -- v0.6.2: taller by AUTO_ROW, for the "Always send automatically" button under the arrows.
  f:SetSize(340, 168 + AUTO_ROW)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  local inner = CreateFrame("Frame", "MerciThanksInner", f, "BackdropTemplate")
  inner:SetAllPoints(f)
  inner:EnableMouse(true)
  P.inner = inner
  ns.LookSkin("thanks", inner, { window = true })   -- v0.6.2: background / border from the Look page
  P.title = ns.Text(inner, "head", "LEFT")
  P.title:SetPoint("TOPLEFT", 12, -10)
  P.title:SetPoint("RIGHT", f, "RIGHT", -34, 0)
  P.title:SetWordWrap(false)
  ns.LookText("thanks", P.title, "head")
  P.sub = ns.Text(inner, "small", "LEFT")
  P.sub:SetPoint("TOPLEFT", 12, -28)
  P.sub:SetPoint("RIGHT", f, "RIGHT", -12, 0)
  ns.LookText("thanks", P.sub, "small")
  local close = ns.Close(inner, function() ns.SkipPrompt() end)
  close:SetPoint("TOPRIGHT", -6, -6)
  P.preview = ns.Text(inner, "body", "LEFT")
  P.preview:SetPoint("TOPLEFT", 12, -48)
  P.preview:SetPoint("RIGHT", f, "RIGHT", -12, 0)
  P.preview:SetHeight(64)
  P.preview:SetJustifyV("TOP")
  P.preview:SetWordWrap(true)
  ns.LookText("thanks", P.preview, "body")

  local prev = ns.Button(inner, "<", 20); prev:SetWidth(24)
  prev:SetPoint("BOTTOMLEFT", 12, 40 + AUTO_ROW)
  local nxt = ns.Button(inner, ">", 20); nxt:SetWidth(24)
  nxt:SetPoint("LEFT", prev, "RIGHT", 4, 0)
  prev:SetScript("OnClick", function() local it = current(); if it then choose(it, -1); ns.RefreshPrompt() end end)
  nxt:SetScript("OnClick", function() local it = current(); if it then choose(it, 1); ns.RefreshPrompt() end end)
  P.count = ns.Text(inner, "small", "LEFT")
  P.count:SetPoint("LEFT", nxt, "RIGHT", 6, 0)
  ns.LookText("thanks", P.count, "small")

  -- Channel for this prompt: click to step through them.
  P.chan = ns.Button(inner, "Whisper", 20); P.chan:SetWidth(80)
  P.chan:SetPoint("BOTTOMRIGHT", -12, 40 + AUTO_ROW)
  P.count:SetPoint("RIGHT", P.chan, "LEFT", -6, 0)   -- the set name may be long: stop before the channel button
  P.count:SetWordWrap(false)
  P.chan:SetScript("OnClick", function()
    local it = current(); if not it then return end
    local i = 1
    for k, c in ipairs(ns.CHANNELS) do if c == it.channel then i = k end end
    it.channel = ns.CHANNELS[(i % #ns.CHANNELS) + 1]
    choose(it); ns.RefreshPrompt()
  end)

  P.send = ns.Button(inner, "Send Thanks", 24); P.send:SetWidth(120)
  P.send:SetPoint("BOTTOMLEFT", 12, 10 + AUTO_ROW)
  P.send:SetScript("OnClick", function() ns.SendFromPrompt() end)
  -- The window's own pieces live in an insecure child. The window itself is a secure state
  -- driver frame: a visibility driver that says "; show" re-shows it whenever its state is
  -- re-checked out of combat, so Merci never hides the window itself any more. It hides and
  -- shows the CHILD. (Even if some driver shows the window, an empty window is invisible.)

  -- Buff Back: a secure button with the same by-name macro as the list rows.
  local bb = CreateFrame("Button", "MerciBuffBack", inner, "SecureActionButtonTemplate,BackdropTemplate")
  bb:SetSize(110, 24)
  bb:SetPoint("LEFT", P.send, "RIGHT", 8, 0)
  bb:RegisterForClicks("LeftButtonUp")   -- v0.4.5: left only, like the list rows
  bb:SetAttribute("useOnKeyDown", false)
  ns.Skin(bb, {})
  bb.label = ns.Text(bb, "body", "CENTER")
  bb.label:SetPoint("CENTER")
  bb.label:SetText("Buff Back")
  ns.LookText("thanks", bb.label, "body")
  bb:SetScript("PreClick", function(self)
    pcall(function()
      local it, b = current(), ns.CurrentBuff()
      if InCombatLockdown() or not (it and b) or it.preview then return end
      ns.ArmMacro(self, it.giver.full, b.name)
      ns.pending = { key = it.giver.key, guid = it.giver.guid, full = it.giver.full, name = it.giver.name, t = ns.now(), spell = b.name }
      if ns.WatchResult then ns.WatchResult(ns.pending) end
    end)
  end)
  bb:SetScript("PostClick", function()
    local it = current()
    if it and it.preview then return end
    ns.Log("Buff Back on", (it and it.giver.full) or "?")
  end)
  P.buffBack = bb

  local skip = ns.Button(inner, "Skip", 24); skip:SetWidth(60)
  skip:SetPoint("BOTTOMRIGHT", -12, 10 + AUTO_ROW)
  skip:SetScript("OnClick", function() ns.SkipPrompt() end)

  -- v0.6.2: "Always send automatically": sends this thanks like Send Thanks, and switches
  -- thanks to automatic so later thanks go out without the approval box.
  local auto = ns.Button(inner, "Always send automatically", 20); auto:SetWidth(170)
  auto:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
  auto:SetScript("OnClick", function() ns.AlwaysAutoFromPrompt() end)
  P.autoBtn = auto
  ns.LookText("thanks", auto.text or auto.label or (auto.GetFontString and auto:GetFontString()), "small")

  local placed = false
  if ns.me and ns.me.RegisterMover then
    placed = ns.try(ns.me.RegisterMover, f, "thanks", "Merci: thanks prompt",
      { "CENTER", UIParent, "CENTER", 0, 200 }, { page = "Merci.look" }) == true
  end
  ns.moverPlaced.thanks = placed
  if not placed then
    local p = ns.db().pos.thanks
    if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", 0, 200) end
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
      self:StopMovingOrSizing()
      local a, _, b, x, y = self:GetPoint(1)
      ns.db().pos.thanks = { a, b, x, y }
    end)
  end
  -- v0.6.4: a plain left-drag on the title area or the border moves the thanks window, also
  -- when Daylight UI's mover owns it. The drop is saved where the mover saves.
  local function startDrag(w)
    if InCombatLockdown() then return end
    w:SetMovable(true)
    w:StartMoving()
    w.dragging = true
  end
  local function stopDrag(w)
    if not w.dragging then return end
    w.dragging = nil
    w:StopMovingOrSizing()
    if ns.moverPlaced.thanks and ns.me and ns.me.SaveMover and ns.try(ns.me.SaveMover, "thanks") ~= false then
      ns.db().pos.thanks = nil
      return
    end
    local a, _, b, x, y = w:GetPoint(1)
    if a then ns.db().pos.thanks = { a, b, x, y } end
  end
  local titleBar = CreateFrame("Frame", nil, inner)
  titleBar:SetPoint("TOPLEFT", inner, "TOPLEFT", 0, 0)
  titleBar:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -30, 0)
  titleBar:SetHeight(26)
  titleBar:EnableMouse(true)
  titleBar:RegisterForDrag("LeftButton")
  titleBar:SetScript("OnDragStart", function() startDrag(f) end)
  titleBar:SetScript("OnDragStop", function() stopDrag(f) end)
  P.thanksTitleBar = titleBar
  P.dragHandles = ns.DragHandles(inner, { start = function() startDrag(f) end, stop = function() stopDrag(f) end })

  -- The game hides it in combat (it holds a secure button). v0.3: NO trailing "; show".
  -- With "; show" the driver showed the window again whenever its state was re-checked out of
  -- combat, so a prompt that Merci had just hidden (after Send, or the X) popped back up.
  -- Coming back after combat is done by PLAYER_REGEN_ENABLED below, only if someone waits.
  if RegisterStateDriver then pcall(RegisterStateDriver, f, "visibility", "[combat] hide") end
  -- Escape closes it and dismisses the giver, like the X. The keyboard is only captured while
  -- the prompt is shown, so Escape works normally the rest of the time.
  if f.EnableKeyboard then f:EnableKeyboard(false) end
  f:SetScript("OnKeyDown", function(self, key)
    if key == "ESCAPE" then
      if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, false) end
      ns.SkipPrompt()
    elseif self.SetPropagateKeyboardInput then
      pcall(self.SetPropagateKeyboardInput, self, true)
    end
  end)
  f:Show()          -- the outer window stays up (invisible); the child holds everything
  inner:Hide()
  prompt = f
  if ns.ApplyLook then pcall(ns.ApplyLook, "thanks", false, true) end   -- v0.6.2: fonts, scale, background
end

-- ShowInner / HideInner: the visible part of the prompt.
local function showInner()
  if not P.inner then return end
  -- v0.6.3: a thanks appearing is "something changed" for the thanks window's fade
  if ns.FadeWake and not P.inner:IsShown() then ns.FadeWake("thanks", ns.WAKE_SECONDS + 1) end
  P.inner:Show()
  if prompt.EnableKeyboard then prompt:EnableKeyboard(true) end
end
local function hideInner()
  if not P.inner then return end
  P.inner:Hide()
  if prompt and prompt.EnableKeyboard then prompt:EnableKeyboard(false) end
end
ns.PromptShown = function() return P.inner ~= nil and P.inner:IsShown() end
ns.PromptFrame = function() return prompt end   -- v0.6.0: for the fade (Fade.lua)

function ns.RefreshPrompt()
  if not prompt or InCombatLockdown() then return end
  local it = current()
  if not it then hideInner(); return end
  local g = it.giver
  P.title:SetText(g.full .. " buffed you")
  P.title:SetTextColor(ns.NameColor("thanks", g.class))
  local more = #queue > 1 and ("   (+" .. (#queue - 1) .. " more)") or ""
  P.sub:SetText(buffText(it) .. (g.level and ("  ·  level " .. g.level) or "") .. more)
  if not P.lines or P.item ~= it then
    P.item = it; choose(it)
    if ns.FadeWake then ns.FadeWake("thanks", ns.WAKE_SECONDS + 1) end   -- the next thanks in the box

  elseif it.dirty and P.lineAt == 1 and P.index and P.list[P.index] then
    P.lines = ns.Lines(P.list[P.index].t, g, buffText(it))   -- same template, more buffs
  end
  it.dirty = nil
  if #P.lines == 0 then
    P.preview:SetText("No line fits (check the chosen sets in the thanks options).")
  else
    -- The lines are already chat-safe ("|" escaped as "||"), and a font string shows
    -- "||" as one "|", so they display exactly as chat will. Sent lines are greyed.
    local shown = {}
    for i, l in ipairs(P.lines) do
      shown[i] = (i < P.lineAt) and ("|cff808080" .. l .. "|r") or l
    end
    P.preview:SetText(table.concat(shown, "\n"))
  end
  local cur = P.index and P.list[P.index]
  P.count:SetText(cur and (P.index .. "/" .. #P.list .. "  ·  " .. cur.set) or "0/0")
  ns.SetButtonText(P.chan, ns.CHANNEL_LABEL[it.channel])
  local ok, why = ns.CanSend(it.channel, g)
  local label = "Send Thanks"
  if #P.lines > 1 and ns.CHANNEL_NEEDS_CLICK[it.channel] then label = "Send " .. P.lineAt .. "/" .. #P.lines end
  ns.SetButtonText(P.send, ok and label or why)
  P.send:SetAlpha(ok and #P.lines > 0 and 1 or 0.5)
  local b = ns.CurrentBuff()
  if b and g.full and not it.preview then
    ns.ArmMacro(P.buffBack, g.full, b.name)
    P.buffBack.label:SetText("Buff Back")
    P.buffBack:SetAlpha(1)
  else
    ns.ArmMacro(P.buffBack, nil, nil)
    P.buffBack:SetAlpha(0.35)
  end
  showInner()
  -- v0.6.0: the shown thanks starts its own Timeout countdown (once, the first time it shows)
  if ns.TimeoutStart then ns.TimeoutStart(it) end
end

-- PreviewPrompt(): the Look page's Preview button. A sample thanks goes into the box (never
-- sent, no cooldown, no Buff Back macro). It waits behind real thanks: those come first.
function ns.PreviewPrompt()
  if InCombatLockdown() then ns.Print("can't preview in combat."); return false end
  if #queue > 0 then
    if queue[1].preview then ns.RefreshPrompt(); return true end
    ns.Print("a real thanks is waiting in the box; answer it first.")
    return false
  end
  local g = {}
  for k, v in pairs(ns.SAMPLE_GIVER) do g[k] = v end
  g.name, g.full = "Sample", "Sample Player"
  local b = ns.CurrentBuff()
  table.insert(queue, { key = "preview", giver = g, buffs = { b and b.name or "Arcane Intellect" }, t = ns.now(),
    channel = ns.Get("channel"), preview = true })
  if ns.FadeWake then ns.FadeWake("thanks", 9) end       -- the sample is seen, even if its fade would hide it
  ns.ShowPrompt()
  return true
end

function ns.ShowPrompt()
  build()
  -- v0.6.0: out of combat the outer window is always up (it is invisible by itself; the
  -- inside holds the box). The combat driver hides it in a fight; if a fight is missed, or
  -- something else hid it, a new thanks brings it back.
  if not InCombatLockdown() and prompt.IsShown and not prompt:IsShown() then prompt:Show() end
  if ns.ApplyPromptOpacity then ns.ApplyPromptOpacity() end   -- v0.6.0: the prompt's Opacity
  ns.RefreshPrompt()
end

-- ---------------------------------------------------------------------
-- Timeout (v0.6.0, the "1.1" thanks prompt timeout)
-- The Thanks page has a "Timeout (seconds)" slider, 0 to 15, default 10. 0 = never.
-- Each thanks waiting in the approval box has its own countdown, which starts the first
-- time that thanks is shown in the box (the queue may hold several; only the first is shown).
-- When it runs out without a click, that thanks leaves the queue unsent, and the next one,
-- if any, gets its own full countdown. When the last one goes, the box hides.
-- It applies to every thanks in the box: Approved mode, and Say/emote thanks, which always
-- need a click. A click (arrows, channel, Send) does not restart it.
-- Pauses: while the box is hidden in combat, and while the mouse is over the box. It resumes
-- where it stopped.
-- Timed out = dismissed, NOT sent (v0.6.2): the person is not counted as thanked, so no
-- cooldown starts and their next buff is offered again. Only a short guard (DISMISS_GUARD)
-- keeps the very same buff, reported twice by the game, from bringing the box straight back.
-- ---------------------------------------------------------------------
local TIMER_STEP = 0.25
local timer

-- PromptVisible(): the box is on screen (its outer window shown, its inside shown, not combat).
local function promptVisible()
  if not prompt or InCombatLockdown() then return false end
  if P.inner == nil then return false end
  if P.inner.IsVisible then return isTrue(try(P.inner.IsVisible, P.inner)) end   -- false when the outer window is hidden too
  return P.inner:IsShown() and (not prompt.IsShown or prompt:IsShown())
end

-- PromptHovered(): the mouse is over the box.
local function promptHovered()
  if not P.inner then return false end
  if P.inner.IsMouseOver then return isTrue(try(P.inner.IsMouseOver, P.inner)) end
  if MouseIsOver then return isTrue(try(MouseIsOver, P.inner)) end
  return false
end
ns.PromptHovered = promptHovered

function ns.PromptTimeout()
  local v = tonumber(ns.Get("promptTimeout")) or 10
  return math.max(0, math.min(15, v))
end

function ns.TimeoutStart(it)
  if it.left == nil then it.left = ns.PromptTimeout() end
  if not timer and ns.PromptTimeout() > 0 then
    timer = C_Timer.NewTicker(TIMER_STEP, function() ns.TimeoutTick(TIMER_STEP) end)
  end
end

function stopTimer()
  if timer then timer:Cancel(); timer = nil end
end

-- TimeoutTick(dt): one step of the shown thanks' countdown.
function ns.TimeoutTick(dt)
  local it = current()
  local limit = ns.PromptTimeout()
  if not it or limit <= 0 then stopTimer(); return end
  if it.left == nil then it.left = limit end
  if not promptVisible() or promptHovered() then return end     -- paused
  it.left = it.left - dt
  if it.left <= 0 then
    ns.Log("Thanks for", it.giver.full, "timed out after", limit, "s: not sent.")
    ns.SkipPrompt()                                           -- like Skip: dismissed; the next one starts its own full countdown
  end
end
-- TimeoutChanged(): the slider moved. The shown thanks starts over with the new value (and
-- so does every thanks not shown yet); 0 stops the countdown.
function ns.TimeoutChanged()
  local limit = ns.PromptTimeout()
  for _, q in ipairs(queue) do q.left = limit end
  local it = current()
  if it and limit > 0 then ns.TimeoutStart(it) else stopTimer() end
end

-- For the tests: how long the shown thanks has left (nil = not started).
ns.TimeoutLeft = function() local it = current(); return it and it.left end

-- finishItem(it, sent): this giver's thanks is over. It leaves the queue and is marked handled.
-- sent = true (a line went out): the cooldown starts now. Otherwise (X / Skip / Escape /
-- timeout) no cooldown starts, only the short DISMISS_GUARD (v0.6.2).
local function finishItem(it, sent)
  for i, q in ipairs(queue) do if q == it then table.remove(queue, i); break end end
  handled[it] = true
  if sent or it.sent then markThanked(it.giver) else markDismissed(it.giver) end
  if P.item == it then P.item, P.lines = nil, nil end
end
-- v0.6.4: in a party or raid the approval window never shows. Thanks that were waiting in it
-- when you joined the group are dropped unsent, with no cooldown, and are not kept to be
-- offered after you leave the group.
function ns.DropGroupPrompts()
  if not ns.InAnyGroup() or #queue == 0 then return end
  for i = #queue, 1, -1 do
    local it = queue[i]
    handled[it] = true
    table.remove(queue, i)
  end
  P.item, P.lines = nil, nil
  hideInner()
  ns.Debug("in a party or raid: waiting thanks dropped, no approval window")
end
ns.On("GROUP_ROSTER_UPDATE", function() ns.DropGroupPrompts() end)
ns.On("PLAYER_ENTERING_WORLD", function() ns.DropGroupPrompts() end)

local function dropHandled()
  for i = #queue, 1, -1 do if handled[queue[i]] then table.remove(queue, i) end end
end

local function nextItem(sent)
  local it = current()
  if it then finishItem(it, sent) end
  dropHandled()
  P.item, P.lines = nil, nil
  ns.RefreshPrompt()
end

function ns.SkipPrompt()
  local it = current()
  if it then ns.Debug("Skipped thanks for", it.giver.full) end
  nextItem()
end

-- SuspendThanks / ResumeThanks: Quiet suspends prompts. Waiting givers are dropped when
-- quiet starts (they are not shown later), and nothing new is queued while quiet.
function ns.SuspendThanks()
  for _, w in ipairs(waiting) do w.dead = true end   -- givers still inside their 2 s wait
  wipe(waiting)
  for _, q in ipairs(queue) do handled[q] = true end
  wipe(queue)
  P.item, P.lines = nil, nil
  hideInner()
end
function ns.ResumeThanks() end

-- SendFromPrompt(): the Send Thanks click. Whisper, guild and party send all lines
-- (1.5 s apart). Say and emote send one line per click ("Send 2/4"), because the game
-- needs a hardware click for each of those outdoors (to be verified on Forever).
function ns.SendFromPrompt()
  local it = current()
  if not it or #P.lines == 0 then return end
  if it.preview then                       -- v0.6.2: a sample never sends anything
    ns.Debug("Preview thanks closed: nothing sent.")
    return nextItem(false)
  end
  local ok, why = ns.CanSend(it.channel, it.giver)
  if not ok then return ns.Print("can't send:", why) end
  if P.index then lastPick = P.list[P.index].t end
  if ns.CHANNEL_NEEDS_CLICK[it.channel] then
    if ns.SendLine(it.channel, it.giver, P.lines[P.lineAt]) ~= false then
      it.sent = true; markThanked(it.giver)       -- v0.6.2: a line went out: the cooldown starts
    end
    P.lineAt = P.lineAt + 1
    if P.lineAt <= #P.lines then return ns.RefreshPrompt() end
  else
    if ns.SendAll(it.channel, it.giver, P.lines) == false then
      return ns.Print("couldn't send the thanks. It stays in the box; Skip drops it.")
    end
    markThanked(it.giver)
  end
  ns.Log("Thanked", it.giver.full, "(" .. ns.CHANNEL_LABEL[it.channel] .. ").")
  nextItem(true)
end

ns.On("PLAYER_REGEN_ENABLED", function()
  C_Timer.After(0.3, function()
    if prompt and not InCombatLockdown() then prompt:Show() end   -- the driver hid the outer window in combat
    dropHandled()
    if #queue > 0 then ns.ShowPrompt() end
  end)
end)

-- For the template editor's preview: a sample giver.
ns.SAMPLE_GIVER = { name = "Aelia", full = "Aelia Brightwater", class = "PRIEST", level = 42, sex = "female",
  race = "human", faction = "alliance" }

-- ---------------------------------------------------------------------
-- v0.6.2: "Always send automatically" on the approval box.
-- Sends the thanks that waits in the box, as the Send Thanks click does, and switches
-- thanks to automatic, so later thanks go out without the box.
-- ---------------------------------------------------------------------
function ns.AlwaysAutoFromPrompt()
  local it = current()
  if not it then return end
  if it.preview then
    ns.Debug("Preview thanks: 'Always send automatically' does nothing in a sample.")
    return
  end
  local sentBefore = it.sent == true
  ns.SendFromPrompt()
  -- Say and emote outdoors need one click per line: the thanks may still wait in the box.
  if not sentBefore and it.sent ~= true and current() == it then
    ns.Print("the thanks wasn't sent, so approval stays on.")
    return
  end
  ns.Set("thanksMode", "automatic")
  local back = " To get the approval box back, set 'Mode' to 'Approved (I click Send)' on the Thanks page in the options (/merci options)."
  if ns.CHANNEL_NEEDS_CLICK[ns.Get("channel")] then
    -- v0.6.7: Say and emote outdoors need one click per line, so "sent automatically" would mislead.
    ns.Print("thanks approval is off: later whisper, guild and party thanks go out automatically, but your thanks channel is "
      .. (ns.CHANNEL_LABEL[ns.Get("channel")] or ns.Get("channel"))
      .. ", and Say and emote thanks still need a click for each line outdoors. Switch the thanks channel to Whisper to make them fully hands-free." .. back)
  else
    ns.Print("thanks approval is off: later thanks are sent automatically." .. back)
  end
  ns.Log("Always send automatically: thanks mode set to automatic.")
end

-- v0.6.4: a zone change starts the "why no thanks" notes again (once per zone or session).
ns.On("ZONE_CHANGED_NEW_AREA", function() ns.ResetAuraWhy() end)
