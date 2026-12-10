# Changelog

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
