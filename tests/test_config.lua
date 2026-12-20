------------------------------------------------------------
-- test_config.lua - saved variables: defaults, the one-time migration off
-- the TBC line, and the Shadow Protection visibility modes.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_config.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T, TC = H.loadAddon()

-- The engine's visibility rule for the Shadow Protection row: the shared
-- F.ShowRule over Priestly's host (#151).
local shadowDef
for _, d in ipairs(T.DEFS) do if d.id == "shadow" then shadowDef = d end end
local function shows(groups, ord) return T.IsVisible(shadowDef, groups, ord) end

------------------------------------------------------------
-- Defaults on a fresh install
------------------------------------------------------------

WoW.reset()
PriestlyAccountDB = nil
Priestly_EnsureDefaults()

H.check(PriestlyAccountDB ~= nil, "a missing PriestlyAccountDB is created")
H.eq(PriestlyAccountDB.trackFort, true, "Fortitude tracked by default")
H.eq(PriestlyAccountDB.trackSpirit, true, "Spirit tracked by default")
H.eq(PriestlyAccountDB.shadowMode, "detect", "Shadow Protection defaults to detect")
H.eq(PriestlyAccountDB.showSolo, false, "solo display off by default")
H.eq(PriestlyAccountDB.trackPets, true, "pets tracked by default")
H.eq(PriestlyAccountDB.flavor, TC.FLAVOR, "the flavor marker is stamped")

local seeded = 0
for _, entry in ipairs(TC.INSTANCE_DB) do
    if PriestlyAccountDB.shadowInstances[entry.key] ~= nil then seeded = seeded + 1 end
end
H.eq(seeded, #TC.INSTANCE_DB, "every instance gets a saved default")
H.eq(PriestlyAccountDB.shadowInstances["Scholomance"], true, "heavy-shadow instances start checked")
H.eq(PriestlyAccountDB.shadowInstances["Onyxia's Lair"], false, "fire raids do not")
-- The Forever raids, from three logged raid nights (#161): no Shadow damage seen in The
-- Barrow Deeps; Kathris the Haunted and Anara Chillwind in Hyjal Summit.
H.eq(PriestlyAccountDB.shadowInstances["The Barrow Deeps"], false, "The Barrow Deeps starts unchecked")
H.eq(PriestlyAccountDB.shadowInstances["Hyjal Summit"], true, "Hyjal Summit starts checked")
for _, entry in ipairs(TC.INSTANCE_DB) do
    if entry.key == "The Barrow Deeps" then
        H.check(entry.tooltip:find("No Shadow damage", 1, true), "its tooltip says why")
    elseif entry.key == "Hyjal Summit" then
        H.check(entry.tooltip:find("Kathris the Haunted", 1, true)
            and entry.tooltip:find("Anara Chillwind", 1, true), "Hyjal's names its Shadow encounters")
    end
end

-- A new default fills only a choice nobody saved: an account that has The
-- Barrow Deeps ticked keeps it.
PriestlyAccountDB.shadowInstances["The Barrow Deeps"] = true
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.shadowInstances["The Barrow Deeps"], true, "a saved choice is not reset")

------------------------------------------------------------
-- Migration from a TBC-era profile
------------------------------------------------------------

WoW.reset()
PriestlyAccountDB = {
    trackFort   = false,            -- a setting the user changed
    shadowMode  = "always",
    frameAlpha  = 0.5,
    shadowInstances = {
        ["Karazhan"]        = true,     -- TBC content: cannot occur here
        ["Black Temple"]    = true,
        ["Naxxramas"]       = true,     -- Vanilla, but not in Forever either
        ["Scholomance"]     = false,    -- reachable, and the user unchecked it
    },
    learnedDurations = { build = "old", fort = 1800 },
}
Priestly_EnsureDefaults()

H.eq(PriestlyAccountDB.trackFort, false, "the user's own settings survive the migration")
H.eq(PriestlyAccountDB.shadowMode, "always", "...all of them")
H.eq(PriestlyAccountDB.frameAlpha, 0.5, "...including the slider")
-- The window state is NOT here: it belongs to the character, not the
-- account, so it lives in the per-character table (see
-- Priestly_SetWindowVisible). tests/test_visibility.lua covers it.
H.eq(PriestlyAccountDB.visible, nil, "...and the shared table holds no window state")

H.check(PriestlyAccountDB.shadowInstances["Karazhan"] == nil, "TBC instances are dropped")
H.check(PriestlyAccountDB.shadowInstances["Black Temple"] == nil, "all of them")
H.check(PriestlyAccountDB.shadowInstances["Naxxramas"] == nil,
    "and Vanilla raids that Forever does not have")
H.eq(PriestlyAccountDB.shadowInstances["Scholomance"], false,
    "an instance the user unchecked stays unchecked - not reset to the default")
H.eq(PriestlyAccountDB.shadowInstances["Hyjal Summit"], true, "new instances are backfilled")
H.check(PriestlyAccountDB.learnedDurations == nil or PriestlyAccountDB.learnedDurations.fort == nil,
    "durations learned on the TBC client are thrown away")
H.eq(PriestlyAccountDB.flavor, TC.FLAVOR, "the marker means this only happens once")

-- Running it again must not undo the user's choices.
PriestlyAccountDB.shadowInstances["Hyjal Summit"] = false
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.shadowInstances["Hyjal Summit"], false,
    "a second run does not re-apply defaults over user choices")

-- Pruning is deliberately one-time, guarded by the flavor marker. An entry the
-- current list does not name is inert - nothing reads shadowInstances except
-- the zone lookup - so pruning on every load would buy tidiness and cost real
-- data: install an older build once, and every choice it does not list is gone.
PriestlyAccountDB.shadowInstances["Some Future Instance"] = true
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.shadowInstances["Some Future Instance"], true,
    "an unknown entry survives, because a build that does not list it may be an old one")
H.eq(PriestlyAccountDB.flavor, TC.FLAVOR, "and the marker keeps the migration from running again")

------------------------------------------------------------
-- Duration store is per client build
------------------------------------------------------------

WoW.reset()
PriestlyAccountDB = nil
Priestly_EnsureDefaults()

-- Keyed by SPELL name, not by buff: the single and group forms of one buff run
-- for different lengths.
H.check(Priestly_GetLearnedDuration("Power Word: Fortitude") == nil, "nothing learned yet")
Priestly_LearnDuration("Power Word: Fortitude", 3600)
H.eq(Priestly_GetLearnedDuration("Power Word: Fortitude"), 3600, "a learned duration is stored")
Priestly_LearnDuration("Power Word: Fortitude", 1800)
H.eq(Priestly_GetLearnedDuration("Power Word: Fortitude"), 1800,
    "and replaced downward on a nerf")
Priestly_LearnDuration("Power Word: Fortitude", 0)
H.eq(Priestly_GetLearnedDuration("Power Word: Fortitude"), 1800, "a nonsense value is ignored")
Priestly_LearnDuration("Prayer of Fortitude", 3600)
H.eq(Priestly_GetLearnedDuration("Prayer of Fortitude"), 3600,
    "the group form of the same buff is stored separately")
H.eq(Priestly_GetLearnedDuration("Power Word: Fortitude"), 1800,
    "...without overwriting the single form")
Priestly_LearnDuration("Shadow Protection", 600)
H.eq(Priestly_GetLearnedDuration("Shadow Protection"), 600, "as is every other spell")
Priestly_LearnDuration(nil, 600)
H.check(true, "a nil spell name is ignored rather than erroring")

WoW.build = "70000"
Priestly_EnsureDefaults()       -- a build change means a restart means a login
H.eq(Priestly_GetLearnedDuration("Power Word: Fortitude"), 1800,
    "a new build keeps the table (#146)")
local realGetBuildInfo = GetBuildInfo
GetBuildInfo = function()
    local version, build, date = realGetBuildInfo()
    return version, build, date, 16002
end
Priestly_EnsureDefaults()
H.check(Priestly_GetLearnedDuration("Power Word: Fortitude") == nil,
    "a new Interface resets it")
GetBuildInfo = realGetBuildInfo
Priestly_LearnDuration("Power Word: Fortitude", 900)
H.eq(Priestly_GetLearnedDuration("Power Word: Fortitude"), 900, "and starts learning again")

------------------------------------------------------------
-- Shadow Protection visibility modes
------------------------------------------------------------

WoW.reset()
PriestlyAccountDB = nil
Priestly_EnsureDefaults()
H.TeachSpells({ "SHADOW_SINGLE" })
T.RefreshSpellData()

PriestlyAccountDB.shadowMode = "always"
H.check(shows(nil, nil) == true, "'always' needs no group at all")

PriestlyAccountDB.shadowMode = "detect"
WoW.SetUnit("party1", { name = "Sten Thornbeard" })
local groups = { [1] = { { unit = "party1" } } }
H.check(shows(groups, { 1 }) == false, "nobody has it")
WoW.SetAura("party1", "Shadow Protection", 600, 300)
H.check(shows(groups, { 1 }) == true, "somebody has it")
H.check(shows(nil, nil) == false, "'detect' with no roster is false")

-- Detect mode runs from ActiveDefs, immediately before the rows ask about the
-- same members - so on a roster where nobody has it, this used to walk
-- everybody's auras once and the rows walked them again. It reads through the
-- engine now, which means an open aura pass covers both (#6).
WoW.reset()
H.TeachSpells({ "SHADOW_SINGLE" })
T.RefreshSpellData()
PriestlyAccountDB.shadowMode = "detect"
local eng = T.ns.engine
H.check(eng ~= nil and eng == T.engine, "the host reads auras through Priestly's own engine")
local roster, bare = {}, {}
for i = 1, 8 do
    WoW.SetUnit("party" .. i, { name = "Raider" .. i, guid = "P" .. i })
    for a = 1, 12 do WoW.SetAura("party" .. i, "Filler" .. a, 600, 300) end
    bare[#bare + 1] = { unit = "party" .. i }
end
roster[1] = bare
WoW.byNameBlind = true          -- force the walk, which is the path being shared

WoW.auraReads.byIndex = 0
H.check(shows(roster, { 1 }) == false, "nobody in the raid has it")
local alone = WoW.auraReads.byIndex

eng:BeginAuraPass()
WoW.auraReads.byIndex = 0
H.check(shows(roster, { 1 }) == false, "same answer inside a pass")
local first = WoW.auraReads.byIndex
WoW.auraReads.byIndex = 0
for _, m in ipairs(bare) do eng:BuffRem(m.unit, shadowDef) end
local second = WoW.auraReads.byIndex
eng:EndAuraPass()

H.check(alone > 0, "the scan really does walk auras: " .. alone .. " reads")
H.eq(first, alone, "the scan inside a pass costs the same walk, once")
H.eq(second, 0, "and the rows that follow it read nothing at all")

WoW.byNameBlind = false

PriestlyAccountDB.shadowMode = "instance"
WoW.instanceName = "Scholomance"
WoW.instanceMapID = 289
PriestlyAccountDB.shadowInstances["Scholomance"] = true
H.check(shows(nil, nil) == true, "in a checked instance")

WoW.instanceName = "Onyxia's Lair"
WoW.instanceMapID = 249
H.check(shows(nil, nil) == false, "in an unchecked instance")

WoW.instanceName = ""
WoW.instanceType = nil
WoW.instanceMapID = 0
H.check(shows(nil, nil) == false, "out in the world")

-- Eleven returns on 70009, nine on 69913. Nothing here reads past the second,
-- and this says so out loud rather than leaving the stub free to model a
-- client shape that no longer exists.
H.eq(select("#", GetInstanceInfo()), 11, "GetInstanceInfo returns the tuple this client returns")

-- Outdoors the live client hands back the CONTINENT with instanceType "none",
-- not an empty name. Gating on the name alone would be correct only by luck -
-- until somebody adds a zone name that collides.
WoW.instanceName = "Eastern Kingdoms"
WoW.instanceType = "none"
PriestlyAccountDB.shadowInstances["Eastern Kingdoms"] = true   -- worst case
H.check(shows(nil, nil) == false,
    "a continent name with instanceType 'none' is not an instance")

WoW.instanceName = "Scholomance"
WoW.instanceType = "party"
WoW.instanceMapID = 289
PriestlyAccountDB.shadowInstances["Scholomance"] = true
H.check(shows(nil, nil) == true, "...but a real instance still counts")
WoW.instanceType = nil

------------------------------------------------------------
-- Matched on the client's instance ID, not on its NAME
--
-- The name is localized: a French client returns French instance names, so
-- name matching was broken for everyone not playing in English. Five of the
-- list's names also differ from the client's own. The ID is identical in every
-- locale, and every entry has one (Family/Instances.lua, #151).
------------------------------------------------------------

-- A client that answers in another language, with the ID we know.
WoW.instanceName = "Ruines de Lordaeron"
WoW.instanceType = "party"
WoW.instanceMapID = 2999
PriestlyAccountDB.shadowInstances["Ruins of Lordaeron"] = true
H.check(shows(nil, nil) == true,
    "a localized instance name still matches, because the ID does")

-- And the setting is still keyed on OUR name, so a player's choices survive.
PriestlyAccountDB.shadowInstances["Ruins of Lordaeron"] = false
H.check(shows(nil, nil) == false,
    "and the saved choice is read under the entry's own name, not the client's")

-- An ID we do not know is not matched by its name: the entry has an ID, so
-- this is another instance with a familiar name.
PriestlyAccountDB.shadowInstances["Scholomance"] = true
WoW.instanceName = "Scholomance"
WoW.instanceMapID = 4242            -- nothing in the list claims this
H.check(shows(nil, nil) == false, "a familiar name with an unknown ID is not a match")

-- The ID WINS over the name. A client that reuses a name we know for a
-- different instance must not be taken at its word.
WoW.instanceName = "Scholomance"
WoW.instanceMapID = 2999
PriestlyAccountDB.shadowInstances["Scholomance"] = true
PriestlyAccountDB.shadowInstances["Ruins of Lordaeron"] = false
H.check(shows(nil, nil) == false,
    "the ID decides which entry it is, and the name does not overrule it")

WoW.instanceMapID = 0
WoW.instanceType = nil

------------------------------------------------------------
-- An instance the list does not know must say so
--
-- The keys are exact instance names, most of which cannot be verified until
-- the level cap rises, and a wrong key fails silently - the mode never fires
-- and nothing explains why. Announcing it turns an invisible bug into a bug
-- report from the only people who can measure it.
------------------------------------------------------------

WoW.reset()
PriestlyAccountDB = nil
Priestly_EnsureDefaults()

PriestlyAccountDB.shadowMode = "instance"
WoW.instanceName = "Scholomance"
WoW.instanceType = "party"
WoW.instanceMapID = 289
local before = #WoW.messages
shows(nil, nil)
H.eq(#WoW.messages, before, "a known instance says nothing")

WoW.instanceName = "Some Unlisted Dungeon"
WoW.instanceMapID = 0
shows(nil, nil)
H.check(#WoW.messages > before, "an instance the list does not know is reported")
H.check(WoW.messages[#WoW.messages]:find("Some Unlisted Dungeon", 1, true) ~= nil,
    "and the message names it, so it can be reported and added")
-- And carries the ID, which is the half worth reporting: it is the same in
-- every language, so pasting it fixes the entry for everybody. The name alone
-- only ever fixes English clients.
-- A name of its own: the once-per-session latch is keyed on the name, and a
-- later section uses "Another Unlisted Dungeon" to prove the warning still
-- arrives when the mode is switched on.
WoW.instanceName = "An Unlisted Dungeon With An Id"
WoW.instanceMapID = 5150
shows(nil, nil)
H.check(WoW.messages[#WoW.messages]:find("5150", 1, true) ~= nil,
    "with the instance ID: " .. WoW.messages[#WoW.messages])
WoW.instanceMapID = 0

-- Once per session, not once per zone-in.
before = #WoW.messages
shows(nil, nil)
H.eq(#WoW.messages, before, "and it does not repeat itself every time you zone in")

-- Out in the world there is no instance to complain about.
WoW.instanceName = "Eastern Kingdoms"
WoW.instanceType = "none"
before = #WoW.messages
shows(nil, nil)
H.eq(#WoW.messages, before, "standing outdoors is not an unknown instance")

-- Battlegrounds and arenas report an instanceType, but their names have no
-- business in a shadow-damage list, so asking for them would be asking for the
-- wrong thing.
for _, kind in ipairs({ "pvp", "arena" }) do
    WoW.instanceName = "Some " .. kind .. " Place"
    WoW.instanceType = kind
    before = #WoW.messages
    shows(nil, nil)
    H.eq(#WoW.messages, before, "a " .. kind .. " instance is not reported as missing")
end

-- And somebody who has not chosen "by instance" is not warned about a feature
-- they are not using - nor quietly marked as already told, which would stop the
-- warning ever appearing once they did turn it on.
for _, mode in ipairs({ "detect", "always" }) do
    PriestlyAccountDB.shadowMode = mode
    WoW.instanceName = "Another Unlisted Dungeon"
    WoW.instanceType = "party"
    before = #WoW.messages
    shows(nil, nil)
    H.eq(#WoW.messages, before, "'" .. mode .. "' mode does not warn about the instance list")
end

PriestlyAccountDB.shadowMode = "instance"
shows(nil, nil)
H.check(#WoW.messages > before,
    "and the warning still arrives the first time the mode is actually on")

WoW.instanceType = nil

------------------------------------------------------------
-- Buff toggles
------------------------------------------------------------

PriestlyAccountDB.trackFort = true
PriestlyAccountDB.trackSpirit = false
H.check(Priestly_IsBuffEnabled("fort") == true, "Fortitude enabled")
H.check(Priestly_IsBuffEnabled("spirit") == false, "Spirit disabled")
H.check(Priestly_IsBuffEnabled("shadow") == true,
    "Shadow has no toggle of its own - the mode controls it")

------------------------------------------------------------
-- Popover side
------------------------------------------------------------

PriestlyAccountDB = nil
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.popoverSide, "auto", "auto is the default - it needs no explanation")
H.eq(Priestly_PopoverSide(), "auto", "and the helper agrees")

PriestlyAccountDB.popoverSide = "right"
H.eq(Priestly_PopoverSide(), "right", "an explicit side is reported back")

-- A saved variable from before this setting existed must not break, and must
-- pick up the default rather than a nil that reads as "no preference".
PriestlyAccountDB.popoverSide = nil
H.eq(Priestly_PopoverSide(), "auto", "an older PriestlyAccountDB falls back to auto")
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.popoverSide, "auto", "and EnsureDefaults backfills the key")

------------------------------------------------------------
-- Frame lock
-- Click hints
------------------------------------------------------------

PriestlyAccountDB = nil
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.lockFrame, false, "unlocked by default - the window has always been draggable")
H.eq(Priestly_FrameLocked(), false, "and the helper agrees")

PriestlyAccountDB.lockFrame = true
H.eq(Priestly_FrameLocked(), true, "locking is reported")

-- A PriestlyAccountDB from before this setting existed must read as unlocked, not as
-- a locked window somebody cannot move and has no reason to look for a
-- setting about.
PriestlyAccountDB.lockFrame = nil
H.eq(Priestly_FrameLocked(), false, "an older PriestlyAccountDB is unlocked")
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.lockFrame, false, "and EnsureDefaults backfills it")
H.eq(PriestlyAccountDB.showClickHints, true, "hints are on by default - they exist to be discovered")
H.eq(Priestly_ShowClickHints(), true, "and the helper agrees")

PriestlyAccountDB.showClickHints = false
H.eq(Priestly_ShowClickHints(), false, "turning them off is respected")

-- Only an explicit false turns them off. A PriestlyAccountDB from before this setting
-- existed has no key, and must not read as "the user turned these off".
PriestlyAccountDB.showClickHints = nil
H.eq(Priestly_ShowClickHints(), true, "an older PriestlyAccountDB still gets hints")

------------------------------------------------------------
-- What a left click in a group may cast (#162)
------------------------------------------------------------

H.eq(Priestly_BuffDuration(), false, "by default a left click casts the Prayer at will")
H.eq(Priestly_GroupMin(), nil, "whoever needs it")
PriestlyAccountDB.buffDuration = true
H.eq(Priestly_BuffDuration(), true, "skipping needless recasts is reported")
for _, case in ipairs({ { "never", 0 }, { "min", 5 }, { "always", nil } }) do
    PriestlyAccountDB.groupMode, PriestlyAccountDB.groupMinCount = case[1], 5
    H.eq(Priestly_GroupMin(), case[2], "the minimum for " .. case[1])
end

-- An account from before the settings gets the defaults, and the rest is kept.
PriestlyAccountDB = { trackFort = false, flavor = TC.FLAVOR }
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.buffDuration, false, "an older account is backfilled")
H.eq(PriestlyAccountDB.groupMode, "always", "with every key")
H.eq(PriestlyAccountDB.groupMinCount, 3, "and the count")
H.eq(PriestlyAccountDB.autoBuyCandles, false, "buying candles off")
H.eq(PriestlyAccountDB.candleTarget, 80, "and its target")
H.eq(PriestlyAccountDB.shadowInBG, false, "Shadow Protection in battlegrounds off")
H.eq(PriestlyAccountDB.growDirection, "down", "and the window growing down")
H.eq(PriestlyAccountDB.trackFort, false, "and keeps what it had")

-- A value no page can write goes back to its default, through the one hook
-- every change is reported to. A good one is left alone, and not reported.
local function login(key, value)
    PriestlyAccountDB[key] = value
    local old, reported = Priestly_OnConfigChanged, {}
    Priestly_OnConfigChanged = function(k) reported[#reported + 1] = k end
    Priestly_EnsureDefaults()
    Priestly_OnConfigChanged = old
    return PriestlyAccountDB[key], table.concat(reported, ",")
end
for _, case in ipairs({
    { "buffDuration", "yes" }, { "buffDuration", 1 }, { "groupMode", "sometimes" }, { "groupMode", true },
    { "groupMinCount", 0 }, { "groupMinCount", 41 }, { "groupMinCount", 2.5 }, { "groupMinCount", "3" },
    { "groupMinCount", 0 / 0 }, { "autoBuyCandles", 1 }, { "autoBuyCandles", "true" }, { "candleTarget", 0 },
    { "candleTarget", 201 }, { "candleTarget", 79.5 }, { "candleTarget", "80" }, { "candleTarget", 0 / 0 }, { "shadowMode", "sometimes" }, { "shadowMode", false },
    { "shadowInBG", 1 }, { "shadowInBG", "true" }, { "growDirection", "sideways" }, { "growDirection", true },
}) do
    local value, reported = login(case[1], case[2])
    H.eq(value, TC.DEFAULTS[case[1]], case[1] .. " = " .. tostring(case[2]) .. " is repaired")
    H.eq(reported, case[1], "and reported")
end
for _, case in ipairs({
    { "buffDuration", true }, { "groupMode", "never" }, { "groupMode", "min" }, { "groupMinCount", 1 },
    { "groupMinCount", 40 }, { "autoBuyCandles", true }, { "candleTarget", 1 }, { "candleTarget", 200 }, { "shadowMode", "always" }, { "shadowMode", "instance" },
    { "shadowInBG", true }, { "growDirection", "up" },
}) do
    local value, reported = login(case[1], case[2])
    H.eq(value, case[2], case[1] .. " = " .. tostring(case[2]) .. " is kept")
    H.eq(reported, "", "and nothing is reported")
end

-- A character's old table can't bring the settings newer than it (a TBC build saved
-- some of these names): they don't make it look configured, and aren't copied.
local NEWER = { shadowInBG = true, growDirection = "up", autoBuyCandles = true, candleTarget = 5,
    buffDuration = true, groupMode = "never", groupMinCount = 9 }
local function old(extra)
    local t = { flavor = TC.FLAVOR }
    for key, value in pairs(NEWER) do t[key] = value end
    for key, value in pairs(extra or {}) do t[key] = value end
    return t
end
PriestlyAccountDB, PriestlyDB = nil, old()
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB[TC.SEED_MARKER], nil, "those alone don't seed the shared settings")
H.eq(Priestly_AdoptCharacterSettings(), 0, "nor give /priestly adopt anything to take")
PriestlyAccountDB, PriestlyDB = nil, old({ frameAlpha = 0.5 })
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.frameAlpha, 0.5, "a real setting still seeds them")
for key in pairs(NEWER) do H.eq(PriestlyAccountDB[key], TC.DEFAULTS[key], "without the old " .. key) end
PriestlyAccountDB.shadowInBG, PriestlyAccountDB.growDirection = true, "up"
PriestlyDB = { frameAlpha = 0.4, flavor = TC.FLAVOR }
H.check(Priestly_AdoptCharacterSettings() > 0, "adopting a character without them")
H.eq(tostring(PriestlyAccountDB.shadowInBG) .. PriestlyAccountDB.growDirection, "trueup", "leaves the shared ones alone")

H.done("test_config")
