# Priestly Forever

**Priestly** is a lightweight buff manager for priests, inspired by **PallyPower**. It tracks
*Power Word: Fortitude*, *Divine Spirit* and *Shadow Protection* across your party or raid and lets
you rebuff with a single click.

This is the **World of Warcraft: Forever** edition (client 1.60.1, Interface `16001`).

> **[Buffy](https://github.com/Spotnick2/Buffy) is the new consolidated version.** It combines
> Priestly, Magely and Wildly in one addon on the same engine, and picks Priest, Mage or Druid
> buffs for the character you log in. It starts with fresh settings rather than importing
> Priestly's, so disable Priestly while you use it, or you get two buff windows.

![Priestly buff window in a group](https://raw.githubusercontent.com/Spotnick2/priestly/main/docs/screenshots/priestly-05.gif)

*Example from an earlier build; the current window has additional controls.*

> **Playing TBC Classic Anniversary?** Install **v1.0.6** — the last release for that client. It
> stays available on CurseForge and the CurseForge app will keep offering it for the Anniversary
> game version. The Anniversary line is no longer being developed.

---

## Features

* **One row per group, per buff** — colour-coded by how many people are missing it, with the lowest
  remaining timer on the bar.
* **One-click buffing** — in a group, left-click casts the group Prayer; right-click casts the
  single-target spell on someone missing the buff, or when everyone has it, on whoever's runs out
  first. If you know a Prayer but not its single-target spell, both clicks cast the Prayer. No
  targeting.
* **You decide when a candle is spent** — let left-click cast the Prayer whenever you click, only
  when enough members need it (you set how many), or never, as long as you know the single-target
  spell to cast instead. It can also skip a Prayer nobody needs. Out of candles, it casts the single buff
  if you know it (the exceptions are under "What a left click casts").
* **Low-level members get a rank they can take** — the single buff is cast at the highest rank you know
  that should land on them. Prayers are still cast at your highest rank.
* **See who is dead or revived** — a row counts the living, the dead and the offline apart, and in
  combat its right click goes to someone who died and was revived (not checked in game yet).
* **Works before you have the Prayers** — while you only know the single-target spells, left-click
  simply buffs whoever needs it. Nothing is wired to a spell you do not have.
* **Per-member popover** — mouse over a row for the full list with range indicators and per-person
  click casting.
* **Group-aware** — follows party and raid changes, subgroups, and pets. Hunter and Warlock pets
  are never listed: on Forever they scale from their master.
* **Reagent tracking** — a counter for each candle your Prayers use, and Light Feathers once you
  know Levitate. Prayer of Fortitude uses Holy Candles at rank 1 and Sacred Candles above it;
  Prayer of Spirit and Prayer of Shadow Protection use Sacred Candles. A Prayer's candles count
  while its buff is turned on; Prayer of Shadow Protection's count whenever you know it.
* **Candle restocking, if you want it** — off by default. When on, opening a vendor who sells candles
  buys the ones your Prayers use, up to a number you set.
* **Shadow Protection when it counts** — always, only when someone in the group already has it, or
  only inside instances you pick, under "Edit instances" in the options. Set to "when someone has
  it", a window that closed itself for lack of rows comes back when someone gets Shadow Protection,
  or when the fight ends if it happens in combat. A window you closed yourself stays closed. While
  buffs can't be read, as at a boss pull, the row stays as it was when Priestly could last read them. If
  you cast it yourself meanwhile, the row appears: at once outside combat, or after the fight.
  You can also have it always show in battlegrounds.
* **Window controls** — minimize without closing, lock its position, adjust size and opacity, choose
  which side the member popover opens on and whether the window grows down or up.

---

## Usage

```
/priestly          toggle the window
/priestly show     force open
/priestly hide     close
/priestly config   open the options
/priestly reset    reset the window position
/priestly test     show the window with five full groups (test 8: eight groups; test off: end it)
/priestly pos      explain the window's saved position
/priestly adopt    use this character's old settings for all your priests
/priestly help     full command and click reference, then the spell names Priestly reads
```

If a member shows `?`, note where it appears: beside the class icon it means the
spell's range is unknown, or, once you know the Prayer, that the member is farther than the
single buff's 30 yards and the Prayer may still reach them; in place of a timer it means the buff
cannot be read and there is nothing to count from: no earlier reading and no cast of yours. A muted
`MISS` means that, while buffs can't be read, they were last seen without the buff or its time ran out.
`LOW` means they are too low level for every rank you know, and `DEAD` that they are dead without the buff.
The two `?` are independent, and neither proves a language problem. For a battleground report, include a
screenshot showing the column, whether you are in combat, whether it recovers afterwards, and the
spell-name report at the end of `/priestly help` (locale, game build, addon/library versions and
resolved names).

The window opens on its own when you join a group.
On a character that isn't a Priest, Priestly does nothing, and every command just says so.

Settings persist between sessions. Buff choices and window options are shared across your priests;
whether the window is open is saved per character. If you previously configured different priests
and want one character's older setup to become the shared setup, log into that character and use
`/priestly adopt`.

### What a left click casts

In a group, left-clicking a row casts the Prayer once you know it, for one candle, even if everyone
already has the buff. Solo it casts the single buff, except Shadow Protection, whose Prayer lasts
twice as long, and a Prayer whose single buff you don't know. **Options > AddOns > Priestly**, under
"Left click in a group", changes that:

* **Group Prayers** — *Whenever you click* (the default), *When enough members need it*, or *Never,
  single buffs only*. Below the number you set, the click casts the single buff instead. The count
  covers members within 30 yards whose buffs Priestly can read.
* **Skip unnecessary group recasts** — off by default. When on, the row's left click casts a Prayer
  only if someone is missing the buff or has under 10 minutes left. Out of combat, Shadow
  Protection's Prayer is also cast when everyone who has the buff has the shorter single. It covers
  only the row's own left click: a click on a member in the popover casts on them when they can take
  the buff, and spends a candle when that cast is the Prayer.

**Out of candles**, the left click casts the single buff, and the row's tooltip says why. It casts even
when nobody needs the buff, with *Skip unnecessary group recasts* on too, and the Prayer is back as soon
as you have its candle again. In combat, the button keeps the spell it held when the fight started.
Priestly keeps the Prayer when it can't tell which candle your rank of Prayer of Fortitude uses, when you
don't know the single buff, or if you have the Reagent Economy perk (not checked in game yet).

**Low-level members.** A single buff is cast at the highest rank you know that the member can take: up to 10
levels above theirs, the classic limit. If Priestly can't read their level, it casts your highest rank, as
Prayers always do. When only members too low for the Prayer are missing the buff, the
left click casts the single buff on one of them within range, without a candle. If that's so when a fight
starts, it stays on that member until the fight ends. With all of them out of range, it can still cast the
Prayer, for a candle, though everyone else has it; with *Skip unnecessary group recasts* on, it casts
nothing then. A member too low for every rank you know shows `LOW` and isn't
counted as missing.

Right-click casts the single buff. If you know a Prayer but not its single buff, both clicks cast the
Prayer, for a candle, whatever you choose under *Group Prayers*. In combat, a change reaches the
buttons after the fight.

### Buying candles

**Options > AddOns > Priestly**, under "Vendor restocking". *Buy candles at vendors to reach target*
is off by default, because it spends your gold. When on, opening a vendor who sells candles buys the
ones your Prayers use, up to the target for each type (80 to start with, 1 to 200):

* Prayer of Fortitude's and Prayer of Spirit's candles are bought while the buff is turned on in the
  options. Prayer of Shadow Protection's are bought whenever you know it.
* It buys what your gold pays for and what fits in your bags. If Priestly can't read your gold, your
  bag space or a Prayer's rank, it doesn't guess: that purchase isn't made.
* Chat says how many more candles are in your bags. Any you bought by hand in the meantime count too.
* **While Buffy is loaded, Priestly buys nothing**, even with Buffy's own restocking off. Your choice
  is kept for when Buffy isn't loaded.

Use **-** in the header to minimize to a small header, and **+** to restore the
buff rows. This keeps the window accessible; **X** still closes it. Minimize and
restore wait until combat ends. The choice lasts for the current session and
resets to expanded on `/reload` or login. Dragging, locking and resetting the
window work in either mode outside combat.

Under **Options > AddOns > Priestly > Window**, *Window growth* says which edge stays in place as rows
come and go: *Down* (the default) keeps the top, *Up* keeps the bottom.

`/priestly test` previews the window with five full groups, and `/priestly test 8` with eight, so you can
size it before a raid, even when you're alone. Its members are invented and clicks cast nothing. It
can't be dragged: `/priestly test off` brings back your own group's window, which you can place, and
outside combat so does any other `/priestly` command. The test opens only outside combat. During a fight,
`/priestly test off` or a command about the real window, such as `show`, `hide`, `reset` or `adopt`, takes
effect when the fight ends; `help`, `pos` and `config` work at once and leave the test open.

**Row colours:** green = everyone has it · yellow = some missing · red = nobody has it ·
grey `?` = buff state cannot be read right now (the client hides aura data during combat; Priestly
keeps counting down from the last reading instead of guessing). While buffs can't be read, a member last seen
without a buff, or whose buff has run out since, is shown in a muted colour.

**The number beside a row's icon** counts the members without the buff: red when they're alive, muted red when
Priestly only remembers it from before, grey when they're dead, white when they're offline. A row where
everybody is dead says `DEAD`.

**Revived during a fight.** When a member of a row's group dies and is revived in combat, the row's right
click casts the single buff on them, up to two clicks per revival. With several members revived, each gets
a first click before anyone gets a second, and the row's tooltip names who is next. Hunters (Feign Death could
look like a death) and pets are left out. Not checked in game yet.

**A grey timer is an estimate.** When you cast a buff on someone while buffs can't be read, their timer
counts from your cast, in grey, until the first real reading replaces it. It can be wrong: a dispel can
end the buff sooner. A remembered timer that would outlast your cast keeps counting down instead. Some
bosses keep buffs hidden out of combat too until the group leaves the dungeon (Mor Grayhoof in Lower
Blackrock Spire); there, the grey timers are how Priestly follows what you cast.

**Where a single-buff click on a row goes while buffs can't be read.** Out of combat it picks someone
still on `?` over someone whose time is only an estimate, so it moves on from the person you just buffed.
A shorter timer from an actual reading still goes first. In combat, the row keeps the target it had when
the fight started, except for a right click on someone revived. A single buff you cast on a pet gives it no grey timer, because pet names aren't unique, so
the row can keep picking that pet: click the others in the member list.

---

## Installation

### CurseForge (recommended)

Install through the CurseForge app and enable it in game.

### GitHub and Wago

Download from [GitHub Releases](https://github.com/Spotnick2/priestly/releases/latest)
or [Wago Addons](https://addons.wago.io/addons/priestly-priest-buff-manager-pally-power-style).
Both include the required libraries.

### Manual

Download the release zip and extract it so the folder lands at:

```
World of Warcraft/_forever_/Interface/AddOns/Priestly/
```

---

## Good to know

Priestly uses single-target buffs until you learn the corresponding Prayer. It learns buff
durations from live auras and relearns them when the game's interface version changes. If an instance is
missing from the Shadow Protection list, please report its in-game name.

Buying candles, the options pages, the left-click choices, *Always show in battlegrounds*, *Window
growth*, `/priestly test`, the ranks for low-level members, the right click on someone revived and how
Shadow Protection's row behaves at a boss pull are checked in Priestly's offline tests only, not yet in
the game with Priestly. The exact level limit for a rank isn't checked either. Please report anything
that looks wrong.

Forever can hide aura data during combat. When it does, Priestly uses its last observation and
shows `?` if no reliable reading is available. Window movement, closing and minimize/restore
requests made during combat take effect after combat ends.

A world buff such as Might of Stormwind or Warchief's Blessing, or Camp Benefits, can make the
game refuse Power Word: Fortitude with "A more powerful spell is already active". When that happens
out of combat to the rank the row casts, whether you cast it from the window, an action bar or a
macro, the row's single-target click moves on to the next member for up to 30 seconds, or until that
member's buffs change. You can still pick them from the popover. A refused lower rank, a refusal in
combat and one on a pet change nothing: the click aims as before.

The window's text uses the font for your game's language, so a Korean or Chinese client shows
names and labels as text. A Korean or Chinese character name on an English client still shows as
boxes: the client's English font has no such characters.

---

## Feedback

Open an [issue on GitHub](https://github.com/Spotnick2/priestly/issues) or leave a comment on
CurseForge. Include whether the problem happened in combat, a screenshot if the display looks
wrong, and the lines `/priestly help` ends with: your locale, game build, Priestly and library
versions, and the spell names Priestly reads from the client, with any it could not read flagged.
Use `/console scriptErrors 1` to show Lua errors that the client otherwise hides.

## Author

**Spotnick**

## License

MIT — see [LICENSE](LICENSE).
