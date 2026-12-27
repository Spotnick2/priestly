------------------------------------------------------------
-- test_family.lua - Buffy's Priest recipe in Priestly (#151, Buffy
-- docs/FAMILY.md): how it is wired, what stays Priestly's, parity with the
-- code before it, and the differences taken on purpose.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_family.lua
--
-- That Family/ is exactly Buffy's at family.pin is tests/verify_family.sh's
-- job (CI runs it; it fetches Buffy). This file checks the adapter.
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T, TC = H.loadAddon()

local ns = T.ns
local PRIEST, host = ns.priest, ns.host

local shadowDef
for _, d in ipairs(T.DEFS) do if d.id == "shadow" then shadowDef = d end end
local function shows(groups, ord) return T.IsVisible(shadowDef, groups, ord) end

local function settle()
    WoW.flushTimers()
    WoW.flushTimers()   -- a deferred UpdateUI can queue another
end
local function saidSince(before) return table.concat(WoW.messages, " | ", before + 1, #WoW.messages) end

------------------------------------------------------------
-- The recipe is built once, for Priestly, in its private table
------------------------------------------------------------

H.check(type(PRIEST) == "table", "PriestlyFamily.lua built the Priest recipe")
H.check(T.DEFS == PRIEST.defs, "Priestly's engine runs the recipe's definitions, not a copy")
H.check(TC.INSTANCE_DB == PRIEST.instances, "and the options list its instances, not a copy")
local ids = {}
for _, d in ipairs(T.DEFS) do ids[#ids + 1] = d.id end
H.eq(table.concat(ids, ","), "fort,spirit,shadow", "Fortitude, Spirit, Shadow Protection")
for _, name in ipairs({ "family", "recipes", "PRIEST", "F", "host" }) do
    H.eq(rawget(_G, name), nil, "no global '" .. name .. "' from Family/")
end

-- A second copy of the files in another addon's table, as Buffy's is when both
-- are loaded: nothing it does reaches Priestly's.
do
    local other = {}
    for _, file in ipairs(H.tocFiles()) do
        if file:find("^Family/") then assert(loadfile(file))("Buffy", other) end
    end
    local theirs = other.family.recipes.PRIEST({
        Get = function() return nil end, IsBuffEnabled = function() return true end, API = Priestly.API,
    })
    H.check(other.family ~= ns.family and theirs.defs ~= T.DEFS and theirs.instances ~= TC.INSTANCE_DB,
        "another addon's copy has its own definitions and instances")
    theirs.defs[1].names, theirs.instances[1].default = { "Not ours" }, "changed"
    WoW.reset()
    H.TeachSpells({ "FORT_SINGLE" })
    T.RefreshSpellData()
    H.eq(T.DEFS[1].names[1] ~= "Not ours", true, "and what it writes there is not seen here")
    H.eq(TC.INSTANCE_DB[1].default, false, "nor in the instance list")
    H.check(ns.family.recipes.PRIEST ~= other.family.recipes.PRIEST, "the factories are apart too")
end

------------------------------------------------------------
-- The host: only the settings Priestly offers, read live
------------------------------------------------------------

WoW.reset()
PriestlyAccountDB, PriestlyDB = nil, nil
H.eq(host.Get("shadowMode"), nil, "before the saved table exists, nothing")
PriestlyAccountDB = "corrupt"
H.eq(host.Get("shadowMode"), nil, "nor from one that isn't a table")
PriestlyAccountDB = nil
Priestly_EnsureDefaults()
Priestly_SetConfig("shadowMode", "always")
H.eq(host.Get("shadowMode"), "always", "a change through Priestly's write path is what the recipe reads next")

-- The list is DEFAULTS plus the instance list, no more and no less: a key
-- missing from it would make the recipe ignore a setting the player sees.
for key in pairs(TC.DEFAULTS) do H.check(ns.supported[key], "the recipe may read " .. key) end
H.check(ns.supported.shadowInstances, "and the instance list")
for key in pairs(ns.supported) do
    H.check(TC.DEFAULTS[key] ~= nil or key == "shadowInstances", key .. " is a setting Priestly stores")
end

-- Every other key of the recipe's reads as nil even when a saved table holds
-- it: Priestly has no control that would change it back.
local extras = 0
for key, value in pairs(PRIEST.defaults) do
    if TC.DEFAULTS[key] == nil then
        extras = extras + 1
        PriestlyAccountDB[key] = value == false and true or value
        H.eq(host.Get(key), nil, "a leftover " .. key .. " is not read")
        PriestlyAccountDB[key] = nil
    end
end
H.check(extras >= 1 and PRIEST.defaults.showReagents ~= nil,
    "the recipe has Buffy's settings beside Priestly's: " .. extras)
for _, key in ipairs({ "pos", "learnedDurations", "seededFrom", "playerChose", "flavor" }) do
    PriestlyAccountDB[key] = PriestlyAccountDB[key] or "x"
    H.eq(host.Get(key), nil, "nor is Priestly's own bookkeeping: " .. key)
end

------------------------------------------------------------
-- Shadow Protection in battlegrounds (#119)
------------------------------------------------------------

WoW.reset()
PriestlyAccountDB, PriestlyDB = nil, nil
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.shadowInBG, false, "off by default")
H.TeachSpells({ "FORT_SINGLE", "SHADOW_SINGLE" })
T.RefreshSpellData()
local function at(name, kind, id) WoW.instanceName, WoW.instanceType, WoW.instanceMapID = name, kind, id end
local PLACES = {
    { "Warsong Gulch", "pvp", 489, true }, { "Nagrand Arena", "arena", 559, false },
    { "Scholomance", "party", 289, false }, { "Onyxia's Lair", "raid", 249, false },
    { "Eastern Kingdoms", "none", 0, false },
}
PriestlyAccountDB.shadowInstances.Scholomance = false
for _, m in ipairs({ "detect", "instance", "always" }) do
    Priestly_SetConfig("shadowMode", m)
    for _, place in ipairs(PLACES) do
        at(place[1], place[2], place[3])
        Priestly_SetConfig("shadowInBG", false)
        H.eq(shows({}, {}), m == "always", m .. ", off: " .. place[1] .. " is as before")
        Priestly_SetConfig("shadowInBG", true)
        H.eq(shows({}, {}), m == "always" or place[4], m .. ", on: " .. place[1])
    end
end

-- The window itself, entering and leaving one: nobody has the buff, in detect mode.
do
    Priestly_SetConfig("shadowMode", "detect")
    at("Eastern Kingdoms", "none", 0)
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
    WoW.groupMembers = 2
    WoW.dispatch("PLAYER_LOGIN")
    settle()
    local function rows()
        local ids = {}
        for _, r in ipairs(T.rows()) do if r._active then ids[#ids + 1] = r._def.id end end
        return table.concat(ids, ",")
    end
    H.eq(rows(), "fort", "outside: Fortitude alone")
    at("Warsong Gulch", "pvp", 489)
    WoW.dispatch("PLAYER_ENTERING_WORLD", false, false)
    settle()
    H.eq(rows(), "fort,shadow", "entering the battleground brings the row")
    WoW.inCombat = true
    at("Eastern Kingdoms", "none", 0)
    WoW.dispatch("ZONE_CHANGED_NEW_AREA")
    settle()
    H.eq(rows(), "fort,shadow", "leaving in combat, the secure rows stay as they are")
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    settle()
    H.eq(rows(), "fort", "and the row goes when the fight ends")
    -- A window with no other row: the battleground opens it, leaving closes it.
    Priestly_SetConfig("trackFort", false)
    Priestly_ForceRebuild()
    settle()
    H.eq(T.ui:IsVisible(), false, "with nothing to show, the window closes itself")
    at("Warsong Gulch", "pvp", 489)
    WoW.dispatch("PLAYER_ENTERING_WORLD", false, false)
    settle()
    H.eq(T.ui:IsVisible() and rows(), "shadow", "the battleground brings it back")
    at("Eastern Kingdoms", "none", 0)
    WoW.dispatch("PLAYER_ENTERING_WORLD", false, false)
    settle()
    H.eq(T.ui:IsVisible(), false, "and it closes again outside")
    H.eq(#WoW.combatWrites + #WoW.blockedCalls, 0, "without a protected action")
end
-- A priest who doesn't know the spell gets no row there either.
shadowDef.hasSingle, shadowDef.hasGroup = false, false
at("Warsong Gulch", "pvp", 489)
H.eq(#T.engine:ActiveDefs({ { { unit = "player", name = "Karuzo Elegia", class = "PRIEST" } } }, { 1 }), 0,
    "a priest without the spell gets no row in a battleground")
WoW.inCombat = false
T.CloseUI(false)

------------------------------------------------------------
-- What stays Priestly's: its defaults, and only the keys it stores
--
-- The values the two share are equal. A re-export that changes one fails
-- here, so changing a Priestly default is a decision, not a side effect: it
-- also moves what LooksConfigured takes for a player's choice.
------------------------------------------------------------

-- The window's own three (#162), which the recipe doesn't hold: their defaults
-- are Buffy's, set in its host.
local WINDOW = { buffDuration = false, groupMode = "always", groupMinCount = 3 }
local shared = 0
for key, value in pairs(TC.DEFAULTS) do if WINDOW[key] ~= nil then
    H.eq(PRIEST.defaults[key], nil, "the recipe has no " .. key .. ": drop it from this list if it gains one")
    H.eq(value, WINDOW[key], "and Priestly's default for it is Buffy's")
else
    H.eq(value, PRIEST.defaults[key], "the recipe has Priestly's default for " .. key)
    shared = shared + 1
end end
H.eq(shared, 14, "and fourteen settings come from the recipe")
WoW.reset()
PriestlyAccountDB, PriestlyDB = nil, nil
Priestly_EnsureDefaults()
for key in pairs(PRIEST.defaults) do
    if TC.DEFAULTS[key] == nil then H.eq(PriestlyAccountDB[key], nil, "a new account is not seeded with " .. key) end
end

-- Each saved instance key is the registry's, with a map ID: what makes
-- adopting it need no migration.
H.eq(#TC.INSTANCE_DB, 31, "the 31 instances")
for _, entry in ipairs(TC.INSTANCE_DB) do
    H.check(type(entry.mapID) == "number", entry.key .. " has a map ID")
end

------------------------------------------------------------
-- Parity with the code before #151, from existing saved data
--
-- tests/family_parity.lua runs one session over six saved files (a v2.2.0
-- account, every setting changed, a per-character profile that seeds the
-- account, a second character that adopts, a TBC profile, a first login; a
-- leftover shadowInBG was a seventh until #119 offered it): what login writes and says, every read the
-- window makes, the rows in four places, a few writes, a duration learned, and
-- the three saved tables left behind. tests/family_parity_431d444.txt is what
-- that session gave on 431d444, Priestly before #151. The same text now means:
--   * existing saved data reads exactly as it did, and
--   * the code writes back exactly what the old code wrote, so reverting #151
--     (the rollback) reads the same data it would have written itself.
-- A re-export that changes what a Priestly player sees fails here. Check the
-- difference, and only then record the new text, saying why in the PR. Recorded again
-- once, for #180: detect mode reads through the engine's BuffRem, which learns the real
-- duration of a Shadow Protection it sees, so two sessions also save its 600 seconds.
------------------------------------------------------------

local expected = H.readFile("tests/family_parity_431d444.txt") or ""
H.check(#expected > 0, "the record from 431d444 is there")
local actual = dofile("tests/family_parity.lua")(T, TC, H)
if actual == expected then
    H.check(true, "the session gives exactly what it gave before #151")
else
    -- Name the first line that differs, so a failure says where.
    local a, e, n = {}, {}, 0
    for l in actual:gmatch("([^\n]*)\n") do a[#a + 1] = l end
    for l in expected:gmatch("([^\n]*)\n") do e[#e + 1] = l end
    for i = 1, math.max(#a, #e) do
        if a[i] ~= e[i] then n = i break end
    end
    H.check(false, "the session differs from 431d444's at line " .. n .. ": got "
        .. tostring(a[n]) .. ", expected " .. tostring(e[n]))
end
for _, name in ipairs({ "v2.2.0 account", "changed settings", "per-character profile",
    "second character, adopting", "TBC profile", "first login", "instance list" })
do
    H.check(expected:find("== " .. name .. "\n", 1, true) ~= nil, "the record covers: " .. name)
end

------------------------------------------------------------
-- The differences taken on purpose (FAMILY.md, "What Priestly takes on")
------------------------------------------------------------

-- An instance is matched by its map ID. These five are the ones whose names in
-- the list differ from the client's own, so "by instance" never found them.
WoW.reset()
PriestlyAccountDB, PriestlyDB = nil, nil
Priestly_EnsureDefaults()
PriestlyAccountDB.shadowMode = "instance"
for _, place in ipairs({
    { "The Deadmines", "Deadmines", 36 }, { "The Stockade", "Stormwind Stockade", 34 },
    { "The Temple of Atal'Hakkar", "Sunken Temple", 109 },
    { "Krol'Dok Stronghold", "Krol'dok Stronghold", 3039 },
    { "Shaper's Terrace", "The Shaper's Terrace", 3001 },
}) do
    PriestlyAccountDB.shadowInstances[place[1]] = true
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = place[2], "party", place[3]
    H.eq(shows(), true, "the client's \"" .. place[2] .. "\" is the list's " .. place[1])
end

-- An invalid saved mode reads as detect. It used to hide the row for good.
WoW.reset()
H.TeachSpells({ "SHADOW_SINGLE" })
T.RefreshSpellData()
PriestlyAccountDB.shadowMode = "sometimes"
WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1" })
local groups = { { { unit = "party1" } } }
H.eq(shows(groups, { 1 }), false, "an invalid mode: no row while nobody has it")
WoW.SetAura("party1", "Shadow Protection", 600, 300)
H.eq(shows(groups, { 1 }), true, "and a row once somebody does, as in detect")
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.shadowMode, "detect", "and login saves detect, so the options page shows the mode in use")

-- The footer's wording, and the Prayer's own duration, which r42 ignored.
WoW.Know(H.SPELL.SHADOW_GROUP, H.NAME.SHADOW_GROUP, "Rank 1")
H.eq(T.FooterItems()[1].usedBy, "group Prayers", "the footer says \"Used by group Prayers\"")
H.eq(shadowDef.grpDuration, 1200, "Prayer of Shadow Protection lasts twice its single")

-- The rank is read even with Fortitude untracked: no candle for it, no warning,
-- and /priestly help can still say what the client said.
WoW.reset()
PriestlyAccountDB = nil
Priestly_EnsureDefaults()
Priestly_SetConfig("trackFort", false)
H.TeachSpells({ "FORT_SINGLE" })
WoW.Know(H.SPELL.FORT_GROUP, H.NAME.FORT_GROUP, "Rang zwei")
T.RefreshSpellData()
H.eq(#T.CandleItems(), 0, "an untracked Fortitude asks for no candle")
H.check(T.engine:SpellReport().ranks ~= nil, "and its unreadable rank is on record after a refresh")

------------------------------------------------------------
-- An unknown instance is said once, in Priestly's words, from a real zone-in
--
-- The rule reports while the window looks for rows, so this goes through the
-- events rather than calling it.
------------------------------------------------------------

WoW.reset()
WoW.inCombat = false
T.CloseUI(false)
PriestlyAccountDB, PriestlyDB = nil, nil
Priestly_EnsureDefaults()
Priestly_SetConfig("shadowMode", "instance")
H.TeachSpells({ "FORT_SINGLE", "SHADOW_SINGLE" })
WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
WoW.groupMembers = 2
WoW.dispatch("PLAYER_LOGIN")
settle()
local before = #WoW.messages
WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "The Family Vault", "party", 7777
WoW.dispatch("ZONE_CHANGED_NEW_AREA")
settle()
H.eq(#WoW.messages, before + 1, "zoning into an unlisted dungeon says one thing: " .. saidSince(before))
local said = saidSince(before)
H.check(said:find("[Priestly]", 1, true) and said:find("The Family Vault", 1, true) and said:find("7777", 1, true),
    "in Priestly's name, with the instance's and its id: " .. said)
T.UpdateUI()
WoW.dispatch("ZONE_CHANGED_NEW_AREA")
settle()
H.eq(#WoW.messages, before + 1, "and not again")

------------------------------------------------------------
-- Without its recipe Priestly does not start, and says so once
--
-- Only a broken package gets here (a Family/ file missing, or from another
-- revision). One line in chat, then the config and the addon stop at their
-- first lines, as they do for a missing library: no frames, no half an addon,
-- and above all no saved data touched.
------------------------------------------------------------

local realCreateFrame = CreateFrame
-- Load Priestly's files after the bridge, in the TOC's order, without `skip`.
-- `prepare(ns, file)` may damage the private table after each file.
local function partial(name, skip, names, prepare)
    local other, frames, errors = {}, 0, {}
    local count = #WoW.messages
    local account = PriestlyAccountDB
    PriestlyAccountDB = { untouched = true }
    CreateFrame = function(...) frames = frames + 1 return realCreateFrame(...) end
    for _, file in ipairs(H.tocFiles()) do
        if file ~= "PriestlyCompat.lua" and file ~= skip then
            local ok, why = pcall(function() assert(loadfile(file))("Priestly", other) end)
            if not ok then errors[#errors + 1] = file .. ": " .. tostring(why) end
            if prepare then prepare(other, file) end
        end
    end
    CreateFrame = realCreateFrame
    H.eq(#errors, 0, name .. ": no Lua error from any file: " .. table.concat(errors, "; "))
    H.eq(other.priest, nil, name .. ": no recipe was built")
    H.eq(frames, 0, name .. ": no frames")
    H.eq(#WoW.messages, count + 1, name .. ": one line in chat")
    local line = tostring(WoW.messages[#WoW.messages])
    H.check(line:find("cannot start", 1, true) and line:find(names, 1, true),
        name .. ": saying Priestly cannot start, and what is missing: " .. line)
    local keys = 0
    for _ in pairs(PriestlyAccountDB) do keys = keys + 1 end
    H.check(keys == 1 and PriestlyAccountDB.untouched, name .. ": the saved settings are untouched")
    PriestlyAccountDB = account
end

partial("no Family.lua", "Family/Family.lua", "Family/Family.lua")
partial("no Instances.lua", "Family/Instances.lua", "Family/Instances.lua")
partial("no Priest.lua", "Family/Priest.lua", "Family/Priest.lua")
for _, part in ipairs({ "Settings", "ClassSheet", "InstancePicker" }) do
    partial("no " .. part .. ".lua", "Family/" .. part .. ".lua", "Family/" .. part .. ".lua")
end
partial("another recipe interface", nil, "recipe interface 1", function(other, file)
    if file == "Family/Family.lua" then other.family.API = 2 end
end)
partial("an older Family.lua without the planner", nil, "restock planner", function(other, file)
    if file == "Family/Family.lua" then other.family.PlanRestock = nil end
end)
partial("an older Family.lua without the reagent rule", nil, "reagent rule", function(other, file)
    if file == "Family/Family.lua" then other.family.ReagentFree = nil end
end)
partial("an older Family.lua without the rules", nil, "visibility rules", function(other, file)
    if file == "Family/Family.lua" then other.family.ShowRule = nil end
end)
partial("an older Family.lua without the aura routing", nil, "visibility rules", function(other, file)
    if file == "Family/Family.lua" then other.family.AuraAction = nil end
end)

partial("an older Family.lua without the cast routing", nil, "visibility rules", function(other, file)
    if file == "Family/Family.lua" then other.family.CastAction = nil end
end)

H.done("test_family")
