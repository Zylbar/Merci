# Merci: design, v0.6.2 (Daylight UI plugin for WoW: Forever, Interface 16001)

Requirements: REQUIREMENTS-v0.15.md (copied to REQUIREMENTS.md). The v0.1 design is kept in DESIGN-v0.1.md. This file explains *how* the code is built.
The design written before the probe is kept in DESIGN-v0-preprobe.md (it had the token route, rank tables and the Thanks stub).

Labels: **[proven]** seen in game with MerciProbe (Dec 8) · **[src]** read in Daylight UI's source/docs ·
**[verify]** a guess that needs an in-game check. We use Daylight UI's API only and never copy its code.

## 1. Facts the design rests on
- Strangers are found only through friendly nameplates: tokens `nameplate1..40` work directly; the full "First Last"
  name comes from the plate's text (UnitName gives only the first name) [proven]. CVar `nameplateShowFriendlyPlayers` [proven].
- Casting: a secure `unit=nameplateN` never casts [proven]. The macro route works and restores the target [proven]:
  `/stopmacro [combat]` · `/targetexact First Last` · `/cast [@target,help,nodead] BUFF` · `/targetlasttarget` (or `/cleartarget` if you had no target).
- The buff is cast by name with no rank: Forever down-ranks by itself [proven]. No rank tables, no rank picker.
- Who buffed me: `UNIT_AURA` → `addedAuras[].sourceUnit` is a `nameplateN` for players [proven]; world buffs have no source [proven].
- Midnight rules: any value may be secret. Every read goes through `plainStr/plainNum/plainBool/plainTable` (Core.lua),
  which check `issecretvalue` and wrap calls in pcall; a secret value is treated as "unknown" and never compared.
- Say and Emote need a hardware click outdoors; whisper, guild and party do not.

## 2. Files (load order = .toc order)
| File | What it does |
|---|---|
| Merci.toc | Interface 16001, Title "Merci (DaylightUI Plugin)", Dependencies DaylightUI, Category "DaylightUI Plugins", Group Merci, SavedVariables MerciDB |
| Core.lua | RegisterPlugin (needs 1.23), `ns`, safe-value helpers, event hub `ns.On`, look wrappers (DUI widget or Blizzard fallback) |
| Data.lua | buffs per class, class list, channels, limits (30 lines per set / 4 lines / 200 / 255), the built-in mood sets (BUILTIN_SETS), default panel position, DEFAULTS, timing, city map IDs |
| Settings.lua | `ns.Get/ns.Set` (DUI profile or MerciDB), mood set storage (AllSets, SetLines, selection, create/rename/delete/restore, v0.1 migration), template cleaning, do-not-thank (names, classes, Ignore list cache), spell known checks |
| Log.lua | session log (last 300 lines in MerciDB), `/merci log` window, debug lines |
| Scan.lua | gate (when Merci is on), plate scan, filters, the 5-slot model with debounce, error handling (UI_ERROR_MESSAGE) |
| Panel.lua | the popup list: title bar (Ctrl+drag, Rescan), 5 secure macro rows, hover freeze, quiet button and spinner, "Turn them on" plates button, mover |
| Thanks.lua | who buffed me, the pool of lines from the chosen sets, pick, token filling, chat-safe trimming, sending, whisper retry, the thanks prompt with Buff Back |
| Editors.lua | mood sets editor (checkbox list, new/rename/delete, line editor, read-only view of the locked set) and do-not-thank names editor (plain frames used in both option paths) |
| Options.lua | the two option pages (Buffing, Thanks) for DUI's RegisterModule; Blizzard Settings fallback |
| Commands.lua | `/merci` and its words; `/dui merci` through me.RegisterCommand |

## 3. Daylight UI hooks
- `DUI:RegisterPlugin("Merci", {needs={1,23}, ...})` [src]; a record with `.off` = the player switched Merci off → the addon stops loading.
- `DUI:RegisterModule("Merci", {plugin="Merci", defaults=ns.DEFAULTS, options={pages={buffing, thanks}}, OnSettingChanged})` [src].
  Pages appear as `Merci.buffing` and `Merci.thanks` under Plugins. Rows: toggle, slider, dropdown, button, text, custom [src].
  The two editors are `custom` rows (build/update/height) [src: 1.22]; re-measuring their height after `API.RefreshOptions()` is [verify].
- Scalar settings in DUI's profile through `me.Get/me.Set` [src: 1.23]; lists (templates, names, log, positions) in MerciDB.
- `me.RegisterMover(panel, "panel", ..., ns.PANEL_DEFAULT)` and `(prompt, "thanks", ...)` [src]; drag-and-save if it fails.
- Ctrl+drag on the title bar: `StartMoving`, then `me.SaveMover("panel")` (DUI 1.25, feature-detected) writes the spot into DUI's own store [src: API.md; verify it reads the moved frame]. Without it Merci keeps `MerciDB.pos.panel` and puts it back at login (`posOwn`).
- `me.RegisterCommand("merci", ...)` [src]; `API.OpenOptions("Merci.buffing")` then `"plugin:Merci"` [verify which form opens].
- Look: API.Skin, Text, Button (label at `b.text` [src Widgets.lua]), Close, Input, Colors, Accent, ClassColor. Each wrapper falls back to a Blizzard widget.
- Fallback when DUI's options can't be used: a Blizzard Settings canvas page "Merci" (RegisterCanvasLayoutCategory), or our own window.

## 4. Buffing
- Gate (`ns.Gate`): off when disabled, no buff known, combat, dead, in a group (option), in an instance (option), quiet timer, city/inn (options), plates off.
- Scan every 2 s: plates → assistable live players, not me, full name readable, level ≥ min (10) and within maxAbove/maxBelow,
  class not skipped, not PvP-flagged (option), not skipped this session. Hidden (secret) aura = left out. Group buff counts as "has".
- Slots: 5 fixed rows, never compacted (stable rows, v0.2). A row's person must be missing 3 ticks (or out of range 3 ticks) before the row is let go;
  a buffed person shows a check mark and leaves after 2 ticks. Counters move once per tick even if the panel redraws more often.
- Secure rows: `type=macro`, macrotext armed in PreClick (out of combat only). The panel is a SecureHandlerStateTemplate with
  `[combat] hide` (v0.3: no trailing "; show"), so the game hides it in combat without our Lua touching protected frames;
  after combat, PLAYER_REGEN_ENABLED refreshes, and the refresh shows the panel only if Merci should be on.
- Errors after a click (within 3 s): "more powerful" → skip that person this session; line of sight → 15 s; too low level → skip;
  out of range → 4 s; mana → log. A success → 30 s backoff and a log line. Low mana (default 20%) shows a warning.

- v0.2 list behaviour:
  - `ns.UpdateModel(hold)`: with `hold` (mouse over the panel) it only refreshes each row's facts; no occupied row is removed or replaced, but an empty slot is filled (v0.3) and the tick counters don't move. The 2 s ticker, plate events and clicks all call `RefreshPanel()`, which sets `hold = IsMouseOver(panel)`. `RefreshPanel(true)` (Rescan) ignores the freeze. Leaving the panel calls `ns.PanelLeft()`, which refreshes after 0.05 s if the mouse is really outside (the panel's OnLeave also fires when the mouse moves onto a row).
  - `NAME_PLATE_UNIT_ADDED/REMOVED` queue ONE refresh 0.3 s later (a flag coalesces bursts).
  - A row is armed (macro set) only when it can be cast: in range (or unknown), seen this tick, not already buffed. Otherwise its attributes are cleared. In PreClick the row's person is looked up again (`ns.FindUnit`) and `ns.RangeOf` is evaluated live; if it fails the macro is cleared before the secure click runs, the row flashes and a log line is written. Attributes only change out of combat, and Merci is off in combat.

## 5. Thanks
- Detect: helpful, from a player, has a source unit, lasts ≥120 s; ignored for 5 s after login/zone; buffs from one person within 5 s merge into one prompt.
- Gates: thanks on, not in an instance (option), not on do-not-thank (names, classes, Ignore list), a non-empty pool of lines (else a silent log line, no cooldown used), 10-minute cooldown per person.
- Approved mode (default): a prompt shows the filled-in message, arrows to change template, a channel button, Send Thanks
  ("Send 2/4" on Say/Emote multi-line, one click per line [verify]), Buff Back (secure macro) and Skip. Hidden in combat, re-shown after.
- Automatic mode: whisper/guild/party go out at once; Say/Emote still use the prompt.
- Mood sets (v0.2) replace the per-channel lists. A set = a name + up to 30 templates, each up to 4 lines × 200 printable characters, tag Any/Female/Male (UnitSex), join toggle.
  `ns.Pool(giver)` = every line (with a matching sex tag) of the chosen sets; the pick is uniform over the pool, never repeating the last line (Cycle and Fixed modes also work on the pool). Channel is separate.
  Three kinds of set: the locked "Zylbar's Blessings" (read from Sets.lua only; every mutator also refuses it), the other built-ins (edits saved as copies in `MerciDB.sets[id]`, Restore deletes the copy), and the player's own (`MerciDB.custom`, ids `u1`, `u2`...; AllSets ignores any other id so saved data cannot pose as a built-in set).
  Selection lives in `MerciDB.setsOn[id]` (nil = the shipped default; own sets default on); "Chaos" is a DUI setting that selects all sets.
  Migration (`ns.MigrateV01`, once at login): v0.1 `MerciDB.templates` → custom set "My Lines" without the old generic defaults (`ns.V01_GENERIC` is only a filter). Tokens {name} {fullname} {buff} {class} {level} ({spell} = {buff}).
  Sending escapes "|" as "||" and trims at a word boundary if a line would pass 255. Lines go out 1.5 s apart.
- Whisper target: the full name [verify]. If the game answers "No player named …", each bounced line is re-sent to the
  GUID name, then the first name, and that form is remembered for the session.
- Zylbar's lines ship as the locked set "Zylbar's Blessings" (credit "by Zylbar", lock icon).

## 6. Storage
MerciDB = { settings (fallback when DUI's profile isn't available), sets, custom, setsOn, nextSet, migrated02, templatesV01 (old data kept once), dntNames, log, pos, posOwn, hidden }.
30 lines × 4 × 200 characters = 24 KB per set at the absolute worst; typical sets are well under 1 KB. Fine for SavedVariables.

## 7. v0.3 changes (addon v0.3, requirements v0.6)
- **Empty list, diagnosis.** v0.1 → v0.2 → v0.3 Scan.lua: the filters and the slot model are the same apart from counters, name fallbacks and the hover fill. The v0.2 hover freeze returned before step 3 (fill empty slots); fixed. The simulation reproduces the "plates visible, unbuffed, in range → shown" case for v0.1, v0.2 and v0.3.
  The one real v0.3 regression found was in Panel.lua build: a loop raising the footer buttons' frame level ran before `platesBtn` (and the placement code) existed; an error there stopped `build()` half way, `platesBtn` stayed nil, and every `RefreshPanel` failed at `platesBtn:SetShown` inside its pcall, so no row was ever painted while the model filled normally. Fixed: the loop runs last, in pcall, only if the frame level is a number. Panel refresh errors and build errors are now always logged.
- **Full name**: `ns.PlateFull` tries `uf.name`, `uf.nameText`, `plate.name`, then the GUID → full-name cache (filled whenever a plate text is read), then `GetPlayerInfoByGUID`.
- **Level limit**: `ns.LevelLimit("maxAbove")`: 60 or more = no limit. Default 60; `ns.MigrateV03()` (once, `MerciDB.migrated03`) moves a saved 5 to 60 and thanks mode "approved" to "automatic".
- **Diagnostics**: `Describe(u, b, st)` counts skip reasons and records per-plate details. `ns.LogSummary` (Rescan, or listed 0 with plates > 0), `ns.GateSummary` (Rescan when not scanning), `ns.WhyReport` for `/merci why`.
- **No flicker**: `setStatus` caches text/colour; height and Show/Hide of panel and rows only change when different; `ns.ArmMacro` skips unchanged macros.
- **Thanks prompt**: outer secure window `MerciThanks` stays shown; insecure child `MerciThanksInner` holds everything and is hidden/shown (`showInner`/`hideInner`, `ns.PromptShown`). Driver `[combat] hide`. `finishItem` on send/X/Skip/Escape: removed from queue, handled, cooldown (`markThanked` under GUID and full-name aliases; `samePerson` merges).
- **Quiet**: `ns.IsQuiet()` reads `ns.quietUntil`. 1 s ticker updates the countdown "Quiet — m:ss" and ends quiet on time ("Awake."). `ns.SuspendThanks()` drops waiting givers and hides the prompt; `thank()` checks `ns.IsQuiet()`. Footer buttons are raised above the rows.
- **Whisper**: `resolveFull` (plate text of the source, same-GUID plate, GUID name). `systemFilter` hides only the exact bounce for the whispered name within 6 s, at most 4 times. Retry outcome logged after 3 s.

## 8. v0.4 changes (addon v0.4, requirements v0.7)
- **Thanks wait** (Thanks.lua): `collect(g, buff)` is called from UNIT_AURA. The first buff from a giver creates an entry in `waiting` and a 2 s timer (`ns.THANKS_WAIT`); more buffs from the same person (`samePerson`) are appended (no duplicates). The timer calls `thank(giver, buffs)` once, in pcall. `thank` takes a list of buffs: `enqueue` appends them to an existing prompt; the item and the automatic message use `joinBuffs(list)`. `ns.SuspendThanks()` marks waiting entries dead.
- **Row lock** (Panel.lua): `ns.LockRows(sec)` / `ns.UnlockRows()` / `ns.ListLocked()`, `ns.ROW_LOCK = 1.5`. A row's PreClick sets `_merciCast` when the cast is allowed; PostClick locks the list (clears every row macro, dims the rows). `paintRows` does not arm macros while locked. A timer ends the lock; `UI_ERROR_MESSAGE` (Scan.lua) ends it early. PreClick during a lock clears the macro.
- **/merci why** (Scan.lua): prints "levels above/below me" (saved, and used via `ns.LevelLimit`), "rows (model)" and "rows (shown)" from `ns.PaintedRows()`; when listed > 0 and no row is shown it prints `ns.LastPanelError()` and does a forced refresh. `ns.LevelLimit` clamps (nil/NaN/text = no limit, >= 60 = no limit, < 0 = 0, floor).
- **Sets editor** (Editors.lua): `ed.expanded[setId]` (default empty = all collapsed). Per row: check, "+/-" button `r.btn` next to the name, name, count, warning, and (lazily made) `r.info`, `r.add`, `r.restore`. A shared pool of line blocks `ed.blocks`; each block carries `k.setId` and `k.index`, so any number of sets can be open. The locked set builds blocks with read-only text and never shows `r.add` / `r.restore`. `ed.cur` is the set opened last: New / Rename / Delete act on it.
- Version 0.4 in Core.lua and the .toc.

## 9. v0.4.1 changes (requirements v0.8)
- **Thanks on every class.** Checked: `Thanks.lua` never reads `ns.myClass` or `ns.CurrentBuff()` in the detect/choose/send path (only Buff Back on the prompt and the buff list use `CurrentBuff()`); `UNIT_AURA`, `CHAT_MSG_SYSTEM` and the slash command register unconditionally. A rogue simulation confirms a stranger's buff is thanked.
- **UNIT_AURA filter** (Thanks.lua): the `isFromPlayerOrPlayerPet ~= false` test is gone. Now: helpful (not false), source present, source is another player (`giverFrom`), and duration unknown or ≥ 120 s. Refused auras are logged by `auraWhy` (once a minute per reason).
- **Commands.lua**: `ns.Status()`; `/merci` with no words toggles the window only when the class has a buff, otherwise prints the status; `/merci status`.
- **Scan.lua** `/merci why`: adds "no buff to offer on this class; thanks still active" and a thanks line (on/off, mode, channel, ticked sets).
- Tools: `tools/mtest-rogue.lua` + `tools/mrun-rogue.py` (rogue with no buff).

## 10. v0.4.2 changes (requirements v0.9)
- **Title bar** (Panel.lua): the bar's OnEnter tooltip adds the buff's full name and "Right-click for settings.". `OnMouseUp` with RightButton calls `ns.OpenOptions()` unless in combat. Drag stays `RegisterForDrag("LeftButton")`.
- **Header**: `HEAD_H` 56. Row 1 (0–24): title "Merci" + Rescan + close. Row 2 (25–40): `panel.buffName` (`setBuffName`, truncates with "..." using `GetStringWidth` when wider than WIDTH-20). Row 3 (40–56): status. Rows start at HEAD_H.
- **Welcome** (Commands.lua, PLAYER_LOGIN): one `ns.Print` line, different for a class with no buff.
- **Shift-click**: `ns.ALT_BUFFS`, `ns.ALT_DEFAULT` (Data.lua). `ns.AltChoices`, `ns.AltChoice`, `ns.SetAltChoice`, `ns.AltBuff` (Settings.lua); storage `MerciDB.chars[playerGUID].shiftBuff`. `ns.MacroFor(full, main, alt)` builds `/cast [mod:shift,@target,help,nodead] ALT; [@target,help,nodead] MAIN`. `paintRows` and `rowPreClick` pass `altName()`. Row tooltip adds "Shift-click: <buff>". Options: a custom row with a cycling button (per character, not DUI profile).
- Version 0.4.2.

## v0.4.4 (Dec 8, 2026)
- Priest Shift-click choices add Power Word: Shield (id 17); priest default Shift-click buff = Power Word: Shield.
- LICENSE.txt added in v0.4.3 (MIT code; Zylbar's Blessings text (c) Zylbar, All Rights Reserved).

## v0.4.5 (Dec 8, 2026, requirements v0.10)
Built on v0.4.4 (priest Shield alternate, LICENSE.txt).

**Root causes**
1. **Shift-click and right-click cast nothing** (Zylbar: only the 1.5 s dimming). Rows set `type1`/`type2` and `macrotext1`/`macrotext2`, and chose the alternate with `[mod:shift]` inside the macro text. The secure button picks the action by button AND modifiers, so a Shift-click looks for `shift-type1`; and a `[mod:...]` condition inside a macro run by a click is not dependable. The Lua PreClick still ran, set `_merciCast`, and PostClick locked the list, which is why the list dimmed with no cast.
2. **Shift-click after the main buff**: `castable()` refused when `s.has == true` ("already has the buff"), and `paintRows` cleared the row's macro for `s.has == true`. The row model also counted such a row as "done" and dropped it after `DONE_LIMIT` ticks.
3. **Alternate casts not logged**: `UNIT_SPELLCAST_SUCCEEDED` only logged when the spell name equalled the main buff's name. A Thorns success was silent, and a click that produced nothing left only "List locked".
4. **Grammar**: the log built `name .. " is " .. why` with `why = "already has the buff"`, giving "X is already has the buff".

**Changes**
- **Secure attributes (Panel.lua `ns.ArmMacro(button, full, plainSpell, shiftSpell)`)**: `type1`/`macrotext1` = plain left-click (main buff); `shift-type1`/`shift-macrotext1` = Shift + left-click (alternate; or the same as plain when no alternate is set). No unsuffixed `type`/`macrotext`, and no right-click attributes (`type2`, `macrotext2`, `shift-type2`, `shift-macrotext2` are cleared). `ns.MacroFor(full, spell)` has no conditions. Rows and Buff Back register `LeftButtonUp` only; PreClick/PostClick ignore any non-left button, so a right-click never locks.
- **Dim "alt-only" rows**: `Describe` records `c.alt` and `c.hasAlt`. `ns.AltOnly(s)` = has main, alternate set, lacks alternate. Such rows stay listed (not "done"), dimmed (alpha 0.4), ordered after people who need the main buff (third sort key), and give way to them when the list is full. Their plain left does nothing; Shift + left casts the alternate. When the alternate lands, the row becomes "done" as before.
- **Guards**: plain click checks the main buff; Shift-click (with an alternate set) checks the alternate (`shiftCastable`). A refused click clears only its own attribute. The 1.5 s lock clears both and applies to Shift-clicks.
- **Result logging**: success matches the main buff or the alternate (by id, then name) and logs "You buffed X with <spell>." `ns.WatchResult(p)` logs "Click on X: no result seen for <spell> within 3 s." if nothing came back. An unknown UI error after a click is logged ("The game answered the click on X: <msg>"). Also on Buff Back.
- **Grammar**: reasons now read after the name: "X already has Mark of the Wild: not casting.", "X is out of range: not casting.", "X is not nearby any more: not casting."
- `/merci why`: "listed, has Mark of the Wild but not Thorns (dim, Shift-click casts Thorns)". Scan summary: separate count "has the main buff, Shift-click alternate left N".
- Version 0.4.5.

## v0.4.6 (Dec 8, 2026, requirements v0.11)
Zylbar's rule: **secondary (Shift-click) buffs have no effect on a target's state from Merci's point of view.** Only the main buff drives the list: after a plain click the person gets the check, the name dims, and the row is removed after the usual timeout, as before v0.4.5.

- **Removed** the v0.4.5 "has main, lacks alt stays listed" logic: `ns.AltOnly`, `wanted()`, the third sort key, step 2b (alt-only rows giving way), the alt-only summary count, and the `/merci why` wording. The list logic in Scan.lua is again the v0.4.4 logic (only `has` = main buff).
- **Kept** from v0.4.5: explicit `shift-type1`/`shift-macrotext1`, left-only clicks (right-click does nothing and never locks), the 1.5 s lock on Shift-clicks, alternate-cast logging, "no result seen", the grammar fix.
- **Shift-click on any shown row**, including a dimmed, checked row before it drops off: `RowSpells` arms `shift-macrotext1` with the alternate whenever the alternate is set and the person lacks it (`s.hasAlt ~= true`), whatever the main-buff state. `macrotext1` (plain) stays cleared once they have the main buff.
- **Already has the alternate**: `RowSpells` returns `shift = false`, and `ArmMacro` then leaves `shift-type1`/`shift-macrotext1` empty (before, a nil shift spell fell back to the plain spell, so Shift would have cast the main buff).
- **No state change from a Shift-click**: a successful alternate cast sets no cast backoff; error answers to a Shift-click (line of sight, out of range, stronger buff, too low level) are logged but set no backoff and no session skip. `p.shift` on the pending click tells the handlers.
- Version 0.4.6.

## v0.4.7 (Dec 8, 2026, requirements v0.12): mood-set strings in their own data file
- **Sets.lua** (new, listed in the TOC right after Core.lua): data only. `local _, ns = ...` then `ns.SETS_DATA = { { id, name, by, locked, on, warn, lines = { "text", { text = "...", sex = "female", join = false } } }, ... }`. A plain string is an Any line with defaults. The header comment explains editing for non-programmers (quotes, `\"`, `\\`, `\n`, tags, limits, `/reload`, the Zylbar lock and © Zylbar, what happens on a syntax error).
- **Loader** `ns.LoadBuiltinSets(data, sourceName)` (Data.lua) validates and fills `ns.BUILTIN_SETS` in the old shape, so Settings/Editors/Thanks are unchanged. It is called at the end of Settings.lua (it uses `ns.ulen`/`ns.usub`).
  - Skipped: a set without a usable id (letters, digits, `_`; not `u<number>`, which is reserved for custom sets), a repeated id, a line that isn't text.
  - Cleaned: control characters removed (`\n` kept as the text-line separator), each text line cut to 200 characters, at most 4 text lines, at most 30 lines per set.
  - Problems are stored in `ns.SETS_PROBLEMS`; `ns.SetsReport()` prints one chat line each, once, at PLAYER_LOGIN.
  - Missing or broken Sets.lua (a syntax error stops that file loading, so `ns.SETS_DATA` is nil): no built-in sets, one message. Custom sets and saved edits in MerciDB are untouched.
- **Lock:** `ns.LOCKED_IDS = { zylbar = true }`. A set is locked if the file says so OR its id is in that table, so `locked = false` in the file cannot unlock Zylbar's Blessings.
- **Saved user edits:** unchanged. An editable built-in set uses `MerciDB.sets[id]` once a copy exists (made on first read); otherwise the Sets.lua lines. The locked set always uses the file. Custom sets stay in `MerciDB.custom`.
- **Future separate addon `Merci_Sets`** (not built): it would set the global `MERCI_SETS` to the same table shape. The loader uses `MERCI_SETS` when it is a table, otherwise `ns.SETS_DATA`. Load order: Merci_Sets should load before Merci (e.g. Merci lists it in OptionalDeps, or it is enabled), so the global exists when Settings.lua runs.
- Version 0.4.7.

## v0.4.8 (Dec 8, 2026, requirements v0.13): Feeling Vulgar is opt-in with its own confirmation
- Vulgar is identified by its id `"vulgar"` (`ns.VULGAR_ID`), the id in Sets.lua.
- `MerciDB.vulgarConfirmed = true` is set only by `ns.ConfirmVulgar()`, which runs when the player presses **Enable** in the confirmation dialog.
- `ns.SetSelected(set)` for Vulgar = `setsOn.vulgar == true AND vulgarConfirmed == true`. So a fresh install, a saved "on" from before v0.4.8, or a Sets.lua / MERCI_SETS `on = true` never turns it on.
- `ns.SelectSet(set, true)` refuses Vulgar unless it is confirmed. Unticking Vulgar clears `vulgarConfirmed`, so the next enable asks again.
- The sets editor checkbox (`Editors.lua`): ticking Vulgar while it is off calls `ns.AskVulgar(onDone)`, a `StaticPopup` ("Enable the mood set Feeling Vulgar?" with the insulting-language warning, Enable / Cancel). Enable confirms and ticks; Cancel leaves it off. If no StaticPopup exists, it stays off with a chat line.
- `ns.ChosenSets()`: Chaos adds every set except Vulgar; Vulgar is added only if it is ticked and confirmed.
- The editor shows the Vulgar checkbox from its own selection only (not from Chaos) and does not dim it under Chaos.
- Options text for Chaos now says it excludes Feeling Vulgar unless ticked and confirmed.
- No change to say/emote behaviour.
- Version 0.4.8.

## v0.6.0 (Dec 9, 2026, requirements v0.14): the "1.1" features

### Load order
Core, Sets, Data, Settings, Log, Scan, Panel, Thanks, **Fade** (new), Editors, Options, Commands.
Fade.lua sits after Panel and Thanks (it reaches their windows through `ns.PanelFrame()` and `ns.PromptFrame()`) and before Options (Options builds its rows with `ns.FadeItems`).

### A. Fading (Fade.lua)
- `ns.FADE_PATH = { panel = "fadePanel", thanks = "fadeThanks" }`. Defaults in `ns.DEFAULTS` are Daylight UI's own (`Fade.DEFAULT`): `{ opacity = 1, mode = "never", alpha = 0, mouseover = true, target = false, targetEnemy = false, delay = 4.5 }`.
- `ns.JoinFade()` runs at PLAYER_LOGIN, after Panel.lua built the list. It needs `ns.me.RegisterFade` **and** `ns.moduleReady` (the settings must live in Daylight UI's profile for the engine to read them at `scope = "Merci"`, `path`). It registers:
  `me.RegisterFade({ key = "panel", scope = ns.NAME, path = "fadePanel", frames = fn, wake = fn })` and the same for `"thanks"`. Then `me.HushWithCampfire(true)`.
  `frames` returns a reused one-item table holding the window, or an empty one before the prompt exists (it is built the first time a thanks waits, and joins then).
- **Wake:** `ns.FadeWake(area)` sets `wakeUntil[area] = now + 1` (`ns.WAKE_SECONDS`); the `wake` function returns `now < wakeUntil[area]`. Daylight UI's engine asks it every 0.1 s, keeps the area shown while it is true, and fades it the area's Delay later.
  - Panel.lua `noticeNewPeople()`, after `ns.UpdateModel` in `RefreshPanel`: a slot key not present on the previous refresh wakes the panel.
  - Thanks.lua: an automatic send wakes the panel; `RefreshPrompt` showing a new item (`P.item ~= it`) wakes the prompt; PLAYER_REGEN_ENABLED with a queue wakes the prompt.
- **Combat:** unchanged `[combat] hide` drivers. Daylight UI only sets alpha, so a hidden window stays hidden; in a fight nothing of Merci shows.
- **No engine** (no DUI, no `RegisterFade`, or options on the fallback page): `ns.fadeJoined = false`; `ns.ApplyOpacity()` sets each window's alpha to its Opacity. It runs at login, when the prompt is built (`ns.ShowPrompt`) and on any `fade*` setting change (`ns.OnSettingChanged`). With the engine it does nothing (Daylight UI owns the alpha).
- **Options:** `ns.FadeItems(area)` returns the rows. With the engine: Opacity, Visible, Faded opacity, Show on mouseover, Show with a target, Only enemies, Delay (Daylight UI's wording and ranges; the rows after Opacity carry `fadeOnly = true` and are dimmed while Visible is Always). Without it: Opacity only. The fallback page skips `fadeOnly` rows and shows `unit = "%"` sliders as a percent, landing on the step.

### B. Line tags (Data.lua, Settings.lua, Thanks.lua, Editors.lua)
- A template is `{ text, sex, join, class, race, faction }`; the three tags are nil (everyone) or lower-case words separated by spaces ("druid paladin"), sorted.
- `ns.ParseTags(value)` splits a string (or a list) on non-letters after joining "night elf" / "blood elf", and sends each word to its kind: `ns.CLASS_WORDS` (the 9 classes, plurals), `ns.FACTION_WORDS` (alliance, horde), `ns.RACE_WORDS` (known races and aliases). Any other word of 3+ letters is kept as a race and returned as unknown.
- `ns.NormTag(value, kind)` keeps only that kind's words (used by the Sets.lua loader and `copyTemplate`, so saved lines keep their tags through `repairList`). `ns.SetTagsFromText(t, text)` fills all three from the editor box; `ns.TagText(t)` shows them back ("druid, alliance").
- The giver (Thanks.lua `giverFrom`) gains `race = ns.RaceWord(UnitRace 2nd value)` and `faction` from `UnitFactionGroup(unit)`, else your own faction. Secret or missing values become nil.
- `ns.TagsMatch(t, giver)`: every tagged kind needs the giver's value in its list. `ns.Pool` adds `and ns.TagsMatch(t, giver)` to the sex test, so untagged lines are always in and tagged ones only when they fit.
- `ns.Expand` first replaces `{a/b}` (no braces or slash inside) with a or b by the giver's sex (a when unknown), then the usual `{word}` tokens. `ns.EstimateLength` counts the longer word. `ns.SendAll` drops empty lines.
- Editor: block height 104 → 132 for the "Only for:" row (label, box 220 px, hint). Typing updates the tags at once; leaving the box shows the cleaned words. Locked set: no box; the read-only meta line adds "Only for: …".
- `ns.MigrateV06()` (once, `MerciDB.migrated06`): for each set in `ns.NEW_LINES_V06` (Feeling Silly), lines the shipped set has but the saved copy lacks are appended (up to 30).

### Tests
- `tools/mmock.lua`: `UnitRace`, `UnitFactionGroup` (`PLAYER_FACTION`, default Alliance); DUI view `RegisterFade` (records `FADE_DEFS[key]`) and `HushWithCampfire` (`HUSHED`), both left out with `NO_FADE`; "Fade" in the load list.
- `tools/mrun2.py` has a fourth mode, `dui-nofade` (an older Daylight UI without `RegisterFade`).
- `tools/mtest2.lua`: v0.6.0 sections for tags, Vulgar unaffected, the migration, the editor box and the fade. `tools/mtest-rogue.lua`: fade and tag checks on a rogue.

## v0.6.0, later on Dec 9 (requirements v0.15): Timeout for the thanks prompt
- Setting `promptTimeout` (default 10, 0–15, step 1), Thanks page > "Thanks" group, right under "Thanks mode"; label "Timeout (seconds)". Same row on the fallback page.
- Each queue item has `left` (seconds left), set to the Timeout the first time it is shown (`ns.TimeoutStart(it)`, at the end of `RefreshPrompt`). A ticker every 0.25 s (`C_Timer.NewTicker`) calls `ns.TimeoutTick(0.25)`, which subtracts from the shown item (`queue[1]`) only.
- Paused when `promptVisible()` is false (combat, or the inside not visible, which includes the outer window hidden by the `[combat] hide` driver) or `promptHovered()` (IsMouseOver on the inside frame, whose rectangle holds its buttons).
- At 0: log line, then `ns.SkipPrompt()` (dismissed: handled, cooldown starts). RefreshPrompt then shows the next item, which gets its own full countdown, or hides the inside when the queue is empty. The ticker stops when the queue is empty or the Timeout is 0.
- `ns.TimeoutChanged()` on a `promptTimeout` change: every queued item gets the new value.
- `ShowPrompt` now shows the outer window again if it is hidden out of combat (a new thanks brings the box back).
- Fade: the prompt is no longer registered with `me.RegisterFade`, and its group is "Opacity (thanks prompt)" with only Opacity. `ns.ApplyPromptOpacity()` sets the prompt's alpha always (Merci owns it); `ns.ApplyOpacity()` does the list only when Daylight UI's fade doesn't. The prompt wake calls are removed.
- Tests: `tools/mmock.lua` gets `IsVisible` (false when the frame or a parent is hidden) and records each frame's parent. The timeout section in `mtest2.lua` steps the countdown by calling `ns.TimeoutTick(0.25)` (the mock's tickers only fire on the 2 s Tick).

## v0.6.1, Dec 9: secret values in UNIT_AURA, self buffs, level checks
Found in a real Forever log of 0.6.0: `attempt to perform boolean test on field 'isFullUpdate' (a secret boolean value, while execution tainted by 'Merci')` dozens of times an hour, and buffs from other players logged as "no source".
- **Rule:** nothing that may be secret is tested (`if x`), compared, indexed, used as a key or concatenated raw. Fields are read with `ns.plainBool / plainNum / plainStr / plainTable`; `type()` is the only thing used on a maybe-secret (to tell "absent" from "hidden"). The event's `unit` argument is checked the same way (`plainStr(unit) ~= "player"`).
- **Thanks.lua UNIT_AURA** now: (1) `plainBool(info.isFullUpdate) == true` = a real full update: baseline, ignore. (2) A plain `addedAuras` list: each aura goes to `processAura` (under `pcall`); its `auraInstanceID` joins `known`. (3) `addedAuras` absent from a plain update: nothing new. (4) The whole update, or its list, or one aura in it, is secret/nil: `rescan()` lists the player's buffs (`C_UnitAuras.GetUnitAuraInstanceIDs("player","HELPFUL")` + `GetAuraDataByAuraInstanceID`; else `GetAuraDataByIndex`) and processes the ids not in `known`. `known` is a baseline (`ns.AuraBaseline()`) taken at PLAYER_ENTERING_WORLD, on full updates and during the 5 s login quiet, and kept up to date from readable updates (removals too). A listing skips a buff that the game says started more than 15 s ago.
- **processAura:** a source of `player`, `pet` or `vehicle`, or a caster GUID equal to your own, is your own buff: debug line only (it used to log "the giver (player) could not be read as another player"). No `sourceUnit` (nil or secret): ask `C_UnitAuras.GetAuraCasterGUID("player", id)`; with a plain GUID, `giverFromGuid` finds a unit token showing that GUID (target, focus, mouseover, party1-4, nameplate1-40) and uses `giverFrom`, else `GetPlayerInfoByGUID` supplies name, class, race and sex. No source and no GUID: "no source (a world buff...)" when the field is nil, "the game hides who cast it (secret)" when it is secret.
- **Not possible:** `COMBAT_LOG_EVENT_UNFILTERED` is restricted for addons on Forever (registering it raises ADDON_ACTION_BLOCKED), so Merci never registers it. A secret `sourceUnit` can't be resolved, compared or passed on by tainted code.
- **Scan.lua:** your own level unreadable (secret) used to count as level 1, so everyone looked "too far above you"; the above/below checks are now skipped when it can't be read. The scan summary says which levels were compared ("too far above you 1 (you are level 40, limit 5 above)") and explains "rows shown N" next to "listed 0" (the window holds a row a few ticks after its person leaves the scan).
- **Tests:** `tools/mmock.lua` has `PLAYER_AURAS`, `C_UnitAuras.GetUnitAuraInstanceIDs / GetAuraDataByAuraInstanceID / GetAuraDataByIndex / GetAuraCasterGUID` (`NO_AURA_LIST` removes the list function). A Lua `if` cannot fail on a mock secret, so the secret-boolean case is tested by behaviour (a secret `isFullUpdate` must not stop the update being read) and by a source check that `Thanks.lua` has no `if info.` test. New section "v0.6.1" in `mtest2.lua`.

## v0.6.2, Dec 10: the thanks cooldown only for a thanks that was sent, and the Look page

**A) Cooldown.** Before, `thank()` started the per-person cooldown when a thanks was queued, and `finishItem()` started it again for every way a prompt could end (send, X, Skip, Escape, timeout). A thanks that timed out therefore blocked that person's next buff for 10 minutes (seen in the 0.6.1 log: Elaine Adegan, 07:14:43 timed out, 07:17:22 "Thanks cooldown"). Now:
- The cooldown starts only when a line was actually sent: in the Automatic path after `ns.SendAll` returns true (it now returns false when nothing could be sent), in `ns.SendFromPrompt` for whisper, guild and party, and for Say/emote at the first line sent.
- `finishItem(it, sent)` / `nextItem(sent)`: a dismissal (X, Skip, Escape, timeout) sets only `dismissedAt` (a 5 second guard, `ns.DISMISS_GUARD`) so the very same buff reported twice by the game cannot bring the box straight back. A real new buff after that is offered again.
- `enqueue` merges a new buff into any thanks of the same person that is still waiting (no 5 second limit any more; buff names already listed are not added twice), so repeat buffs while a prompt is pending never stack prompts.

**B) Look page** (`Look.lua`, page id `look`, "Look" under Plugins > Merci). Two tabs (card `tab` field): "Merci window" (the buff list, area `panel`) and "Thanks window" (area `thanks`), each with the cards: a head card with a Preview button, Timing (the old Opacity and fade rows, moved here), Size, Text, Background and border. Daylight UI draws the tab row, the Reset page button, the card columns, pill switches and gradient sliders itself.
- Settings: `panelScale`, `listSize` (Max shown), `panelGrow` (down | up), `panelFlip`, `panelFont`, `panelTextSize`, `panelNameColor` (class | white), `panelBg`, `panelBgAlpha`, `panelLook` (DUI look table); `thanksScale`, `thanksFont`, `thanksTextSize`, `thanksNameColor`, `thanksBg`, `thanksBgAlpha`, `thanksLook`.
- Text: `ns.LookText(area, fs, role)` registers a text; `ns.ApplyText` sets font file (`API.FontFile`) and size (the body size setting is 13; every role moves by the difference from 13) starting from what a Daylight UI text of that role looks like now (read from a probe text Merci never changes), so Daylight UI's own font choice, outline and size stay the base. `OnStyleChanged` re-applies after Daylight UI repaints.
- Size: scale uses `me.SetMoverScale` when Daylight UI's mover owns the frame, else `SetScale`; at login a scale of 100% is not applied, so a size set earlier with the mouse wheel on the mover handle survives. Grow direction and flip are done by `layoutRows(used)` in Panel.lua (rows are re-anchored; out of combat only). Changes made in a fight wait for `PLAYER_REGEN_ENABLED`.
- Background and border: `ns.LookSkin(area, frame, base)` skins with `{ look = { "Merci", area.."Look" }, noBackground }`. The rows are Daylight UI's own `Options.LookRows`, and the defaults come from `Style.LookDefaults()`. These two are Daylight UI internals, not promised API, so both are checked at load; without them the card has a plain Background switch and a Background opacity slider (`BgAlpha`). Without Daylight UI `ns.Skin` draws a backdrop with that opacity.
- Preview: `ns.PreviewPanel()` paints five sample people for 8 seconds (rows get no macro; the real list is untouched); `ns.PreviewPrompt()` shows a sample thanks (`it.preview`): Send closes it without sending, no Buff Back macro, no cooldown. A real thanks waiting in the box comes first.
- Tests: `mmock.lua` gained `SetFont/GetFont`, `SetScale`, `ClearAllPoints`, DUI `SetMoverScale`, `API.FontRow/FontFile/Font`, `Style.LookDefaults/LookOf`, `Options.LookRows`; `NO_LOOK` and `NO_MOVERSCALE` remove them (`mrun2.py dui-nolook`, `dui-nomoverscale`). New sections "v0.6.2" in `mtest2.lua`.

## v0.6.2, later on Dec 10: bare /merci always opens the list, /merci reset (not yet released)

- Bare `/merci` was a toggle (`TogglePanel`: flip the saved `MerciDB.hidden`). If the window was "shown" but invisible (Daylight UI's fade/campfire hush at alpha 0, a saved hidden state the player could not see), the toggle hid it and nothing appeared or was printed. It is now `ns.OpenFromCommand` in the new `Open.lua`: it always opens, never hides. `/merci hide` hides.
- Every bare `/merci` logs one line: what it did, the window before and after (shown, visible, alpha, scale, point) and the saved values (hidden flag, enabled, opacity, fade mode, scale, campfire state). If it can't open (combat, a group, an instance, quiet...) a chat line says why. The slash handler is wrapped in pcall; an error is logged and said in chat.
- An explicit open: clears the saved hidden flag, lifts a saved `enabled = false`, sets an Opacity of 0% back to 100%, centers the window when its place is off the screen, and keeps the fade awake for 30 s (`ns.PanelWake`, used as the fade's `wake`).
- `/merci reset`: centers both windows (DUI `ResetMover` when the mover owns them, then CENTER), scale and opacity 100%, clears hidden, enabled=false, fade modes.
- Not proven: the real cause. Suspects that fit "restart did not fix it, /merci options and /merci log work": the saved hidden flag, a saved enabled=false, a saved Opacity 0%, a saved fade mode, and DUI's campfire hush (the log shows "Welcoming Campfire"). The new log line will show which.

## v0.6.2, later still on Dec 10: campfire rest is not an inn

- `ns.Gate` (Scan.lua): "at an inn" needed `IsResting()` outside a city and `quietAtInns`. On Forever campfires make you rested, so a campfire counted as an inn and the list stayed hidden with no message (bare `/merci` called `RefreshPanel` without `manual`, so the gate reason was never printed). Now: campfire aura on you (`ns.AtCampfire`: spell ids 1229739, 1289723, 1229741 or the names, read secret-safely from the player's buff list, plus Daylight UI's campfire scene state) means not an inn; otherwise an inn needs a sign (`ns.AtInn`: subzone/minimap text contains "inn"/"tavern", or the hearthstone bind equals the subzone). Unknown = not an inn.
- Bare `/merci` (Open.lua) prints the gate reason in chat with what to change; quiet gates are never overridden.
