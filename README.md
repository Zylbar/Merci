# Merci (DaylightUI Plugin)

Merci is a Daylight UI plugin for World of Warcraft: Forever (client 1.60.1). It helps you buff strangers you pass and thank the people who buff you.

- **Buffing:** a small movable window lists nearby friendly players who are missing your buff. One click on a name buffs them, and your previous target comes right back.
- **Thanks:** when someone buffs you, Merci picks a thank-you line from the mood sets you chose and whispers it to them, either automatically or after you approve it.

- **Look:** a page in Daylight UI's own style with a tab for each window: scale, font, text size, name color, background and border (including Daylight UI's global style and border glow), max rows, grow direction and flip, fade, and a Preview button.

**Requires [Daylight UI](https://www.curseforge.com/wow/addons/daylightui).**

## Install

1. Download the latest `Merci-vX.Y.Z.zip` from the [CurseForge project page](https://www.curseforge.com/projects/1862675).
2. Unzip it into the `Interface\AddOns\` folder of your World of Warcraft: Forever installation, so that you have `AddOns\Merci\Merci.toc`.
3. Make sure Daylight UI is installed and switched on. Type `/merci options` to open Merci's options.

## Layout

| Folder | Contents |
| --- | --- |
| `Merci/` | The addon, exactly as shipped. |
| `docs/` | Requirements, design notes, the CurseForge description page and the CurseForge project settings. |
| `art/` | The icon: the 1024×1024 master, the 400×400 CurseForge icon and the 64×64 in-game icon. |

## Credits

Made by **Zylbar**.

Special thanks to **Glowey**, whose Daylight UI plugin **Buff Manners** was the first thank-you addon I tried and inspired Merci's customizable thank-you messages, and to **fpsacha**, whose addon **Manners** also inspired Merci.

## License

The code is MIT licensed (see [LICENSE](LICENSE)). The text of the message lines in the "Zylbar's Blessings" mood set is © Zylbar, All Rights Reserved, and is not covered by the MIT License.
