# Merci (DaylightUI Plugin)

<table>
<tr>
<td style="width:320px; min-width:320px; vertical-align:top;"><img src="https://media.forgecdn.net/attachments/description/1862675/description_cd7e9699-3c3e-4dde-a999-3dc9c7f45b73.png" style="width:300px; min-width:300px; height:auto;"></td>
<td valign="top">
<p><b>BETA.</b> Merci is first shared with the Daylight UI community. Expect rough edges, and please tell us what you find.</p>
<h2>What it does</h2>
<p>Sitting at a campfire outside a town, or hustling through the streets of your great capital city, your Merci panel quietly shows you friendly strangers nearby, missing a buff you could give. One click on their name buffs them; your targeting is unchanged. And when someone buffs <i>you</i>, Merci randomly selects a line, according to your mood, and whispers it, spreading a culture of mutual support in our realm. It is a small Daylight UI plugin for World of Warcraft: Forever, made especially for casual roleplay.</p>
</td>
</tr>
</table>

## Features

**Buffing strangers**

- **Buff list:** a small movable window lists nearby players who don't have your buff (1–5 rows, your choice). Rows keep their place, so the list doesn't jump around while you try to click.

- **Click to buff:** click a name to cast your buff on that person by their full name. Your previous target is restored afterwards.

- **Shift-click alternate buff:** choose a second buff for Shift-click (druids start with Thorns, priests with Power Word: Shield). It works on anyone in the list, even someone you just buffed. Saved per character.

- **Editable text file:** all the built-in mood-set lines live in `Merci/Sets.lua`, a plain data file you can edit in any text editor, then `/reload`. Shared by all your characters.

- **Stable and calm:** after a click the whole list locks for 1.5 seconds, so a quick second click can't try to buff the same person twice while the first cast is going out. A row that is out of range or has been buffed just a moment ago fades and won't cast.

- **Rescan** button, and the list also updates when nameplates appear or disappear.

- Classes with a buff Merci can offer: priest, druid, mage, paladin. On other classes the list stays hidden, and the thanks side still works.

**Thanking people who buff you**

- **Automatic thanks** (the default): whisper, guild and party thanks go out by themselves. **Approved** mode shows an approval box first, with arrows to look at other lines.

- Merci waits 2 seconds after a person's first buff, so several buffs from the same person get **one** thanks.

- **Cooldown:** the same person is thanked at most once per 10 minutes (adjustable).

- **Mood sets:** tick one set, several, or **Chaos (all sets)**, which uses every set except Feeling Vulgar. Each thanks picks one line at random from the ticked sets, never the same line twice in a row.

- **Your own lines and sets:** add lines to any editable set, and create up to 20 of your own sets. A line can have up to 4 text lines of 200 characters.

- **Female / Male tags:** a line can be marked for givers of one sex only.

- **Do-not-thank list:** skip individual names or whole classes, and optionally anyone on your **Blizzard Ignore list**.

- **Buff Back** button on the approval box (for classes that have a buff).

**Quiet and control**

- **Quiet** button: hides the buff rows and pauses thanks for a few minutes (default 5). While quiet, the list shows a live countdown and a Wake button. It ends by itself.

- Options to stay off in groups and raids and inside instances (on by default).

**Daylight UI**

- Merci's settings live under **Plugins** in Daylight UI's options.

- The list can be moved with Daylight UI's Unlock Frames, or with **Ctrl+drag** on its title bar. Right-click the title for settings.

## Getting started

1. Install **Daylight UI**, then Merci. The folder must be named `Merci`.

2. Make sure **friendly player nameplates** are on. Merci finds nearby players through them. If they are off, Merci says so at login, and the list has a "Turn them on" button.

3. Open the options (right-click the Merci title, or `/merci options`) and pick the mood sets you like.

4. **Macro tip:** make a macro with `/merci` and put it on an action bar to open or close the buff list.

## Slash commands

| Command | What it does |
| --- | --- |
| `/merci` | Show or hide the buff list. On a class with no buff, it prints Merci's status instead. |
| `/merci status` | What Merci is doing: buff list, thanks on or off, mode, chosen sets. |
| `/merci options` | Open Merci's options. |
| `/merci log` | Open the session log (who buffed you, whom you buffed, what failed). |
| `/merci why` | For each visible nameplate: name, level, and why it is listed or skipped. |
| `/merci quiet [minutes]` | Be quiet for a while. |
| `/merci wake` | End quiet. |
| `/merci on` / `/merci off` | Switch Merci on or off. |
| `/merci debug` | Extra details in the log, on or off. |
| `/merci thanks` | Show the thanks approval box again if any thanks are waiting. |

`/dui merci ...` works too, when Daylight UI offers plugin commands.

## Options overview

**Buffing**

- Enable Merci, which buff to offer, the Shift-click buff, how many players the list shows.

- Who to offer it to: minimum level (default 10), levels above me and levels below me (default: no limit), skip PvP-flagged players.

- When to stay quiet: off in a group or raid, off inside instances, quiet in cities, quiet at inns, Quiet button length.

- Low-mana warning, and classes to skip when buffing.

**Thanks**

- Thank people who buff me, thanks mode (Automatic or Approved), channel, message choice (random, cycle, fixed), cooldown per person.

- Mood sets: tick sets, Chaos, and the editor for lines and custom sets.

- Do not thank: names, classes, and the Blizzard Ignore list.

## Mood sets

In this order:

1. **Zylbar's Blessings** (by Zylbar, on by default). Read-only for everyone: you can tick it or untick it, but not change it.

2. **Feeling Happy** (on by default)

3. **Feeling Silly**

4. **Feeling Sad or Defensive**

5. **Feeling Angry**

6. **No Manners**

7. **Feeling Vulgar** (off by default)

> **Warning:** Feeling Vulgar contains insulting language. Insulting language sent to strangers can get your account reported and banned. Most players also see it as **** with the profanity filter. It is off by default. Ticking it asks you to confirm, and **Chaos (all sets)** never includes it unless you ticked and confirmed it yourself.

Lines can use tokens: `{name}` (first name), `{fullname}`, `{buff}`, `{class}`, `{level}`.

## Notes and limits

- **Forever's restrictions:** the game hides some information from addons. Merci reads names from nameplates and casts by full name; if a name can't be read, that person isn't listed.

- **Automatic and Approved:** in Automatic mode, whisper, party and guild thanks go out by themselves. Choose **Approved** mode if you want to approve every message first.

- **Say and emotes need a click** for each line. This is a rule of the game, so on those channels the thanks waits in the approval box, even in Automatic mode.

- **Friendly nameplates** must be on for the buff list. Thanks work from the buff's source and don't need the list.

- **In combat or while dead:** the buff list stays hidden. The game also hides the thanks approval box during combat; if someone is still waiting for a reply, it comes back afterwards.

- The 2-second wait means a thanks arrives a moment after the buff.

## FAQ

**Nothing shows in my buff list.**
Check that friendly player nameplates are on, that your class has a buff Merci can offer, and that you are not in a group, instance or combat (unless you changed those options). Then type `/merci why`: it tells you, for each visible nameplate, why it was listed or skipped.

**Nobody gets thanked.**
Type `/merci status` to see whether thanks is on, the mode, and which sets are ticked. If no set is ticked, nothing is sent. The log (`/merci log`) writes a line when a buff is not thanked, with the reason.

**Can I use Merci without Daylight UI?**
No. Merci is a Daylight UI plugin and needs Daylight UI installed.

**Does Merci cast by itself?**
No. Buffing always needs your click.

## Beta notes

This is a beta for the Daylight UI community. Please report bugs in the **CurseForge comments** or **issues** [Discord: DISCORD_LINK_PLACEHOLDER].

Please include:

- what you did and what happened;

- the output of `/merci log`;

- the output of `/merci why` (when it is about the buff list);

- your class and the Merci version.

## Credits

Made by **Zylbar**. "Zylbar's Blessings" is by Zylbar.

Thanks to the Daylight UI team for the plugin system.

Special thanks to **Glowey**, whose Daylight UI plugin **Buff Manners** was the first thank-you addon I tried and inspired Merci's customizable thank-you messages, and to **fpsacha**, whose addon **Manners** also inspired Merci.

## License

The code is MIT licensed. The lines in the **Zylbar's Blessings** set are © Zylbar, All Rights Reserved, and are not part of the MIT license. See `LICENSE.txt` in the addon folder.
