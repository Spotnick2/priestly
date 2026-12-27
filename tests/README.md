# Priestly tests

Automated unit tests that run under **Lua 5.1** (the interpreter WoW uses) with
no game client. Plain scripts on **[WowTestKit](https://github.com/Spotnick2/WowTestKit)**,
the scaffolding the addons share (assertions, the WoW API mock's mechanics, the
methods and TOC checks, each Forever build's API lists), at the commit and
client build `tests/kit.pin` names.

## Running

All tests:

```powershell
pwsh tests/run.ps1
pwsh tests/run.ps1 -KitDev    # against the ..\WowTestKit working copy, not the pin
```

`run.ps1` puts the pinned kit in `%LOCALAPPDATA%\WowTestKit\<sha>` (fetched
once, offline after that) and hands off to the kit's runner. `tests/kit.lua`,
`kit.ps1` and `fetch_kit.sh` are the kit's bootstrap copies: never edit them
here. A kit need is an issue on the kit, worked around in `wow_stubs.lua` with
a `-- WowTestKit #N:` comment meanwhile.

A single test, once `run.ps1` has fetched the kit (from the repo root, so the relative `loadfile`/`dofile` paths
resolve):

```powershell
& 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_clicks.lua
```

> Use the Lua **5.1** interpreter, not a newer Lua that may be first on `PATH`.
> `run.ps1` defaults to `C:\Program Files (x86)\Lua\5.1\lua.exe`; override with
> `-Lua <path>`. It also runs `luac -p` over the shipping files first.

**The tests need LibGroupBuffs-1.0 and LibGlass-1.0 checked out next to this
repository** (`../LibGroupBuffs`, `../LibGlass`), because Priestly loads both
before its own files: LibGlass first, then LibGroupBuffs, which draws with it.
`run.ps1` takes `-Library <path>` and `-LibGlass <path>` instead, or the
`LIBGROUPBUFFS` and `LIBGLASS` environment variables (#155), and prints which
copy and revision it used, warning when one is not at its `.pkgmeta` pin. At
the pins: `Use-LibAt.ps1 -Repo . -Pin -Run 'pwsh -NoProfile -File tests/run.ps1'`
(`C:\Projects\WoW\References\Tools`), which sets the variables to clean
copies. A single test run by hand reads the same variables, or the sibling
checkouts. There is no vendored copy to
fall back to, on purpose; a missing checkout fails loudly.

`test_probe.lua` also needs **ForeverProbe** (`../ForeverProbe`, or
`FOREVERPROBE`), the host PriestlyProbe is a module of. It is private, so CI
sets `FOREVERPROBE_OPTIONAL=1` and the file skips itself there; locally a
missing checkout is an error.

To test exactly what a release ships, clone each library at its pin:
`bash tests/fetch_external.sh Libs/LibGlass-1.0 <dir>` (and
`Libs/LibGroupBuffs-1.0`), then point the variables at those clones. CI does
exactly that.

## How it works

- **`wow_stubs.lua`** — Priestly's thin layer over the **shared** stub in
  `../LibGroupBuffs/tests/wow_stubs.lua`. The client surface itself lives
  there, so every absence and refusal measured on this client is measured
  once, for Priestly, Wildly and Magely. What stays local is Priestly's alone:
  a priest as the default unit, the globals this addon owns, the Encounter
  Journal functions only its probe calls, and the journal's defaults re-applied
  on every `WoW.reset()`. **Add a new global here; look for an API's stub in
  the library.**
- **The shared stub** — LibGroupBuffs' client APIs on top of WowTestKit's
  core (r35 on). It loads the kit through this repository's `tests/kit.lua`,
  so Priestly picks its own kit commit and build. Frames are the kit's: they
  *record their secure attributes*, a `C_Timer` that
  collects callbacks instead of waiting, `C_UnitAuras` backed by an injectable
  per-unit aura table with a secrecy switch, `C_Spell` / `C_SpellBook` backed
  by an injectable known-spell set, and units that carry a GUID and a Forever
  surname. Drive it through the exported `WoW` table:
  `WoW.reset()`, `WoW.SetUnit`, `WoW.SetAura`, `WoW.Know`, `WoW.DefineSpell`,
  `WoW.dispatch`. `dofile("tests/wow_stubs.lua")` **first** in every test.
- **`harness.lua`** — `check`/`eq`/`done` are the kit's globals (`H.check`,
  `H.eq`, `H.done` are the same functions), plus `near`, `loadAddon()` (loads LibGlass and
  then LibGroupBuffs, each through its own XML, then Priestly's files in TOC
  order, passing each `("Priestly", ns)` as the client does, failing on anything
  missing, and hands back the test seams) and `TeachSpells{...}` for the common
  "this priest knows X" setup.
- **`libfiles.lua`** — the one reader of the libraries' XML (the harness,
  `run.ps1`, `deploy.ps1` and CI use it), and the check that every texture
  LibGroupBuffs draws is in LibGlass's `Media/`.
- **`check_package.py`** — Buffy's package validator (Buffy #88), copied
  byte for byte from Buffy's `tests/check_package.py`: never edit it here. CI
  runs it on the BigWigs zip, and AGENTS.md's release step runs it on
  CurseForge's. **`package.txt`** lists the files Priestly ships that its TOC
  doesn't load: none.
- **`pkgmeta.lua`** — the one reader of `.pkgmeta`'s externals, by path.
  **`fetch_external.sh`** clones one at its pin and proves the checkout is it;
  **`pins.ps1`** (dot-sourced by `run.ps1` and `Tools/deploy.ps1`) says whether
  a local checkout is at its pin.
- **`test_deploy.ps1`** — runs `Tools/deploy.ps1` into temporary folders, through an absolute path,
  a relative one, one holding `..`, one ending in a slash and a drive root (a `subst` letter,
  removed after): each deploy must hold exactly the files the TOC lists, with stale ones purged
  (#151, ported from Wildly #95). `run.ps1` runs it last. CI doesn't: it runs on Linux.
- Internals that are file-local are reached through a **test seam**:
  `Priestly._test` at the end of `Priestly.lua` and `Priestly._testConfig` at
  the end of `PriestlyConfig.lua`. Both are harmless in game.
- A file's last line is the kit's `name: N passed, M failed`, and it exits
  non-zero on failure. `done` also fails on a stray `|` in any printed line
  (the client reads one as an escape).

## Test files

| File | What it pins down |
|---|---|
| `test_bridge.lua` | Priestly on top of LibGroupBuffs-1.0: `Priestly.GB` is the instance `lib:New` made, `Priestly.API` the library's own table, every `API.*` function Priestly calls exists there, rejected events and the settings checks reach the player through the one reporter, and Priestly refuses to start - saying why in chat, worded by `lib:Refusal`'s code - when the library is missing, did not finish loading, is below the floor, or LibGlass is missing or half-loaded; a code it does not know, a `Refusal` that throws, and an active copy with no `Refusal` are covered too. Run against the real library put into each state, not a fake. The real load order: r25's six files and r27's one, loaded first by another addon, are upgraded and accepted without a word. The compat adapters' own tests are in LibGroupBuffs' suite. |
| `test_methods.lua` | Every widget method the exercise reaches (login, the window, every slash command, both options pages and the instance dialog) exists on that widget type in the pinned build: `Kit.checkMethods`, with a floor on how many it records so the exercise cannot quietly shrink. |
| `test_manifest.lua` | The kit's `Kit.checkToc` (interface, version token, every listed `.lua` file exists, none listed twice), then the TOC and `.pkgmeta`: load order (LibGlass, LibGroupBuffs, `PriestlyCompat.lua`, Buffy's six `Family/` files, the adapter `PriestlyFamily.lua`, then the config, the options pages, the restock and the addon), `family.pin` naming exactly the `Family/` files the TOC loads, both externals read by path and pinned, `NEEDS_MINOR` equal to the pinned MINOR, saved variables, and each library's dev files ignored from here. |
| `test_availability.lua` | Which buffs get a row and what each click casts, per spell the priest actually knows — including the level-20 case where no group Prayer exists, and the Divine-Spirit-without-Prayer-of-Spirit case that used to show nothing. |
| `test_buffs.lua` | `GroupStat` counts, offline handling, the GUID-keyed aura cache surviving a roster reshuffle, combat secrecy (count down from cache, `UNKNOWN` rather than a confident `MISS`), duration learning in both directions, kept on a new build and reset on a new Interface, `PickTarget`, and `UNIT_AURA` filtering. |
| `test_clicks.lua` | The secure attributes after a rebuild: what `spell1`/`unit1` are actually set to, that they clear rather than cast on a corpse, that `PreClick` re-aims out of combat and leaves things alone in it, the popover rows, and what each "Left click in a group" setting makes the row and the popover cast (#162). |
| `test_roster.lua` | `GatherGroups` for solo / party / raid / pets, subgroup ordering, pets last, and two raiders sharing a first name. |
| `test_frames.lua` | Executes every script handler and event rather than asserting behaviour — the popover hover poll, row and popover clicks, the ticker, reagent tooltips, close in and out of combat, every registered event, every slash command. Also the spell report: an English fallback and a name built by an older library (r34) counted apart, and `/priestly help` in combat writing nothing to the protected window (`WoW.combatTouches`). Strict globals only catch what runs. |
| `test_class_gate.lua` | Another class gets nothing (#163): a Warrior on a new account, then beside a Priest's saved settings and with an old table of its own. Only `PLAYER_LOGIN` is ever registered there, and no event reaches the window, the policy or the engine (the list is checked against the source), no chat, no options page, no saved table written, taken or wiped, and one line from every `/priestly` command. Nothing before login either. Then the Priest: settings kept, pages registered, window open, old settings still carried over, every event registered, defaults run once. An error in the options pages, or a missing options file, is reported and the window still opens. |
| `test_build_silence.lua` | No build check (#146): a development copy on a new build says nothing about it and writes no build, read once from the chat of its whole load, login, zone change and `/reload`; no `newBuild` filter and no `measuredOnBuild` (LibGroupBuffs r40 retired both); a saved `seenBuild` is removed once, reported through the change hook, without a word in chat. Its own file, so the chat starts empty. |
| `test_detect_visibility.lua` | A window that closed itself for want of rows reopens when a detect-mode Shadow Protection aura gives it one (#150): out of combat at once, in combat at `PLAYER_REGEN_ENABLED` with no secure writes, never over a manual close, not for an unrelated aura removed or updated (only a unit that now has it asks), and not outside detect mode. What latches in combat (`F.AuraAction`): only a learned, enabled, detect-mode buff, one rebuild however many auras, and a latch that stays until the fight ends. A read the client refuses isn't a detection (#180): the row keeps its last answer through a boss pull, the priest's own cast shows it until its estimate ends and reopens a hidden window, and a changed mode drops the answer. |
| `test_low_level.lua` | On Priestly's own rows (#180): the Priest recipe's rank lists, the rank a low-level member gets with and without the Prayer, `LOW`, the dead counted apart, and a right click on someone revived in combat. |
| `test_candles.lua` | One candle per Prayer known (#49): Holy for tracked Fortitude rank 1, Sacred for tracked Fortitude rank 2+, tracked Spirit at any rank (an unreadable one too) and the Shadow Prayer in every mode; an unreadable Fortitude rank keeps the Shadow Prayer's candle, and warns only while Fortitude is tracked. |
| `test_family.lua` | Buffy's Priest recipe in Priestly (#151): built once from the private table, apart from another addon's copy; the host answering only for the settings Priestly offers; Shadow Protection in battlegrounds (#119) in each mode, entering and leaving one, in and out of combat; the fourteen defaults Priestly shares with the recipe equal to it, the window's three (#162) equal to Buffy's and none of Buffy's extra keys seeded; parity, where `family_parity.lua` runs one session over six saved-data fixtures and must give exactly `family_parity_431d444.txt`, recorded on Priestly before #151; the differences taken on purpose (instances by map ID, an invalid mode read as detect and repaired at login, the footer's words, the rank read while Fortitude is untracked); an unknown instance said once; and a partial install, in twelve shapes: one line in chat, no frames, saved data untouched. `Family/` being Buffy's bytes is `verify_family.sh`'s job, in CI. |
| `test_visibility.lua` | When the window opens itself and when it must not: a deliberate close surviving a reload and roster churn, joining a group reopening it, and a show asked for during combat happening once combat ends. |
| `test_merchant.lua` | Buying candles at a vendor (#122), ported from Buffy's: off by default, only the candles this priest's Prayers use, every limit (gold, stock, bags, packs, the vendor's limit per call), unknown facts buying nothing, one pending record per candle with its own timeout, and nothing bought while Buffy is loaded. |
| `test_preview.lua` | The test window (#121), ported from Buffy's: five or eight groups alone, in a group and over a closed window; no secure attribute on any row or member button, after hovering and clicking too; nothing saved; events, settings, "Show while solo", a group joined or left and a spell learned meanwhile; every other command ending it, a bare toggle from an open and a closed window; combat at each step, and a command about the window typed in it taking effect after, a waiting reset holding over a drag, and the others acting at once; and the real window opening where it would have without a test. |
| `test_growth.lua` | The edge that stays put (#120): positions saved by four different points open where they were, at two scales and in both directions, then keep the chosen edge through a new row, a `/reload`, minimizing, a drag, a reset and a fight. |
| `test_reagent_count.lua` | No candle left, so the left click casts the single buff (#178): which candle each Prayer needs, a rank it can't read, Reagent Economy, spent and bought again on the row and in the open member list, in combat, while closed and during a test, with the skip on, under a minimum and "single buffs only", a Prayer without its single, solo, and what `/priestly help` says. |
| `test_options.lua` | The two options pages (#162) as a player uses them: registration, one control per stored setting and none for the others, each change saved through the write path with the refresh it needs, the modes of Shadow Protection, the instance dialog (staged, saved, cancelled, "Use recommended"), the rows that come and go with "Left click in a group", an open page after `/priestly adopt`, and another addon's copy of `Family/` beside it. |
| `test_config.lua` | SavedVariables: fresh defaults (the Forever raids' from three logged raid nights, #161, with a saved choice kept), the one-time migration off the TBC line (drops TBC instances, keeps the user's own settings), the duration store (kept across builds, reset on a new Interface), and the three Shadow Protection modes. |

## The stub is an allowlist, and it must model absences

The shared stub fails the run on the read of any global it does not define, so it is the list of
APIs verified present on this client. Priestly's own globals are added on top of it, in the local
`wow_stubs.lua`, with `WoW.allowGlobal`.

Anything the addon reads **guarded** — `if Priestly_OpenConfig then`, which exists because
`PriestlyConfig.lua` can fail to load while `Priestly.lua` carries on — has to be allowed as nil
there, or the guard throws inside the stub and the branch it protects can never be tested.
`tests/test_bridge.lua` scans the source for those guards and checks them against the list, so the
two cannot drift. That only works if it is also honest about what is *missing*
and about behaviour that differs:

- `MouseIsOver` is deliberately **not** defined — Forever removed it. Defining it is how a call to
  it survived into a build and surfaced only as a Lua error on mouseover in game.
- `UnitName` returns only the first name for units other than the player, as measured.
- `C_Spell.GetSpellInfo(name)` resolves only spells the player knows; by ID it always resolves.
- Aura reads throw under combat secrecy, while `GetAuraDataBySpellName` returns nil.
- A widget method the pinned build lacks reads as nil and fails where it is called; one the build
  has but on another widget type fails `test_methods`.
- `WoW.dispatch(event, ...)` fires every frame registered for an event, the way the game does. The
  addon has three event frames; firing one leaves the others in a state that never occurs in play.

## What these cannot cover

Anything that needs the real client: whether a `SecureActionButtonTemplate`
click genuinely casts, combat lockdown behaviour, whether `GetInstanceInfo()`
returns the map IDs in `Family/Instances.lua`, and how the options pages
render. Those live in the in-game checklist in `AGENTS.md`.
