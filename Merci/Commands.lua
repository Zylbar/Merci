-- Merci, Commands.lua: /merci and /dui merci.
local _, ns = ...
if ns.off then return end

local HELP = {
  "/merci  - show or hide the Merci window (on a class with no buff: print the status)",
  "/merci status  - what Merci is doing (buff list, thanks mode, chosen sets)",
  "/merci options  - open Merci's options",
  "/merci log  - the session log (who buffed you, whom you buffed)",
  "/merci quiet [minutes]  - quiet for a while;  /merci wake  - end it",
  "/merci on | off  - switch Merci on or off",
  "/merci debug  - extra details in the log, on/off",
  "/merci thanks  - show the thanks prompt again (if any are waiting)",
  "/merci why  - for each visible nameplate: name, level, and why it is listed or skipped",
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
  lines[#lines + 1] = "Commands: /merci options, /merci log, /merci why, /merci help"
  for _, l in ipairs(lines) do ns.Print(l) end
  return lines
end

function ns.Command(rest)
  rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local word, arg = rest:match("^(%S*)%s*(.*)$")
  if word == "" then
    -- v0.4.1: on a class with no buff to give the list window can never show, so "/merci"
    -- used to look like it did nothing. Print the status instead (and toggle the window
    -- only when there is a list to show).
    if ns.CurrentBuff() then ns.TogglePanel() else ns.Status() end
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
  else for _, line in ipairs(HELP) do ns.Print(line) end end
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
    ns.Print(ns.VERSION .. " loaded. Tip: make a macro with /merci and put it on an action bar to open the buff list.")
  else
    ns.Print(ns.VERSION .. " loaded. Your class has no buff to offer, so /merci shows Merci's status. Thanks still works.")
  end
end)
