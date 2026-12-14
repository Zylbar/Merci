-- Merci, Commands.lua: /merci and /dui merci.
local _, ns = ...
if ns.off then return end

local HELP = {
  "/merci  - open the Merci window (always written to the log; on a class with no buff: print the status). /merci hide hides it",
  "/merci status  - what Merci is doing (buff list, thanks mode, chosen sets)",
  "/merci options  - open Merci's options",
  "/merci log  - the session log (who buffed you, whom you buffed)",
  "/merci quiet [minutes]  - quiet for a while;  /merci wake  - end it",
  "/merci on | off  - switch Merci on or off",
  "/merci export [set name | setup]  - your thanks sets, one set, or your whole Merci setup (sets and settings) as text to copy and share",
  "/merci import  - paste a shared Merci export to add its thanks sets",
  "/merci debug  - extra details in the log, on/off",
  "/merci thanks  - show the thanks prompt again (if any are waiting)",
  "/merci why  - for each visible nameplate: name, level, and why it is listed or skipped",
  "/merci reset  - if /merci shows nothing: center both windows, scale and opacity 100%, and clear a saved hidden or off state",
}

-- Status(): a few lines that say what Merci is doing, always printed for "/merci" on a class
-- with no buff (the buff list can't show) and for "/merci status".
function ns.Status()
  local b = ns.CurrentBuff()
  local lines = {}
  lines[#lines + 1] = "Merci " .. ns.VERSION
  if b then
    lines[#lines + 1] = "Buff list: " .. b.name .. (ns.db().hidden and " (window hidden)" or "")
  else
    lines[#lines + 1] = "Buff list: no buff to offer on this class; thanks still active."
  end
  local sets = {}
  for _, set in ipairs(ns.ChosenSets and ns.ChosenSets() or {}) do sets[#sets + 1] = set.name end
  lines[#lines + 1] = "Thanks: " .. (ns.Get("thanks") and "on" or "OFF") .. ", mode " .. tostring(ns.Get("thanksMode"))
    .. ", channel " .. tostring(ns.CHANNEL_LABEL and ns.CHANNEL_LABEL[ns.Get("channel")] or ns.Get("channel"))
    .. ", sets: " .. (#sets > 0 and table.concat(sets, ", ") or "NONE ticked")
  if ns.IsQuiet and ns.IsQuiet() then lines[#lines + 1] = "Quiet is on." end
  -- v0.6.2: why the list can or can't show, and what the window is doing right now.
  local on, why = ns.Gate()
  lines[#lines + 1] = "Gate: " .. (on and "open (the list can show)" or ("closed: " .. tostring(why)))
  local f = ns.PanelFrame and ns.PanelFrame()
  local state = ns.FrameState and ns.FrameState(f) or "not built"
  local fade = "fade: opacity " .. tostring(ns.Opacity and ns.Opacity("panel")) .. ", mode " .. tostring(ns.Get(ns.FADE_PATH.panel .. ".mode"))
  if ns.fadeJoined then fade = fade .. " (Daylight UI's fade)" end
  if ns.PanelForced and ns.PanelForced() then fade = fade .. ", kept visible after /merci" end
  lines[#lines + 1] = "Buff window: " .. state .. " | " .. fade .. " | rows: " .. tostring(ns.panelRowCount or 0)
  if b then
    lines[#lines + 1] = "Show buff list at login: " .. (ns.Get("panelLoginShow") ~= false and "on" or "off") .. " (/merci options, Look & Feel)"
      .. ((ns.SessionNotOpened and ns.SessionNotOpened()) and "; not opened yet this session, /merci opens it" or "")
    lines[#lines + 1] = "Wake when someone buffable comes in range: " .. ((not ns.WakeRangeOn or ns.WakeRangeOn()) and "on" or "off") .. " (/merci options, Look & Feel)"
  end
  if ns.TargetModeOn and ns.TargetModeOn() then
    lines[#lines + 1] = "Show with friendly target: on" .. (ns.TargetKey and ns.TargetKey() and " (a target is pinned on top" ..
      ((ns.TargetOnly and ns.TargetOnly()) and ", and it is what opened the window)" or ")") or " (no eligible target; the window follows the normal rules)")
      .. (ns.db().hidden and "; /merci hide is in effect: a friendly target opens it for that target only, /merci opens it for good" or "")
  end
  lines[#lines + 1] = "Commands: /merci options, /merci log, /merci why, /merci help"
  for _, l in ipairs(lines) do ns.Print(l) end
  return lines
end

local function run(rest)
  rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local word, arg = rest:match("^(%S*)%s*(.*)$")
  if word == "" then
    -- v0.4.1: on a class with no buff to give the list window can never show, so "/merci"
    -- used to look like it did nothing. Print the status instead (and toggle the window
    -- only when there is a list to show).
    -- v0.6.2: always says what happened (Open.lua), and a window that is "shown" but
    -- invisible (faded to 0, saved hidden flag) is opened rather than toggled off.
    ns.OpenFromCommand()
  elseif word == "reset" then ns.ResetWindows()
  elseif word == "hide" then ns.HideFromCommand()
  elseif word == "status" then ns.Status()
  elseif word == "options" or word == "config" or word == "opt" then ns.OpenOptions()
  elseif word == "log" then ns.ToggleLog()
  elseif word == "quiet" then ns.Quiet(tonumber(arg))
  elseif word == "wake" then ns.Wake()
  elseif word == "on" then ns.Set("enabled", true); ns.SetShown(true); ns.Print("on.")
  elseif word == "off" then ns.Set("enabled", false); ns.Print("off.")
  elseif word == "debug" then ns.Set("debug", not ns.Get("debug")); ns.Print("debug log", ns.Get("debug") and "on" or "off")
  elseif word == "thanks" then if ns.ShowPrompt then ns.ShowPrompt() end
  elseif word == "why" then ns.WhyReport()
  elseif word == "export" then
    local setup = arg == "setup"
    local set = (arg ~= "" and not setup) and ns.ShareFindSet(arg) or nil
    if arg ~= "" and not setup and not set then return ns.Print("Can't export: no set named \"" .. arg .. "\".") end
    local ok, why = ns.ShareShowExport(setup and "setup" or set and "set" or "all", set and set.id)
    if not ok then ns.Print("Can't export: " .. tostring(why) .. ".") end
  elseif word == "import" then ns.ShareShowImport()
  else for _, line in ipairs(HELP) do ns.Print(line) end end
end

-- Every command runs guarded (v0.6.2): an error is written to the log and said in chat,
-- never swallowed.
function ns.Command(rest)
  local ok, err = pcall(run, rest)
  if not ok then
    ns.Log("/merci " .. tostring(rest or "") .. ": error: " .. tostring(err))
    ns.Print("the command failed: " .. tostring(err) .. " (written to the log, /merci log)")
  end
end

SLASH_MERCI1 = "/merci"
SlashCmdList.MERCI = function(msg) ns.Command(msg) end

-- Also /dui merci ... when Daylight UI offers plugin commands.
if ns.me and ns.me.RegisterCommand then
  ns.try(ns.me.RegisterCommand, "merci", function(rest) ns.Command(rest) end, "/dui merci - Merci (same as /merci)")
end

ns.On("PLAYER_LOGIN", function()
  ns.db()
  ns.Log("Merci " .. ns.VERSION .. " loaded.")
  if ns.SetsReport then ns.SetsReport() end   -- v0.4.7: problems in Sets.lua, one chat line each
  -- v0.4.2: one welcome line in chat, with a tip about an action bar macro.
  if ns.CurrentBuff() then
    -- v0.6.6: autostart. /merci on its own opens the list; the options are at /merci options.
    if ns.Get("panelLoginShow") ~= false then
      ns.Print(ns.VERSION .. " loaded. Autostart is on: the buff list opens at login and fades. To change it, type /merci options and open Look & Feel.")
    else
      ns.Print(ns.VERSION .. " loaded. Autostart is off: the buff list stays closed until you type /merci. To change it, type /merci options and open Look & Feel.")
    end
  else
    ns.Print(ns.VERSION .. " loaded. Your class has no buff to offer, so /merci shows Merci's status. Thanks still works.")
  end
end)
