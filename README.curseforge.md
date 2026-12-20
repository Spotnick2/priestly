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

In a group, left-click casts the group Prayer once you know it; until then it buffs someone who
needs the single-target spell. You can also have it cast the Prayer only when enough members need
it, or never. Right-click casts the single-target spell: on someone missing the buff, or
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
to a number you set. That is off until you turn it on.

## New in v2.3.0

- **Left-click now casts the group Prayer every time you click in a group**, for a candle each, even
  when everyone has the buff. You can have it skip a Prayer nobody needs, cast it only when enough
  members need it, or never cast it. Solo, it casts the single buff, except for Shadow Protection.
  If you don't know a Prayer's single buff, the Prayer is cast in these cases too, for a candle,
  because there's nothing to cast instead.
- **Priestly can buy your candles at a vendor**, if you turn it on. While Buffy is loaded, it buys
  nothing. Not checked in game yet.
- New options pages, with a searchable list of instances for Shadow Protection. Your settings are kept.
- Picking The Deadmines, The Stockade, The Temple of Atal'Hakkar, Krol'Dok Stronghold or Shaper's
  Terrace for Shadow Protection did nothing. Priestly now recognizes them, and the list works in
  every game language.
- Once you knew a Prayer, the member list couldn't tell who was in range. It now shows who is within
  the single buff's 30 yards.
- On a character that isn't a Priest, Priestly does nothing.

## Getting started

Join a group and the window opens. **`/priestly config`** opens the options, and
**`/priestly help`** lists every command and click. Settings are shared by all your priests.

**[Full guide, commands & troubleshooting](https://github.com/Spotnick2/priestly#readme)** ·
**[Report a bug or suggest a feature](https://github.com/Spotnick2/priestly/issues)**

*For World of Warcraft: Forever (Interface 16001). For TBC Classic Anniversary, use the archived
v1.0.6 release. Created by Spotnick. MIT licensed.*
