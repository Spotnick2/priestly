-- ============================================================================
-- PriestlyConfig.lua  –  Priestly's settings: defaults, saved data, migrations
-- and every write to them. The options pages are PriestlyOptions.lua.
-- ============================================================================

local _, ns = ...
local API = Priestly.API

-- PriestlyCompat.lua has already said in chat why Priestly cannot start if the
-- shared library is missing. Stop here rather than building half an addon and
-- failing further down, far from the cause.
if not API then return end

-- Buffy's Priest recipe, through PriestlyFamily.lua (#151), which has already
-- said so in chat if it is missing.
local PRIEST = ns.priest
if not PRIEST then return end

-- ─── Default configuration ──────────────────────────────────────────────────

-- The settings Priestly stores, and only those. The recipe's defaults also name
-- Buffy's (showReagents, ...), which Priestly
-- doesn't offer and never seeds. The values the two share are checked equal in
-- tests/test_family.lua, so a re-export that changes one is a decision here.
-- The three left-click ones are the window's, not the recipe's: they say what a left click
-- in a group may cast (#162), under the keys and defaults Buffy uses.
-- A key added here is added to PriestlyFamily.lua's SUPPORTED too.
local DEFAULTS = {
    trackFort       = true,
    trackSpirit     = true,
    shadowMode      = "detect",   -- "always" | "detect" | "instance"
    shadowInBG      = false,      -- true: also in every battleground, whatever the mode (#119)
    showSolo        = false,
    trackPets       = true,
    frameAlpha      = 0.96,
    frameScale      = 1.00,
    popoverSide     = "auto",     -- "auto" | "left" | "right"
    growDirection   = "down",     -- "down": the top edge stays put; "up": the bottom one (#120)
    lockFrame       = false,
    showClickHints  = true,
    buffDuration    = false,      -- true: the group Prayer only when someone needs it
    groupMode       = "always",   -- "always" | "min" | "never"
    groupMinCount   = 3,          -- 1-40, read in "min"
    autoBuyCandles  = false,      -- buying at vendors is opt-in (#122)
    candleTarget    = 80,         -- 1-200 of each candle
}

-- Deliberately NOT in DEFAULTS: a nil value creates no key, so the pairs()
-- backfill below would never see them. Each is initialised by hand in
-- Priestly_EnsureDefaults:
--   shadowInstances   -- [instanceName] = tracked
--   learnedDurations  -- [spellName] = seconds, scoped to the client's Interface
--   flavor            -- migration marker
--
-- And one that must NEVER be in DEFAULTS, or it stops working:
--   svLoadCheck       -- proof the client read the file; see the load check

-- ─── One write path for PriestlyAccountDB ─────────────────────────────────────────────
--
-- Nothing an addon wrote survived a real client restart until build 70009,
-- which fixed it - account-wide and per-character SavedVariables both. CVars
-- have NOT been re-measured there and did not persist through 69977 (issue
-- #9, docs/FOREVER-PROBE.md section 11). Players on an older build still lose
-- everything, so the single write path below stays as it is; issue #9 is
-- where moving back to account-wide storage gets decided. Until then,
-- every settings change goes through one setter anyway, so that whatever the
-- fix needs - a migration, a validation pass, a different store - lands in one
-- place instead of in each handler.
--
-- The setter and the check that notices the fix are shared by every addon on
-- LibGroupBuffs-1.0 (Settings.lua, issue #3). Priestly supplies what is its
-- own: the saved tables, and how it speaks in chat.
--
-- Priestly_OnConfigChanged is empty on purpose. It fires once per instance
-- when the instance dialog is saved, so whatever fills it later must be cheap, or debounce.
--
-- The contract, enforced by a source scan in tests/test_config_seam.lua: no
-- file writes PriestlyAccountDB or PriestlyDB directly except inside a
-- `config-owner` region - the code that creates the tables, seeds defaults,
-- runs migrations and keeps the learned-duration cache. Everything else calls
-- one of the setters below.

-- No build constant (#146, the root CLAUDE.md's rule). A new client build with
-- the same Interface is a diff, checked centrally: Priestly gets an issue only
-- when it uses a name the diff removed or changed. Only an Interface bump is a
-- full re-measure (AGENTS.md, "At an Interface bump"). So nothing here names
-- the build Priestly was checked on, and nothing announces a new one: the
-- client already flags an out-of-date Interface. The builds that were checked,
-- and how, stay in docs/FOREVER-PROBE.md as dated findings. LibGroupBuffs r40
-- retired the library's build watch (LibGroupBuffs#101), so Settings is given
-- no build and no "newBuild" report is ever sent.

-- Saved settings were broken through 69977 and load again on 70009
-- (docs/FOREVER-PROBE.md section 11). Priestly used to carry that build as
-- SV_BROKEN_ON_BUILD and hand it to the library, which trusted a returning
-- marker on every build except that one - so every relog on a build the
-- constant did not name announced a fix that had not happened, in three
-- addons at once.
--
-- r14 removed the need: the marker records the build it was written on, a
-- build only changes when the client is patched, and a patch requires a full
-- exit - so a marker returning under a DIFFERENT build proves the restart by
-- itself, with nothing here to keep current. The constant is gone rather than
-- left passed-and-ignored, because a dead build number invites exactly the
-- bump that caused the bug.

-- ─── Where settings live, and how they got there ──────────────────────────────
--
-- PriestlyAccountDB, account-wide: settings are shared by every character on
-- the account. That is where they were before #8 moved them, because this
-- client wrote account-wide SavedVariables and never read them back - so
-- per-character storage was a workaround for a client bug. Build 70009 fixed
-- the bug (#9, docs/FOREVER-PROBE.md section 11).
--
-- PriestlyDB, per character, is that workaround's data. It is still DECLARED
-- in the TOC, deliberately: it is the only way to read what a player already
-- configured, and a variable the TOC stops declaring may never be handed back
-- at all. Priestly never writes a settings key to it again, so it stays as it
-- was - a backup, and what `/priestly adopt` re-seeds from.
--
-- Which character wins, when several were configured differently? The first
-- one logged in after this update seeds the shared table, and no later
-- character overwrites it. That is the only rule this code CAN implement -
-- one character's file is all the client hands over - and it is the one a
-- player can steer: log in as the character whose setup you want, run
-- `/priestly adopt`.
--
-- The per-character table is not only history: this character's window state
-- lives there too, because whether the window is open is not something to
-- share between characters. See Priestly_SetWindowVisible.
--
-- Between them the two tables give the load check one live table in each
-- scope, which is all PriestlySVCheck ever existed for as a store. It is
-- still DECLARED and read once, though - the account scope's "already told
-- them" latch is in it, and dropping that would announce the SavedVariables
-- fix to every existing player a second time. See InheritLoadCheck.

-- config-owner: begin
local SEED_MARKER = "seededFrom"     -- who the shared settings came from
local CHOICE_MARKER = "playerChose"  -- the player has set these up by hand
local OFFER_MARKER = "adoptOffered"  -- the one key written back to a legacy table

local function Announce(text)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r " .. text)
    end
end

local function AccountStore()
    if not PriestlyAccountDB then PriestlyAccountDB = {} end
    return PriestlyAccountDB
end

-- Absent for anyone who never ran a per-character release, which is the
-- ordinary case from here on.
local function LegacyStore()
    if not PriestlyDB then PriestlyDB = {} end
    return PriestlyDB
end

-- A choice is an ACT, and its result can be a default: turn a buff off and
-- back on, or use the recommended instances, and every value matches DEFAULTS again
-- while the player has plainly configured the shared settings. Comparing
-- values cannot see that, so the setters record that it happened - and an
-- automatic seed then declines even when nothing looks different.
local function RememberPlayerChose()
    AccountStore()
    PriestlyAccountDB[CHOICE_MARKER] = true
end

local function LoadCheckKey()
    return (Priestly.GB and Priestly.GB.LOAD_CHECK_KEY) or "svLoadCheck"
end

-- Cycle-safe: a saved file is text on disk and can be hand-edited or written
-- badly, and recursing off the end of the stack here would abort login before
-- defaults are backfilled - with client errors off, silently.
local function CopyValue(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local out = {}
    seen[value] = out
    for key, inner in pairs(value) do out[key] = CopyValue(inner, seen) end
    return out
end

-- config-owner: end

function Priestly_OnConfigChanged(key)
end

-- For a choice that may write nothing: the instance dialog's Save, when every
-- tick already matches (PriestlyOptions.lua).
function Priestly_RememberChoice() RememberPlayerChose() end

-- What the settings checks say goes through Priestly's one reporter
-- (PriestlyCompat.lua); the kind this file owns is reworded here. Read by the
-- reporter when a message arrives.
Priestly.reportFilters.settingsLoaded = function(text)
    return "|cff55ff55" .. text .. "|r"
end

-- owner and report are the instance's: GB.Settings fills them in.
local settings = Priestly.GB.Settings({
    scopes = {
        -- The settings store first: the library keeps its load-check marker
        -- in every scope, and watching both mechanisms is how a client that
        -- fixes one and not the other gets noticed.
        { label = "account-wide",  get = AccountStore },
        { label = "per-character", get = LegacyStore },
    },
    -- Looked up at call time, not captured: the hook is Priestly's extension
    -- point, and whatever replaces it later (or a test) must be the one called.
    onChanged = function(key) Priestly_OnConfigChanged(key) end,
})

-- An unchanged value is not a change: UpdateUI sets `visible` on every
-- refresh, which would otherwise run the hook on the aura hot path. Tables
-- are always reported.
function Priestly_SetConfig(key, value)
    RememberPlayerChose()
    settings:Set(key, value)
end

-- One entry of the Shadow Protection instance list.
function Priestly_SetShadowInstance(name, tracked)
    RememberPlayerChose()
    settings:SetIn("shadowInstances", name, tracked)
end

-- ─── The instance list ──────────────────────────────────────────────────────
--
-- Buffy's: the instances and their map IDs from Family/Instances.lua, the
-- defaults and tooltips from Family/Priest.lua. Each entry's `key` is the name
-- its saved choice lives under, the one Priestly has always saved, and `label`
-- the text to show when it differs.
--
-- A ticked instance describes the INSTANCE, not the player: whether its bosses
-- deal meaningful shadow damage. It says nothing about whether the buff is
-- available, because the engine already refuses to build a row for a spell the
-- priest has not learned.
local INSTANCE_DB = PRIEST.instances

-- Where an instance's default changed. A default fills only a choice nobody
-- saved, so a changed one never touches saved data. But LooksConfigured reads
-- "differs from the default" as "the player chose this", so each table is
-- compared with the defaults it was actually seeded with:
--
-- PER_CHARACTER_DEFAULTS: what the per-character releases (v2.0.0 to v2.0.6)
-- shipped. Every PriestlyDB instance list comes from one of them, seeded whole
-- at login. Against these, an untouched old profile claims nothing, and one
-- whose only change was unticking The Barrow Deeps is still configured, and
-- adoptable (Codex on #160).
--
-- FORMER_DEFAULTS: values the shared table may hold from the defaults of a
-- release before the change. PriestlyAccountDB was seeded under either, so
-- either counts as a default there.
local PER_CHARACTER_DEFAULTS = {
    ["The Barrow Deeps"] = true,                -- every release until v2.2.0 (#161)
}
local FORMER_DEFAULTS = {
    ["The Barrow Deeps"] = { [true] = true },   -- until v2.2.0 (#161)
}

-- ─── Ensure defaults ────────────────────────────────────────────────────────

local FLAVOR = "forever"

-- The client's Interface (GetBuildInfo's 4th value), which scopes the learned
-- durations. Resolved once per session (see Priestly_EnsureDefaults) so that
-- learning a duration does not call GetBuildInfo for every member of every group.
local g_Interface

local function ClientInterface()
    local ok, _, _, _, interface = pcall(GetBuildInfo)
    if ok and interface ~= nil then return tostring(interface) end
    return "?"
end

-- Settings newer than the per-character releases, so no Forever release ever saved
-- one in a character's own table (a TBC build might have). One found there is no sign
-- that the character was configured, and is never copied: only a tick in the options
-- may let Priestly spend gold. Its absence says nothing either, so adopting leaves the
-- player's choice alone: putting "single buffs only" back to its default would start
-- spending candles.
local SHARED_ONLY = {
    buffDuration = true, groupMode = true, groupMinCount = true,   -- #162
    autoBuyCandles = true, candleTarget = true,                    -- #122
    shadowInBG = true, growDirection = true,                       -- #119, #120
}

-- config-owner: begin
-- Did a release configure this table? Any setting, the instance list or a
-- saved position says yes.
--
-- Configured means DIFFERENT FROM THE DEFAULTS, not merely present. The
-- per-character releases ran EnsureDefaults on every character, priest or
-- not, so every one of them has a PriestlyDB holding the whole DEFAULTS table
-- and the whole instance list. Treating a key's presence as evidence let an
-- alt nobody ever configured claim the shared settings and lock the real ones
-- out - the same failure as the first attempt, which used `flavor`: that is
-- stamped at login too. `flavor` is doubly wrong as the test, since a TBC-era
-- profile has none at all - its absence is what triggers that migration - so
-- the profile most in need of carrying across was the one refused.
--
-- `perCharacter` is true for a character's own PriestlyDB, which only a
-- per-character release ever seeded, and false for PriestlyAccountDB.
local function LooksConfigured(t, perCharacter)
    if type(t) ~= "table" then return false end
    for key, default in pairs(DEFAULTS) do
        if t[key] ~= nil and t[key] ~= default and not (perCharacter and SHARED_ONLY[key]) then return true end
    end
    if t.pos ~= nil then return true end
    if type(t.shadowInstances) == "table" then
        local default = {}
        for _, entry in ipairs(INSTANCE_DB) do default[entry.key] = entry.default end
        for name, tracked in pairs(t.shadowInstances) do
            -- A name this build does not know is a TBC-era choice, and the
            -- player made it; anything else counts only if it differs.
            if default[name] == nil then
                if tracked then return true end
            elseif perCharacter then
                local shipped = PER_CHARACTER_DEFAULTS[name]
                if shipped == nil then shipped = default[name] end
                if tracked ~= shipped then return true end
            elseif tracked ~= default[name]
                and not (FORMER_DEFAULTS[name] and FORMER_DEFAULTS[name][tracked]) then
                return true
            end
        end
    end
    return false
end

-- Never carried across. The load check's marker describes the table it lives
-- in; `visible` is this session's window state, and one character closing the
-- window must not close it for everybody; the two markers are bookkeeping.
local function Carried(key)
    return key ~= LoadCheckKey() and key ~= "visible" and key ~= SEED_MARKER
        and key ~= OFFER_MARKER and key ~= CHOICE_MARKER and key ~= "flavor"
end

-- Settings a player would recognise as theirs - what the count reports.
-- `learnedDurations` is a cache the addon rebuilds, and the flavor migration
-- may drop it moments later, so counting it would overstate what was kept.
local function Countable(key)
    return DEFAULTS[key] ~= nil or key == "pos" or key == "shadowInstances"
end

-- Copy this character's old settings into the shared table. `force` is
-- `/priestly adopt`: the player saying this character's setup is the one they
-- want everywhere. Returns how many settings were applied.
--
-- Writes go to PriestlyAccountDB by name, not through a local alias: the
-- scanner in tests/config_scan.lua reads source text and cannot follow an
-- alias, and an unseen write is how this file's one rule gets broken quietly.
local function AdoptCharacterSettings(force)
    local legacy = PriestlyDB
    if not LooksConfigured(legacy, true) then return 0 end
    AccountStore()
    if not force then
        if PriestlyAccountDB[SEED_MARKER] ~= nil then return 0 end
        -- Nobody seeded, but the shared settings are not untouched either:
        -- an alt logged in first and the player then changed something in the
        -- options pages. Those are deliberate choices about the shared table,
        -- and a character logging in later must not silently undo them. The
        -- same test as for a legacy table - different from the defaults -
        -- because that is what "somebody chose this" means either side.
        if PriestlyAccountDB[CHOICE_MARKER] or LooksConfigured(PriestlyAccountDB) then
            return 0
        end
    end

    local applied = 0
    -- Replace, not merge. A key this character never set must fall back to
    -- the default rather than keep whichever other character's value happens
    -- to be sitting there - "use this character's settings" has to mean it.
    for key, default in pairs(DEFAULTS) do
        if legacy[key] == nil and not SHARED_ONLY[key] and PriestlyAccountDB[key] ~= default then
            PriestlyAccountDB[key] = default
            applied = applied + 1
        end
    end
    -- The optional keys have no default to fall back to, so they are cleared:
    -- a window position, an instance list or a duration cache this character
    -- never had must not be left standing from whoever seeded first.
    -- EnsureDefaults rebuilds the instance list from INSTANCE_DB afterwards.
    for _, key in ipairs({ "pos", "shadowInstances", "learnedDurations" }) do
        if legacy[key] == nil and PriestlyAccountDB[key] ~= nil then
            PriestlyAccountDB[key] = nil
            if Countable(key) then applied = applied + 1 end
        end
    end
    for key, value in pairs(legacy) do
        if Carried(key) and not SHARED_ONLY[key] then
            PriestlyAccountDB[key] = CopyValue(value)
            if Countable(key) then applied = applied + 1 end
        end
    end
    -- Carried deliberately, nil included: a table from the TBC line has no
    -- flavor, and copying that absence is what re-runs the migration over the
    -- instance names and learned durations it just brought with it.
    PriestlyAccountDB.flavor = legacy.flavor
    PriestlyAccountDB[SEED_MARKER] =
        (GetUnitName and GetUnitName("player", false)) or "another character"
    -- Nothing left to offer THIS character: the shared settings are its own.
    if type(PriestlyDB) == "table" then PriestlyDB[OFFER_MARKER] = true end
    return applied
end

-- ─── Window state stays with the character ───────────────────────────────────
--
-- Whether the window is open is not a preference to share: it is where you
-- left it on THIS character, and a priest you park in a city should not close
-- the window for the one you raid on. So it lives in the per-character table,
-- which is the one thing that table holds going forward. The seed leaves
-- `visible` behind for the same reason, and an upgrading character keeps its
-- own because that is where it already was.
function Priestly_WindowVisible()
    local per = LegacyStore()
    return per.visible
end

function Priestly_SetWindowVisible(visible)
    local per = LegacyStore()
    if per.visible == visible then return end
    per.visible = visible
    settings:Changed("visible")
end

-- The account scope's load-check history used to live in PriestlySVCheck,
-- which existed only to give that scope a table. Carry its marker over, or
-- the move throws away the latch saying this player was already told the
-- settings bug was fixed - and the next client patch tells them again.
local function InheritLoadCheck()
    local previous = PriestlySVCheck
    if type(previous) ~= "table" then return end
    local key = LoadCheckKey()
    if PriestlyAccountDB[key] == nil and type(previous[key]) == "table" then
        PriestlyAccountDB[key] = CopyValue(previous[key])
    end
end

function Priestly_EnsureDefaults()
    if not PriestlyAccountDB then PriestlyAccountDB = {} end
    -- Both tables: the shared settings, and the per-character one that holds
    -- this character's window state.
    LegacyStore()
    InheritLoadCheck()
    -- BEFORE the defaults below: the seed replaces a key this character never
    -- set with the DEFAULT, and it can only tell which those are while the
    -- backfill has not filled them all in.
    local seeded = AdoptCharacterSettings(false) > 0
    if seeded then
        Announce("Your settings are shared by all your characters again, starting from "
            .. tostring(PriestlyAccountDB[SEED_MARKER]) .. "'s. |cffffffff/priestly adopt|r "
            .. "on another character uses that one's instead.")
    end
    -- Nothing was taken, but this character has settings of its own: say so
    -- once, or the only sign is an addon that looks reset. Marked in the
    -- character's own table - the one bookkeeping key it ever gets - so it is
    -- said once per character rather than at every login.
    if not seeded and LooksConfigured(PriestlyDB, true) and PriestlyDB[OFFER_MARKER] == nil then
        PriestlyDB[OFFER_MARKER] = true
        local from = PriestlyAccountDB[SEED_MARKER]
        Announce("This character has its own settings saved from before they were shared. "
            .. (from and ("The shared ones came from " .. tostring(from) .. "; ")
                     or "The shared ones are the ones already set up; ")
            .. "|cffffffff/priestly adopt|r uses this character's for everyone instead.")
    end
    -- The client can only change across a restart, which means a fresh login,
    -- which means this runs again. Re-resolving here is what keeps the cached
    -- Interface honest while keeping GetBuildInfo off the aura hot path.
    g_Interface = nil
    for k, v in pairs(DEFAULTS) do
        if PriestlyAccountDB[k] == nil then
            PriestlyAccountDB[k] = v
        end
    end

    -- A choice that holds something no page can write goes back to its default:
    -- the rule or the window would read it one way and the page show another
    -- (an invalid shadowMode runs as detect, and the shared menu shows Always).
    local function Repair(key, good)
        if good then return end
        PriestlyAccountDB[key] = DEFAULTS[key]
        settings:Changed(key)
    end
    local shadowMode, groupMode = PriestlyAccountDB.shadowMode, PriestlyAccountDB.groupMode
    local count = PriestlyAccountDB.groupMinCount
    Repair("shadowMode", shadowMode == "always" or shadowMode == "detect" or shadowMode == "instance")
    Repair("shadowInBG", type(PriestlyAccountDB.shadowInBG) == "boolean")
    Repair("growDirection", PriestlyAccountDB.growDirection == "down" or PriestlyAccountDB.growDirection == "up")
    Repair("buffDuration", type(PriestlyAccountDB.buffDuration) == "boolean")
    Repair("groupMode", groupMode == "always" or groupMode == "min" or groupMode == "never")
    Repair("groupMinCount", type(count) == "number" and count >= 1 and count <= 40
        and count == math.floor(count))
    local target = PriestlyAccountDB.candleTarget
    Repair("autoBuyCandles", type(PriestlyAccountDB.autoBuyCandles) == "boolean")
    Repair("candleTarget", type(target) == "number" and target >= 1 and target <= 200
        and target == math.floor(target))

    if PriestlyAccountDB.shadowInstances == nil then
        PriestlyAccountDB.shadowInstances = {}
    end

    -- One-time migration off the TBC line: drop the instances that build knew
    -- about, and the durations it learned, neither of which mean anything here.
    if PriestlyAccountDB.flavor ~= FLAVOR then
        local known = {}
        for _, entry in ipairs(INSTANCE_DB) do known[entry.key] = true end
        for name in pairs(PriestlyAccountDB.shadowInstances) do
            if not known[name] then PriestlyAccountDB.shadowInstances[name] = nil end
        end
        PriestlyAccountDB.learnedDurations = nil
        PriestlyAccountDB.flavor = FLAVOR
    end

    -- Deliberately NOT pruning unknown keys on every load. An entry the current
    -- list does not name is inert - nothing reads shadowInstances except the
    -- visibility rule, which looks up the zone you are standing in - so
    -- pruning buys tidiness and costs real data: install an older build once,
    -- or hand-edit an instance the list is missing, and every choice for those
    -- entries is gone with no way to get it back.

    -- Backfill instances added since this profile was written
    for _, entry in ipairs(INSTANCE_DB) do
        if PriestlyAccountDB.shadowInstances[entry.key] == nil then
            PriestlyAccountDB.shadowInstances[entry.key] = entry.default
        end
    end

    PriestlyAccountDB.shadowBosses = nil  -- migration

    -- Up to v2.1.3 a development copy remembered the last build it announced
    -- as PriestlyAccountDB.seenBuild (#77). There is no build notice any more
    -- (#146), so the key goes, once, as Buffy, Wildly and Magely remove theirs.
    if PriestlyAccountDB.seenBuild ~= nil then
        PriestlyAccountDB.seenBuild = nil
        settings:Changed("seenBuild")
    end
end
-- config-owner: end

-- ─── Learned buff durations ─────────────────────────────────────────────────
--
-- Forever's durations match neither TBC nor Vanilla and are still moving
-- during the beta, so the recipe's values are only seeds: whatever a live aura
-- reports wins. Replacement goes in BOTH directions - pinning "the longest we
-- ever saw" would survive a duration nerf and quietly mis-colour every bar -
-- and the whole table is discarded when the client's Interface changes. Not at
-- every build (#146): builds come twice a week and durations don't move with
-- them, and one that does is fixed by hand. A table from before this, keyed
-- `build`, has no `interface` and is discarded once.

-- config-owner: begin
local function DurationStore()
    if not PriestlyAccountDB then return nil end
    if not g_Interface then g_Interface = ClientInterface() end
    local store = PriestlyAccountDB.learnedDurations
    if not store or store.interface ~= g_Interface then
        store = { interface = g_Interface }
        PriestlyAccountDB.learnedDurations = store
        -- Replaced from inside a getter, so it reports here or not at all.
        settings:Changed("learnedDurations")
    end
    return store
end

function Priestly_LearnDuration(spellName, seconds)
    if not spellName or not seconds or seconds <= 0 then return end
    local store = DurationStore()
    if not store then return end
    -- Almost every call re-learns the value we already have; only write when it
    -- actually changed.
    if store[spellName] == seconds then return end
    store[spellName] = seconds
    -- A write through a local alias, which the source scan cannot see, so it
    -- reports by hand.
    settings:Changed("learnedDurations")
end
-- config-owner: end

function Priestly_GetLearnedDuration(spellName)
    if not spellName then return nil end
    local store = DurationStore()
    return store and store[spellName] or nil
end

-- `/priestly adopt`: use THIS character's pre-70009 settings everywhere.
-- Only reachable for someone who configured this character under a
-- per-character release; for everyone else there is nothing to adopt and it
-- says so rather than pretending.
--
-- Returns how many settings were applied.
function Priestly_AdoptCharacterSettings()
    local applied = AdoptCharacterSettings(true)
    if applied == 0 then return 0 end

    -- The flavor migration may prune what was just copied, so run it before
    -- anything reads the result.
    Priestly_EnsureDefaults()

    -- Report every key, so anything watching settings sees them all - the
    -- list is snapshotted first, because the hook is an extension point and
    -- one that writes a key would otherwise be mutating what we iterate.
    local keys = {}
    for key in pairs(PriestlyAccountDB) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do settings:Changed(key) end

    if Priestly_ApplyAlpha then Priestly_ApplyAlpha() end
    if Priestly_ForceRebuild then Priestly_ForceRebuild() end
    if ns.RefreshOptions then ns.RefreshOptions() end
    return applied
end

function Priestly_TrackPets()
    return PriestlyAccountDB and PriestlyAccountDB.trackPets ~= false
end

function Priestly_IsBuffEnabled(defId)
    if not PriestlyAccountDB then return true end
    -- Shadow Protection has no toggle of its own: its mode decides.
    local key = PRIEST.enabledKeys[defId]
    return key == nil or PriestlyAccountDB[key] ~= false
end

function Priestly_GetFrameAlpha()
    return PriestlyAccountDB and PriestlyAccountDB.frameAlpha or 0.96
end

-- How large the window is drawn. 1.00 is the size Priestly has always been, so
-- an upgrading player sees no change until they move the slider. The library
-- clamps whatever it gets, which is what protects the window from a 0 here.
function Priestly_GetFrameScale()
    return PriestlyAccountDB and PriestlyAccountDB.frameScale or 1.00
end

-- True when the window must not be dragged. Checked in the drag handler
-- rather than by unregistering the drag, which keeps this clear of the secure
-- frame rules and safe to toggle in combat.
function Priestly_FrameLocked()
    return PriestlyAccountDB and PriestlyAccountDB.lockFrame == true
end

-- Whether a row explains what its clicks will cast, on hover.
function Priestly_ShowClickHints()
    return not (PriestlyAccountDB and PriestlyAccountDB.showClickHints == false)
end

-- "auto" | "left" | "right". Auto means "wherever there is room", decided
-- fresh each time the popover opens - see PopoverSide in Priestly.lua.
function Priestly_PopoverSide()
    return (PriestlyAccountDB and PriestlyAccountDB.popoverSide) or "auto"
end

-- Which edge of the window stays put as rows come and go: "down" keeps the top,
-- "up" the bottom (#120).
function Priestly_GrowDirection()
    return PriestlyAccountDB and PriestlyAccountDB.growDirection or "down"
end

function Priestly_ShowSolo()
    return PriestlyAccountDB and PriestlyAccountDB.showSolo == true
end

-- PallyPower's "Buff Duration", its polarity and its default: false, a row's
-- left click casts the group Prayer at will; true, only when somebody needs it
-- (LibGroupBuffs r44).
function Priestly_BuffDuration()
    return PriestlyAccountDB ~= nil and PriestlyAccountDB.buffDuration == true
end

-- When that click may spend a candle at all (LibGroupBuffs r45): nil whenever
-- it would, 0 never, N only when at least N members need it.
function Priestly_GroupMin()
    local mode = PriestlyAccountDB and PriestlyAccountDB.groupMode
    if mode == "never" then return 0 end
    if mode == "min" then return PriestlyAccountDB.groupMinCount end
    return nil
end

-- ─── Has Blizzard fixed it? ─────────────────────────────────────────────────
--
-- The check lives in LibGroupBuffs-1.0's Settings.lua. It keeps a
-- `svLoadCheck` marker in each scope - written every session, never in
-- DEFAULTS - and says so once when one comes back carrying a build OTHER than
-- the one running, which only a patched client can produce. There is no build
-- check any more (#146; LibGroupBuffs r40 retired the library's).

-- PLAYER_LOGIN fires on /reload too and cannot tell the two apart.
-- PLAYER_ENTERING_WORLD can: on 1.60.1.69913 it carries (isInitialLogin,
-- isReloadingUi), checked against the API dump. It also fires on every zone
-- change with both false, which is ignored.
function Priestly_HandleEnteringWorld(isInitialLogin, isReloadingUi)
    settings:HandleEnteringWorld(isInitialLogin, isReloadingUi)
end

-- ─── Zoning ─────────────────────────────────────────────────────────────────
--
-- Registered by Priestly.lua once its login handler has read a Priest: on any
-- other class zoning does nothing, neither a rebuild nor a load-check marker
-- written into the saved tables (#163). The login's own PLAYER_ENTERING_WORLD
-- comes after PLAYER_LOGIN, so it still arrives here.

local detectFrame = CreateFrame("Frame", "PriestlyInstanceDetector")
function ns.RegisterZoneEvents()
    Priestly.RegisterEvents(detectFrame, "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD")
end
detectFrame:SetScript("OnEvent", function(self, event, isInitialLogin, isReloadingUi)
    if event == "PLAYER_ENTERING_WORLD" then
        Priestly_HandleEnteringWorld(isInitialLogin, isReloadingUi)
    end
    -- A rebuild, not a refresh. A refresh never opens a closed window, and
    -- zoning is exactly when a row can APPEAR: with Shadow Protection set
    -- to "by instance", a window that closed itself outdoors for want of
    -- rows has one again the moment you step into a checked instance.
    -- ScheduleRefresh left it shut until some unrelated event happened to
    -- fire. Magely already rebuilds here, for this reason.
    if Priestly_ForceRebuild then Priestly_ForceRebuild() end
end)

-- ─── Test seam ───────────────────────────────────────────────────────────────

Priestly._testConfig = {
    INSTANCE_DB   = INSTANCE_DB,
    DEFAULTS      = DEFAULTS,
    FLAVOR        = FLAVOR,
    DurationStore = DurationStore,
    -- The key that records which character the shared settings came from.
    -- Exported so a test names it once rather than spelling it everywhere.
    SEED_MARKER = SEED_MARKER,
    CHOICE_MARKER = CHOICE_MARKER,
}
