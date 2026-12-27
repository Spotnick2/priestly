# Priestly Agent Instructions

Trust these instructions. Search the codebase only when information here is incomplete, stale, or
appears incorrect.

## Review policy

Use `$wow-addon-review` as the shared source of truth for review routing, committed-diff scope,
client/API evidence handling, validation, finding format, and merge-readiness verdicts.

Repository-specific additions:

- Post every pull-request review and follow-up review on the PR, then link the posted review in the
  final response.
- A new client build is a diff, checked centrally; only an Interface bump is a full re-check
  ("Changing patch compatibility" below). The API reference is the newest
  `C:/Projects/WoW/References/Forever/api/forever-api-<version>.<build>.md`. Runtime measurements live in
  `docs/FOREVER-PROBE.md`; addon-agnostic Forever findings live in
  `C:/Projects/WoW/References/Docs/PORTING-TBC-TO-FOREVER.md`.

## What This Repository Is

Priestly Forever is a World of Warcraft addon for **WoW: Forever 1.60.1** (Interface `16001`). It
provides PallyPower-style Priest buff management for Power Word: Fortitude, Divine Spirit / Prayer
of Spirit, and Shadow Protection across party and raid members.

**TBC Classic Anniversary is no longer supported.** v1.0.6 was the final TBC release; it stays
downloadable on CurseForge for Anniversary players, and the code is archived on the
`tbc-anniversary` branch / `v1.0.6` tag. Do not add flavor branching for it.

Forever is *Vanilla content running on Blizzard's Retail (Mainline) codebase*: content assumptions
are Vanilla, API assumptions are Retail. The field notes for this client are
`C:\Projects\WoW\References\Docs\PORTING-TBC-TO-FOREVER.md` — read them before touching an unfamiliar API.

There is no build system, compiler or package manager. The BigWigs packager handles releases.

## Repository Layout

- `Priestly.toc` — addon manifest. Interface version, saved variables, load order.
- `PriestlyCompat.lua` — the bridge to the shared library: asks it for Priestly's instance
  (`lib:New`, exposed as `Priestly.GB`) and its compat layer as `Priestly.API`, and holds Priestly's
  one reporter, which prints everything the library has to say — the settings checks and rejected
  events. No API code lives here any more.
- `Family/Settings.lua`, `Family/ClassSheet.lua`, `Family/InstancePicker.lua` — **Buffy's** options
  widgets, class sheet and "Edit instances" dialog (#162), under the same rule as the recipe below.
- `Family/Family.lua`, `Family/Instances.lua`, `Family/Priest.lua` — **Buffy's** Priest recipe, a
  byte-for-byte copy at the Buffy commit `family.pin` names (#151): `DEFS`, the pet filter, the
  candles and the feather, the spec icon, the instance list, and when Shadow Protection shows.
  **Never edit them here**; see "Who owns what".
- `family.pin` — that Buffy commit and the files copied, written by Buffy's export script. Not
  packaged.
- `PriestlyFamily.lua` — the adapter: builds the host the recipe reads settings through and calls
  the recipe once, into the addon's private table (`ns.priest`, `ns.host`), never a global.
- `PriestlyConfig.lua` — defaults, the saved tables and every write to them, migrations, exported
  config helpers.
- `PriestlyOptions.lua` — the two options pages ("Priestly" and "Window") built from Buffy's
  widgets: their words, Priestly's own rows, and what each change does to the window.
- `PriestlyRestock.lua` — buying candles at a vendor (#122), opt-in; see "The candle restock".
- `Priestly.lua` — the engine and the window built from the recipe, chat text, event handling,
  slash commands and the test seam. Everything else is LibGroupBuffs (one file, `LibGroupBuffs.lua`, since r26;
  the names below are its sections, and each is built through `Priestly.GB`):
  - `Engine` is the buff logic (aura cache, roster, stats, targeting, click mapping,
    `UNIT_AURA` filtering). Priestly builds one engine with the recipe's definitions and
    member filter, `MAX_MEMBERS` as the pet bucket size, its config accessors, the shared
    `F.ShowRule` as `isVisible` and its duration store, and calls it through thin locals (`BuffRem`, `GroupStat`, `PickTarget`, ...).
  - `UI` is the window (rows, popover, secure buttons, dragging, ticker, and what combat
    defers), drawn in LibGlass-1.0's material.
    Priestly builds one `ui` with its title, the recipe's spec icon and footer, and its config
    accessors, and its events and slash commands call `ui:Update()`, `ui:Open(delay)`,
    `ui:Close(manual)`, `ui:ScheduleRefresh()`, `ui:OnCombatEnd()`, `ui:ResetPosition()` and so on.
  - `Visibility` decides **when** the window opens and when it must not. Priestly builds one
    `vis` with its class, solo setting and saved `visible`, and its events report what happened —
    `vis:Login()`, `ReadyCheck()`, `GroupJoined()`, `RosterChanged()`, `SoloToggled(on)`,
    `ContentChanged()`. **Do not add a window-policy branch to `Priestly.lua`.** This used to live
    here, in Wildly and in Magely as three copies, and every defect they produced was one found in
    a single addon and left standing in the other two (LibGroupBuffs#22 lists them). `ContentChanged`
    is one method for every source — a setting, a spell learned, zoning — because splitting it is
    what grew the copies. What stays Priestly's is whether a notification is worth making at all.
  A change to how buffs are read, targeted or drawn belongs in the library.
- `tests/` — Lua 5.1 unit tests, no game client. See `tests/README.md`.
- `Tools/deploy.ps1` — deploy to the local Forever AddOns folder: Priestly's files as the TOC lists
  them, `Family/` included (a listed file that's missing stops it before anything is copied, and one
  the TOC no longer names is removed), and both libraries, at their
  `.pkgmeta` pins (`-SiblingLibs` for the checkouts next to this repository).
- `Tools/PriestlyProbe/` — throwaway in-game API probe, a **ForeverProbe module** (`/fp pp`; its
  procedures are `/fp steps pp smoke|auras|secure|click|persist`; `smoke` is the priest check an
  Interface bump rests on: Priestly's window, its buff read and a row click). Read `C:\Projects\WoW\References\Docs\PROBES.md`
  before changing it. `Tools\deploy.ps1 -Probe` deploys it through ForeverProbe's own
  `Tools\deploy.ps1 -Module` (`..\ForeverProbe`, or `$env:FOREVERPROBE`), which deploys the host first,
  checks and lints the module and stamps its TOC. Its tests
  (`tests/test_probe.lua`) load the host from that checkout, so CI skips them
  (`FOREVERPROBE_OPTIONAL=1`) and they run locally only. Delete once `docs/FOREVER-PROBE.md` is
  settled.
- `.github/workflows/` — package-check: tests against the pinned libraries, `Family/` checked
  against Buffy at `family.pin`, dry-run package, and a
  check that the zip is exactly the addon plus both libraries at their pins (`tests/check_package.py`,
  Buffy's validator, with `tests/package.txt`). On a tag it then
  publishes that zip as a GitHub Release and on Wago Addons (see Packaging).
- `tests/release_files.sh` — the tag's release notes and `release.json`, for those two jobs.
- `.pkgmeta`, `README.md`, `CHANGELOG.md`, `LICENSE` — packaging and user-facing material.

**Two dependencies, embedded side by side:**

- **[LibGroupBuffs-1.0](https://github.com/Spotnick2/LibGroupBuffs)**, the shared library behind
  Priestly, Wildly and Magely (issue #3): compat layer, engine, window, window policy, settings.
- **[LibGlass-1.0](https://github.com/Spotnick2/LibGlass)**, the glass material LibGroupBuffs'
  window draws with. LibGroupBuffs does not embed it itself (the packager does not fetch an
  external's own externals), so Priestly declares both. See "The glass material" below.

Neither is ever committed here — `Libs/` is git-ignored:

- **Release:** `.pkgmeta` `externals` embeds them at `Libs/LibGroupBuffs-1.0` and
  `Libs/LibGlass-1.0`, each **pinned** — to a tag (`r<MINOR>`), or to a full commit while Priestly
  pilots a library release before it is tagged — so a release cannot change underneath its own
  source. Never `tag: latest`, and **no comment on a value line**: the packager's YAML reader keeps
  it as part of the ref. **Never push a Priestly tag, alphas included, with a commit pin:**
  CurseForge's webhook silently builds no file from one (Buffy v0.1.1-alpha1/-alpha2). Get the
  library tagged first.
- **Development:** `Tools/deploy.ps1` ships each library **at its `.pkgmeta` pin** (#149): it asks
  the shared `C:\Projects\WoW\References\Tools\Use-LibAt.ps1 -Pin -KeepSet -PassThru` for clean
  cached copies, and stops without deploying if a pin can't be resolved. `-Library` / `-LibGlass`, or
  `$env:LIBGROUPBUFFS` / `$env:LIBGLASS` already set (`Use-LibAt.ps1 -Lib <name> -PR <n> -Deploy`),
  win over the pins; `-SiblingLibs` deploys the checkouts **next to this repository**
  (`../LibGroupBuffs`, `../LibGlass`) as they are. `tests/run.ps1` reads `-Library` / `-LibGlass`,
  else the variables (#155), else those checkouts: run it at the pins with
  `Use-LibAt.ps1 -Repo . -Pin -Run 'pwsh -NoProfile -File tests/run.ps1'`. Both print the revision
  they used, warn when a copy is not at its pin, and fail loudly if one is missing. There is no
  vendored fallback: a stale copy would pass the suite against code that no longer ships.
- **CI** fetches each pinned ref (`tests/fetch_external.sh`), not the libraries' `main`.

`.pkgmeta`'s externals are read **by path**, through `tests/pkgmeta.lua` — run.ps1, deploy.ps1, CI
and the manifest test all use it. With two externals, "the first `tag:` in the file" is LibGlass's.

To change something in the compat layer: change it in the library (with its tests), merge and tag
it `r<MINOR>`, then move the pin in `.pkgmeta` — in a release made anyway: players get library
fixes earlier through whichever addon ships the newest copy, since LibStub runs that one.
`tests/test_manifest.lua` checks the TOC paths, the `.pkgmeta` externals, the pins, `NEEDS_MINOR`
and the ignore rules all agree.

## Architecture

**Who owns what** is decided in Buffy's
[`docs/FAMILY.md`](https://github.com/Spotnick2/Buffy/blob/8355388f6eaaac76bc3e4c2c2eaef52797985a68/docs/FAMILY.md)
(Buffy #85, merged in Buffy PR #90). Read it before changing class behaviour here.
- **LibGroupBuffs** stays the class-agnostic engine and window.
- **Class behaviour starts in Buffy**, in its `Family/` folder. That covers the buff definitions,
  defaults, targeting rules such as the pet filter, instance lists, reagents and the spec icon.
  Later it also covers the host policy every addon repeats, such as aura → visibility with the
  combat latch.
- **Priestly keeps the product:** its TOC and identity, slash commands, `PriestlyAccountDB` and
  `PriestlyDB` with every write to them, migrations, which options pages there are, their
  words, and its chat text.

**Since #151, `Family/` is Buffy's**, a byte-for-byte copy at the commit `family.pin` names. CI's
`tests/verify_family.sh` (Buffy's checker, exported with the files) fails on a missing, extra or
edited file, or a commit that isn't on Buffy's `main`. It reads the **committed** tree, so commit
before running it. `.gitattributes` stores the files with LF, because the check compares git blobs.
To take a newer recipe:
1. From Buffy's checkout: `bash Tools/family/export.sh ../Priestly PRIEST --settings` (without
   `--settings` it leaves out the options pages' three files). It rewrites `Family/`, `family.pin` and
   `tests/verify_family.sh`, and commits nothing.
2. Run the suite. `tests/test_family.lua` holds Priestly to what its players see: its defaults
   equal to the recipe's, and a scripted session over six saved-data fixtures giving exactly
   `tests/family_parity_431d444.txt`, recorded on Priestly before #151. A difference there is a
   change players will see: check it, and record the new text only with the reason in the PR.
3. One Priestly PR: the pin bump and whatever the adapter needs.

**Which shared behaviours Priestly has adopted is recorded in Buffy, not here**, in its
[`Tools/family/manifest.json`](https://github.com/Spotnick2/Buffy/blob/main/Tools/family/manifest.json)
(procedure: [`docs/FAMILY.md`](https://github.com/Spotnick2/Buffy/blob/main/docs/FAMILY.md), "The
family manifest"). Buffy's Family drift report checks `family.pin` on `main` against it. A merged
adoption, or an exception (`n/a`, `excluded`), is recorded there by a Buffy PR. When you change
`family.pin`, say so on the Buffy issue the manifest names for that behaviour.

**The adapter, `PriestlyFamily.lua`:**
- `host.Get` reads `PriestlyAccountDB` live, and answers **only for the keys in `SUPPORTED`**, the
  settings Priestly offers. Anything else is nil even when a saved table holds it: a leftover
  `showReagents` would otherwise change something no Priestly control can change back. A new setting
  goes in both `DEFAULTS` and `SUPPORTED`; the test compares them.
- `ReadAura` and `WantsOpen` are late-bound to `ns.engine` and `ns.vis`, which `Priestly.lua` sets.
- `BuffRem` and `ScheduleRefresh` are late-bound too (#180, Buffy #163): what detect mode reads, so it knows
  the priest's own cast while the client hides buffs, and the rebuild when that cast's estimate ends. A
  refused read keeps the last readable answer. `Priestly_OnConfigChanged` calls the rule's
  `ForgetDetected(key)` first, with every key, and `refusalFrame` acts on `F.CastAction` after
  `ui:RefusalEvent`, through `AskToReopen` as `UNIT_AURA` does.
- `UnknownInstance` words the message about an unlisted instance; the shared rule decides when.
- It refuses to start, naming what's missing in one chat line, without any of the six files, the
  shared rules, or recipe interface 1. The config, the options pages and the addon then stop at
  their first lines, before any saved data is touched.

**The options pages, `PriestlyOptions.lua` (#162):**
- It adds to `ns.host` what only the pages use: `SetConfig(key, value)` and `SetInstance(id, key,
  on)`, complete writes (the value through the one write path, then the window's effect from
  `EFFECTS`), `Stores(key)` (the same list as `Get`), and the title, scope line and icon.
- "Priestly" is Buffy's class sheet plus `CastingRows` ("Left click in a group"); "Window" is
  Priestly's. Pages build on their first show and re-read the saved values on every show;
  `ns.RefreshOptions()` re-reads an open one, for `/priestly adopt`.
- `buffDuration`, `groupMode` and `groupMinCount` are the **window's** settings, not the recipe's:
  `Priestly.lua` passes them to `GB.UI` as `buffDuration` (covers only the row's own left click) and
  `groupMin` (covers the popover too). Neither choice holds back a Prayer known without its single
  buff; `ns.PrayersWithoutSingle()` names those for the page's note and `/priestly help`.
- **Out of candles (#178):** `groupReagentCount` is the recipe's, passed to `GB.UI` as it is. Exactly 0
  makes the left click cast the single buff, even with the skip on and nobody needing it, so no text may
  say that click casts nothing. `nil` (uncertain Fortitude rank, unlearned Prayer, Reagent Economy) changes
  nothing. `BAG_UPDATE` and the end of a fight call `ui:RefreshFooter()` directly: a fight
  inherits what the buttons hold.
- `Priestly_OpenConfig` selects the page in place when Settings is already open: `OpenToCategory`
  would drop a change still waiting for Apply. Never call `RegisterGameMenuEscHandler`: it taints
  every Escape press (Buffy #121).

**The candle restock, `PriestlyRestock.lua` (#122):**
- LibGroupBuffs r49 reads the facts, Buffy's `F.PlanRestock` decides what to buy and in which calls,
  and this file makes the calls, keeps one pending record per candle and reports what the bags
  gained, in the family's wording ("Restock: N more ... in your bags."), never "Bought". A
  change to what is bought goes to Buffy's `Family/` first.
- **It spends the player's gold, so it fails closed:** off by default, and an unknown fact (gold, bag
  room, rank, whether Buffy is loaded) buys nothing. `/priestly adopt` never carries
  `autoBuyCandles` or `candleTarget` from an old table (`SHARED_ONLY`, every setting newer than the
  per-character releases: a new one goes in it too).
- **Fortitude's candle needs a confirmed rank (Buffy #146):** the spellbook's text read it, and it's
  the highest rank known by spell ID (21562, 21564). An empty rank text reads as 1, even beside a
  readable "Rank 1", so it could be a rank 2. The footer spends nothing and shows the rank as read.
- **Buffy always (the owner, Buffy #130):** while Buffy is loaded, asked at each `MERCHANT_SHOW`,
  Priestly buys nothing, even with Buffy's restock off.

**The test window, `/priestly test` (#121), and the edge that stays put (#120):**
- The library draws both (`ui:SetPreview`, the `growDirection` host input). `StartPreview` and
  `EndPreview` in `Priestly.lua` follow Buffy's: during a test the live events are dropped except the
  end of combat and the vendor's, joining a group and "Show while solo" are remembered, and the end
  replays them, then asks the visibility policy. The real window is rebuilt at once, not on a timer: a
  bare `/priestly` that ends the test then toggles what is open.
- **In combat during a test, a command about the real window waits with the exit** (`waitingCommands`) and
  runs after the fight, after `ui:OnCombatEnd()`: that finishes a drag, which saves a position a waiting
  reset must clear (#173). The commands in `NOT_THE_WINDOW` act at once. `adopt` waits
  because it replaces the saved position, and an unknown word because it toggles. `test off` only ends the test.
- **A test never moves the real window, and saves no position.** One frame draws both, so since r50 the
  library puts the real window's place aside during a preview and back after it (LibGroupBuffs #154).
  Priestly had its own workaround on r49; don't add one again. `tests/test_preview.lua` compares the
  window with and without a test around whatever moves it.

**The class gate (#163):** on a character that isn't a Priest, Priestly builds nothing, writes
nothing and says nothing but `/priestly`'s one line.
- `Priestly.lua` has the only `PLAYER_LOGIN` handler. It reads the class, then runs the defaults, the
  options pages (`ns.RegisterOptions`) and the window, in that order.
- `PLAYER_LOGIN` is the only event registered at file load. The rest are registered from that
  handler once it has read a Priest (`RegisterGameplayEvents`, `ns.RegisterZoneEvents`), so another
  class never receives them. Never register one at file scope.
- An error in the options pages is reported and costs only the pages: the window still starts.
- Another class's old `PriestlyDB` is neither adopted, marked nor wiped.
- `tests/test_class_gate.lua` checks which events are registered, and sends every one. A new event
  goes in its list.

`PRIEST.refresh()` reads Prayer of Fortitude's rank and returns nothing: judge it by
`PRIEST.candleItems()` and the engine's `SpellReport().ranks`. `DEFAULTS` stays Priestly's own list.
The recipe's other settings are Buffy's, and Priestly never seeds them.

**A class or host-policy fix found here is filed on Buffy, or made there first**, so it reaches
every addon in the family, not only this one. The rest goes to the repo that owns it: a fix in the
engine or the window (the secure click, aura reads, visibility) to LibGroupBuffs, and one in the
product (saved data, migrations such as `/priestly adopt`, the options pages' words, chat text) here.

Load order from `Priestly.toc`:

1. `Libs\LibGlass-1.0\LibGlass-1.0.xml` — LibStub, then the glass material.
2. `Libs\LibGroupBuffs-1.0\LibGroupBuffs-1.0.xml` — LibStub, then the library.
3. `PriestlyCompat.lua` — `Priestly.GB = lib:New({ owner, report, needs = NEEDS_MINOR })` under
   pcall, and `Priestly.API = GB.API`. `New` refuses a copy that did not finish loading, a missing
   or half-loaded LibGlass, and one older than the floor. The bridge words the refusal for the
   player by **`lib:Refusal`'s code** (r28): `incomplete` and `glass-incomplete` say how to see
   which addon's copy failed (`/console scriptErrors 1`), not a reinstall that would change
   nothing; `glass-missing` and `too-old` say reinstall Priestly. A `nil` reason (a crash or host
   mistake) and a code this build does not know read as "failed to load completely", and an
   active copy with no `Refusal` (another addon's r26/r27) is read from the libraries' markers
   instead. `New`'s own text goes only into the developers' `error()`, as `lib:New said: …`. The
   bridge prints one chat line and stops, and Priestly's files below stop when `Priestly.API` is
   nil. Nothing else may touch a moved API directly.
4. `Family/Family.lua` — Buffy's: creates `ns.family` (the recipe interface and the shared rules) in
   the private table the client gives each of Priestly's files.
5. `Family/Instances.lua`, `Family/Priest.lua` — Buffy's: the instance registry, then the recipe,
   registered as a factory.
6. `Family/Settings.lua`, `Family/ClassSheet.lua`, `Family/InstancePicker.lua` — Buffy's: the
   options pages' widgets, the class sheet and the instance dialog.
7. `PriestlyFamily.lua` — calls the recipe with Priestly's host, into `ns.priest`.
8. `PriestlyConfig.lua` — `PriestlyAccountDB` defaults and writes, `Priestly_*` helpers.
9. `PriestlyOptions.lua` — the options pages, and the rest of the host.
10. `PriestlyRestock.lua` — the candle restock, called by `Priestly.lua`'s events.
11. `Priestly.lua` — UI and event logic; calls the config helpers.

Constructors are **dot calls on the instance**: `GB.Engine(host)`, `GB.UI(host)`,
`GB.Settings(spec)`, `GB.Visibility(spec)`; shared data is `GB.STATES`, `GB.PET_GROUP`,
`GB.LOAD_CHECK_KEY`, `GB.MINOR`. Each instance function looks the library's code up when it runs,
so a newer copy another addon loads is the one that runs.

**One reporter.** The library never prints; everything it says arrives at the `report(text, kind)`
the bridge passed to `New`, which the settings object inherits. A kind's rewording lives with the
file that owns it, in `Priestly.reportFilters[kind]` (PriestlyConfig.lua: `newBuild`,
`settingsLoaded`); a filter returns the text to print, or nil to say nothing. Rejected events
arrive as kind `"events"`.

`Priestly.API` (the only sanctioned route to a changed API; implemented in the compat section of
LibGroupBuffs' `LibGroupBuffs.lua`, and `tests/test_bridge.lua` checks every function Priestly
calls exists there):

| Contract | Replaces |
|---|---|
| `ReadBuff(unit, names)` → `"HAS"\|"NONE"\|"BLOCKED"`, remaining, duration, expirationTime, matchedName | `UnitBuff` walk |
| `AurasAreSecret()` | — (`C_Secrets.ShouldAurasBeSecret`) |
| `SpellInfo` / `SpellName(id)` / `SpellIcon(spell, fallback)` | `GetSpellInfo` tuple |
| `SpellRange(unit, spell)` → `"IN_RANGE"\|"OUT_RANGE"\|"OFFLINE"\|"UNKNOWN"` | `IsSpellInRange` 1/0/nil |
| `KnowsSpell(idOrName)` / `GetSpellRank(name)` | the spell-tab walk |
| `ItemIcon(itemID)` | `GetItemIcon` |
| `ItemInfo(itemID)` → name, r, g, b (quality colour), or nil on a cache miss after requesting a load | `GameTooltip:SetItemByID` — **no item setter exists on `GameTooltip` here**; wraps `C_Item.GetItemInfo`, `IsItemDataCachedByID`, `RequestLoadItemDataByID`, `GetItemQualityColor` |
| `UnitKey(unit)` / `UnitDisplayName(unit, fallback)` | `UnitGUID` / `UnitName` |
| `RegisterEventsReported(frame, owner, report, ...)` → ok, list of rejected names; calls `report` with them. Priestly calls `Priestly.RegisterEvents`, which passes a reporter that prints them | bare `RegisterEvent` (throws on unknown names here) |
| `ClientBuild()` | `select(2, GetBuildInfo())` |
| `ClickEdges()` → the four `RegisterForClicks` names | — (both edges; the client picks) |
| `CountItem(itemID)` — whole carried inventory, reagent bag included | `GetItemCount` / the `GetContainerNumSlots` walk |
| `AddonVersion(addonName)` | `GetAddOnMetadata` |
| `IsMouseOver(frame)` | `MouseIsOver` (absent on this client) |

`PriestlyConfig.lua` exposes: `Priestly_EnsureDefaults`, `Priestly_ShowSolo`, `Priestly_TrackPets`,
`Priestly_IsBuffEnabled`, `Priestly_GetFrameAlpha`, `Priestly_BuffDuration`, `Priestly_GroupMin`,
`Priestly_LearnDuration`, `Priestly_GetLearnedDuration`,
`Priestly_PopoverSide`, `Priestly_FrameLocked`, `Priestly_ShowClickHints`,
`Priestly_AdoptCharacterSettings`, `Priestly_WindowVisible`,
`Priestly_SetWindowVisible`, and the write path:
`Priestly_SetConfig(key, value)`, `Priestly_SetShadowInstance(name, tracked)`,
`Priestly_OnConfigChanged(key)`. Plus `Priestly_HandleEnteringWorld`, which the config's event
frame calls. `PriestlyOptions.lua` exposes `Priestly_OpenConfig`, and
calls `Priestly_RememberChoice` when the instance dialog is saved, which may write nothing.

**Every write to `PriestlyAccountDB` goes through `Priestly_SetConfig` or
`Priestly_SetShadowInstance`.**

`PriestlyDB`, the per-character table, takes exactly three kinds of write and no settings:
`visible` through `Priestly_SetWindowVisible` (window state belongs to the character), the seed's
one bookkeeping key, and the library renewing its own `svLoadCheck` marker. Its settings — what a
per-character release left there — are never written again, because they are the backup
`/priestly adopt` reads. `PriestlySVCheck` is read once and never written. The only exceptions are inside `-- config-owner: begin/end` regions
in `PriestlyConfig.lua`: the two saved-table accessors, `EnsureDefaults` and the learned-duration
cache. `tests/test_config_seam.lua` scans the source with LibGroupBuffs' `tests/config_scan.lua`
(from the library checkout the suite runs against) and fails on any other write, and counts the
owner regions so a new one has to be added on purpose. Owner code that writes through a local alias
reports it with `settings:Changed(key)`: the scan cannot see an alias.

The setters and the `svLoadCheck` load check are LibGroupBuffs' `Settings` section (#3).
`PriestlyConfig.lua` builds one settings object with `GB.Settings`, from Priestly's saved-table
accessors; it reports through the instance's reporter, with this file's `settingsLoaded` filter.
There is no build watch: LibGroupBuffs r40 retired it (LibGroupBuffs#101), so Priestly hands
`Settings` no build and has no `newBuild` filter, and `Priestly_EnsureDefaults` removes the
`seenBuild` a development copy saved up to v2.1.3, once (#146, #151). The `Priestly_*`
functions above are thin wrappers so the options panel and tests keep their names. A change to how
the checks behave or what they say belongs in the library, not here. `Priestly_OnConfigChanged` is
empty today; it is the one place the SavedVariables fix, or a migration, will land. The library
looks it up at call time, so replacing it works. It fires once per instance during Select All, so
anything put in it must be cheap.

The library's `ui:Update()` runs each buff's members through `MembersFor` once and uses that list
for the row's stats, targets, `_members` and popover, so a host filter can never make them
disagree.

`Priestly.lua` exposes: `Priestly_ScheduleRefresh`, `Priestly_ForceRebuild`,
`Priestly_OnSoloToggle` and `Priestly_ApplyAlpha`. To its own files only, it sets `ns.engine` and
`ns.vis`, which the recipe's host reads.

**SavedVariables were broken through 69977 and are FIXED in 70009** — the installed build. Saved
tables load back again, account-wide and per-character, measured from launch counters read at
`PLAYER_LOGIN` (`docs/FOREVER-PROBE.md` §11). **CVars have not been re-measured on 70009** and did
not persist through 69977, so assume nothing about them.

Measure this from the counters, never from a dump comparison: a dump lists the same symbols whether
or not the client reads the file back. And **read the counter in an event, never at file scope** —
the client runs an addon's saved file *after* its own Lua files, so a file-scope read is nil however
well loading works, and the file-scope write it guards is then overwritten by the file being loaded.
Priestly's own probe did that and reported "nothing came back" on a build where loading worked.

The history, because the reasoning still applies: first measured broken on 1.60.1.69913
(2026-09-21 01:14) with two instruments — the launch counters, and Priestly's own `pos` sitting on
disk while `PriestlyDB.pos` was nil in the next session.

An earlier pass concluded per-character storage worked. **That was wrong**, and the way it was wrong
is the thing to learn from: it was verified by reading the saved file, which looks perfectly
populated either way, because `Priestly_EnsureDefaults` rewrites every `DEFAULTS` key each session.
Only a key that is *not* in `DEFAULTS` can expose the failure — `pos` is the only one, and it is
the only thing that ever went missing. Both this file and the porting guide already warned against
exactly that verification method.

**Never verify persistence by reading the SV file or diffing it against `.bak`.** Count launches
inside the addon, or check a key that defaults to nil.

**And never with `/reload` alone.** `/reload` keeps the client process alive, so anything held in
memory - CVars included - reads back as if it had persisted. That is how CVars were briefly recorded
here as a working store; a full client exit showed they are lost like everything else. `/reload` can
prove something is broken, never that it works. Confirm with a **full exit and relaunch**.

Through 69977 there was no store to fall back to at all: CVars fail across a real restart too
(measured in AltStable, PR #33 there). 70009 fixed SavedVariables; **CVars have not been
re-measured there**, so they are still assumed lost.

**Settings are account-wide, in `PriestlyAccountDB`** (#9). They were per-character only because
this client never read account-wide storage back; 70009 fixed that, so the workaround is over —
most of what is stored is knowledge about the *game* rather than the character (`learnedDurations`
is a property of the build, `shadowInstances` of the content), and a second priest inherits a
configured setup instead of starting blank.

`PriestlyDB`, per character, is that workaround's data and **stays declared**. It is the only way
to read what a player already configured, and a variable the TOC stops declaring may never be
handed back at all. Priestly writes no settings key to it again: it is a backup, the seed for the
migration, the per-character scope the load check watches, and where this character's **window
state** lives — whether the window is open is not shared between characters (`Priestly_WindowVisible`
/ `Priestly_SetWindowVisible`).

`PriestlySVCheck` is no longer a store, but it is **still declared** and read once: the account
scope's "already told them" latch is in it, and dropping it would announce the SavedVariables fix
to every existing player a second time. `tests/test_manifest.lua` asserts the whole arrangement.

The first character logged in after the move **that was actually configured** seeds the shared
table — configured meaning a setting, instance choice or position that *differs from the defaults*,
because every character that ran a per-character release has a `PriestlyDB` full of defaults and an
alt holding only those must not claim the settings. No later character overwrites it, and a missing
key is filled from `DEFAULTS` rather than from whichever alt logged in. Nor does a seed overwrite
shared settings the player set up by hand: `Priestly_SetConfig` and `Priestly_SetShadowInstance`
record that a choice was **made**, because a choice whose result equals the default — a buff turned
off and back on, or Reset Defaults — is invisible to any comparison of values. `/priestly adopt` is how a
player picks a different character's setup afterwards; it replaces rather than merges, clearing
optional keys (`pos`, the instance list, the duration cache) that the chosen character never had.

**Settings do persist on 70009.** Code may rely on that — but only as far as the measurement goes:
it holds for SavedVariables on 70009 and later, not for CVars (unmeasured there) and not for anyone
still on 69977 or earlier, who loses everything at every restart. Priestly still runs on those
builds, so nothing may *require* a setting to have survived; read it, and cope when it is absent.

Keep `Tools/PriestlyProbe`: `/fp pp sv` (and `/fp steps pp persist`, which walks the full exit) is how the client gets re-tested if saved variables ever
misbehave again, and it reads its counters at `PLAYER_LOGIN` for the reason §11 gives.

**Spell names come from the client, by ID** — never from the English literals in `DEFS`, which
are only a fallback. `Priestly_PrintSpellReport` (in `/priestly help`) shows what each one
resolved to and where it came from, and a login warning fires once when a tracked buff is still on
its English name. That is issue #21: a localized client matches no aura, every member reads as
missing, and it looks exactly like a raid with no buffs. Do not gate any of it on `GetLocale()` —
resolution can fail on an English client too, and a German one whose names all resolved is fine.

Always call `Priestly_EnsureDefaults()` before assuming saved variable keys exist. Current keys:
`trackFort`, `trackSpirit`, `shadowMode`, `showSolo`, `trackPets`, `frameAlpha`, `frameScale`,
`popoverSide`, `lockFrame`, `showClickHints`, `buffDuration`, `groupMode`, `groupMinCount`,
`autoBuyCandles`, `candleTarget` (the last five repaired at login when they hold something no page
can write, as `shadowMode` is), `shadowInstances`, `learnedDurations`, `flavor`, `visible`, `pos`,
and `svLoadCheck` (never in `DEFAULTS`, see below), plus `seededFrom` — which character the
shared settings came from. `PriestlySVCheck` is no longer a store: it is read once so the account
scope inherits its `svLoadCheck` latch, and dropping that would tell a player about the
SavedVariables fix a second time.
`learnedDurations` is keyed by **spell name**,
not by buff id: the single and group forms of one buff share an id and do not share a duration.

## The glass material

The window's look is **LibGlass-1.0** (`..\LibGlass`, github.com/Spotnick2/LibGlass, public, MIT),
the material every glass addon embeds. LibGroupBuffs draws with one LibGlass instance per session;
Priestly never calls LibGlass itself. Its repo owns the code, the textures (34 at r13) and the write-up
(`docs/GLASS-MATERIAL.md`), and its `CLAUDE.md` holds the contract.

- **Material changes are LibGlass PRs**, never edits here; how the window uses it is a
  LibGroupBuffs PR. Never edit either checkout from this repository's session: a need found here
  goes on that library's issue tracker.
- **How it's embedded:** `.pkgmeta` externals put it in `Libs\LibGlass-1.0\` — the only supported
  path, since `MEDIA` is derived from it; anywhere else draws blank textures with no error — and
  the TOC loads its XML **before** LibGroupBuffs'. A dev copy comes from the LibGlass checkout's own
  `Tools\deploy.ps1`, which `Tools\deploy.ps1` here calls first.
- **The pin:** a tag, never `tag: latest`. Bump it only in a release made anyway.
- **Priestly has no textures of its own**, so nothing here builds a path from `Glass.MEDIA`; it is
  for library textures only. `tests/libfiles.lua` checks every texture LibGroupBuffs names is in
  LibGlass's `Media/`.
- **Colours passed to a glass bar's `SetStatusBarColor` must be plain** (the library's hook
  compares them): never a secret value.

## WoW API And Lua Rules

- Target the **Retail/Mainline** API. `WOW_PROJECT_ID == WOW_PROJECT_MAINLINE` here.
- Keep `## Interface: 16001` in `Priestly.toc` as the source of compatibility. The format is
  `%d%02d%02d`, so 1.60.1 → 16001. `11601` is a transposed-digit bug you will see in the wild.
- Never call a moved API directly. Add it to LibGroupBuffs' compat section and reach it through
  `Priestly.API`, taking a file-local alias.
- Watch the false friends: `C_Item.GetItemIconByID`, **not** `C_Item.GetItemIcon` (that takes an
  ItemLocation); reputation is `C_Reputation`, not `C_CreatureInfo.GetFactionInfo`.
- **`C_Spell.GetSpellInfo(name)` only resolves spells the player KNOWS.** By ID it always works.
  Resolve names *from* IDs, never the reverse, or every unlearned buff silently gets a nil name.
- **`UnitName(unit)` is a trap.** On 70009 it returns only the **first name** for *every* unit,
  player included, with the surname sitting where the realm normally does — so
  `local name, realm = UnitName(unit)` hands you a surname and calls it a realm. On 69913 the
  player was the exception and came back joined with a real realm; whether that changed with the
  client or with the realm the two runs sat on is **unresolved** (`docs/FOREVER-PROBE.md` §4), so
  write nothing that depends on either reading. Use `API.UnitDisplayName` (`GetUnitName(unit,
  false)`), which joins under both. The test stub models 70205 by default and the 69913 shape for
  a unit given a `realm`, so a player-only name path can be tested against both.
- **`GetInstanceInfo()` returns the continent outdoors**, not an empty string — gate on
  `instanceType ~= "none"`.
- Declared API evidence is the build-matched
  `C:/Projects/WoW/References/Forever/api/forever-api-<version>.<build>.md`. For a live declaration check, use
  `/api search <name>`, `/api system list`, or `/api <system> list` (system names omit `C_`).
  Runtime behaviour is measured in `docs/FOREVER-PROBE.md`; re-probe with
  `Tools/PriestlyProbe` rather than assuming.
- `RegisterEvent` **throws** on an unknown event name, and is declared to return
  `registered:bool`, so `false` is a refusal too. Go through **`Priestly.RegisterEvents`**, never the
  library's `API.RegisterEvents*`, `GB.RegisterEvents` or a bare `frame:RegisterEvent`. The wrapper
  calls `GB.RegisterEvents`, whose rejections reach Priestly's reporter as kind `"events"`, so every
  one is printed and recorded in `Priestly.eventFailures`. `tests/test_bridge.lua` fails on any
  other registration.
- Never copy a library function into a local (`local F = API.F`). `API` is shared with every addon
  that embeds LibGroupBuffs and a newer copy upgrades it in place; a copy keeps the old version.
  Call through `API`, or wrap: `local function F(...) return API.F(...) end`. Also enforced by
  `tests/test_bridge.lua`.
- `ReloadUI()` is protected — use the `/reload` slash command.
- Errors are off by default (`/console scriptErrors 1`) and stop being delivered after 100 in a
  session.
- Lua 5.1. `0` is truthy — `x or default` does not guard a numeric that can be 0.

## Content Rules (Vanilla, mid-beta)

- **Level cap is 60**, and the live beta is capped far lower (20, then 30). Never hardcode a cap.
- **The group "Prayer of X" spells may not exist.** Every buff row must work single-target-only;
  `ClickSpells(def)` falls back so the primary click is never dead.
- **Buff durations differ from both TBC and Vanilla and are still moving.** `DEFS[].duration` is a
  seed; the real value is learned from live auras and stored per client build. Do not hardcode.
- **Characters have a surname** ("Karuzo Elegia"), and first names are not unique. Display the full
  name; key every cache on `UnitGUID` via `API.UnitKey`. Never split a name to strip a realm.
- **Auras are unreadable in combat, for every unit** — not just the player. Measured: index reads
  *throw* ("Auras cannot be accessed when secret while tainted by '<addon>'"), while
  `GetAuraDataBySpellName` quietly returns nil, which looks exactly like "not buffed". Never read an
  aura outside `API.ReadBuff`, which guards everything and returns `BLOCKED` as distinct from
  `NONE`. `BuffRem` then falls back to the GUID-keyed cache, or reports `UNKNOWN` rather than a
  confident `MISS`. Since r51, `UNKNOWN` with time left (basis `"cast"`) is a time estimated from the
  player's own cast, drawn grey and never counted as `HAS` (LibGroupBuffs #155). The library learns the
  cast from the events `refusalFrame` forwards, so they must keep arriving whole.
  Since r52 a single-buff click aims at a member never read before one with only an estimate (#163 there).
- **What a button carries can be a spell ID** (r54, LibGroupBuffs #169): a lower rank for a low-level
  member, from the recipe's `snglRanks`. Compare names through `engine:SpellLabel`. The stub's default
  level is 60, so a test about low levels sets them (#180).
- **Someone revived in combat** (r55, LibGroupBuffs #166) takes the row's right click through the library's
  secure snippets; `unit2` and `spell2` don't change. Whether that works in a real fight is unmeasured.
- **A secret value throws when it is COMPARED or TRUTH-TESTED, not only when it is read.**
  `if updateInfo.isFullUpdate then` raises *"attempt to perform boolean test on field 'isFullUpdate'
  (a secret boolean value)"*; so does `nm == name` on a secret string and `if aura then` on a secret
  table. Guarding the field read and testing the result one line later is **not** enough — that shape
  shipped once and errored on the first pull. Every touch of data that came from the client in
  combat belongs *inside* the same `pcall`.
- **The `UNIT_AURA` payload is secret data too**, not just the auras it describes: `isFullUpdate`
  arrives as a secret boolean and `updatedAuraInstanceIDs` as a secret table.
- Instances are matched by the map ID in `Family/Instances.lua`, never by name. The IDs come from
  the client's Map table; only Ruins of Lordaeron (2999) has also been measured in game.

## Secure UI Rules

Combat lockdown matters. Any code that changes secure frame attributes, shows or hides a frame that
parents secure buttons, or rebuilds secure UI must guard with `InCombatLockdown()` and defer.

The window is LibGroupBuffs' `UI.lua`, which owns these rules. **In combat it touches neither
frame.** Both parent secure buttons, which makes them protected: hiding, moving, re-anchoring,
unclamping or stopping a drag on one is refused (`ADDON_ACTION_BLOCKED`, silent, blamed on some
other addon's taint - measured in game, see `docs/FOREVER-PROBE.md`). Closing, resetting the
position and releasing a drag are remembered and done by `ui:OnCombatEnd()`, which Priestly calls
on `PLAYER_REGEN_ENABLED`. `ui:Close()` returns false when it could not hide the window, and
the host says so through `onCloseDeferred(ui, manual)`. Since r27 the window's own closes reach it
too (the group emptied, the solo checkbox unticked), with `manual` false. **Priestly speaks for
both, in different words**, as Magely and Wildly do (LibGroupBuffs#55): "The window closes when you
leave combat." for the player's close, "Nothing to show here now: the window closes itself when you
leave combat." for an automatic one. One line for both would print twice when the player clicks X
after an automatic close in the same fight. Anything that opens the window later goes through `ui:Open(delay)`, so a
close always beats an older queued show. The frames are anonymous — look them up through the `ui`
object (`ui.main`, `ui.rows`, `ui.popRows`, `ui.footerBtns`), not `_G`.

**Known limitation, do not try to "fix" it.** Row click targets are unit tokens, wired during
`UpdateUI`. If the roster changes during combat, `party2`/`raid3` can be handed to a different
player while the attribute still names that token, so a click can land on the wrong person. There is
no way out: attributes cannot be rewritten under lockdown, and an insecure `PreClick` cannot cancel
a secure action. Parking the affected rows would need the same forbidden writes. It corrects itself
on `PLAYER_REGEN_ENABLED`.

**Row buttons register BOTH mouse edges.** `API.ClickEdges()` returns all four names and nothing
re-registers later. The client's secure handler performs the action when `down == useOnKeyDown`
(`useOnKeyDown` = the button's attribute, or `GetCVarBool("ActionButtonUseKeyDown")` when unset, and
Priestly sets no attribute), so **exactly one edge ever acts** — the gating is the client's, not
ours. Registering a single edge is what made rows dead for anyone whose client acts on release.

Do not "fix" this back to one edge, and do not add a `CVAR_UPDATE` handler to chase the setting:
`RegisterForClicks` is protected under lockdown, so a single-edge design goes dead for the rest of
any fight the CVar changes during, and there is nothing it could do about it.

Measured with `/pprobe click`: one cast per click on all three of no-attribute, forced-keydown and
forced-keyup. The reason it does not double-cast is worth knowing before touching these buttons. Two things have
to hold: `down == useOnKeyDown` admits one edge, **and** the press-and-hold release path that the
other edge can reach (when `ActionButtonUseKeyHeldSpell` is on) looks up the **`typerelease`**
attribute rather than `type`, which Priestly never sets. **Setting `typerelease` on a row button
would double-cast and consume two reagents.**

Secure *snippets* are broken on this client (`loadstring_untainted` is missing, so
`SecureHandlerWrapScript`, `_onstate-*` and state drivers throw). Priestly uses none of them — plain
`SecureActionButtonTemplate` + `SetAttribute` + insecure `PreClick`/`PostClick`. Do not introduce a
`SecureHandler*`.

## Common Change Patterns

Adding or changing a buff, an instance or a candle:

1. Change it in Buffy's `Family/` first, with its test, then re-export ("Who owns what").
2. A buff with a toggle: add its key (the recipe's `enabledKeys`) to `DEFAULTS` in
   `PriestlyConfig.lua` and to `SUPPORTED` in `PriestlyFamily.lua`. Buffy's class sheet
   draws its checkbox.
3. Add a case to `tests/test_availability.lua`.

Adding a config option:

1. Add the default to `DEFAULTS` and the key to `SUPPORTED` (`PriestlyFamily.lua`), and write it only
   through `Priestly_SetConfig`.
2. Add the row to its page in `PriestlyOptions.lua` with Buffy's widgets (`O.Check`, `O.Dropdown`,
   `O.Slider`), and add the control to the page's `list` so it re-reads its value.
3. Expose a `Priestly_*` helper if `Priestly.lua` needs it.
4. Trigger the right refresh: a change rebuilds the window (`Priestly_ForceRebuild`) unless `EFFECTS`
   in `PriestlyOptions.lua` names something lighter, such as `Priestly_ScheduleRefresh` for data.
5. `tests/test_options.lua` needs the key's expected refresh, or it fails.

Changing patch compatibility:

- Update only `## Interface:` in `Priestly.toc` unless Lua API changes are required.
- **A new client build is a diff, not a re-measure** (the root `CLAUDE.md`, #146). Builds with the
  same Interface come twice a week or more; each is dumped and diffed centrally, and Priestly gets
  an issue only when it uses a name the diff removed or changed. Nothing in the addon names the
  build it was checked on, announces a new one or writes one to SavedVariables
  (`tests/test_build_silence.lua`): the client already flags an out-of-date `## Interface:`. The
  learned durations are kept across builds and relearned only when the Interface changes.
  `PriestlyAccountDB.seenBuild`, which only a development copy ever wrote, is ignored.
- **At an Interface bump**, re-measure: `/apidump`, `/fp pp all` and `/fp steps pp auras` (in
  combat as well as out), `/fp steps pp smoke` on a priest, and a **full-exit** check
  (`/fp steps pp persist`) of saved settings. A dump comparison is not enough on its own: identical
  declarations say nothing about runtime behaviour like aura secrecy or secure click casting.
  Record what was measured in `docs/FOREVER-PROBE.md`, whose per-build sections up to 71091 are
  the dated history of the old per-build bumps.
- `WoW.build`'s default in the shared stub (`../LibGroupBuffs/tests/wow_stubs.lua`) tracks the
  **client** - it is the default every other test runs under, and it should show them what a
  player sees. `tests/test_config_seam.lua` pins it as a literal.
- **There is no second constant to set for saved settings**, and there deliberately is not. As of
  LibGroupBuffs r14 the library decides that from the marker's own recorded build: a build changes
  only when the client is patched, a patch requires a full exit, so a marker returning under a
  *different* build cannot be the in-process cache a relog produces. Priestly used to pass
  `SV_BROKEN_ON_BUILD`, the library trusted every build but that one, and each relog on a build the
  constant did not name announced a fix that had not happened — in three addons at once. If you
  find yourself wanting to add that build back, the answer is in `Settings.lua`, not here.
- **`svLoadCheck` must never be added to `DEFAULTS`.** It detects Blizzard's SavedVariables fix by
  being written every session and never defaulted; a default would recreate it every login and the
  check could never fire. `tests/test_config_seam.lua` asserts this, and the library refuses to
  `Set` it.
- Keep `@project-version@`; the packager replaces it. `Tools/deploy.ps1` rewrites it to `dev` in the
  deployed copy only — never in the repo copy.

## Workflow

Work is tracked on GitHub and lands through pull requests, so that reviews — including automated
ones — have something to attach to.

1. **Open an issue first** describing the change, with enough context to review against.
2. **Branch** off `main` (`gh issue develop`, or a plain `git switch -c`). Never commit to `main`
   directly.
3. **Open a PR** referencing the issue (`Closes #N`). The `package-check` workflow runs the syntax
   check, the unit tests and a dry-run package build on every PR.
4. **Review before merge** using `$wow-addon-review`; post the result on the PR.
5. Squash-merge, then delete the branch.

## Releasing

CurseForge builds from the repository webhook when it sees a tag, and publishes `CHANGELOG.md` as
the release notes. The same tag's `package-check` run then publishes the zip it built and checked
as a GitHub Release (with `release.json`) and on Wago Addons, with the tag's `CHANGELOG.md` section
as the notes on both (see Packaging). A tag therefore reaches three places: watch its run, not just
CurseForge.

**Every tag needs a `CHANGELOG.md` entry, committed before the tag is pushed.** A tag without one
publishes the *previous* release's notes against the new build, which is worse than no notes at all
and is invisible from this side.

1. Add a `## <version> - <date>` section at the top. Write it for players, not from the diff: what
   changed for someone using the addon, in what they would call it. Internal refactors belong in
   commit messages.
   A release tag (`vX.Y.Z`, not an alpha or beta) also updates **both READMEs** in its prep PR:
   `README.md` and `README.curseforge.md` (tracked since v2.2.0, never shipped: `.pkgmeta`
   ignores it, and the deploy copies only the TOC's files) describe what this release does, and
   nothing it no longer does. Say in the PR whether `README.curseforge.md` changed: the owner pastes
   it into CurseForge and Wago after the release (RELEASING.md §3, §4; #128).
2. Note anything that resets or behaves differently after updating — a settings change, a default
   that moved — under its own heading. People read release notes to find out what broke.
3. Commit the changelog, then tag: `git tag v2.0.0-beta1 && git push --tags`.
4. **Expect the changelog commit's own `package-check` to fail, and do not chase it.** The
   packager refuses to build a snapshot a tag supersedes, and says so in one line: *"Found future
   tag "v2.0.10", not packaging."* Pushing the tag straight after the commit means the `push main`
   run sees it and skips, so the zip step finds nothing and the job is red. That is the packager
   being right, not a broken release - CurseForge builds from the tag via the webhook regardless.
   It has hit two of the last three releases and looks alarming each time.

   The check isn't lost any more: the **tag's own run** builds the tag and checks that zip,
   libraries included, before `release` and `wago` publish it (#103). If that run's `check`
   fails, nothing goes to GitHub or Wago, but CurseForge's webhook build has already happened.
   So still confirm the last code commit's run is green before tagging.
5. The release type comes from the **tag name**: `alpha` → Alpha, `beta` → Beta, anything else →
   Release. **This is a distribution channel, not a stability claim.** CurseForge defaults every
   user to the Release channel, so an Alpha or Beta file is not offered for install or update
   unless they deliberately opt in - which almost nobody does. Tag `beta` only when you want the
   build held back from the people who already have the addon. The fact that the *game client* is
   in beta is not a reason: say that in the release notes, where players read it, and ship a
   Release so they can actually get it.
6. **Check the published zip with the package validator.** CI checks the BigWigs packager's zip,
   but releases are built by CurseForge's own packager from the tag webhook, which CI cannot run,
   and **the two do not behave the same**. Download the published file and run the same checker
   CI runs, with the libraries at the tag's pins:
   ```powershell
   pwsh C:\Projects\WoW\References\Tools\Use-LibAt.ps1 -Repo . -Pin -Run 'python tests/check_package.py <zip> --ref <tag> --version <tag> --extras tests/package.txt --lua lua'
   ```
   `-Pin` reads the checkout's `.pkgmeta`. If `main` has moved a pin since the tag, give that
   library the tag's pin instead (`-Lib LibGroupBuffs -Ref <pin>`).
   `tests/check_package.py` is Buffy's, copied unchanged (Buffy #88); never edit it here. It fails
   on any of these:
   - a file missing or extra: the TOC, the files it loads, `tests/package.txt`'s extras (none
     for Priestly) and each library's files from `tests/libfiles.lua` at the pins, plus `LICENSE`;
   - a TOC that isn't the source TOC with only the version filled in;
   - an own file that isn't the git blob;
   - a library file that isn't the pinned commit's.
   A zip without either library is an addon that does not start for everyone who updates.

   **CurseForge does not apply an external's own `.pkgmeta`.** Measured on the v2.0.6 download: the
   library's `tests/`, `AGENTS.md`, `CLAUDE.md` and `README.md` all shipped, 46 files instead of 7,
   though the library's own ignore list excludes them and the BigWigs packager honours it. Nothing
   there loads, so it is noise rather than breakage - but the library's list is not the guarantee.
   The entries under `Libs/LibGroupBuffs-1.0/` and `Libs/LibGlass-1.0/` in *this* addon's `.pkgmeta`
   are, and `tests/test_manifest.lua` mirrors them from each library's own list.

## Validation

Offline, on every change:

```powershell
pwsh tests\run.ps1        # luac -p + all unit tests; needs ../LibGroupBuffs and ../LibGlass
pwsh C:\Projects\WoW\References\Tools\Use-LibAt.ps1 -Repo . -Pin -Run 'pwsh -NoProfile -File tests/run.ps1'   # the same at the .pkgmeta pins
pwsh tests\run.ps1 -KitDev   # the same against the ..\WowTestKit working copy, not the pin
bash tests/fetch_external.sh Libs/LibGlass-1.0 <dir>   # clone a library at its .pkgmeta pin (what CI does)
```

The first lines of output name each library checkout and revision the tests ran against, and
warn when one is not at its `.pkgmeta` pin. They differ while working on a library, which is fine;
they must match before a release.

**The test scaffolding is WowTestKit** (`C:\Projects\WoW\WowTestKit`; its README is the reference)
at the commit and client build `tests\kit.pin` names. `tests\run.ps1` puts that commit in
`%LOCALAPPDATA%\WowTestKit\<sha>` and hands off to the kit's runner; CI fetches it with
`tests\fetch_kit.sh`. `tests\kit.lua`, `kit.ps1` and `fetch_kit.sh` are the kit's bootstrap
copies: never edit them here. A kit need is an issue on the kit, worked around in
`tests\wow_stubs.lua` with a `-- WowTestKit #N:` comment meanwhile. `tests\run.ps1 -KitDev`
runs against the `..\WowTestKit` working copy instead of the pin. LibGroupBuffs' shared stub
(r35 on) loads the kit through **this** repository's `tests/kit.lua`, so Priestly picks its own
kit commit and build. `kit.pin`'s `build` picks only the API lists the kit checks against; it
moves at an Interface bump, or when verifying a name a build's diff changed needs that build's
data. The stub's `WoW.build` still models 70338, the client the shared stub pins. At a kit pin
bump, copy the kit's three `bootstrap/` files first, then compare the two pins with
`tests\kit.ps1 -Compare HEAD` (under `Use-LibAt.ps1 -Pin -Run`, plus `-Snapshot <script.lua>` for
the load snapshot; WowTestKit's README, "Comparing two pins"). Assertions are the kit's globals (`check`, `eq`, `done`; `H.check` / `H.eq` / `H.done` are
the same functions), and a file's last line is `<name>: N passed, M failed`. `done` also fails on
a stray `|` in any printed line. `tests/test_methods.lua` checks every widget method the exercise
reaches exists on that widget type in the pinned build (`Kit.checkMethods`).

**The stub is shared.** The client surface lives in `../LibGroupBuffs/tests/wow_stubs.lua`, one
copy for Priestly, Wildly and Magely (LibGroupBuffs#21); `tests/wow_stubs.lua` is a thin layer
holding only what is Priestly's — the priest default, this addon's globals, the Encounter Journal
its probe calls, and those journal defaults re-applied by wrapping `WoW.reset`. A new *API* stub
goes in the library, where all three get it; a new *global* goes in the local layer. Anything the
source reads guarded (`if Priestly_OpenConfig then`) must be allowed as nil, or the guard throws
inside the stub instead of exercising the branch it protects — `tests/test_bridge.lua` checks the
guards against the list.

The stub fails the run on the read of **any global it does not stub**. That is
deliberate: the stub is the list of APIs verified present on this client, so it has to model the
client's *absences* too. Defining something there that Forever does not actually have is how a call
to `MouseIsOver` — removed on this client — survived into a build and surfaced only as a Lua error
on mouseover in game. Before stubbing a new global, confirm it exists in the newest
`C:/Projects/WoW/References/Forever/api/forever-api-<build>.md`, and stub it with the client's exact signature
(`strmatch = string.match`, not a two-argument wrapper). If what matters is how it *behaves* rather
than whether it exists, measure that with `Tools/PriestlyProbe`: the dump says what exists, not
what works.

`tests/test_frames.lua` exists to *execute* every script handler and event the addon installs,
rather than to assert behaviour: strict globals only catch what actually runs. A new handler belongs
in that file the day it is written.

**Strict globals do not cover METHODS.** The stub's catch-all `__index` returns a no-op for any
method it does not define, so a call to a widget method this client lacks is silently swallowed -
the opposite of the loud failure an undefined global gets. That is how `GameTooltip:SetItemByID`
survived: the method does not exist on Forever at all, and the suite could not see it because
nothing executed the handler and a no-op looks like success.

So for anything built on a widget method: **execute the handler AND assert what it produced.**
A test that only checks the handler ran would have passed against the broken call. Check the
method against the newest `C:/Projects/WoW/References/Forever/api/forever-api-<build>.md` before relying on it - the
widget-method section is the only place that lists them.

In game:

```powershell
pwsh Tools\deploy.ps1
```
```
/console scriptErrors 1
/reload
```

- AddOn list: enabled **and not flagged out of date** (this client does not hard-block a wrong
  interface number, so "it loaded" proves nothing).
- `/priestly help | config | show | hide | reset`; drag the frame, `/reload`, confirm the position.
- Log in on another class: no chat line, no window, no Priestly page in the options, and `/priestly`
  answers in one line.
- Rows appear for whatever the priest actually knows; no Prayer wiring when no Prayer is known.
- Left-click and right-click both cast, out of combat and in combat, on a live party member.
- Enter combat: timers keep counting from the cache instead of flipping red; a member with no
  cached state shows `?`, not `MISS`.
- Roster churn: invite/leave, reshuffle subgroups, summon/dismiss a pet — buff state must follow the
  *player*, not the unit slot.
- A grouped player with a surname renders in full.
- Options, both pages: every checkbox, menu and slider; "Edit instances" with Save, Cancel and "Use
  recommended"; `/priestly config` with Settings closed and already open; Escape afterwards raises no
  blocked-action error.
- Vendor restocking: with it on, a shortfall over 20 is bought in full and said in chat; with Buffy
  loaded, nothing is bought.
- "Left click in a group": with the Prayer known, each choice casts what it says, and "Skip
  unnecessary group recasts" casts nothing on a fully buffed group.
- Log in with a pre-existing per-character `PriestlyDB`: its settings become the shared ones, chat
  says which character they came from, and a TBC-era profile (no `flavor`) also migrates, losing
  only its TBC instance keys.
- Log in a second configured character: the shared settings are unchanged and chat points at
  `/priestly adopt`, which then applies that character's; an open options page shows them at once.

## Packaging

`.pkgmeta` packages the addon as `Priestly`, uses `CHANGELOG.md` as the manual changelog, and
excludes `.github`, `docs`, `screenshots`, `tests`, `Tools`, `README.md`, `CHANGELOG.md`, `LICENSE`,
`family.pin`.

**Publishing is CurseForge's own packager, triggered by a repository webhook** — not a GitHub
Actions workflow. The webhook posts to `curseforge.com/api/projects/1489106/package` on push, and
CurseForge builds from `.pkgmeta` when it sees a tag. The credential is a per-project package token
embedded in that webhook URL; it is **not** `CF_API_KEY`, which is an account-level API token for
the upload API and is not used here.

**Never let the packager publish from CI.** A release workflow was added during the Forever port and
removed again: running `BigWigsMods/packager` on a tag without `-d` would publish a second time
alongside the webhook, and without a secret it would silently skip the CurseForge upload while still
cutting a GitHub release (the whole `CHANGELOG.md` as its notes): a failure shaped to look like
success. So the packager only ever runs with `-d`, and CurseForge stays the webhook's.

`.github/workflows/package-check.yml` (#103):
- **`check`**, on every pull request, push to `main` and tag: the syntax check, the unit tests, the
  `-d` dry-run package, the zip's exact contents, and `tests/release_files.sh` (the tag's notes and
  `release.json`). It keeps the zip as an artifact and has read-only permissions.
- **`release`**, on a tag once `check` passed: a GitHub Release with **that** zip, `release.json`
  (the packager's schema, read from the packaged TOC, so addon managers such as WowUp pick the
  Forever zip) and the tag's `CHANGELOG.md` section as the notes. Alpha/beta tags are pre-releases.
  It's the only job with `contents: write`.
- **`wago`**, on a tag once `check` passed: the same zip to
  [Wago Addons](https://addons.wago.io/addons/priestly-priest-buff-manager-pally-power-style)
  through its upload API (`curl`), to the project named by the packaged TOC's `## X-Wago-ID:`. It
  sends the tag's section as the changelog, `alpha`/`beta`/`stable` from the tag, and
  `supported_forever_patches` from the TOC's interface (16001 → `1.60.1`). It fails if Wago doesn't
  list that patch for Forever yet (a new client build). Only this job sees the `WAGO_API_TOKEN`
  secret: an account API key from addons.wago.io/account/apikeys.

The packager's own Wago upload (`WAGO_API_TOKEN` without `-d`) is not used. It would package a
second zip nobody checked and send the whole `CHANGELOG.md`; the same two reasons it doesn't make
the GitHub Release. It also writes `release.json` only inside its GitHub upload, which is why
`tests/release_files.sh` writes it.

**To publish a tag again** where one target failed (Wago didn't list the patch yet, a network
error): Actions → Package check → Run workflow **from `main`**, with the tag and `github` or `wago`.
`check` rebuilds the **tag's** tree: its zip, and its notes from the tag's own `CHANGELOG.md`. A
fixed changelog on `main` doesn't change them. A retry skips the tests, so it first requires the
tag's own push run to have passed `check`. A tag with no push run left (past GitHub's run
retention) can't be retried: make a new tag. The publishers take all three from `check`'s
artifacts. If another tag points at the same commit (an alpha promoted without a code change),
`check` drops it from its checkout so the zip carries the requested tag's version. A second `github`
run fails if the release already exists. Delete the release first if it has to be redone.

The release type comes from the **tag name**: `alpha` → Alpha, `beta` → Beta, anything else →
Release. Flavor is derived from `## Interface: 16001` → `forever` (CurseForge `gameVersionTypeID`
88568).
