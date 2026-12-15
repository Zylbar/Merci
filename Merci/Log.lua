-- Merci, Log.lua: the session log ("who buffed me, whom I buffed, what failed")
-- and a small window to read and copy it (/merci log).
local _, ns = ...
if ns.off then return end

local MAX_LINES = 300
local win, edit, scroll

-- Log(text...): add one time-stamped line. Kept in MerciDB, so the last 300 lines
-- survive a reload. Every part goes through ns.show, so a secret can't break it.
function ns.Log(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = ns.show((select(i, ...))) end
  local stamp = date and date("%H:%M:%S") or ""
  local line = stamp .. "  " .. table.concat(parts, " ")
  line = line:gsub("|", "/")                 -- no color or link codes in the log text
  local log = ns.db().log
  log[#log + 1] = line
  while #log > MAX_LINES do table.remove(log, 1) end
  if win and win:IsShown() then ns.RefreshLog() end
end

-- Debug(...): only when the "Debug log" option is on.
function ns.Debug(...)
  if ns.Get and ns.Get("debug") then ns.Log("[debug]", ...) end
end

local function build()
  if win then return end
  local f = CreateFrame("Frame", "MerciLogWindow", UIParent, "BackdropTemplate")
  f:SetSize(520, 280)
  local p = ns.db().pos.log
  if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER", 0, 120) end
  -- v0.6.7: above the options pages it is opened from. Daylight UI's options window is DIALOG
  -- and comes to the front when clicked, and so is the fallback options window, so a log on
  -- DIALOG opened behind them. FULLSCREEN_DIALOG is the strata the share window uses.
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local a, _, b, x, y = self:GetPoint(1)
    ns.db().pos.log = { a, b, x, y }
  end)
  ns.Skin(f, { window = true })
  local title = ns.Text(f, "head", "LEFT")
  title:SetPoint("TOPLEFT", 14, -12)
  title:SetText("Merci log  (click the text, Ctrl+A, Ctrl+C to copy)")
  local close = ns.Close(f, function() f:Hide() end)
  close:SetPoint("TOPRIGHT", -8, -8)
  local clear = ns.Button(f, "Clear", 20)
  clear:SetWidth(60)
  clear:SetPoint("RIGHT", close, "LEFT", -8, 0)
  clear:SetScript("OnClick", function() wipe(ns.db().log); ns.RefreshLog() end)

  scroll = CreateFrame("ScrollFrame", "MerciLogScroll", f, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 12, -38)
  scroll:SetPoint("BOTTOMRIGHT", -30, 12)
  edit = CreateFrame("EditBox", nil, scroll)
  edit:SetMultiLine(true)
  edit:SetAutoFocus(false)
  edit:SetFontObject(ChatFontNormal or "ChatFontNormal")
  edit:SetWidth(460)
  edit:SetScript("OnEscapePressed", edit.ClearFocus)
  -- Read-only: if the player types, put the log back (selecting and copying still work).
  edit:SetScript("OnTextChanged", function(self, user) if user then ns.RefreshLog() end end)
  scroll:SetScrollChild(edit)
  f:Hide()
  win = f
end

-- LogText(): the text the /merci log window shows (debug lines left out when Debug log is off).
function ns.LogText()
  local lines = ns.db().log
  if not (ns.Get and ns.Get("debug")) then
    lines = {}
    for _, l in ipairs(ns.db().log) do
      if not l:find("%[debug%]") then lines[#lines + 1] = l end
    end
  end
  return table.concat(lines, "\n")
end

function ns.RefreshLog()
  if not edit then return end
  edit:SetText(ns.LogText())
  local h, view = edit:GetHeight() or 0, scroll:GetHeight() or 0
  scroll:SetVerticalScroll(math.max(0, h - view))
end

function ns.ToggleLog()
  build()
  if win:IsShown() then win:Hide() else win:Show(); win:Raise(); ns.RefreshLog() end
end
