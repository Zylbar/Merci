# Changelog

## Unreleased (0.6.4)

- **Even quieter log.** Every "Buff on you not thanked: ..." note (short effects such as Blood Pact and Rejuvenation, "your buffs can't be listed right now (hidden by the game, usually in combat)", hidden or missing caster, and "within 5 s of login or a zone change") is now written only when Debug log is on. Each distinct reason is written at most once per zone or session (a zone change starts it again). In a long dungeon these used to repeat about every minute. Thanks that are sent, and the reasons that matter to you (cooldown, ignore list), are logged as before.
- **Honorless Target** is treated as a world effect: it is not a buff from anyone and is not logged unless Debug log is on.
- **First click after opening the window.** A click on a row could say "<name> is not nearby any more: not casting." even though the person was right there (a second click worked). Before, a row's person counted as nearby only if a nameplate showed them. Now your target, the player under your mouse, and your group or raid members also count, and the row's cast is by name anyway. Bare `/merci` already redrew the list when it opened the window; that is unchanged.
- **Debug lines in `/merci log`.** With Debug log off, the `/merci log` window no longer shows `[debug]` lines that were stored while Debug log was on. They stay saved and come back when Debug log is turned on again.

- **"Show on mouseover" fix.** With Visible set to "Only when something changes", the buff window could end up hidden instead of just invisible, and Daylight UI's fade only looks for the mouse on a window that is shown, so hovering could not bring it back. Merci now watches the cursor itself (ten times a second, by position against the window's rectangle, without asking whether the window is shown). When the mouse is over a window that is out of sight and nothing says it must stay hidden, it is shown again and the fade is woken, so it appears while the mouse is over it and fades again after the Delay when the mouse leaves. Merci also gives Daylight UI's fade its own mouse test for both windows. Mouseover never undoes a real hide: combat, a gate (off, dead, in a group or instance, inn, city), Quiet, `/merci hide` and the X, or "Show with friendly target" without an eligible target.
- **Quiet button.** It now reads "Be quiet for XX minutes", with XX from the Quiet button setting. While Quiet is running the buff window is hidden completely, and targeting a friendly does not open it either. Bare `/merci` ends Quiet early and shows the window, unless something else stops it (in a group it still refuses and says why, and Quiet stays on).
- **Drag with a plain left-click.** Both windows can be moved by dragging their title area or their border (a 6-pixel strip along each edge) with a plain left-click, no Ctrl. The player rows still buff on a click. Positions are saved as before.
- **Quieter log.** "Buff on you not thanked: ... lasts under 2 minutes" and world or rest effects (Resting, Well-Rested, Camp Benefits, Welcoming Campfire, Campfire Nearby) are now written only when Debug log is on. They used to be normal log lines. Real own buffs such as Inner Fire are logged as before.

## 0.6.3 (2026-12-10): Look & Feel page, "Show with friendly target"

- **Look & Feel page.** The Look page is renamed and is now the first page under Plugins > Merci (and on the game's AddOns options page), then Buffing, then Thanks. The General tab and the sub-tabs are gone: two group boxes side by side, **Buff window** on the left and **Thanks window** on the right, each with its own independent settings in this order: Use Daylight UI global style, Opacity, Visible, Faded opacity, Show on mouseover, Delay, Font, Text size, Name color, Background (and Background opacity), Scale, Preview, Reset position. The Buff window adds **Show with friendly target**, **Max shown**, **Grow direction** and **Flip left/right**; the Thanks window adds **Timeout** (the same setting as on the Thanks page).
  - **Use Daylight UI global style** also brings in Daylight UI's border and glow (there is no separate Border glow row). While it is on, Font, Text size, Name color and Background are greyed out and not used, because Daylight UI decides them; switch it off to use your own.
  - **Reset position** puts that one window back in its default place at 100% scale and opacity (`/merci reset` still does both).
  - The thanks window now has the same fade rows as the buff window (Visible, Faded opacity, Show on mouseover, Delay) through Daylight UI's fade. A new thanks appearing counts as "something changed". The default (Always) changes nothing, and a thanks keeps counting down its Timeout while the window is faded.
  - **Your settings carry over.** The first time 0.6.3 runs, both windows are set from the look you had in 0.6.2 (the General values), once. If that look was customised (font, text size, name color or background), the window's global style is switched off so your look stays. Nothing needs cleaning up, and no file is added or removed.
- **Show with friendly target** (Buff window, off by default). When on, the buff window opens when you target a friendly player you could buff: not you, missing your buff, in range, and passing the same level, class and PvP rules as the list, while Merci is allowed to show (not in combat, dead, a group or instance when those are on, and so on). That player is the top row, and the other players nearby follow, up to Max shown. It closes when you buff them, drop the target, or target someone who can't be buffed. Targeting another eligible friendly keeps it open with the new target on top. A target who steps out of range stays for a few seconds. With the setting off, the window shows the nearby players as before.
  - It never changes the saved hidden state. `/merci hide` is honored (the window stays closed until `/merci`); the X on the window only closes it for the current target. `/merci` opens it on purpose for about 30 seconds. **Visible** still decides how solid the window is: pinning a target wakes Daylight UI's fade, so it is seen and then fades as you chose.
- **Empty list** now says "No eligible players nearby" (in the window and in the chat line after `/merci`).
- **Tidier `/merci` messages.** "Merci window opened (it was hidden (saved); shown again)" is now "Merci window opened. It was hidden from before." The other reasons read the same way: "Its opacity was 0%, so it was set to 100%.", "It was invisible (alpha 0.00), so it was made visible.", "It was off the screen, so it was centered."
- `/merci status` also tells whether Show with friendly target is on.

## 0.6.2 (2026-12-10): a thanks that wasn't sent doesn't start the cooldown, and a Look page

- **Cooldown fix:** the "don't thank the same person again for N minutes" cooldown now starts only when a thanks is actually sent. A thanks that times out, or that you skip or close, no longer blocks that person's next buff; they are offered again. (A 5-second guard stops the very same buff, reported twice by the game, from bringing the box straight back.) Several buffs from one person while their thanks is still waiting join that one thanks instead of stacking boxes.
- **New "Look" page** under Plugins > Merci, laid out like Daylight UI's own pages (for example Extras > Loot feed): a tab for the **Merci window** and one for the **Thanks window**, each with cards for **Timing**, **Size**, **Text** and **Background and border**, and a Preview button. Daylight UI supplies the tab row, the Reset page button and the card layout.
  - **Timing:** the opacity and fade settings, moved here from the Buffing page (the thanks window's opacity from the Thanks page).
  - **Size:** Scale for each window; for the Merci window also **Max shown** (moved here from Buffing), **Grow direction** (first player at the top or at the bottom) and **Flip left/right**.
  - **Text:** **Font** (Daylight UI's font list), **Text size**, and **Name color** (class color or white).
  - **Background and border:** a **Background** switch and Daylight UI's own rows: Use Daylight UI global style, border, border glow, background opacity. With an older Daylight UI that lacks them, a plain Background opacity slider instead.
  - Without Daylight UI the same settings are on Merci's own page in the game's AddOns options, minus the font list, border and glow.

- **Bare `/merci` always opens the buff list** (it used to toggle it, so when the window was "shown" but invisible it could be hidden instead). `/merci hide` hides it. Every `/merci` writes one log line with what it did, the window's shown/visible/alpha/scale/position, and the saved values that decide whether it can show (hidden flag, enabled, opacity, fade mode, scale, campfire). If the window can't show, a chat line says why. An error in the command is logged and said in chat.
- **`/merci reset`:** centers both windows, puts scale and opacity back to 100%, and clears the saved hidden flag, a saved "Merci is off" and a fade mode other than Always.
- An explicit `/merci` lifts a saved "Merci is off", clears the saved hidden flag, brings an Opacity of 0% back to 100%, centers the window if its place is off the screen, and keeps Daylight UI's fade awake for 30 seconds (so the campfire scene can't keep it at alpha 0).

- **"Quiet at inns" no longer treats a campfire as an inn.** On Forever a campfire (Welcoming Campfire, Camp Benefits) also makes you rested, and Merci counted any rest outside a city as an inn. If "Quiet at inns" was on, the list stayed hidden at a campfire, silently. Now a campfire rest is never an inn, and otherwise only a real inn counts (the subzone says inn or tavern, or your hearthstone is bound to this subzone).
- When bare `/merci` can't show the list, it says why in chat, for example "Merci is quiet: you're resting at an inn. Turn off 'Quiet at inns' in the options to see the list here". It never overrides a quiet setting silently.

- **Look page in three tabs.** **General** holds the look both windows share: Font, Text size, Name color, Background, and Daylight UI's look rows (Use Daylight UI global style, border, border glow, background opacity), or a plain Background opacity slider without them. **Buff list** holds Preview, Scale, Max shown, Grow direction, Flip left/right, and Opacity and fade. **Thanks window** holds Preview, Scale and the Timeout slider (the same setting as on the Thanks page). The thanks window has no fade settings.
- The "Show with a target" and "Only enemies" fade switches are gone from Merci's fade card. Their saved values stay off.
- Look values you set for each window in the earlier 0.6.2 build are copied once into the shared General values. The buff list's value is used; the thanks window's is used only where the buff list still had its default.
- **`/merci status`** now also prints whether the gate is open or closed and why, and the buff list window's shown, visible, alpha and position, its fade opacity and mode, and how many rows it shows.
- **Empty list:** when no players are nearby, the list window still shows and says "No players nearby to buff." Bare `/merci` then says the same in chat.
- **"Always send automatically"** button on the thanks approval box, on its own row under Send Thanks, Buff Back and Skip. It sends the waiting thanks like Send Thanks, switches thanks to automatic, and says in chat how to get the approval box back. If the thanks can't be sent, approval stays on. It does nothing in a Preview sample.

## 0.6.1 (2026-12-09): fixes from the first real-game log of 0.6.0

- **Secret values:** Forever hides parts of buff data from addons. Merci tested one of those fields directly, which raised an error dozens of times an hour and made it miss some buffs. Every buff field is now read safely. When the game hides an update completely, Merci lists your buffs itself and finds the new one.
- **Who cast it:** when the game hides the caster, Merci asks for the caster's ID and finds the person from it (a nearby nameplate, or the game's record of that ID). If the game says nothing at all, the log now says "the game hides who cast it" instead of calling it a world buff.
- **Your own buffs** (Inner Fire, Well-Rested, Camp Benefits, your pet's buffs) are no longer logged as "the giver could not be read".
- **"Too far above you":** if the game won't give your own level, nobody is skipped for level any more. The log line now shows your level and the limit it compared with. "rows shown" next to "listed 0" is explained (the window keeps a row for a few seconds).
- LICENSE: the Zylbar's Blessings lines are in Sets.lua (it said Data.lua).

## 0.6.0 (2026-12-09): beta, the "1.1" features (in testing)

- **Fading like Daylight UI:** the buff list can fade like the rest of Daylight UI, with an "Opacity & fade" group on the Buffing page (Opacity, Visible, Faded opacity, Show on mouseover, Show with a target, Delay). It comes back when a new stranger appears in the list or a thanks is sent automatically, and goes away at the campfire. Default is Always. Without Daylight UI, an Opacity slider only.
- **Thanks timeout:** a "Timeout (seconds)" slider on the Thanks page, 0 to 15, default 10 (0 = never). A thanks waiting in the approval box for your click goes away unsent when its countdown runs out; the next one gets its own full countdown, and the box closes when the last one goes. The countdown pauses in combat and while the mouse is over the box.
- **Line tags:** thank-you lines can be limited to certain classes, races and factions ("Only for:" box in the editor; `class`, `race`, `faction` fields in Sets.lua). Untagged lines are for everyone.
- **Gender switch:** `{bulls/cows}` in a line becomes the first word for a male buffer and the second for a female one.
- Two new lines in Feeling Silly: the Alliance druid ("Darnassus") line and the Horde tauren line.

## 0.5.0 (2026-12-08): beta baseline

First beta for the Daylight UI community. One-click buffing for nearby strangers, automatic or approved thanks with mood sets, Shift-click alternate buff, and the Feeling Vulgar set off unless you confirm it.

- Same addon as 0.4.8; only the version number changed, to match the release number of the whole set.
