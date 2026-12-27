# Priestly Changelog

## v2.4.0 - 2026-12-27

### Different after you update
- **Out of candles, the left click casts the single buff**, if you know it, instead of a Prayer the game
  refuses. The row's tooltip says why. That click casts even when nobody needs the buff, with "Skip unnecessary group
  recasts" on too, and the Prayer is back as soon as you have its candle again. In combat, the button
  keeps the spell it held when the fight started. Priestly keeps the Prayer when it can't tell which
  candle your rank of Prayer of Fortitude uses, when you don't know the single buff, or if you have the
  Reagent Economy perk. (#178)
- **When only low-level players are missing a buff, the left click casts the single buff** on one of them
  within range, without a candle. If that's so when a fight starts, it stays on that player until the
  fight ends. With all of them out of range, it can still cast the Prayer, for a candle, though everyone
  else has it; with "Skip unnecessary group recasts" on, it casts nothing then. (#180)
- **The number beside a row's icon is split by colour:** red for alive and missing the buff, muted red when
  Priestly only remembers it from before, grey for dead, white for offline. (#180)
- Your settings are kept.

### Added
- **Low-level players get a rank of the single buff they can take.** Priestly used to cast your highest rank
  on everyone, and the game refused it with "Target is too low level". The single buff is now cast at the
  highest rank you know that should land on that player, when Priestly can read their level. Prayers are
  still cast at your highest rank. A player too low for every rank you know shows `LOW` and
  isn't counted as missing. The limit Priestly uses is the classic one, a rank up to 10 levels above
  the player; the exact limit isn't checked in game yet. (#180)
- **Rebuff someone revived in combat with a right click.** When a player in a row's group dies and comes
  back during the fight, the row's right click casts the single buff on them, up to two clicks per
  revival in case the first doesn't land. With several players revived, each gets a first click before
  anyone gets a second. The row's tooltip names who is next. After that, the right click goes back to the
  player set before the fight. Hunters are left out, since Feign Death could look like a death, and so
  are pets. *Not checked in game yet.* (#180)
- **See who is dead.** A row where everybody is dead says `DEAD`, and so does a dead member in the member
  list. In combat, the row's tooltip says who is dead and who was revived. (#180)
- **Shadow Protection in battlegrounds**, if you turn on "Always show in battlegrounds" on its card in
  the options. The row then shows in every battleground, whatever you chose under "Appears". Arenas
  don't count. It is off by default. (#119)
- **You choose which way the window grows**, under "Window growth" on the options' Window page. Down,
  the default, keeps the top of the window in place as rows come and go; Up keeps the bottom in
  place. Until now neither was guaranteed. The window opens where you left it. (#120)
- **`/priestly test` shows the window with five full groups**, or eight with `/priestly test 8`, so you
  can see how much room it needs before a raid, even alone. Nobody in it is real and its rows cast
  nothing. `/priestly test off` returns to your own group, and outside combat so does any other
  `/priestly` command. The test opens outside combat only. In combat, `/priestly test off` or a command
  about the real window, such as `show`, `hide`, `reset` or `adopt`, takes effect after the fight; `help`,
  `pos` and `config` work at once and leave the test open. (#121, #173)

### Changed
- **A grey timer instead of `?` after your own cast.** While the game hides buffs, a buff you cast shows
  a grey time estimated from your cast, until the first real reading replaces it. A dispel can end it
  sooner. In Lower Blackrock Spire, Mor Grayhoof keeps buffs hidden out of combat too until the group
  leaves, which left Shadow Protection on `?` for the rest of the run. (#176)
- Out of combat with buffs hidden, a single-buff click on a row picks someone still on `?` over someone
  whose time is only an estimate, so it moves on from the person you just buffed. A shorter timer from an
  actual reading still goes first. In combat, a row keeps the target it had when the fight started, except
  for the right click on someone revived (above). A member seen dead counts as missing the buff. A single
  buff cast on a pet gives it no grey timer. (#176)

### Fixed
- **Shadow Protection set to "When detected on a group member" no longer shows up at a boss pull** when
  nobody has it. The game hides buffs as a boss fight begins, and Priestly took a hidden buff for a
  detected one, so the row sat on `MISS` or `?` for the whole fight. It now keeps what it last saw:
  if it had read that nobody has the buff, the row stays hidden; if somebody had it, the row stays. If you
  cast Shadow Protection yourself while buffs are hidden, its row still appears, with the grey timer: at
  once outside combat, or after the fight. If somebody else casts it a moment before the pull, or while
  you keep the window closed, the row may only appear once buffs can be read again. After a `/reload` in
  the middle of a fight Priestly has seen nothing yet, so the row shows as before. *Not checked at a
  boss pull yet.* (#180)

### Under the hood
- Updated the embedded LibGroupBuffs library from r49 to r55.

Everything in this version is checked in Priestly's offline tests, not yet in game with Priestly. The same
library was tried in game with Buffy, in groups of 2 and 5; the final boss pull rule came after that.

## v2.3.0 - 2026-12-20

### Different after you update
- **In a group, a left click on a row now casts the group Prayer every time, for a candle each**,
  even when everyone already has the buff. To hold it back when nobody needs it, turn on "Skip
  unnecessary group recasts" in the options. Solo, the left click now casts the single buff, except
  for Shadow Protection, whose Prayer lasts twice as long, and for a Prayer whose single buff you
  don't know.
- **Priestly does nothing on a character that isn't a Priest:** no message at login, no options page
  and no saved settings. `/priestly` says so in one line. Settings an older version saved on such a
  character are left as they are.
- Your settings and instance choices are kept.

### Added
- **You choose what a left click in a group casts**, in the options under "Left click in a group":
  the group Prayer whenever you click, only when enough members need it (from 1 to 40), or never,
  for single buffs only. If you know a Prayer but not its single buff, either click still casts the
  Prayer, for a candle, and the options say so.
- **"Skip unnecessary group recasts"**, off by default. When on, a row's left click casts the Prayer
  only if someone is missing the buff or has under 10 minutes left. Out of combat, Shadow
  Protection's Prayer is also cast when everyone who has the buff has the shorter single. It covers
  only the row's own left click, not a click on a member in the popover.
- **Priestly can buy your candles**, if you turn on "Buy candles at vendors to reach target" in the
  options. It is off by default, because it spends your gold. Opening a vendor who sells them then
  buys the candles your Prayers use, up to the number you set (80 of each type to start with),
  within your gold and bag space, and says in chat how many more are in your bags. While Buffy is
  loaded, Priestly buys nothing, even with Buffy's own restocking off. Checked in offline tests; not
  yet checked in game.

### Fixed
- Shadow Protection's "by instance" mode now works in The Deadmines, The Stockade, The Temple of
  Atal'Hakkar, Krol'Dok Stronghold and Shaper's Terrace. The game's own names for them differ from
  the ones in Priestly's list, so ticking them did nothing. Instances are now recognized by the
  game's ID for them, so the mode also works when the game isn't in English. Checked against the
  game's data, not yet inside each instance.
- Once you knew a Prayer, the member list showed `?` beside every member instead of their range: on
  Forever a Prayer has no range to a target, and Priestly read the range from it. It now reads the
  single buff's range (30 yards), so members within it show as in range. Anyone farther away still
  shows `?`, since the Prayer may reach them. Checked in offline tests; not yet checked in game.

### Changed
- The options are new, with the same layout as Buffy's, on two pages: "Priestly" (your buffs, the
  left click and the candles) and "Window". Checked in offline tests; not yet checked in game.
- Shadow Protection's instances are now in their own dialog, behind "Edit instances". You can search
  and filter them, and nothing changes until you press Save. "Use recommended" replaces Reset
  Defaults; Select All and Deselect All are gone.
- In combat, a member last seen without a buff, or whose buff has run out since, is shown in a muted
  color, and as `?` once you have cast it on them, until their buffs can be read again. A buff that
  still has time left keeps counting down. `/priestly help` explains the `?`.
- `/priestly adopt` now updates options that are already open, without a `/reload`.
- The message about an instance Priestly doesn't recognize now appears only when the window is
  looking for rows there, not while you keep it closed.
- Priestly's priest rules (the buffs, who each one covers, the candles, the instance list and when
  Shadow Protection shows) now come from the code Buffy shares with it, so a fix to them reaches
  both addons.
- Updated the embedded LibGroupBuffs library from r42 to r49, the version Buffy, Magely and Wildly
  use.

## v2.2.0 - 2026-12-10

### Fixed
- With Shadow Protection set to show when someone has it, and nothing else to show, the window
  closed itself and then stayed closed when someone got Shadow Protection. It now comes back. If
  the buff appears during a fight, the window comes back when the fight ends. A window you closed
  yourself stays closed.
- The reagent counter now shows a counter for each candle your Prayers use. At levels 56 to 59
  (Prayer of Shadow Protection known, Prayer of Fortitude still rank 1) it showed only Holy Candles,
  though Prayer of Shadow Protection uses Sacred Candles. Not checked in game yet: the first Prayer
  needs level 48.

### Changed
- The candle a Prayer of Fortitude or Prayer of Spirit uses is counted only while its buff is
  turned on in the options. Prayer of Shadow Protection's is counted whenever you know it, since
  it can't be turned off.
- If Priestly can't read a Prayer's rank, it still counts the candles of your other Prayers.
- New Shadow Protection defaults for the two Forever raids, from the damage players took over
  three raid nights logged on Warcraft Logs (one in The Barrow Deeps, two in Hyjal Summit; The
  Wild King was attempted, not killed). The Barrow Deeps is no longer ticked, since those logs
  show no Shadow damage on any of its encounters. Hyjal Summit stays ticked, for Kathris the
  Haunted and Anara Chillwind. The tooltips name the encounters. A choice you already have saved
  is kept, so this only changes a first setup: to follow the new advice, untick The Barrow Deeps
  in the options' instance list.
- The buff durations Priestly learns are kept when the game updates, and relearned only when its
  interface version changes. The first login after this update relearns them once.
- Updated the embedded LibGroupBuffs library from r39 to r42, the version Buffy, Magely and
  Wildly use. Nothing changes in Priestly's window. The game build a development copy last noted
  is removed from your saved settings at the first login; release copies never saved one.

## v2.1.3 - 2026-11-25

### Fixed
- Out of combat, when the game refuses a single-target buff on a group member with "A more
  powerful spell is already active" (a world buff such as Might of Stormwind or Warchief's
  Blessing, or Camp Benefits), the row's single-target click now moves on to the next member
  instead of trying the same one again: the left click, or the right click once you know Prayer
  of Fortitude (which is unchanged). The refused cast can come from the window, an action bar or a
  macro, as long as it is the rank the row casts. It tries that member again after 30 seconds, or
  sooner if their buffs change, and you can still pick them yourself from the popover. In combat,
  and on pets, the click aims as before. Needs LibGroupBuffs r39 (its refusal memory, LibGroupBuffs
  #97).

### Changed
- **Checked on game build 1.60.1.71091**, the current WoW: Forever client. Nothing Priestly relies on
  changed in this build, so there is nothing to do after updating.
- Updated the embedded LibGroupBuffs library from r36 to r39. Apart from the fix above, the
  window looks and behaves as before. LibGlass stays at r13. The fix was checked in game with
  Buffy, which runs on the same LibGroupBuffs r39.

## v2.1.2 - 2026-11-22

### Fixed
- Hunter and Warlock pets no longer count as missing Divine Spirit or Shadow Protection, or
  appear as their click targets, as with Fortitude. On Forever these pets scale from their
  master. Other pet types are unchanged.
- The pet option is now **Track other pets**, and its description says which pets it covers:
  Priestly never lists Hunter and Warlock pets, and lists other pets in your group.

### Changed
- **Checked on game build 1.60.1.71037**, the current WoW: Forever client. Nothing Priestly relies on
  changed in this build, so there is nothing to do after updating.
- Same libraries as v2.1.1: LibGroupBuffs r36 and LibGlass r13. The pet change has passed offline
  tests; its in-game check follows this release.

## v2.1.1 - 2026-11-18

### Changed
- **Checked on game build 1.60.1.70959**, the current WoW: Forever client. Nothing Priestly relies on
  changed in this build, so there is nothing to do after updating.
- The buff window's text now uses the font for your game's language: on a Korean or Chinese client,
  names and labels show as text instead of empty boxes. English and other Latin-alphabet clients,
  and Russian, keep the same font as before. A Korean or Chinese character name on an English
  client still shows as boxes; that is a limit of the game client.
- Updated the embedded libraries: LibGroupBuffs r34 to r36 and LibGlass r11 to r13, both included
  in the download.

## v2.1.0 - 2026-11-04

### Changed
- Updated the embedded LibGroupBuffs library to r34. LibGlass stays at r11. The window looks
  and behaves as before.
- The spell report at the end of `/priestly help` now also counts names it cannot vouch for
  either way (built by an older copy of the library another addon loaded), apart from names it
  could not read from the client.

## v2.0.17 - 2026-10-22

### Added
- Header controls to minimize the window and restore it without closing it.
  Requests made in combat apply when combat ends. Minimized state is session-only.

### Changed
- The buff window and popup now sit below normal UI panels, including bags.
- Updated the embedded LibGroupBuffs library to r31 for minimize/restore controls
  and lower window layering.
- Updated the embedded LibGlass material from r8 to r11.

### Fixed
- `/priestly help` now distinguishes unknown spell range (`?` beside the class icon)
  from unreadable buff state (`?` instead of a timer).
- Hunter and Warlock pets no longer count as missing Fortitude or appear as Fortitude
  click targets. Forever deliberately prevents these pets from receiving stat buffs.
  Tracking for other priest buffs and other pet types is unchanged.

## v2.0.16 - 2026-10-17

### Changed
- **A cleaner glass look** for the buff window, from the updated shared libraries (LibGroupBuffs
  r29 and LibGlass r8, both included in the download). Coloured bars are now slightly
  see-through.
- **Priestly is now also on [Wago Addons](https://addons.wago.io/addons/priestly-priest-buff-manager-pally-power-style)**
  and on GitHub Releases, so the Wago app and WowUp can install and update it.

## v2.0.15 - 2026-10-11

### Changed
- **Checked on game build 1.60.1.70338**, the current WoW: Forever client. Nothing Priestly relies on
  changed in this build, so there is nothing to do after updating.
- Updated the shared libraries it ships with: needs LibGroupBuffs r28 and LibGlass r5 (was
  LibGlass r1), both included in the download. Nothing changes on screen.

## v2.0.14 - 2026-10-04

### Changed
- **Closing the window in combat is explained either way.** If the window closes itself during a
  fight - say your group empties, or you untick "show when solo" - Priestly now says it will close
  when you leave combat, in words of its own, so it no longer looks like it ignored you.
- Needs LibGroupBuffs r28 and LibGlass r1, both included in the download.

## v2.0.13 - 2026-10-04

### Fixed
- **The "new client build … re-measure" message no longer appears for players.** v2.0.11 meant to
  show it only in development copies, but the way a release is packaged made every copy count as
  one, so v2.0.11 and v2.0.12 could still show it once after a game update. It is a note for the
  addon's developer and never meant anything for your game; nothing else is affected.

## v2.0.12 - 2026-10-04

### Changed
- **The buff window's glass now comes from LibGlass**, a small library shared by the Glass addons
  and included in the download - nothing extra to install. The window's rim is a little softer;
  nothing else changes on screen.
- **Clearer messages if Priestly can't start.** When a shared library is missing or another
  addon's copy of it failed to load, the chat message now says which, and what to do about it -
  reinstall Priestly, or turn on `/console scriptErrors 1` to see which addon's copy broke -
  instead of a developer's error text.
- Needs LibGroupBuffs r26 and LibGlass r1, both included in the download.

## v2.0.11 - 2026-10-04

### Fixed
- **No more "this version was tested on game build …" message at login.** It appeared every time
  the game client updated, even though Priestly kept working fine. It was a reminder meant for the
  addon's developer, not for players, and now only shows in development copies. If something
  does misbehave after a game update, please still report it.

## v2.0.10 - 2026-09-29

### Added
- **A Frame Size slider**, in Settings beside Frame Opacity: 70% to 200%. Priestly's window was
  sized for TBC Anniversary, and this client draws its interface differently, so the rows can look
  small — this scales the window on its own rather than making you rescale the whole game UI. The
  new size lands on the next redraw, so if you move it mid-fight it applies when the fight ends.

### Fixed
- **Learning a spell brings the window back when it has something to show.** If the window had
  closed itself because there was nothing to display — every buff untracked, or none of them known
  yet — learning one, or respeccing, left it shut until something else woke it.

### Under the hood
- **Priestly now shares one copy of the rules for when the window opens** with Wildly and Magely,
  instead of each addon carrying its own. Nothing should look different; the fixes in v2.0.9 were
  all cases where those copies had drifted apart.
- **Much less work per refresh in a raid.** Checking whether somebody is missing a buff means
  reading their auras, and Priestly was doing that once per buff per person — three times over for
  a priest tracking three. It now reads each person once and answers every buff from that, and the
  "show Shadow Protection when somebody has it" setting shares the same read instead of scanning
  the raid all over again. On a 40-man raid one refresh drops from about 2,600 aura reads to about
  900. Nothing looks different; there is simply less of it happening forty times a minute.
- Needs LibGroupBuffs r25, included in the download.

## v2.0.9 - 2026-09-28

### Fixed
- **"Show Shadow Protection by instance" now works if you do not play in English.** Priestly
  matched the instance by its NAME, which the game gives you in your own language — so on a French
  or German client it never recognised anywhere, and the setting quietly did nothing. It matches on
  the instance's own ID now, which is the same in every language. If Priestly still does not
  recognise somewhere, it says so in chat and prints the ID to report.
- **The reagent counter no longer names the wrong candle.** Which candle a Prayer burns depends on
  its rank, and Priestly reads that from a line of text the game writes in your language. When it
  cannot read a number out of it, it now shows no candle rather than guessing — and
  `/priestly help` says what the game actually told it. (Only reachable from level 48.)
- **Changing a setting no longer reopens a window you closed.** Any settings change — the Shadow
  Protection mode, an instance checkbox, anything — used to bring the window straight back. A
  window that closed *itself* because there was nothing to show still reopens when a setting gives
  it rows again.
- **Zoning into an instance brings the window back when it has something to show.** With Shadow
  Protection set to "by instance", a window that had closed itself outdoors — nothing to display —
  stayed shut after you walked into an instance on your list, until something else happened to
  wake it.
- **Turning solo mode on during a fight now works.** It was silently ignored until the fight ended,
  and then forgotten.
- **Closing the window now sticks when you log in already in a group.** The game reports your
  group a moment after you log in, and Priestly read that as you having just joined — which is the
  one thing that reopens a window you closed on purpose. So it came back every login, and forgot
  that you had closed it. It stays closed now, however long the game takes to load, and a real
  invite still reopens it.

## v2.0.8 - 2026-09-27

### Changed
- **A new look.** The window is drawn in glass: a translucent, softly lit panel with rounded
  corners instead of the flat Blizzard dialog box, and every buff bar filled the same way.
- **It is easier to read at a glance.** The rows are taller and the spell icons bigger, each one
  in a rounded tile of its own, and the text is a cleaner typeface with a shadow behind it so it
  stays legible wherever the window sits. Group separators are centred across the window rather
  than tucked against one edge, and the close button matches the rest of it instead of being
  Blizzard's gold disc.
- **The window is a little wider and taller** because of that. If you keep it tucked against
  something, you may want to nudge it once; where you put it is remembered as always.
- **Tooltips no longer land on top of the window** they are describing, and are drawn slightly
  smaller so they suit it.

Nothing about how it *works* has changed: same rows, same clicks, same colours telling you who is
missing what.

### Added
- **`/priestly help` now shows the spell names Priestly is matching on**, with your client's
  language and version numbers. If the addon ever reports everybody as unbuffed when they are not,
  those lines say why — and pasting them into a bug report is enough to diagnose it. Priestly also
  says so once at login if it could not read a name for a buff you track.

## v2.0.7 - 2026-09-27

### Read this if you had Priestly before

- **Your settings move, once, and Priestly tells you when it happens.** They used to be kept
  separately for each character; now they are shared by all of them again. The first character you
  log in after updating brings its settings across for everyone, and says so in chat by name.
- **If that was the wrong character**, log in as the one whose setup you want and run
  **`/priestly adopt`**. Nothing is lost in the meantime: every character's own settings are still
  saved, and any character that has some is told once that `/priestly adopt` will use them.
- **Whether the window is open stays with the character.** Closing it on one priest does not close
  it on another.

### Fixed
- **Your settings stop resetting.** Game build 70009 fixed the client bug that wrote addon settings
  to disk and never read them back, so Priestly remembers your setup again — position, opacity,
  which buffs you track, the Shadow Protection list. If you played through that patch, it says so
  in chat the first time it sees them come back. On an older build they still reset every session;
  that was never something an addon could work around.
- **The "this version was tested on game build …" notice is gone** for anyone on 70009. Priestly's
  findings have been re-checked against it, in and out of combat. The notice returns at the next
  game patch, which is what it is for.
- **A clearer message when the bundled library is out of date.** It used to report a failed load —
  sending you looking for a crash that never happened — where the real answer was an old copy. It
  now names both versions and says to reinstall.

## v2.0.6 - 2026-09-23

### Known issue
- **Your settings still reset every time you reload.** Unchanged: a client bug that affects every
  addon, reported to Blizzard. Priestly says so in chat once a game update fixes it.

### Fixed
- **Closing or dragging the window during a fight no longer throws an error.** If you have an error
  display installed, closing Priestly mid-combat produced a "tried to call the protected function"
  message, and so did dragging it. The window holds the buttons you click to cast, which the game
  protects in combat: it cannot be hidden or moved until the fight ends. Priestly now waits instead
  of trying. Close it during a fight and it says *"The window closes when you leave combat"*, then
  does exactly that.

### Added
- **Hovering a row in combat now lists who still needs the buff.** The per-member panel cannot open
  during a fight - same protection as above - so the hover text carries it instead:

      Needs it, from what can still be seen:
      Zoruka Mortalis    was missing
      Sten Thornbeard    ran out
      Mirel Dawnsong     offline

  Each line says how current it is, because the game hides auras in combat: *was missing* is what
  was seen at the last look, *ran out* is a buff whose timer expired during the fight, and *?* is
  somebody never seen at all, such as a player who joined mid-fight. A buff that somebody strips or
  that another priest casts cannot be seen, so nothing here claims to know about it.

### Under the hood
- **The buff logic and the window itself now live in the shared library** that the druid and mage
  versions will use, which is most of what changed in this release. Priestly's own file is a third
  of the size. Nothing about it should look different to you: the rows, the panel, the clicks, the
  timers and the settings all behave as before. If anything does look different, that is a bug -
  please report it.

## v2.0.5 - 2026-09-22

### Known issue
- **Your settings still reset every time you reload.** Unchanged from v2.0.4: a client bug that
  affects every addon, reported to Blizzard. Priestly will say so in chat once a game update fixes
  it.

### Changed
- **A group Prayer now lands on whoever needs it most.** Left-clicking a row casts the Prayer on a
  member who is missing the buff, or on whoever has the least time left, instead of on the first
  person in the list. A Prayer only covers its target's own party, and a raid's pet row mixes pets
  from several parties - so on that row the first pet kept getting the Prayer while the others
  stayed unbuffed. Nothing changes until your priest learns the Prayers.

### Under the hood
- **Priestly now runs on a shared library, LibGroupBuffs**, which the druid and mage versions
  (Wildly and Magely) will use too. It comes inside Priestly's download, in its `Libs` folder -
  there is nothing extra to install. If Priestly ever says in chat that it *cannot start*, that
  folder is missing or damaged: reinstalling Priestly fixes it.

## v2.0.4 - 2026-09-21

### Known issue
- **Your settings reset every time you reload.** A client bug, affecting every addon rather than
  this one: Forever writes addon settings to disk correctly and never reads them back at login.
  Storing them per character fails the same way as account-wide, so the window position, the lock,
  the buff toggles and the Shadow Protection list all start fresh each session. No addon can work
  around it - there is nowhere on this client an addon can save to that survives a restart - so
  this waits on Blizzard's fix, which has been reported. It is not worth reporting as a Priestly
  bug.

### Added
- **Priestly tells you when the settings bug is fixed.** Once a game update fixes it, Priestly says
  so in chat the first time your saved settings come back - once, not at every login. Nothing to do
  until then.
- **A note when the game client updates.** Priestly was tested on one build of the beta. On a newer
  one it says so at login until an update catches up, so you know what to report if something
  misbehaves.
- **`/priestly pos`** - says where the window is, where it was told to be, and what the addon
  decided at login. Worth running before reporting anything about the window moving on its own.

### Fixed
- **The reagent counters would have errored when you hovered them.** Priestly asked the game to
  build that tooltip using a call this client does not have, which would have thrown every time the
  mouse crossed the candle or feather. Nobody hit it because the counters only appear once you know
  a spell that uses a reagent, which is not yet possible - it was waiting for the level cap to rise.
  The tooltip is now built by the addon, and says what the reagent is for and how many you are
  carrying.
- **`/priestly reset` left a locked window stranded.** Reset recentres the window even when it is
  locked, so a window dragged somewhere unreachable can always be recovered. But it then sat in the
  middle of the screen, still locked, refusing to be dragged, with nothing to say why. It now tells
  you the window is locked and where to unlock it.

## v2.0.3 - 2026-09-21

### Fixed
- **A buff row could stop responding until you clicked it twice.** If nobody in a group could be
  buffed at all - everyone dead, offline, or gone - the row disarmed itself so a click could not
  land on you by mistake. It then failed to re-arm once somebody could be buffed again, so the next
  click did nothing and only the one after it cast. Found while building the click hints below: the
  hint said what the click should do, and the click disagreed.

### Added
- **Lock frame position** in Options - Appearance. Stops the window being dragged by its header, so
  it cannot be nudged out of place by a stray click mid-fight. `/priestly reset` still recentres it,
  so a locked window can always be recovered.

  Thanks to **Warbullio** on CurseForge for the request.
- **Click hints.** Hovering a buff row now tells you what each mouse button will cast, and on whom.
  Worth reading once even if you know the addon: what left-click does depends on which spells you
  have, so while you have no group Prayer it buffs a single person rather than the group. Turn it
  off with **Show click hints on mouseover** in Options - Appearance.

  Thanks to **Giruy** on CurseForge, who lost a lot of candles finding this out the other way.

## v2.0.2 - 2026-09-21

### Fixed
- **The per-member popover opened off-screen if you kept Priestly on the left.** It always opened to
  the left of the frame, so anyone who put Priestly where Pally Power normally sits lost the popover
  past the edge of the screen - and with it the per-member click casting. It now opens on whichever
  side has room, and follows the frame when you drag it.

### Added
- **Popover Side** in Options - Appearance. Automatic by default, which is what the above describes;
  set it to always-left or always-right if you would rather pin it.

  Thanks to **zoikes** on CurseForge for the report.

## v2.0.1 - 2026-09-20

### Fixed
- **Clicking a buff row did nothing at all, for some people.** If you use AdvancedInterfaceOptions,
  MiniPressRelease, or anything else that makes your buttons fire when you *release* the mouse
  rather than when you press it, every row in Priestly was dead - no cast, no error message,
  nothing to suggest the addon had even noticed. The rows now work whichever way you have that set,
  and keep working if you change it without reloading.

  Still one cast per click, so this costs you no extra reagents.

  Thanks to **Jaybeoh** on CurseForge for the report, and for working out what the two addons had in
  common - that was the whole answer.

## v2.0.0 - 2026-09-20

**Priestly Forever** - a port to World of Warcraft: Forever 1.60.1 (Interface 16001).
TBC Classic Anniversary is no longer supported; v1.0.6 remains available for that client.

Forever itself is in beta and capped at level 20, so parts of this are waiting on content: the
group "Prayer of X" spells do not exist yet, reagents do not apply, and most instances cannot be
reached. Everything that can work at the current cap does, and is verified in game.

### Ported
- Rebuilt every removed or moved API call behind a compatibility layer: auras now read through
  `C_UnitAuras`, spell data through `C_Spell`, the spellbook through `C_SpellBook`, item icons
  through `C_Item`.
- Event registration is guarded: this client throws on an unknown event name instead of ignoring it,
  and anything unsupported is now reported rather than silently dead.
- The options panel no longer depends on Classic-only frame templates.

### New behaviour for Forever
- **Works before the Prayers exist.** Every buff row is built from the spells you actually know, and
  left-click falls back to the single-target spell when there is no group Prayer - so no click is
  ever wired to a spell that does not exist. This applies to Fortitude and Shadow Protection now,
  not just Divine Spirit.
- **Buff durations are learned, not assumed.** Forever's durations match neither TBC nor Vanilla and
  are still being tuned, so the timer bars scale against what your own buffs actually report, and
  reset whenever the client build changes.
- **Combat aura secrecy is handled.** This client makes every aura unreadable once combat starts -
  for the whole group, not just you - and the by-name lookup returns "no buff" rather than an error,
  so a naive port would report the entire raid as unbuffed the moment you pull. Priestly detects the
  block, counts down from the last reading instead, and shows `?` for anyone it never saw buffed.
- **Surnames.** Forever characters have one, and first names are not unique, so full names are shown
  and the popover is wider to fit them. Buff state now follows the character, not the raid slot.
- `UNIT_AURA` is filtered to the units and spells that matter - it fires far more often here.

### Known client issue
- **Settings are stored per character.** This client writes account-wide saved variables but never
  reads them back, so any addon using them resets to defaults every session. Per-character storage
  does work, so that is where Priestly keeps its settings. Configuring one character does not
  configure the others.

### Changed
- **The instance list is Forever's content**, not Vanilla's: the three raids — The Barrow Deeps
  (10), Hyjal Summit (20) and Onyxia's Lair (40) — and all twenty-eight dungeons, ordered by level.
  That includes Forever's nine new ones, from The Hall of Thanes at 13 up to Shaper's Terrace at 60.
  They are listed but unchecked, because nothing is known about their encounters yet and the
  tooltip says so rather than inventing detail. The Vanilla raids beyond Onyxia are gone; they are
  not in the game.
- Multi-wing instances are one entry each. Scarlet Monastery, Maraudon, Dire Maul, Stratholme and
  Blackrock Spire report a single name to addons however you enter them, so one row is what the
  game actually exposes.
- If Priestly does not recognise an instance you walk into, it now says so instead of quietly doing
  nothing — most of these names cannot be checked against the game until the level cap rises, and a
  wrong one would otherwise just fail in silence.
- The TBC instance list is gone; the options panel is now **Settings | Instances**. Priestly will
  migrate a v1.x profile if it ever sees one - keeping your settings and dropping the TBC-only
  entries - but on this client it will not: v1.x stored settings account-wide, and account-wide
  saved variables are not read back (see above). Expect to configure Forever from defaults.
- The main frame now survives being closed during combat the same way the popover already did.
- Reagent tracking follows the spells you know instead of a hardcoded level, and counts the whole
  carried inventory including a reagent bag.
- Clicks prefer somebody in range. Casting at a member who is out of reach simply fails, and a
  group Prayer reaches further than the single-target spell, so each click is measured against the
  spell it will actually cast.
- Closing the window is remembered. It no longer reopens on the next login, ready check or roster
  change - only on joining a group, which is what the addon promises. A `/priestly show` asked for
  during combat now happens when combat ends instead of being dropped.
- Pets get as many rows as they need. A raid with more pets than the popover can list is split into
  several pet groups rather than counting members it gave you no way to click.
- The per-member popover follows a roster change while it is open, instead of showing the previous
  group under the new names.

### Added
- A unit test suite (`tests/`, plain Lua 5.1, no game client) and a deploy script.
- A package check on every pull request: syntax, the full test suite, and a dry-run build of the
  release zip.

## v1.0.6 - 2026-05-13

### Fixed
- Fixed the main frame displaying an extra `v` before addon versions that already include the prefix.

## v1.0.3

### Fixed
- Fixed Divine Spirit tracking not appearing for priests who know Divine Spirit but do not yet know Prayer of Spirit.
- Fixed the popover closing behavior during combat.
- Prevented the popover from trying to fully hide while in combat, which could cause secure frame issues.
- Popover now becomes visually hidden during combat and is properly restored or fully hidden once combat ends.
- Fixed cases where manually closing Priestly during combat could leave the popover in a bad state.

### Improved
- Improved combat-safe handling for UI elements attached to secure buttons.
- Added cleanup logic so the popover is properly reset after leaving combat.

### Changed
- Updated addon version metadata.

## v1.0.2 - 2026-04-06

- Fix a bug with GetAddOnMetadata

## v1.0.1 - 2026-04-06

- Fixed changelog packaging

## v1.0.0 - 2026-04-06

Priestly’s first stable release brings a full in-game configuration experience, more flexible buff tracking, and better support for solo play, pets, and Shadow Protection management.

### Added
- Full in-game options panel with dedicated tabs for:
  - General settings
  - TBC instance Shadow Protection settings
  - Vanilla instance Shadow Protection settings
- New `/priestly config` command, with additional aliases for opening the options panel.
- Solo mode option to keep Priestly visible even when you are not in a party or raid.
- Optional pet tracking, with pets shown in their own group at the bottom of the frame.
- Per-buff tracking toggles for:
  - Power Word: Fortitude / Prayer of Fortitude
  - Divine Spirit / Prayer of Spirit
- Configurable Shadow Protection display modes:
  - Always show
  - Show when detected on a group member
  - Show by instance
- Curated TBC and Vanilla instance lists for Shadow Protection, including encounter notes and default recommendations.
- Appearance control for frame opacity, applied to both the main window and the popover.

### Changed
- Priestly now supports being shown automatically in solo mode as well as in groups.
- Group/solo visibility handling now refreshes more cleanly when your party state changes.
- Main frame version text now reads from addon metadata instead of a hardcoded version string.
- Addon metadata updated for current TBC Classic Anniversary interface support and CurseForge packaging.

### Improved
- Better control over when Shadow Protection appears in the buff tracker.
- Better control over whether pets are included in buff assignments.
- Better control over which core priest buffs Priestly actively tracks.
- Improved onboarding by advertising both `/priestly help` and `/priestly config` when the addon loads.

### Compatibility
- Updated for TBC Classic Anniversary interface version `20505`.

## v0.2.0 alpha2

### Configuration Panel
- Added full options panel integrated into WoW's Interface → AddOns → Priestly (no standalone window needed)
- Three-tab layout: **Settings**, **TBC Instances**, **Vanilla Instances**
- Accessible via `/priestly config` (also accepts `options`, `settings`, `opt`)

### Settings Tab
- **Show when solo** — keeps the frame visible even without a group; toggling it on/off takes effect immediately
- **Buff tracking checkboxes** — independently toggle Fortitude and Spirit tracking
- **Shadow Protection mode** — three radio options:
  - *Always* — permanently visible
  - *Detected* — shows when any group member already has the buff (default)
  - *By instance* — activates when entering a whitelisted instance from the Instances tabs
- **Pet tracking toggle** — show/hide the Pets group at the bottom of the frame
- **Frame opacity slider** — 20%–100%, applies live to both main frame and popover; custom dark track background for visibility

### TBC Instances Tab
- All 25 TBC instances listed (9 raids, 16 dungeons) in a two-column layout
- Instances with significant shadow damage are pre-checked by default
- Hover any instance for a tooltip describing which boss encounters deal shadow damage
- Select All / Deselect All / Reset Defaults buttons

### Vanilla Instances Tab
- 17 classic instances (7 raids, 10 dungeons) in the same two-column layout
- Shadow-relevant instances pre-checked (Naxx, BWL, AQ40, ZG, Scholomance, Stratholme, Dire Maul, Sunken Temple)
- Same tooltip and button controls as the TBC tab

### Detection System
- Instance-based detection uses `GetInstanceInfo()` on zone change — no NPC/GUID parsing needed
- New instances are automatically backfilled into existing saved data on addon upgrade

### Other
- SavedVariables migration cleans up old `shadowBosses` data from any earlier builds
- Login message now mentions `/priestly config`
- `/priestly help` updated with the new config command

## v0.1
- Initial release
