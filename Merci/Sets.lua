-- Merci/Sets.lua: the mood sets and their thank-you lines. DATA ONLY, no code.
-- ============================================================================
-- HOW TO EDIT THIS FILE (no programming needed)
--
--  * Open it in Notepad (or any text editor) and save it as plain text.
--  * Each mood set is one block between { and }, ending with a comma.
--  * Each thank-you line is written between double quotes: "like this",
--  * After editing, type /reload in the game (or log out and back in).
--    You do NOT need a new version of Merci.
--
-- TAGS (optional)
--  * A plain line in quotes is for everyone.
--  * To give a line a tag, write it as a small block instead:
--        { text = "May your road be kind.", sex = "female" },
--    sex  = "female"  the line is only used for female characters
--    sex  = "male"    the line is only used for male characters
--    (leave sex out, or use "any", for everyone)
--    class   = "druid"            only for druids
--    class   = "warrior, paladin" for warriors OR paladins (commas or spaces)
--    race    = "tauren"           human, dwarf, night elf, gnome, orc, undead,
--                                 tauren, troll, skyborne ...
--    faction = "horde"            "alliance" or "horde"
--    (leave a tag out for everyone). Tags can be mixed; then ALL must fit:
--        { text = "Frickin' droods...", class = "druid", faction = "alliance" },
--    The tags are about the person who buffed you. Tags don't count toward
--    the 200 characters.
--  * A gender switch inside the text: {bulls/cows} becomes "bulls" for a
--    male buffer and "cows" for a female one (male word first).
--  * A line can have up to 4 text lines. Separate them with \n :
--        "First text line.\nSecond text line.",
--    join = true      sends those text lines together as one chat message
--    (leave join out to send them one after another)
--
-- CHARACTERS YOU MUST WRITE SPECIALLY (inside the quotes)
--  * A double quote:  \"      e.g.  "Like Renee said, \"You complete Me\"."
--  * A backslash:     \\
--  * A line break:    \n
--  * Everything else (apostrophes, commas, emoji-free symbols) is fine as is.
--  * Don't remove the commas at the end of lines, or the { } brackets.
--
--  * "on = true" next to a set's name means it is ticked by default. Leave it
--    out and the set starts unticked. "warn" is a warning shown next to the set.
--
-- LIMITS
--  * Up to 30 thank-you lines per set.
--  * Each text line up to 200 characters.
--  * Merci removes characters that can't be printed, and cuts lines that are
--    too long. A line or set it can't read is skipped, and Merci says so in chat.
--
-- ZYLBAR'S BLESSINGS
--  * The set "Zylbar's Blessings" is locked in the game: players can tick it on
--    or off, but cannot change it there. The lock is enforced by Merci's code,
--    so changing locked = true here does not unlock it.
--  * Its text is (c) Zylbar, All Rights Reserved (see LICENSE.txt).
--
-- IF SOMETHING GOES WRONG
--  * A typing mistake (a missing quote, comma or bracket) stops this file from
--    loading. Merci then keeps working with no built-in lines and prints a
--    message in chat. Fix the mistake and /reload.
-- ============================================================================

local _, ns = ...

ns.SETS_DATA = {

  { id = "zylbar", name = "Zylbar's Blessings", by = "Zylbar", locked = true, on = true,
    lines = {
      "May all your goats be free of fleas, and may your camels never spit.",
      { text = "May you be the mother of a hundred sons.\nMay you be the lover of a hundred men.\nMay you be the keeper of a hundred friends.\nAnd may you be the killer of a hundred snakes.", sex = "female", join = false },
      "Though you walk through the valley of the shadow of death, you shall fear no evil, and you know why.",
    },
  },
  { id = "happy", name = "Feeling Happy", on = true,
    lines = {
      "Oooh. That tickles. Thanks for the buff.",
      "I'll raise a glass to you over the next miscreant i eliminate.",
      "Hope i saw you in time to return the kindness.",
      "Thanks for setting our culture in this realm with drive-by buffing.",
    },
  },
  { id = "silly", name = "Feeling Silly",
    lines = {
      "You can lead a horse to water, but you can't stop'em from pissin' in it",
      "Thanks for the buff, what with the incoming comet and all. Or was it an asteroid?",
      "I farted just when your buff hit me, and i thought, no, a fart curse?",
      "I'm hopelessly cross-eyed, but i think it was you who buffed me. tyvm.",
      "Like Renee said to Tom, \"You complete Me\".",
      { text = "Frickin' droods. Think you own Darnassus.  Well gl anyway and thanks for the buff buddy.", class = "druid", faction = "alliance" },
      { text = "Frickin' {bulls/cows} buncha smelly tree huggers. Thanks for the buff anyway.", race = "tauren", faction = "horde" },
    },
  },
  { id = "sad", name = "Feeling Sad or Defensive",
    lines = {
      "I can't believe you were nice to me. Nobody is ever nice to me. tyvm.",
      "Great buffs, but i'll be dead and they'll all get wiped soon enough.",
      "You were nicer to me than momma. She never gave no buffs.",
      "I may be beyond help on this mission, but i appreciate the buff.",
    },
  },
  { id = "angry", name = "Feeling Angry",
    lines = {
      "Go away.  Leave me alone.   Oh and thanks.",
      "I don't need jack from you. But thanks anyway.",
      "OK great. You're generous. We get it. Bah humbug. well thanks.",
      "Was that you, messing with my careful balance of buffs? :-}",
    },
  },
  { id = "nomanners", name = "No Manners",
    lines = {
      "OK. Got it. Whatever. Thanks i guess.",
      "Say while your handing stuff out, lemme hab 5 gold",
      "Never look a gift horse under the tail",
      "What, like i can't take care of myself ?",
    },
  },
  { id = "vulgar", name = "Feeling Vulgar",
    warn = "Insulting language sent to strangers can get your account reported and banned. Most players also see it as **** with the profanity filter.",
    lines = {
      "Fuck off and die",
      "Bitches don't do shit without expecting something back",
      "GTFO away from me",
    },
  },
}
