# Priestly Forever

![Priestly's buff window in a group](https://media.forgecdn.net/attachments/1590/502/priestly-05-gif.gif)

*Example from an earlier build; the current window has additional controls.*

**The PallyPower-style buff manager for priests on World of Warcraft: Forever.** Power Word:
Fortitude, Divine Spirit and Shadow Protection for your whole party or raid, one click at a time.

> **[Buffy](https://www.curseforge.com/projects/1760483) is the consolidated version.** It combines
> Priestly, Magely and Wildly in one addon on the same engine, and picks Priest, Mage or Druid
> buffs for the character you log in. It starts with fresh settings rather than importing
> Priestly's, so disable Priestly while you use it, or you get two buff windows.

## Who needs a buff, at a glance

Each buff has a row for every group, coloured by how many people are missing it, with the lowest
remaining timer on the bar. Hover over a row to see each member, whether they're in range, and
click anyone to buff them.

## One click to rebuff

In a group, left-click casts the group Prayer once you know it; until then it casts the single-target
spell. It also does when Priestly is sure you're out of the Prayer's candles and you know the
single-target spell. When only low-level players are missing the buff, it casts
that on one of them within range, at a rank they can take. You can also have it cast the Prayer only
when enough members need it, or never. Right-click casts the single-target spell: on someone missing the buff, or
when everyone has it, on whoever's runs out first. If you know a Prayer but not its single-target
spell, both clicks cast the Prayer, for a candle, even if you chose never. No targeting, nothing
wired to a spell you don't have yet.

## Shadow Protection when it counts

Show it always, only when someone in the group already has it, or only inside the dungeons and
raids you pick. In the "when someone has it" mode, a window that closed itself comes back on its
own when someone gets it.

## Your candles, counted

A counter for each candle your Prayers use, Holy and Sacred, and Light Feathers once you know
Levitate, so you notice before you run out. Priestly can also buy the candles for you at a vendor, up
to a number you set. That is off until you turn it on, and not checked in game yet.

## New in v2.4.0

- **Out of candles? Left-click casts the single buff**, if you know it, instead of a Prayer the game
  refuses, and goes back to the Prayer once you have its candle again. It keeps the Prayer if you have the
  Reagent Economy perk, or if Priestly can't tell which candle your Prayer of Fortitude uses.
- **Low-level players get a rank of the single buff they can take**, when Priestly can read their level.
  Someone too low for every rank you know shows `LOW`. Prayers are still cast at your highest rank.
- **See who is dead.** The number on a row counts who is without the buff: the living in red, the dead in
  grey, the offline in white.
- **Someone was revived in the middle of a fight? Right-click the row** to rebuff them. Hunters and pets are
  left out. Not checked in game yet.
- **Shadow Protection no longer pops up at a boss pull** in the "when detected" mode, if Priestly had read
  before the pull that nobody has it. Not checked at a boss pull yet.
- **A grey timer after your own cast** while the game hides buffs, where there used to be a `?`. It's an
  estimate, until the buff can be read again.
- Shadow Protection can always show in battlegrounds, if you turn that on.
- Choose whether the window grows down or up as rows come and go.
- **`/priestly test`** shows the window with five full groups, or eight with `/priestly test 8`, so you can
  size it before a raid.

## Getting started

Join a group and the window opens. **`/priestly config`** opens the options, and
**`/priestly help`** lists every command and click. Settings are shared by all your priests.

**[Full guide, commands & troubleshooting](https://github.com/Spotnick2/priestly#readme)** ·
**[Report a bug or suggest a feature](https://github.com/Spotnick2/priestly/issues)**

*For World of Warcraft: Forever (Interface 16001). For TBC Classic Anniversary, use the archived
v1.0.6 release. Created by Spotnick. MIT licensed.*
