# Merci: Requirements Summary (Draft 0.16, Dec 10, 2026; addon 0.6.2)

A DaylightUI plugin for World of Warcraft: Forever (client 1.60.1) that helps you buff strangers you pass and thank people who buff you.

Tags: **[proven]** shown by MerciProbe in game on Dec 8 · **[decided]** agreed with Zylbar · **[verify]** built, needs an in-game check on Forever · **(proposed)** not built yet.

## Changelog
v0.9 (Dec 8, after v0.4/v0.4.1 were confirmed in game on the rogue: automatic thanks 2 s after a buff, a custom Sad line and settings saved across sessions, per-set expand/collapse working). Addon v0.4.2:
- **Title tooltip and right-click (item 68).** The title-bar tooltip adds "Right-click for settings." Right-clicking the title opens Merci's options through the existing path (DUI `API.OpenOptions`, then the fallback page). It is ignored in combat. Ctrl+drag (and plain drag without the DUI mover) is unchanged: dragging is registered for the left button only.
- **Welcome line (item 69).** One chat line at login. With a buff: "Merci 0.4.2 loaded. Tip: make a macro with /merci and put it on an action bar to open the buff list." On a class with no buff: "… Your class has no buff to offer, so /merci shows Merci's status. Thanks still works."
- **Buff name on its own line (item 70).** The header row has "Merci" at top left and Rescan at top right; the buff name is on a second line, the status on a third; the rows move down (header height 40 → 56). The full name is also in the title tooltip. If a name is wider than the line it is shortened with "..." (checked with the font string's width).
- **Shift-click alternate buff (item 71).** A per-character "Shift-click buff" choice (button that steps through "None" and the class's other buffs), in Buffing options. Default Thorns for druids, None otherwise. The macro becomes `/cast [mod:shift,@target,help,nodead] ALT; [@target,help,nodead] MAIN` with the same target and restore lines. The list is still driven by the main buff. An alternate that isn't known (or is the main buff) is not used. Row tooltip adds "Shift-click: <buff>". The click lock clears the whole macro, so shift-clicks are locked too.

## Changelog (earlier)
v0.8 (Dec 8, after the v0.4 test on the rogue "Zylbar": `/merci` did nothing, and a bunch of buffs came in with no thanks sent). Addon v0.4.1:
- **Rule: thanks works on every class** (item 65), including rogues and warriors who have no buff to give. The buff list and the thanks are separate: a class with no buff only loses the list.
- **Found:** no class gate exists in the thanks path. The thanks event code, the 2-second merge, the send and the slash command register and run for a rogue in the simulation, and a stranger's buff produces an automatic whisper. The one thing that dropped buffs was the aura filter `isFromPlayerOrPlayerPet ~= false` in Thanks.lua (present since v0.1). Documentation says the flag means "applied by ANY player or a player's pet", so it should be true for other players' buffs; MerciProbe found it false for world buffs. v0.4.1 removes that test and decides by the source unit: a source that is another player. Buffs with no source (world buffs) are still ignored, and so are your own (source = you).
- **Refused auras are logged** ("Buff on you not thanked: <reason>", each reason at most once a minute): no source, lasts under 2 minutes, giver unreadable, within 5 s of login/zone, aura data unreadable. So the next log shows why no thanks went out.
- **Duration unknown** (secret/nil) no longer drops the buff; only a known duration under 120 s does.
- **`/merci` on a class with no buff** prints a status (buff list: none on this class, thanks on/off, mode, channel, chosen sets) instead of silently doing nothing. New `/merci status`.
- **`/merci why`** says "no buff to offer on this class; thanks still active" and shows the thanks settings and ticked sets.
- The buff list panel stays hidden on a class with no buff.

## Changelog (earlier)
v0.7 (Dec 8, after Merci v0.3 in-game test: the buff, Quiet, cooldown and Automatic loops work; the owner will first release a beta to the Daylight community only, not all of CurseForge). Addon v0.4:
- **2-second merge per giver (item 60).** After the FIRST buff from a person, Merci waits 2 seconds, collects every buff that same person casts in that window, and makes ONE thanks (one line chosen, one message or one prompt). The 10-minute per-person cooldown, Approved and Automatic modes and the prompt behave as before. (Owner: "Maybe 2 second wait".)
- **Row click lock (item 61).** After a list row is clicked, the whole list is locked for about 1.5 seconds (all row macros cleared, rows dimmed), or until the game answers the cast with an error. This stops the double-click "Spell is not ready yet" (second click during the global cooldown).
- **`/merci why` prints the live rows (item 62)**: the list's data ("model") and the row frames you can see ("shown", with greyed/locked ones marked), and, if people are listed but no row is shown, the last panel error plus the rows after a Rescan. It also prints "levels above me" and "levels below me" as saved and as used.
- **Expand / collapse per set (item 63).** Each mood set has its own "+" / "-" button next to its name in the options; all sets start collapsed; several can be open at once. Add line, Restore defaults and the line editor are inside an opened set. Zylbar's Blessings stays read-only: no add, edit, delete, restore or copy.
- **"Too far below you" (item 64)**: code check, see below. The saved level limits are clamped when used (below 0 = 0, not a number = no limit, 60 or more = no limit).
- Version 0.4 in the .toc.

## Changelog (earlier)
v0.6 (Dec 8, after Merci v0.2 in-game test: the buff list "keeps refreshing" but is "always empty" at the Lakeshire campfire with unbuffed strangers nearby; the thanks prompt didn't clear after sending and reopened when closed; the Quiet button didn't work):
- **Empty buff list (top priority).** Diff of v0.1 and v0.2 scan/model/panel code: no regression in the filters or the slot model; v0.2 added the hover freeze, which returned before filling empty slots, so an empty list under the mouse stayed empty until the mouse left (Rescan overrides it). v0.3 (addon) fixes: empty slots are filled even while hovered; the full name is also read from other plate fields, a GUID cache and `GetPlayerInfoByGUID`; "Levels above me" defaults to no limit (60) with a one-time migration (a level-5 player next to a level-11 player was hidden by the old default of 5). A separate v0.3 code slip was caught in simulation: a footer frame-level loop ran before the rest of the panel was built, and an error there left the panel half built, so every refresh failed and the list stayed empty. That loop now runs last, inside pcall, and panel/build errors are always written to the log.
- **Scan summary** (always on Rescan, and automatically when nothing is listed while plates are visible): plates visible, player plates, listed, skips by reason (NPC, yourself, not friendly, dead, no full name, level unknown, below min level, too far above/below, class skipped, PvP, session skip, buff state unknown), of the listed already buffed / out of range, and where the full name came from.
- **`/merci why`**: gate, buff, your level, filter settings, and for each visible nameplate its name, level and the exact reason it is listed or skipped; the rows.
- **No flicker** when nothing changed: status text, panel height, panel/row show/hide and the row macros are only touched when they change; the post-combat/zone refresh no longer shows the panel before deciding.
- **Thanks prompt**: after sending, or X / Skip / Escape, the prompt hides and that giver is finished (cooldown starts under every alias: GUID, full name, first name). It reopens only for a new giver. Cause found: the visibility state driver "[combat] hide; show" re-showed the window; now "[combat] hide", and the visible pieces live in an insecure child that Merci hides and shows.
- **Quiet button**: the click path is wrapped so errors are logged; the button label becomes "Wake"; the status shows "Quiet — m:ss" with a live countdown; quiet ends on its own; thanks prompts and Automatic sends are suspended while quiet (Thanks.lua had its own login-quiet timer, so Quiet never reached it); `/merci quiet N` and `/merci wake` do the same; log "Quiet for N min." and "Awake.".
- **Thanks Mode default Automatic**, with a one-time migration of the old "approved" default.
- **Whisper by full name first**; a bounce "No player named 'X' is currently playing." for the name Merci just whispered is hidden while a retry is possible (narrow, time-limited chat filter) and the line is retried with another name form; the outcome is logged.
- **Mood set order and names**: Zylbar's Blessings, Feeling Happy, Feeling Silly, Feeling Sad or Defensive, Feeling Angry, No Manners, Feeling Vulgar. New vulgar warning text.
- Version 0.3 of the addon.
v0.5 (Dec 8, after Merci v0.1 in-game test: DUI integration and buffing work; 15 Fortitudes by full name in about 2 minutes):
- **Mood sets replace the per-channel template lists** as the source of thanks lines (items 24–26, 24a–24k). Seven built-in sets ship (24d); "Zylbar's Blessings" is locked read-only for everyone (24e). The v0.1 generic defaults are gone; v0.1 per-channel user templates migrate to a custom set "My Lines" (24j).
- Better default list position, right side at mid-height (13a). Ctrl+drag on the title bar moves the list and saves to DUI's own position store (13b).
- Rescan button on the title bar, and the list also updates when a nameplate appears or goes, throttled to about 0.3 s (13c, 13d). The 2 s poll stays.
- Stable rows: rows keep their slots, new players fill empty slots, no reflow, and the list freezes while the mouse is over it (15e).
- A greyed (out of range) row never casts: it flashes and logs (15f).
- Version 0.2 in the .toc.

v0.4 (Dec 8, after MerciProbe v0.3–v0.5 tests):
- Casting is by full name through a secure macro; nameplate-token casting doesn't work (items 14a–14d).
- Minimum target level 10 (item 6a). Group buffs count as "already has" (item 4a).
- Error handling: "more powerful spell" skips that player for the session; line of sight backs off ~15 s; low-mana warning (items 15a–15c).
- The nearby list is debounced (item 15d).
- Who buffed you comes from `aura.sourceUnit`; world buffs are ignored (items 23a–23b).
- Thanks mode Approved/Automatic with a 10-minute per-person cooldown (items 29, 34).
- The do-not-thank list takes names and whole classes, stays separate from the buffing skips, and can include your Blizzard Ignore list (item 35).
- Random thank-you messages are first-class (Zylbar: "a unique and super attractive feature"): each channel has its own editable list of templates, picked at random without repeating the last one, with tokens {name}, {fullname}, {buff}, {class}, {level} and RP-flavored defaults (items 24–26, 31).
- Login noise spells are suppressed (item 40a). Ranks: Forever downranks by itself (item 11–12).
- Items 47–49 ("to be decided by testing") are answered and moved into the findings.

v0.3: back and forward arrows on the thanks prompt in the cycle and random custom modes.
v0.2: Zylbar's thanks spec (23–33) and survey features (34–46).

## Findings proven in game (MerciProbe, Dec 8)
- F1 [proven] `C_NamePlate.GetNamePlates()` plates have a nil `namePlateUnitToken`; the direct tokens `nameplate1`..`nameplate40` work.
- F2 [proven] For strangers `UnitName` gives only the first name; the nameplate text holds the full "First Last".
- F3 [proven] Level, class, `C_Spell.IsSpellInRange`, buff presence and `UnitGUID` of nearby players are readable (not secret) out of combat.
- F4 [proven] Friendly player plates are controlled by the CVar `nameplateShowFriendlyPlayers` (`nameplateShowFriends` doesn't exist on Forever).
- F5 [proven] A secure button with `unit1 = nameplateN` never casts (no event, no error), even in range.
- F6 [proven] A secure macro by full name casts: Fortitude (1244) and about 20 Mark of the Wild (6756) landed. The previous target came back as specified (Zylbar confirmed).
- F7 [proven] Forever downranks by itself (1244 → 1243 on a low target). Level-1 targets still fail with "Target is too low level".
- F8 [proven] `UNIT_AURA` `aura.sourceUnit` is a `nameplateN` token when the giver has a visible plate (Timmy Blisters, Oneus Anzigast named with full name and GUID).
- F9 [proven] World buffs such as Might of Stormwind (460939) have a nil source and `isFromPlayerOrPlayerPet = false`.
- F10 [proven] Login `UNIT_SPELLCAST_FAILED_QUIET` spells 1282612, 1305967, 1305992 are internal talent setup; 836 is LOGINEFFECT.
- F11 [proven] Errors seen: "A more powerful spell is already active", "Target not in line of sight", "Not enough mana", "Out of range", "Target is too low level".
- F12 [proven] `DaylightUI.API.Skin` dresses a plain frame.

## Platform
1. Merci is a DaylightUI plugin. It requires DaylightUI, uses DaylightUI's look, and puts its settings in DaylightUI's options window under Plugins > Merci (also `/merci options`).
2. Merci's TOC targets Interface 16001. It uses only original code, with no DaylightUI code copied.
2a. [decided] If a DaylightUI call Merci uses is missing, Merci keeps working without it (plain frames, a Blizzard Settings page for the options, its own saved settings in `MerciDB`).

## Finding buff candidates
3. Merci finds nearby friendly players through friendly nameplates, walking `nameplate1..40` directly (F1).
3a. [decided] If friendly player plates are off (F4), Merci says so and offers to turn them on.
4. A candidate must be a friendly player, in spell range, and missing the selected buff.
4a. [decided] A group version of the buff (Prayer of Fortitude, Gift of the Wild, Arcane Brilliance, Greater Blessings) counts as "already has".
5. Merci skips players more than N levels above you (default 5, configurable).
6. Merci skips players more than M levels below you (configurable).
6a. [decided] Merci skips targets below a minimum level, default 10, configurable ("before that real players should be in their starting zones").
7. Merci skips classes you've chosen to ignore.
8. Merci skips PvP-flagged players (optional, on by default).
9. Merci never lists someone whose details the game hides from addons.

## Buffs and ranks
10. Buff choices match your class and are detected from what you know: Priest Power Word: Fortitude; Druid Mark of the Wild, Thorns; Mage Arcane Intellect; Paladin Blessings. Data-driven.
11–12. [decided, changed] Forever picks the right rank for a lower target by itself (F7), so Merci casts the buff by name and the rank picker is dropped for now. The minimum level (6a) avoids the level-1 failures.

## Popup panel
13. A movable DaylightUI-styled popup shows 1–5 candidates (configurable). It can be moved with `/dui unlock` (or dragged when DaylightUI's movers aren't there).
13a. [decided] Default position: right side of the screen at about mid-height, clear of the action bars (v0.2: `RIGHT`, 130 px in, 30 px below centre). The best default will come from player feedback. A position the player has already set is kept.
13b. [decided, verify] Ctrl+drag on the list's title bar moves it without unlocking DUI. It is saved to DUI's own position store through `me.SaveMover("panel")` (DUI 1.25+), so the Unlock Frames handle and the Ctrl+drag always agree. Older DUI without `me.SaveMover`: Merci keeps its own copy in MerciDB. Without a DUI mover, a plain drag on the title bar works. No moving in combat.
13c. [decided] A **Rescan** button on the title bar does a full update at once, even while the mouse is over the list.
13d. [decided] The 2 s poll stays. In addition the list updates when the game reports `NAME_PLATE_UNIT_ADDED` or `NAME_PLATE_UNIT_REMOVED`, throttled so that at most one extra update happens about every 0.3 s however many plates change.
14. Each candidate is a button showing name, level, and class. Clicking it casts the buff on that person.
14a. [proven] The click runs a secure macro: `/stopmacro [combat]`, `/targetexact First Last`, `/cast [@target,help,nodead] <Buff>`, then `/targetlasttarget`.
14b. [proven] If you had no target before the click, the last line is `/cleartarget` instead. This is decided just before the click, out of combat.
14c. [proven] The full name comes from the nameplate text (F2). A candidate without a readable full name isn't listed.
14d. [proven] Nameplate-token casting doesn't work (F5) and isn't used.
15. A buffed or clicked candidate drops off the list.
15a. [decided] After "A more powerful spell is already active", Merci skips that player (by GUID) for the rest of the session.
15b. [decided] After "Target not in line of sight", Merci backs off that player for about 15 seconds.
15c. [decided] Merci warns when your mana is below a threshold (configurable, default 20%).
15d. [proven need, decided] The list is debounced: a row stays until its player has been missing or out of range for 3 ticks (2 s each), and a buffed player shows a check mark for 2 ticks before the row is reused.
15e. [decided] Stable rows (in busy places such as Stormwind between the Auction House and the bank the list jumped too much to click):
   - A row keeps its slot. Someone leaving does not move the rows below them up (no reflow).
   - New players fill empty slots only.
   - While the mouse is over the list, no occupied row is removed or replaced: the list is frozen. v0.6: an **empty** slot may still be filled while hovered (filling an empty slot moves nobody), so the list can't stay empty just because the mouse is over it. The facts on each row (range dot, check mark, "gone?") still refresh. When the mouse leaves, the list catches up at once.
   - The Rescan button (13c) overrides the freeze.
15f. [decided] A greyed row never casts. A row whose person is out of range (or no longer nearby, or already buffed) has its macro cleared: out of combat the secure button's attributes can be changed, and Merci is off in combat anyway. Clicking such a row flashes it red and writes a line to the log ("X is out of range: not casting."). Range is checked live at the moment of the click, so a row that was in range a second ago but isn't now also doesn't cast, and a row that just came into range does. Rows that are only waiting out a short back-off after a failed cast stay clickable. (Extension beyond the ask: "already buffed" and "gone" rows are blocked the same way.)
16. Casting always needs your click or keypress. Blizzard doesn't allow automatic casting.

## Quiet and auto-disable
17. The popup has a "Quiet for X minutes" button with a spin control (default 5).
18. There are options to stay quiet in cities and when resting at an inn (off by default).
19. Merci disables itself in combat and while dead, and (options, on by default) in a group or raid and inside instances.

## Nameplates
20. At login, if friendly nameplates are off, Merci warns that it's paused.
21. The warning has a "Turn them on" button, plus an option (off by default) to turn friendly nameplates on automatically at login.
22. Merci pauses and resumes on its own when nameplates are switched off or on.

## Thanking people who buff you
23. Merci detects buffs that other players cast on you.
23a. [proven] The giver comes from `UNIT_AURA` `aura.sourceUnit` (a `nameplateN` token, F8): full name from the plate, GUID, class.
23b. [proven] Buffs with no source, or with `isFromPlayerOrPlayerPet = false`, are ignored (world buffs, F9). So are your own buffs.
24. [decided, key feature, v0.5] **Mood sets** are the source of thanks lines (they replace v0.4's per-channel lists). A set is a named list of templates. Players choose which sets thanks are drawn from: tick one set, several, or "Chaos (all sets)".
24a. [decided] A template (a "line" of a set) keeps every v0.4 feature: up to 4 text lines of 200 characters (25a–25f), the Any/Female/Male tag (25g), joined or separate lines, and the tokens (31). Limit: **30 lines per set** (v0.4: 30 per channel).
24b. [decided] Pick: uniform over all usable lines of all chosen sets (so a set with more lines is drawn more often), where usable means the line's gender tag matches the giver's sex (an unknown sex only matches "Any"). The same line is never picked twice in a row (unless it is the only usable line). The v0.4 message modes (26) still apply to the pool: Random (default), Cycle, Fixed.
24c. [decided] **No usable line = no thanks.** If no set is ticked, the ticked sets are empty, or have only lines for the other sex, Merci sends nothing, shows no prompt, and writes a log line ("No thanks sent to X: the chosen sets have no line for them."). It does not use up the person's cooldown. This also holds in Automatic mode.
24d. [decided] Built-in sets (default selection in brackets), lines exactly as supplied by Zylbar with two typo fixes ("lover a a" to "lover of a", "somthing" to "something"), trailing spaces trimmed, all other spelling and slang kept:
   - **Zylbar's Blessings** (by Zylbar; locked; ON): the goats-and-camels line; the 4-line Female-tagged blessing sent as separate lines; the "valley of the shadow of death" line.
   - **Feeling Happy** (ON): 4 lines.
   - **What Manners - Feeling Sad or Defensive** (off): 4 lines.
   - **No Manners** (off): 4 lines.
   - **Bad Manners - Feeling Angry** (off): 4 lines.
   - **Feeling Vulgar** (off): 3 lines. A warning is shown next to its checkbox: "Crude lines sent to strangers can get you reported; most players see them as **** with the profanity filter."
   - **Feeling Silly** (off): 5 lines.
   - The v0.1 generic defaults are removed.
24e. [decided] **Zylbar's Blessings is fully read-only in game, for everyone.** The only thing a player can do with it is tick or untick it. There is no add, edit, delete, restore, rename, or copy-to-custom control; its lines are shown as plain text with a lock icon and the credit "by Zylbar". It is always loaded from shipped code (Sets.lua) and never from SavedVariables, so edited saved data cannot change its lines (a saved record claiming to be a built-in set is ignored). The code paths that change a set also refuse it. [verify] the lock texture `Interface\Buttons\LockButton-Locked-Up` exists on Forever. Honest limit: addon files are plain text, so someone can edit their own local copy of the addon; they can't change what other players' copies send.
24f. [decided] Every other built-in set is editable: add, edit and delete lines. Edits are saved in MerciDB (a copy made the first time the set is read). "Restore defaults" is per built-in set, asks for a second click to confirm, and puts that set's shipped lines back.
24g. [decided] Players can create, rename and delete their own sets (up to 20, names up to 32 characters, unique ignoring case). A set may be empty. Deleting asks for a second click. A new set starts ticked.
24h. [decided] The thanks options show: a checkbox per set (with lock icon, credit, line count, and an Edit/View button), the "Chaos (all sets)" option, then the editor for the set picked. Chaos draws from every set, ticked or not, including Feeling Vulgar (the option's help says so); ticks are shown dimmed while Chaos is on.
24i. [decided] The output channel (27) is still chosen separately (setting and per prompt). Lines are not tied to a channel. Note: emotes are prefixed with your name by the game, so a first-person line reads oddly as an emote; the lines are the player's choice.
24j. [decided] Migration: on the first login of v0.2, any v0.1 per-channel templates move into one custom set named "My Lines" (merged across channels, duplicates removed, capped at 30, ticked). Untouched v0.1 generic defaults are dropped, not migrated. The old table is kept once as `templatesV01` for safety.
24k. Storage: which sets are ticked, edited built-in sets, and custom sets live in MerciDB (not in DUI's profile, so they don't follow DUI profiles). 7 built-in sets plus 20 custom, 30 lines each, is a few tens of KB.
25. [decided] Lines are edited in the options panel: add, edit, delete and preview (the preview fills the tokens with a sample giver). (Not for the locked set, 24e.)
25a. [decided] Up to 200 characters per text line, 4 text lines per template, 30 templates per set. The editor enforces the limits and shows a character counter (e.g. "2 lines · 87/200 · filled ~131/255").
25b. [decided] Printable characters only: control characters and tabs are stripped (a newline is kept only as the line break of a multi-line template, 25f). No other content filter.
25c. [decided] When sending, "|" is escaped as "||" (chat reserves pipe codes). If the final message after token expansion is longer than 255 characters (the chat limit), it is trimmed at the last word boundary that fits.
25e. [decided] The counter also estimates the length after tokens are filled in, assuming 24 characters for `{name}` / `{fullname}`, 2 for `{level}`, and the real lengths of the longest buff name and class name. It turns to a warning when that estimate could pass 255. (The 255 trim in 25c stays as a safety net.)
25f. [decided] Multi-line templates: a template may have up to 4 lines, each at most 200 characters.
   - By default the lines go out as separate chat messages about 1.5 seconds apart.
   - A per-template switch "Join lines" sends them as one message joined with a space instead (then the 255 trim of 25c applies).
   - Whisper, guild and party send every line on their own after the first click (or with no click in Automatic mode).
   - [verify] Say and emote may need one hardware click per line. The Send Thanks button advances line by line ("Send 2/4"). Needs an in-game check on Forever.
25g. [decided] Each template has an optional gender tag: Any (default), Female or Male. Merci reads the giver's sex with `UnitSex` (from the giver's nameplate when the buff lands). A Female/Male line is only used for a giver of that sex.
25h. [decided] Zylbar's own signature lines now ship as the locked set "Zylbar's Blessings" (24e) with his credit. Anything else a player writes is their own content in their own sets.
26. [decided] Message mode (applies to the pool of 24b):
   - **Random** (default): a random line, never the same one twice in a row (unless there is only one).
   - **Cycle**: the next line in the pool.
   - **Fixed**: always the first line in the pool.
27. Output channel: whisper, say, guild, party, or emote.
28. When someone buffs you, Merci shows a thanks prompt (it also names the set the line came from) naming the buff and the person, with a preview and a Send Thanks button. It has back and forward arrows to step through the channel's templates, and a channel picker. Send Thanks sends the message showing.
28a. The prompt has a Buff Back button that puts your buff on the giver with the same macro route (14a), if they lack it.
29. [decided] Thanks mode:
   - **Approved**: nothing is sent until you click Send Thanks.
   - v0.6: **Automatic is the default.** On the first login of addon v0.3, a saved "approved" becomes "automatic" once (logged). Choosing Approved afterwards is kept.
   - **Automatic**: whisper, guild and party thanks are sent at once. Say and emote still show the prompt, because the game needs a click for them outdoors.
30. If the giver's name isn't known, a whisper has no recipient; the prompt offers say or emote instead.
31. [decided] Tokens: `{name}` (giver's first name), `{fullname}` ("First Last"), `{buff}` (the buff's name; `{spell}` works too), `{class}` (e.g. "Paladin"), `{level}`. A token whose value isn't known becomes a neutral word ("friend", "a buff") or is dropped.
32. Several buffs from the same person in a short time produce one prompt.
33. Merci ignores its own buffs, NPC buffs, and buffs present at login, reload or zone change.

## Thanks: further features
34. [decided] One thanks per person per 10 minutes (configurable cooldown).
35. [decided] A do-not-thank list, kept separate from the buffing skips (class and PvP). It takes both:
   - individual player names (with or without realm), and
   - whole classes.
35a. [decided, verify] "Also skip anyone on my Blizzard Ignore list", on by default. Merci reads the list at login with `C_FriendList.GetNumIgnores` / `C_FriendList.GetIgnoreName` (guarded: only if they exist, through pcall), refreshes it on `IGNORELIST_UPDATE`, and matches names with and without the realm. Needs an in-game check on Forever.
36. Skip thanks for buffs from party or raid members (proposed, off by default).
37. Skip thanks for buffs from guild members (proposed, off by default).
38. Skip thanks for buffs you choose to ignore, by name (proposed).
39. Buff back: built as item 28a.
40. A session log of who buffed you, who you buffed and what failed, viewable with `/merci log`.
40a. [proven] The login noise spells (F10) never reach the log.
41. Thank for resurrections, summons, trades (proposed, later).
42. Localization (proposed, later).

## Buffing: further features
43. Put whoever just buffed you first in the candidate list for a short time (proposed).
44. Show the buff on each candidate's button (proposed).
45. Keep your target: built as item 14a/14b [proven].
46. Low-mana warning: built as item 15c.

## Commands
- `/merci` shows or hides the list, `/merci options` opens the options, `/merci log` the session log, `/merci quiet N`, `/merci wake`, `/merci debug`. Also `/dui merci ...` when DaylightUI offers commands.

## Later
50. Beta release on CurseForge under an open license such as MIT, titled "Merci (DaylightUI Plugin)".

## v0.6 additions (addon v0.3)
51. [decided] **Scan summary.** On every Rescan, and automatically whenever a scan lists nobody while nameplates are visible, the log gets one summary line: nameplates visible, player plates, listed, skips by reason, and where the full name came from. Automatic repeats of the same summary are held for 60 s.
52. [decided] **`/merci why`** prints (chat and log), for each visible nameplate: its unit token, name, level, and the exact reason it is listed ("LISTED", "listed, already buffed", "listed, out of range (grey)"...) or skipped; plus the gate state, the buff, your level, the filter settings and the current rows.
53. [decided] **No visible refreshing when nothing changed**: the status line, the height and show/hide of the panel and rows, and the row macros are only written when the value changes.
54. [decided] **Errors that empty the list must be visible**: a panel refresh error or a failure while building the panel is always written to the log (once per distinct error), not only with the debug option.
55. [decided] **Thanks prompt lifecycle.** After a successful send (or the last line of a multi-line send) the prompt clears its current giver/line and hides. X, Skip or Escape dismisses that giver's pending thanks and marks it handled; the cooldown starts. Only a new pending giver (another person, or the same person after the cooldown) shows the prompt again.
56. [decided] **Quiet.** The Quiet button hides the buffable rows and shows "Quiet — m:ss" counting down, with the button reading "Wake". It suspends thanks prompts and Automatic sends for N minutes and resumes on its own. `/merci quiet N` and `/merci wake` do the same. Log lines "Quiet for N min." and "Awake.".
57. [decided] **"Levels above me" default: no limit (60 = no limit)**, with a one-time migration from the old default of 5.
58. [decided] **Whisper by full name first**: the full "First Last" from the giver's plate text, another plate with the same GUID, or `GetPlayerInfoByGUID`; the first name only when no full name is known. On a bounce, the yellow system line for exactly that name is hidden while a retry is possible, and the line is retried with another form of the name (full names first). The retry and its outcome are logged.
59. [decided] **Mood set order**: 1 Zylbar's Blessings (read-only, unchanged), 2 Feeling Happy, 3 Feeling Silly, 4 Feeling Sad or Defensive (was "What Manners - Feeling Sad or Defensive"), 5 Feeling Angry (was "Bad Manners - Feeling Angry"), 6 No Manners, 7 Feeling Vulgar. Saved edits and ticks follow the stable set id, so renaming keeps them. Default ticks unchanged (Zylbar's and Happy on). The vulgar warning: "Insulting language sent to strangers can get your account reported and banned. Most players also see it as **** with the profanity filter."

## v0.7 additions (addon v0.4)
60. [decided] **Thanks wait.** A buff from a giver starts a 2-second wait (`ns.THANKS_WAIT`). Further buffs from the same person (same GUID, or same full name; a first name only matches a person known only by first name) inside the window are added to the same event; the same buff twice is named once. When the wait ends: the do-not-thank, quiet, no-usable-line and 10-minute cooldown checks run once, then one line is picked. The buffs are named in `{buff}` as "A", "A and B" or "A, B and C". Quiet or SuspendThanks during the wait drops the pending thanks. Every buff is still logged when it arrives ("X buffed you with Y."). The 5-second prompt merge (item 32) stays for Approved prompts already showing.
61. [decided] **Row click lock.** A click that casts locks the list for 1.5 s (`ns.ROW_LOCK`): rows dimmed, macros cleared (out of combat only, which is the only time Merci is on), repaints inside the lock do not re-arm. The lock ends early on a UI error after the click (out of range, line of sight, not ready...). A click that Merci itself refused (greyed row) does not lock. The log gets "List locked for 1.5 s after a click."
62. [decided] **`/merci why` rows.** "rows (model)" = the five slots; "rows (shown)" = the visible row frames, with "(greyed/locked: no cast)" for rows whose macro is cleared. If the scan lists people but no row is shown, it prints the last panel error and repeats both lines after a Rescan.
63. [decided] **Sets in the options.** Per set: checkbox, "+/-" expand button, name (lock icon and "by Zylbar" where there is one), line count. Collapsed by default. Open: info line, one block per line (edit box, For: tag, Lines: separate/joined, Delete, counter), Add line, and Restore defaults (built-in sets only, two clicks). Below all sets: New set, and Rename / Delete for the own set opened last ("Rename and Delete act on: ..."), and the preview of the line last clicked. The locked set shows plain read-only text and none of the editing buttons.
64. [decided] **Level limits.** A target is skipped when `level < myLevel - maxBelow` (that is, myLevel - level > maxBelow) or `level > myLevel + maxAbove`. Both default to 60 = no limit. A saved value of 60 or more means no limit, a negative number counts as 0, text counts as no limit. `/merci why` shows both settings as saved and as used. The migration (v0.3) only touches maxAbove 5 → 60 and thanks mode "approved" → "automatic", once; maxBelow is never migrated and has been 60 since v0.1.

### Finding on "too far below you 4/5" at level 23 (Dec 8, 14:30)
The comparison is correct and nothing in the code lowers maxBelow: its default is 60 (no limit) in v0.1, v0.2 and v0.3, and no migration writes it. For a level-23 player, a level-10 plate is 13 levels below, so it is only skipped as "too far below you" when maxBelow is 12 or smaller (a level-12 plate: 10 or smaller). So the saved value must have been small: most likely the "Levels below me" slider was moved in the options before the test (the slider runs 0-60 and 60 means no limit). v0.4 makes `/merci why` print the saved value, so the next occurrence names the number.

## v0.8 additions (addon v0.4.1)
65. [decided] **Thanks works on every class.** Nothing in the thanks path may depend on the player's class or on `ns.CurrentBuff()`. A class with no buff to give (rogue, warrior) still detects buffs on you and thanks the giver (Automatic or Approved), and `/merci` still answers with a status. Simulation covers a rogue: a stranger's buff gives one automatic whisper thanks, `/merci` prints.
66. [decided] **Which buffs count as "someone buffed me":** helpful, has a `sourceUnit`, the source is another player (not you, not an NPC), and the duration is unknown or at least 120 s. `isFromPlayerOrPlayerPet` is not used. Login / zone-change quiet (5 s) and full-update refreshes are still ignored.
67. [decided] **Every refused aura leaves a reason in the log** (throttled per reason to once a minute).

## v0.9 additions (addon v0.4.2)
68. [decided] Title-bar tooltip: "Right-click for settings." Right-click opens the options (not in combat). Moving by Ctrl+drag / drag stays as before.
69. [decided] One login welcome line in chat recommending an action bar macro with `/merci`; on a class with no buff it says `/merci` shows the status.
70. [decided] The buff name is on its own line under the header row ("Merci" left, Rescan right). Long names are shortened with "..." only if wider than the line; the tooltip shows the full name.
71. [decided] **Shift-click alternate buff.** Per character (MerciDB.chars[character GUID]). Choices: the class's buffs in `ns.BUFFS` plus extras (`ns.ALT_BUFFS`: Mage Amplify Magic and Dampen Magic, Warlock Unending Breath), minus the main buff, plus None. Default: druid Thorns, others None. Secure macro with `[mod:shift,...]`; same `/targetexact` and restore lines. Unknown alternate = not used (the button is dimmed). Row tooltip: "Shift-click: <buff>". The row click lock applies to shift-clicks. [verify] that the `[mod:shift]` clause in a secure macro works on Forever.

## v0.10 additions (addon v0.4.5)
72. [decided] **Shift-click must cast.** Each kind of click gets its own secure attribute: plain left-click `type1`/`macrotext1` (main buff), Shift + left-click `shift-type1`/`shift-macrotext1` (alternate, or the main buff when none is set). No `[mod:shift]` inside the macro text. [verify in game]
73. [decided] **Right-click on a row does nothing** and never locks the list. Rows and Buff Back register left-button clicks only.
74. [decided] **Mark, then Shift-click Thorns.** A person who has the main buff but not the alternate stays on the list, dimmed, after the people who need the main buff; only Shift-click casts there. The plain-click guard checks the main buff, the Shift-click guard checks the alternate.
75. [decided] **Every click that casts ends in a result line**: "You buffed X with <spell>." (alternate included), an error line, or "Click on X: no result seen for <spell> within 3 s."
76. [decided] Grammar: "X already has <buff>: not casting."
77. The 1.5 s click lock applies to Shift-clicks.
- Addon v0.4.4 (Zylbar): priest Shift-click choices add Power Word: Shield, priest default Shield; LICENSE.txt (v0.4.3).

## v0.11 additions (addon v0.4.6)
78. [decided] **Secondary buffs have no effect on a target's state.** Only the main buff decides whether a person is listed, checked, dimmed or removed. The v0.4.5 "has main, lacks alt stays listed dimmed" behaviour, its ordering, its summary count and its `/merci why` wording are removed. Half-buffed people are not re-added by a rescan.
79. [decided] **Shift + left-click works on any shown row**, including a dimmed, checked row before it drops off. Its `shift-macrotext1` stays armed while the row is shown; its plain `macrotext1` stays cleared once the person has the main buff.
80. [decided] The Shift-click guard checks only the alternate (skip if they already have it), plus range and nearby. If they already have the alternate, `shift-macrotext1` is empty.
81. [decided] A Shift-click cast adds no check, no dimming, no removal and no timer change (no backoff, no session skip from its result).
- Kept from v0.4.5 (items 72, 73, 75, 76, 77): explicit shift attributes, right-click does nothing, result lines, grammar, lock on Shift-clicks.

## v0.12 additions (addon v0.4.7)
82. [decided] **Mood-set strings in a separate data file** `Merci/Sets.lua` (data only, editable in Notepad, `/reload` to apply). Same set order and exact text as before.
83. The loader validates: skips bad sets and lines, removes control characters, cuts over-long lines, keeps the limits (30 lines per set, 4 text lines of 200 characters), and reports problems once in chat at login. A missing or broken file leaves Merci working with no built-in sets and a message.
84. Zylbar's Blessings stays locked in game by code (`ns.LOCKED_IDS`), whatever the file says. Its text is © Zylbar (LICENSE.txt).
85. Players' saved edits and custom sets in MerciDB are kept, not duplicated.
86. (later) A separate addon `Merci_Sets` may supply the same table as the global `MERCI_SETS`, which takes priority over Sets.lua. Not built.

## v0.13 additions (addon v0.4.8)
87. [decided] **Feeling Vulgar is opt-in with its own confirmation.** Ticking it shows a confirmation dialog; it is enabled only when the player presses Enable. Cancelling leaves it off. Unticking it means the next enable asks again.
88. [decided] **Chaos (all sets) never includes Feeling Vulgar**, unless Vulgar was itself ticked and confirmed.
89. [decided] Fresh installs, migrations, Restore defaults, and a Sets.lua or MERCI_SETS file that says `on = true` never turn Vulgar on.
- Description page: light clarity edit of the say/emote note (Automatic sends whisper, party and guild thanks by itself; Approved lets you approve every message first; the say/emote click is a game rule). No behaviour change.

## v0.14 additions (addon v0.6.0, the "1.1" features, Dec 9, 2026)
The feature freeze is lifted for these two features only. Release number 0.6.0 (still a beta).

**A. Daylight UI fading**
90. [decided] The buff list and the thanks prompt fade like Daylight UI's own frames. With Daylight UI they join its fade engine through the public `me.RegisterFade` as two areas, `panel` and `thanks`, with separate settings `fadePanel` and `fadeThanks`.
91. [decided] Each has an **"Opacity & fade"** group with Daylight UI's own fields and wording: Opacity, Visible (Always, Fade out of combat, Fade in combat, Fade until mouseover, Only when something changes), Faded opacity, Show on mouseover, Show with a target / Only enemies, Delay. The list's group is on the Buffing page; the prompt's group ("Opacity & fade (thanks prompt)") is on the Thanks page.
92. [decided] **Default is Always** (mode "never", opacity 100%, DUI's other defaults: faded opacity 0, mouseover on, target off, delay 4.5 s), so nothing changes after the update until the player picks a fade.
93. [decided] **"Something changes"** is reported through the `wake` function handed to `RegisterFade` (not the internal `DUI.Fade.Wake`). It is true for 1 s after: a new person appears in the list (panel); a thanks is sent automatically (panel); a new thanks starts waiting for approval, including the next one in the queue and one still waiting after a fight (prompt). Daylight UI then fades it again after the area's Delay.
94. [decided] Both windows keep their `[combat] hide` driver (secure buttons). So in a fight they are hidden whatever the fade says, and "Only when something changes" means mouseover plus changes, out of combat. "Fade in combat" works like Always for Merci; it is offered so Daylight UI's "set all" and fade groups can't leave Merci with an unknown choice.
95. [decided] `me.HushWithCampfire(true)`: Merci goes away by the campfire with the rest of the UI. Fade groups, flight-path fading and "Fade only in the open world" come with the engine.
96. [decided] If `me.RegisterFade` is missing (older Daylight UI) or Merci's options could not be added to Daylight UI: no fading, Merci stays fully shown; only Opacity is offered and applied by Merci.
97. [decided] **Without Daylight UI:** one Opacity slider for the list and one for the prompt on Merci's Blizzard Settings page (shown as a percent, 5% steps). Merci sets the alpha itself.
98. [decided] Saved variables: only new keys with defaults (`fadePanel.*`, `fadeThanks.*` in the Daylight UI profile, or in MerciDB.settings without it). No migration.

**B. Line tags for class, race and faction**
99. [decided] A thank-you line may be tagged for one or several **classes**, **races** and **factions**, beside the existing sex tag. Untagged = everyone. Within one kind any listed word fits (druid OR paladin); across kinds all must fit (druid AND alliance), together with the sex tag. Tags are about the buffer (the person thanked).
100. [decided] **Sets.lua syntax** follows the `sex = "female"` convention: `class = "druid"`, `class = "warrior, paladin"`, `race = "tauren"`, `faction = "horde"` (commas or spaces; any case; plurals and "night elf" accepted). Example: `{ text = "Frickin' droods...", class = "druid", faction = "alliance" }`.
101. [decided] **In-game editor:** each editable line gets an **"Only for:"** box under the For / Lines / Delete controls. Type class, race and faction words in any mix ("druid, alliance"); each word goes to its kind by itself. Empty = everyone. A hint says who the line is for, or points out a word Merci doesn't know. The locked set shows its tags read-only.
102. [decided] Races are matched on the game's English race name (`UnitRace`, 2nd value), lower case without spaces ("NightElf" → nightelf, "Scourge" → undead). Known words: human, dwarf, night elf, gnome, orc, undead (forsaken), tauren, troll, skyborne. Because Forever adds races of its own, an unknown word is kept as a race tag and only pointed out (editor hint; login report for Sets.lua). A class or faction tag with no known word is ignored and reported.
103. [decided] **Fallback:** untagged lines are always in the pool; a tagged line joins only when the buffer fits all its tags. When the game doesn't give the buffer's race or faction (unknown or secret), lines tagged with that kind are left out, so the set falls back to its untagged lines. Faction falls back to your own (buffs only come from your own faction). An empty pool sends nothing (silent log line); empty lines are never sent.
104. [decided] **Tags don't count toward the 200-character limit**: they live in their own fields, never in the text.
105. [decided] **Gender switch in the text:** `{bulls/cows}` becomes the first word for a male buffer and the second for a female one (the first when the game doesn't say). The editor's length estimate counts the longer word. (New in 0.6.0; before, such text was sent as typed.)
106. [decided] Two sample lines in **Feeling Silly**: "Frickin' droods. Think you own Darnassus.  Well gl anyway and thanks for the buff buddy." (druid, alliance) and "Frickin' {bulls/cows} buncha smelly tree huggers. Thanks for the buff anyway." (tauren, horde). Players who already have their own copy of Feeling Silly get the two lines added once at login (their edits are kept; nothing is added to a full set).
107. [decided] Zylbar's Blessings stays read-only and unchanged. The Feeling Vulgar opt-in rules (items 87–89) are unchanged.

## v0.15 additions (addon v0.6.0, Dec 9, 2026): Timeout for the thanks prompt
108. [decided] **Timeout slider** on the Thanks page, in the "Thanks" group right under "Thanks mode". Label **"Timeout (seconds)"**, 0 to 15, step 1, default **10**. **0 = never time out** (the behaviour before). The same row is on Merci's Blizzard Settings page without Daylight UI. Saved as a new key `promptTimeout` with a default; no migration.
109. [decided] Each thanks waiting in the approval box has **its own countdown**, which starts the first time that thanks is shown in the box. A click (arrows, channel, Send on a multi-line Say/emote thanks) does not restart it.
110. [decided] When the countdown runs out without a click, that thanks **leaves the queue unsent** (logged: "Thanks for X timed out after N s: not sent."). The next one in the queue, if any, is shown with **its own full countdown**. When the last one goes, **the box hides**.
111. [decided] Timed out counts as **dismissed**, like Skip: the person counts as thanked, so their per-person cooldown starts and the same buff can't bring the box back.
112. [decided] **Pauses:** the countdown pauses while the box is hidden in combat, and while the mouse is over the box. It resumes where it stopped.
113. [decided] Applies to every thanks waiting in the box: Approved mode, and Say/emote thanks, which always need a click.
114. Moving the slider while a thanks is shown restarts that countdown with the new value.
115. [decided] **The prompt no longer joins Daylight UI's fade.** The box is only on screen while a thanks waits, and the Timeout decides when that ends, so a fade for the prompt would either fade a waiting thanks or have nothing to fade. The prompt keeps only its **Opacity** slider ("Opacity (thanks prompt)" group on the Thanks page), applied by Merci with or without Daylight UI. The buff list keeps its full "Opacity & fade" group. (Replaces the prompt part of item 91 and the prompt wake in item 93.)
116. [decided, Dec 10, addon 0.6.2] **Replaces item 111:** a thanks that times out, or is skipped, closed with the X or dismissed with Escape, was **not sent**, so the person does not count as thanked. **Only a thanks that is actually sent starts the per-person cooldown** (Automatic: when the line goes out; Approved: on Send; Say/emote: at the first line sent). A short 5-second guard stops the same buff, reported twice by the game, from bringing the box straight back. Repeat buffs from a person whose thanks is still waiting join that thanks (no stacked boxes).
117. [decided] **A "Look" page** (Plugins > Merci) in the style of Daylight UI's own pages, with a tab for the Merci window and one for the Thanks window; each has cards Timing, Size, Text, Background and border, and a Preview button. It carries the opacity and fade settings (replacing the groups named in items 91 and 115), **Max shown** (formerly "Players in the list"), and: Scale (both windows); Grow direction and Flip left/right (Merci window); Font, Text size and Name color (class color or white); Background switch, and Daylight UI's own look rows (Use Daylight UI global style, border, border glow, background opacity) or, without them, a Background opacity slider.
118. [decided] Without Daylight UI the same settings are on Merci's Blizzard Settings page, without the font list, the border and glow rows (they need Daylight UI).
