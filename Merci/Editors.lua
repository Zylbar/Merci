-- Merci, Editors.lua: the two list editors of the options panel.
--   * the mood sets editor: tick which sets thanks come from, make / rename / delete your own
--     sets, and add / edit / delete the lines of a set (up to 30 lines per set, each up to 4
--     text lines of 200 characters, a gender tag, "join lines", and a character counter that
--     warns when the filled-in text could pass 255). The locked set is shown read-only.
--   * the do-not-thank names editor
-- Both are plain frames, so they work inside a Daylight UI "custom" options row and
-- inside the Blizzard Settings fallback page alike.
local _, ns = ...
if ns.off then return end

local BLOCK_H = 132        -- one template block: text box (4 lines) + controls + counter + "Only for:" (v0.6.0)
local HEAD_H, FOOT_H = 34, 64
local SEX_LABEL = { any = "Any", female = "Female", male = "Male" }
local SEX_NEXT = { any = "female", female = "male", male = "any" }

-- RelayoutOptions(): ask whoever shows the options to measure the rows again (a list grew).
function ns.RelayoutOptions()
  if ns.API and ns.API.RefreshOptions and ns.moduleReady then pcall(ns.API.RefreshOptions) end
  if ns.FallbackRelayout then ns.FallbackRelayout() end
end

-- limitText(text): what may stay in a template box while typing. Control characters
-- go (a newline stays: it splits lines), at most 4 lines, at most 200 characters each.
local function limitText(text)
  text = text:gsub("\r\n", "\n"):gsub("[%z\1-\9\11-\31\127]", "")
  local lines = {}
  for raw in (text .. "\n"):gmatch("(.-)\n") do
    local line = raw
    if #lines < ns.MAX_LINES then
      if ns.ulen(line) > ns.MAX_TEMPLATE_LEN then line = ns.usub(line, ns.MAX_TEMPLATE_LEN) end
      lines[#lines + 1] = line
    end
  end
  return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------------
-- The mood sets editor (v0.2; per-set expand / collapse in v0.4)
--
--   one row per set: a checkbox (draw thanks from it), a "+" / "-" button (expand or collapse
--   THIS set's lines; everything starts collapsed), its name, a lock + "by Zylbar" credit
--   where there is one, and how many lines it has.
--   An expanded set shows its lines right under its name: each with a 4-line text box, a
--   For: tag, Lines: separate/joined, Delete and a character counter, then Add line and
--   (built-in sets) Restore defaults. The LOCKED set shows its lines as plain read-only text
--   with no controls at all (no add, edit, delete, restore or copy).
--   below the sets: New set, and Rename / Delete for the own set opened last, and the preview.
-- ---------------------------------------------------------------------
local LOCK_ICON = "|TInterface\\Buttons\\LockButton-Locked-Up:14:14|t"
local SET_H, WARN_H = 26, 30

-- A small checkbox made from textures, so it looks the same with or without Daylight UI.
local function makeCheck(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(18, 18)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.bg:SetColorTexture(1, 1, 1, 0.14)
  b.mark = b:CreateTexture(nil, "OVERLAY")
  b.mark:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  b.mark:SetPoint("CENTER")
  b.mark:SetSize(16, 16)
  b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
  function b.SetOn(on) b.mark:SetShown(on and true or false) end
  return b
end

function ns.BuildSetsEditor(parent)
  local ed = CreateFrame("Frame", nil, parent)
  ed:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
  ed:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
  ed.blocks, ed.setRows = {}, {}
  -- v0.4: every set has its own expand / collapse button. ed.expanded[setId] = true shows
  -- that set's lines under its name. Everything starts COLLAPSED.
  ed.expanded = {}
  ed.cur = nil              -- the set the New / Rename / Delete strip acts on (last one opened)
  ed.focusSet, ed.focusIdx = nil, 1   -- the line the preview shows
  ed.total = 400
  ns.setsEditor = ed        -- the share window redraws it after an import

  -- The set the strip (rename / delete) works on.
  local function curSet()
    return ed.cur and ns.GetSet(ed.cur) or nil
  end
  local function linesOf(setId)
    local set = setId and ns.GetSet(setId)
    return set and ns.SetLines(set) or {}
  end

  -- rowFor(setId): the row object of a set (used by the tests and the handlers).
  function ed.rowFor(setId)
    for _, r in ipairs(ed.setRows) do if r.setId == setId then return r end end
  end

  -- ---- the rows of sets ----
  local function makeSetRow(i)
    local r = CreateFrame("Frame", nil, ed)
    r:SetHeight(SET_H)
    r.check = makeCheck(r, function()
      local set = ns.GetSet(r.setId); if not set then return end
      -- v0.4.8: turning Vulgar ON needs its own confirmation dialog.
      if ns.IsVulgar(set) and not ns.SetSelected(set) then
        ns.AskVulgar(function() ed.Update() end)
        ed.Update()
        return
      end
      ns.SelectSet(set, not ns.SetSelected(set))
      ed.Update()
    end)
    r.check:SetPoint("TOPLEFT", 2, -4)
    -- The expand / collapse button sits right next to the set's name: "+" opens, "-" closes.
    r.btn = ns.Button(r, "+", 20); r.btn:SetWidth(24)
    r.btn:SetPoint("LEFT", r.check, "RIGHT", 6, 0)
    r.btn:SetScript("OnClick", function()
      local id = r.setId; if not id then return end
      ed.expanded[id] = not ed.expanded[id]
      if ed.expanded[id] then ed.cur = id; ed.focusSet, ed.focusIdx = id, 1 end
      ed.Update(); ns.RelayoutOptions()
    end)
    r.name = ns.Text(r, "body", "LEFT")
    r.name:SetPoint("LEFT", r.btn, "RIGHT", 8, 0)
    r.name:SetWordWrap(false)
    r.count = ns.Text(r, "small", "RIGHT")
    r.count:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r.count:SetPoint("TOP", r, "TOP", 0, -8)
    r.name:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
    r.warn = ns.Text(r, "small", "LEFT")
    r.warn:SetPoint("TOPLEFT", r.check, "BOTTOMLEFT", 26, -2)
    r.warn:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r.warn:SetWordWrap(true)
    r.warn:SetJustifyV("TOP")
    -- The set's own line heading, and its Add line / Restore defaults buttons (made here, shown
    -- only while the set is expanded; the locked set never shows the buttons).
    r.info = ns.Text(ed, "small", "LEFT")
    r.info:SetWordWrap(true)
    r.info:SetJustifyV("TOP")
    r.add = ns.Button(ed, "Add line", 22); r.add:SetWidth(110)
    r.add:SetScript("OnClick", function()
      local set = ns.GetSet(r.setId); if not set or set.locked then return end
      local n = ns.AddLine(set)                      -- refuses the locked set and a full set
      if not n then return end
      ed.focusSet, ed.focusIdx, ed.cur = set.id, n, set.id
      ed.Update(); ns.RelayoutOptions()
      for _, k in ipairs(ed.blocks) do
        if k.setId == set.id and k.index == n and k:IsShown() then k.edit:SetFocus() end
      end
    end)
    r.restore = ns.Button(ed, "Restore defaults", 22); r.restore:SetWidth(140)
    r.restore:SetScript("OnClick", function()
      local set = ns.GetSet(r.setId)
      if not set or not set.builtin or set.locked then return end
      -- Two clicks to confirm, so a misclick can't wipe your own lines.
      if r.confirmAt and ns.now() - r.confirmAt < 4 then
        ns.RestoreSet(set.id); r.confirmAt = nil
        ns.SetButtonText(r.restore, "Restore defaults")
        ed.Update(); ns.RelayoutOptions()
      else
        r.confirmAt = ns.now()
        ns.SetButtonText(r.restore, "Click again to confirm")
        C_Timer.After(4, function() r.confirmAt = nil; ns.SetButtonText(r.restore, "Restore defaults") end)
      end
    end)
    -- v0.6.7: Export set (never the locked set or Vulgar).
    r.export = ns.Button(ed, "Export set", 22); r.export:SetWidth(100)
    r.export:SetScript("OnClick", function()
      local ok, why = ns.ShareShowExport("set", r.setId)
      if not ok then ed.say("Can't export: " .. tostring(why) .. ".", true) end
    end)
    return r
  end

  -- ---- the management strip (New set / Rename / Delete) ----
  ed.nameInput = ns.Input(ed, { hint = "Set name", maxLetters = ns.MAX_SET_NAME })
  ed.nameInput:SetWidth(200)
  ed.msg = ns.Text(ed, "small", "LEFT")
  local function say(text, bad)
    ed.msg:SetText(text or "")
    local c = ns.Color(bad and "WARN" or "LABEL")
    ed.msg:SetTextColor(c[1], c[2], c[3])
  end
  ed.say = say
  ed.new = ns.Button(ed, "New set", 22); ed.new:SetWidth(80)
  ed.new:SetScript("OnClick", function()
    local id, why = ns.CreateSet(ed.nameInput:GetText())
    if not id then return say("Can't make it: " .. why .. ".", true) end
    ed.nameInput:SetText(""); ed.nameInput:ClearFocus()
    ed.cur, ed.expanded[id] = id, true
    ed.focusSet, ed.focusIdx = id, 1
    say("Made the set. It is empty: add lines below its name.")
    ed.Update(); ns.RelayoutOptions()
  end)
  ed.rename = ns.Button(ed, "Rename", 22); ed.rename:SetWidth(80)
  ed.rename:SetScript("OnClick", function()
    local set = curSet()
    if not set or set.builtin then return end
    local ok, why = ns.RenameSet(set.id, ed.nameInput:GetText())
    if not ok then return say("Can't rename: " .. why .. ".", true) end
    ed.nameInput:SetText(""); ed.nameInput:ClearFocus()
    say("Renamed."); ed.Update()
  end)
  ed.delete = ns.Button(ed, "Delete set", 22); ed.delete:SetWidth(90)
  ed.delete:SetScript("OnClick", function()
    local set = curSet()
    if not set or set.builtin then return end
    -- Two clicks to confirm: a set can hold up to 30 lines you wrote.
    if ed.confirmDelete == set.id and ns.now() - (ed.confirmAt or 0) < 4 then
      ns.DeleteSet(set.id); ed.expanded[set.id] = nil; ed.confirmDelete = nil; ed.cur = nil
      ed.focusSet, ed.focusIdx = nil, 1
      say("Deleted."); ed.Update(); ns.RelayoutOptions()
    else
      ed.confirmDelete, ed.confirmAt = set.id, ns.now()
      ns.SetButtonText(ed.delete, "Click again to confirm")
      C_Timer.After(4, function() ns.SetButtonText(ed.delete, "Delete set") end)
    end
  end)
  -- v0.6.7: share your sets as text (Export / Import), like Daylight UI's profile sharing.
  ed.exportAll = ns.Button(ed, "Export all", 22); ed.exportAll:SetWidth(100)
  ed.exportAll:SetScript("OnClick", function()
    local ok, why = ns.ShareShowExport("all")
    if not ok then say("Can't export: " .. tostring(why) .. ".", true) end
  end)
  ed.exportSetup = ns.Button(ed, "Export setup", 22); ed.exportSetup:SetWidth(110)
  ed.exportSetup:SetScript("OnClick", function()
    local ok, why = ns.ShareShowExport("setup")
    if not ok then say("Can't export: " .. tostring(why) .. ".", true) end
  end)
  ed.import = ns.Button(ed, "Import", 22); ed.import:SetWidth(80)
  ed.import:SetScript("OnClick", function() ns.ShareShowImport() end)
  ed.which = ns.Text(ed, "small", "LEFT")

  -- ---- one block per line (made as needed, reused when sets open / close) ----
  -- A block belongs to (k.setId, k.index); the handlers look the set up by k.setId.
  local function makeBlock(i)
    local k = CreateFrame("Frame", nil, ed)
    k:SetHeight(BLOCK_H - 6)
    k.bg = k:CreateTexture(nil, "BACKGROUND")
    k.bg:SetAllPoints()
    k.bg:SetColorTexture(1, 1, 1, 0.03)
    k.num = ns.Text(k, "small", "RIGHT")
    k.num:SetPoint("TOPLEFT", 2, -6)
    k.num:SetWidth(22)
    local function mySet() return k.setId and ns.GetSet(k.setId) end
    local function myLine() local l = linesOf(k.setId); return l[k.index] end
    -- The text box: multi-line, up to 4 lines. Enter adds a line break.
    local e = ns.Input(k, { height = 62 })
    e:SetMultiLine(true)
    e:SetHeight(62)
    e:SetPoint("TOPLEFT", k, "TOPLEFT", 28, -2)
    e:SetPoint("RIGHT", k, "RIGHT", -4, 0)
    e:SetMaxLetters(0)                         -- our own limits apply (per line), not the box's
    e:SetScript("OnEnterPressed", function(self)
      local set = mySet()
      if not set or set.locked then return end
      if select(2, self:GetText():gsub("\n", "")) < ns.MAX_LINES - 1 then self:Insert("\n") end
    end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- HookScript (not SetScript): Daylight UI's box keeps its own text-change handling.
    e:HookScript("OnTextChanged", function(self, user)
      if not user or k.busy then return end
      local set = mySet()
      if not set or set.locked then return end       -- the locked set can never be edited
      local t = myLine()
      if not t then return end
      local raw = self:GetText() or ""
      local fixed = limitText(raw)
      if fixed ~= raw then
        k.busy = true
        local pos = self:GetCursorPosition()
        self:SetText(fixed)
        self:SetCursorPosition(math.min(pos, #fixed))
        k.busy = false
      end
      t.text = fixed
      ed.focusSet, ed.focusIdx = k.setId, k.index
      ed.Count(k); ed.Preview()
    end)
    e:HookScript("OnEditFocusGained", function() ed.focusSet, ed.focusIdx = k.setId, k.index; ed.Preview() end)
    e:HookScript("OnEditFocusLost", function(self)
      local set = mySet()
      if not set or set.locked then return end
      local t = myLine()
      if t then t.text = ns.CleanTemplate(t.text); k.busy = true; self:SetText(t.text); k.busy = false end
      ed.Count(k)
    end)
    k.edit = e
    -- Read-only view (the locked set): plain text, no box.
    k.ro = ns.Text(k, "body", "LEFT")
    k.ro:SetPoint("TOPLEFT", k, "TOPLEFT", 32, -6)
    k.ro:SetPoint("RIGHT", k, "RIGHT", -8, 0)
    k.ro:SetWordWrap(true)
    k.ro:SetJustifyV("TOP")
    k.ro:SetHeight(62)
    k.meta = ns.Text(k, "small", "LEFT")
    k.meta:SetPoint("TOPLEFT", e, "BOTTOMLEFT", 0, -8)
    -- Controls under the box.
    k.sex = ns.Button(k, "For: Any", 20); k.sex:SetWidth(96)
    k.sex:SetPoint("TOPLEFT", e, "BOTTOMLEFT", 0, -4)
    k.sex:SetScript("OnClick", function()
      local set = mySet(); if not set or set.locked then return end
      local t = myLine(); if not t then return end
      t.sex = SEX_NEXT[t.sex] or "any"; ed.Update()
    end)
    k.join = ns.Button(k, "Lines: separate", 20); k.join:SetWidth(120)
    k.join:SetPoint("LEFT", k.sex, "RIGHT", 6, 0)
    k.join:SetScript("OnClick", function()
      local set = mySet(); if not set or set.locked then return end
      local t = myLine(); if not t then return end
      t.join = not t.join; ed.Update()
    end)
    k.del = ns.Button(k, "Delete", 20); k.del:SetWidth(64)
    k.del:SetPoint("LEFT", k.join, "RIGHT", 6, 0)
    k.del:SetScript("OnClick", function()
      local set = mySet(); if not set then return end
      ns.DeleteLine(set, k.index)                   -- refuses the locked set itself
      ed.focusIdx = math.max(1, math.min(ed.focusIdx or 1, #linesOf(k.setId)))
      ed.Update(); ns.RelayoutOptions()
    end)
    k.count = ns.Text(k, "small", "RIGHT")
    k.count:SetPoint("LEFT", k.del, "RIGHT", 8, 0)
    k.count:SetPoint("RIGHT", k, "RIGHT", -6, 0)
    -- v0.6.0: "Only for:" class / race / faction words, e.g. "druid, alliance". Empty = everyone.
    k.onlyLabel = ns.Text(k, "small", "LEFT")
    k.onlyLabel:SetPoint("TOPLEFT", k.sex, "BOTTOMLEFT", 0, -9)
    k.onlyLabel:SetText("Only for:")
    k.only = ns.Input(k, { height = 20 })
    k.only:SetHeight(20); k.only:SetWidth(220)
    k.only:SetPoint("LEFT", k.onlyLabel, "RIGHT", 6, 0)
    k.only:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    k.only:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    k.onlyHint = ns.Text(k, "small", "LEFT")
    k.onlyHint:SetPoint("LEFT", k.only, "RIGHT", 8, 0)
    k.share = ns.Button(k, "Export line", 20); k.share:SetWidth(84)
    k.share:SetPoint("TOPRIGHT", k, "TOPRIGHT", -6, -(2 + 62 + 4 + 20 + 9 - 1))
    k.share:SetScript("OnClick", function()
      local ok, why = ns.ShareShowExport("line", k.setId, k.index)
      if not ok then ed.say("Can't export: " .. tostring(why) .. ".", true) end
    end)
    k.onlyHint:SetPoint("RIGHT", k.share, "LEFT", -6, 0)
    k.only:HookScript("OnTextChanged", function(self, user)
      if not user or k.busy then return end
      local set = mySet(); if not set or set.locked then return end
      local t = myLine(); if not t then return end
      local unknown = ns.SetTagsFromText(t, self:GetText() or "")
      ed.Hint(k, unknown)
    end)
    k.only:HookScript("OnEditFocusLost", function(self)
      local set = mySet(); if not set or set.locked then return end
      local t = myLine(); if not t then return end
      k.busy = true; self:SetText(ns.TagText(t)); k.busy = false   -- shown cleaned: "druid, alliance"
      ed.Hint(k)
    end)
    return k
  end

  -- Hint(k, unknown): next to "Only for:": who the line is for, or the words Merci doesn't know.
  function ed.Hint(k, unknown)
    local t = linesOf(k.setId)[k.index]
    if not t then return end
    if unknown and #unknown > 0 then
      k.onlyHint:SetText("not a class, race or faction Merci knows: " .. table.concat(unknown, ", ") .. " (kept as a race)")
      local c = ns.Color("WARN"); k.onlyHint:SetTextColor(c[1], c[2], c[3])
    else
      k.onlyHint:SetText(ns.IsTagged(t) and "only buffers who fit all of these" or "everyone (e.g. druid, alliance)")
      local c = ns.Color("LABEL"); k.onlyHint:SetTextColor(c[1], c[2], c[3])
    end
  end

  -- Count(k): "2 lines · 87/200 · filled ~131/255". Warning color past a limit.
  function ed.Count(k)
    local t = linesOf(k.setId)[k.index]
    if not t then return end
    local longest, lines = 0, 0
    for line in ((t.text or "") .. "\n"):gmatch("(.-)\n") do
      lines = lines + 1
      longest = math.max(longest, ns.ulen(line))
    end
    local est = ns.EstimateLength(t.text or "", t.join)
    local warn = est > ns.MAX_CHAT_LEN
    k.count:SetText(string.format("%d line%s · %d/%d · filled ~%d/%d%s", lines, lines == 1 and "" or "s",
      longest, ns.MAX_TEMPLATE_LEN, est, ns.MAX_CHAT_LEN, warn and " (may be cut)" or ""))
    local c = ns.Color(warn and "WARN" or "LABEL")
    k.count:SetTextColor(c[1], c[2], c[3])
  end

  ed.preview = ns.Text(ed, "small", "LEFT")
  ed.preview:SetWordWrap(true)
  ed.preview:SetJustifyV("TOP")

  function ed.Preview()
    local t = ed.focusSet and linesOf(ed.focusSet)[ed.focusIdx or 1]
    if not t then ed.preview:SetText("Preview: open a set and click a line to see it filled in.") return end
    if (t.text or "") == "" then ed.preview:SetText("Preview: (empty)") return end
    local lines = ns.Lines(t, ns.SAMPLE_GIVER, "Power Word: Fortitude")
    ed.preview:SetText("Preview (" .. ns.SAMPLE_GIVER.full .. "):\n" .. table.concat(lines, "\n"))
  end

  function ed.Height() return ed.total end

  function ed.Update()
    local sets = ns.AllSets()
    local chaos = ns.Get("chaos") == true
    local y = 4
    local used = 0                                   -- blocks used so far (they are shared)
    -- 1. one row per set; an expanded set shows its lines right under its name
    for i = 1, math.max(#sets, #ed.setRows) do
      local set, r = sets[i], ed.setRows[i]
      if set then
        if not r then r = makeSetRow(i); ed.setRows[i] = r end
        r.setId = set.id
        local lines = ns.SetLines(set)
        local open = ed.expanded[set.id] == true
        local h = SET_H + (set.warn and WARN_H or 0)
        r:SetHeight(h)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -y)
        r:SetPoint("RIGHT", ed, "RIGHT", 0, 0)
        if ns.IsVulgar(set) then
          -- v0.4.8: Chaos never shows Vulgar as ticked; only its own confirmed tick does.
          r.check.SetOn(ns.SetSelected(set))
          r:SetAlpha(1)
        else
          r.check.SetOn(chaos or ns.SetSelected(set))
          r:SetAlpha(chaos and 0.6 or 1)
        end
        local label = set.name
        if set.locked then label = LOCK_ICON .. " " .. label end
        if set.by then label = label .. "  |cff999999by " .. set.by .. "|r" end
        if set.id == ed.cur and open then label = "|cffe6b86a" .. label .. "|r" end
        r.name:SetText(label)
        r.count:SetText(#lines .. (#lines == 1 and " line" or " lines"))
        ns.SetButtonText(r.btn, open and "-" or "+")
        if set.warn then r.warn:SetText(set.warn); local c = ns.Color("WARN"); r.warn:SetTextColor(c[1], c[2], c[3]); r.warn:Show()
        else r.warn:SetText(""); r.warn:Hide() end
        r:Show()
        y = y + h
        -- the opened part
        if open then
          r.info:ClearAllPoints(); r.info:SetPoint("TOPLEFT", ed, "TOPLEFT", 8, -y)
          r.info:SetPoint("RIGHT", ed, "RIGHT", -8, 0)
          if set.locked then
            r.info:SetText(#lines .. " lines. This set is locked (read-only): you can switch it on or off, but not change it. Tokens: {name} {fullname} {buff} {class} {level}")
          else
            r.info:SetText(#lines .. "/" .. ns.MAX_TEMPLATES .. " lines · up to 4 text lines of 200 characters · tokens: {name} {fullname} {buff} {class} {level} · {male/female} words, e.g. {bulls/cows}")
          end
          r.info:SetHeight(30)
          r.info:Show()
          y = y + 34
          for li = 1, #lines do
            used = used + 1
            local k = ed.blocks[used]
            if not k then k = makeBlock(used); ed.blocks[used] = k end
            k.setId, k.index = set.id, li
            k:ClearAllPoints()
            k:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -y)
            k:SetPoint("RIGHT", ed, "RIGHT", 0, 0)
            k.num:SetText(li .. ".")
            local t = lines[li]
            local locked = set.locked and true or false
            k.edit:SetShown(not locked)
            k.ro:SetShown(locked)
            k.sex:SetShown(not locked); k.join:SetShown(not locked); k.del:SetShown(not locked)
            k.only:SetShown(not locked); k.onlyLabel:SetShown(not locked); k.onlyHint:SetShown(not locked)
            k.share:SetShown(ns.ShareExportable(set) and true or false)
            k.meta:SetShown(locked)
            if locked then
              k.ro:SetText(t.text or "")
              local only = ns.TagText(t)
              k.meta:SetText("For: " .. (SEX_LABEL[t.sex] or "Any") .. "  ·  Lines: " .. (t.join and "joined" or "separate")
                .. (only ~= "" and ("  ·  Only for: " .. only) or ""))
            else
              if not k.edit:HasFocus() then k.busy = true; k.edit:SetText(t.text or ""); k.busy = false end
              if not k.only:HasFocus() then k.busy = true; k.only:SetText(ns.TagText(t)); k.busy = false end
              ed.Hint(k)
              ns.SetButtonText(k.sex, "For: " .. (SEX_LABEL[t.sex] or "Any"))
              ns.SetButtonText(k.join, t.join and "Lines: joined" or "Lines: separate")
            end
            ed.Count(k)
            k:Show()
            y = y + BLOCK_H
          end
          if #lines == 0 then y = y + 4 end
          -- Add line / Restore defaults (never for the locked set)
          r.add:ClearAllPoints(); r.add:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -y)
          r.add:SetShown(not set.locked)
          r.add:SetAlpha(#lines >= ns.MAX_TEMPLATES and 0.4 or 1)
          r.restore:ClearAllPoints(); r.restore:SetPoint("LEFT", r.add, "RIGHT", 8, 0)
          r.restore:SetShown((set.builtin and not set.locked) and true or false)
          r.export:ClearAllPoints()
          r.export:SetPoint("LEFT", (set.builtin and not set.locked) and r.restore or r.add, "RIGHT", 8, 0)
          r.export:SetShown(ns.ShareExportable(set) and #lines > 0)
          if not set.locked then y = y + 30 end
          y = y + 6
        else
          r.info:Hide(); r.add:Hide(); r.restore:Hide(); r.export:Hide()
        end
      elseif r then
        r:Hide(); r.info:Hide(); r.add:Hide(); r.restore:Hide(); r.export:Hide()
      end
    end
    -- blocks no set uses now
    for i = used + 1, #ed.blocks do ed.blocks[i]:Hide(); ed.blocks[i].setId = nil end
    -- 2. new / rename / delete (they act on the set opened last)
    y = y + 8
    ed.nameInput:ClearAllPoints(); ed.nameInput:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -y)
    ed.new:ClearAllPoints(); ed.new:SetPoint("LEFT", ed.nameInput, "RIGHT", 6, 0)
    ed.rename:ClearAllPoints(); ed.rename:SetPoint("LEFT", ed.new, "RIGHT", 6, 0)
    ed.delete:ClearAllPoints(); ed.delete:SetPoint("LEFT", ed.rename, "RIGHT", 6, 0)
    local cur = curSet()
    local own = cur and not cur.builtin
    ed.rename:SetShown(own and true or false)
    ed.delete:SetShown(own and true or false)
    ed.new:SetAlpha(#ns.db().custom >= ns.MAX_SETS and 0.4 or 1)
    y = y + 28
    -- v0.6.7: Export all / Import, on their own row under New set
    ed.exportAll:ClearAllPoints(); ed.exportAll:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -y)
    ed.exportSetup:ClearAllPoints(); ed.exportSetup:SetPoint("LEFT", ed.exportAll, "RIGHT", 6, 0)
    ed.import:ClearAllPoints(); ed.import:SetPoint("LEFT", ed.exportSetup, "RIGHT", 6, 0)
    y = y + 28
    ed.which:ClearAllPoints(); ed.which:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -y)
    ed.which:SetText(own and ("Rename and Delete act on: " .. cur.name) or "")
    ed.msg:ClearAllPoints(); ed.msg:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -(y + 16))
    y = y + 38
    -- 3. the preview of the line being edited
    ed.preview:ClearAllPoints()
    ed.preview:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -y)
    ed.preview:SetPoint("RIGHT", ed, "RIGHT", -4, 0)
    ed.total = y + 70
    ed:SetHeight(ed.total)
    ed.Preview()
  end

  ed.Update()
  return ed
end

-- ---------------------------------------------------------------------
-- The do-not-thank names editor
-- ---------------------------------------------------------------------
local NAME_ROW = 22
function ns.BuildNamesEditor(parent)
  local ed = CreateFrame("Frame", nil, parent)
  ed:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
  ed:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
  ed.rows = {}
  local input = ns.Input(ed, { hint = "Name (First Last, or just First)", maxLetters = 48 })
  input:SetPoint("TOPLEFT", 0, -4)
  input:SetWidth(240)
  local add = ns.Button(ed, "Add", 22); add:SetWidth(60)
  add:SetPoint("LEFT", input, "RIGHT", 6, 0)
  local function doAdd()
    local name = ns.CleanLine(input:GetText() or "")
    if name ~= "" then
      table.insert(ns.db().dntNames, name)
      input:SetText("")
      ed.Update(); ns.RelayoutOptions()
    end
    input:ClearFocus()
  end
  add:SetScript("OnClick", doAdd)
  input:SetScript("OnEnterPressed", doAdd)
  ed.status = ns.Text(ed, "small", "LEFT")
  ed.status:SetPoint("LEFT", add, "RIGHT", 10, 0)

  function ed.Height() return 34 + math.max(1, #ns.db().dntNames) * NAME_ROW + 6 end

  function ed.Update()
    local names = ns.db().dntNames
    local n = ns.ignoreCount
    ed.status:SetText(n and ("Blizzard Ignore list: " .. n .. " names") or "Blizzard Ignore list: not readable here")
    for i = 1, math.max(#names, #ed.rows, 1) do
      local r = ed.rows[i]
      if not r then
        r = CreateFrame("Frame", nil, ed)
        r:SetHeight(NAME_ROW)
        r.text = ns.Text(r, "body", "LEFT")
        r.text:SetPoint("LEFT", 6, 0)
        r.del = ns.Button(r, "Remove", 18); r.del:SetWidth(70)
        r.del:SetPoint("LEFT", r, "LEFT", 250, 0)
        r.del:SetScript("OnClick", function()
          table.remove(ns.db().dntNames, r.index)
          ed.Update(); ns.RelayoutOptions()
        end)
        ed.rows[i] = r
      end
      r.index = i
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -(34 + (i - 1) * NAME_ROW))
      r:SetPoint("RIGHT", ed, "RIGHT", 0, 0)
      if names[i] then
        r.text:SetText(names[i]); r.del:Show(); r:Show()
      elseif i == 1 then
        r.text:SetText("(nobody yet)"); r.del:Hide(); r:Show()
      else
        r:Hide()
      end
    end
    ed:SetHeight(ed.Height())
  end

  ed.Update()
  return ed
end
