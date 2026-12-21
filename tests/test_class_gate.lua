------------------------------------------------------------
-- test_class_gate.lua - Priestly does nothing on a character that isn't a
-- Priest, and nothing before login (#163).
--
-- One player's characters in turn, as the client runs them: a Warrior on a new
-- account, the same Warrior beside a Priest's saved settings and with an old
-- table of its own, then the Priest.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_class_gate.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")

PriestlyAccountDB, PriestlyDB, PriestlySVCheck = nil, nil, nil
local T = H.loadAddon()

-- The events registered on any frame now, sorted: the client calls Priestly for
-- these and no others.
local function registered()
    local names, list = {}, {}
    for _, set in pairs(WoW.events) do
        for name, on in pairs(set) do if on then names[name] = true end end
    end
    for name in pairs(names) do list[#list + 1] = name end
    table.sort(list)
    return table.concat(list, " ")
end
H.eq(registered(), "PLAYER_LOGIN", "loading registers the login event and nothing else")

-- Every call to these, by name. On another class there must be none.
local calls = {}
local function watch(object, label, names)
    for _, name in ipairs(names) do
        local real = object[name]
        assert(type(real) == "function", "no " .. label .. name)
        object[name] = function(...)
            calls[#calls + 1] = label .. name
            return real(...)
        end
    end
end
watch(T.ui, "ui:", { "Init", "Open", "Update", "Close", "ScheduleRefresh", "RefreshFooter",
    "ApplyAppearance", "OnCombatEnd", "RefusalEvent" })
watch(T.ns.vis, "vis:", { "Login", "ReadyCheck", "GroupJoined", "RosterChanged", "ContentChanged" })
watch(T.engine, "engine:", { "PruneCache", "AuraEventIsRelevant", "RefreshSpells" })
watch(T.ns, "ns.", { "RestockReagents", "ReportRestock" })

-- Every event Priestly registers, in the order a session brings them.
local EVENTS = {
    { "PLAYER_ENTERING_WORLD", true, false },
    { "SPELLS_CHANGED" },
    { "PLAYER_TALENT_UPDATE" },
    { "ACTIVE_TALENT_GROUP_CHANGED" },
    { "GROUP_JOINED" },
    { "GROUP_ROSTER_UPDATE" },
    { "RAID_ROSTER_UPDATE" },
    { "UNIT_PET", "party1" },
    { "UNIT_AURA", "player", { isFullUpdate = true } },
    { "READY_CHECK" },
    { "BAG_UPDATE", 0 },
    { "MERCHANT_SHOW" },
    { "BAG_UPDATE_DELAYED" },
    { "PLAYER_REGEN_DISABLED" },
    { "PLAYER_REGEN_ENABLED" },
    { "ZONE_CHANGED_NEW_AREA" },
    { "UNIT_SPELLCAST_SENT", "player", "Friend", "Cast-1", H.SPELL.FORT_SINGLE },
    { "UNIT_SPELLCAST_FAILED", "player", "Cast-1", H.SPELL.FORT_SINGLE },
    { "UNIT_SPELLCAST_FAILED_QUIET", "player", "Cast-1", H.SPELL.FORT_SINGLE },
    { "UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", H.SPELL.FORT_SINGLE },
    { "UI_ERROR_MESSAGE", 57, "A more powerful spell is already active" },
    { "PLAYER_ENTERING_WORLD", false, false },
}
local function session()
    for _, event in ipairs(EVENTS) do WoW.dispatch(unpack(event)) end
    WoW.flushTimers()
    WoW.flushTimers()
end

-- The list above is every event Priestly registers, read from the frames, so a
-- new event can't skip the gate unnoticed.
local wanted = {}
do
    local covered = { PLAYER_LOGIN = true }
    for _, event in ipairs(EVENTS) do covered[event[1]] = true end
    local missing = {}
    for _, file in ipairs({ "Priestly.lua", "PriestlyConfig.lua", "PriestlyOptions.lua", "PriestlyRestock.lua" }) do
        for args in H.readFile(file):gmatch("RegisterEvents(%b())") do
            for name in args:gmatch('"([%u_]+)"') do wanted[name] = true end
        end
    end
    for _, name in ipairs(T.ui:RefusalEvents()) do wanted[name] = true end
    for name in pairs(wanted) do if not covered[name] then missing[#missing + 1] = name end end
    H.check(wanted.SPELLS_CHANGED and wanted.ZONE_CHANGED_NEW_AREA, "the registrations were read")
    H.eq(table.concat(missing, ", "), "", "every registered event is sent below")
end

-- A copy of a saved table as text, keys sorted: equal text, nothing written.
local function dump(value)
    if type(value) ~= "table" then return tostring(value) end
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = tostring(key) end
    table.sort(keys)
    for i, key in ipairs(keys) do keys[i] = key .. "=" .. dump(value[key]) end
    return "{" .. table.concat(keys, ",") .. "}"
end

local function as(name, class)
    WoW.reset()
    H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP", "SHADOW_SINGLE" })
    WoW.SetUnit("player", { name = name, guid = "P0", class = class })
    WoW.SetUnit("party1", { name = "Friend", guid = "P1", class = "MAGE" })
    WoW.groupMembers = 2
    calls = {}
end
local function chatFrom(fn)
    local before = #WoW.messages
    fn()
    return table.concat(WoW.messages, " | ", before + 1, #WoW.messages)
end

------------------------------------------------------------
-- Before login, even a Priest's: SPELLS_CHANGED can arrive first
------------------------------------------------------------

as("Karuzo Elegia", "PRIEST")
session()
H.eq(table.concat(calls, " "), "", "before login no event reaches the window")
H.eq(PriestlyAccountDB, nil, "and nothing is saved")
H.eq(PriestlyDB, nil, "for this character either")
H.eq(registered(), "PLAYER_LOGIN", "and only login is registered")

------------------------------------------------------------
-- A Warrior on a new account
------------------------------------------------------------

as("Tanky Person", "WARRIOR")
local said = chatFrom(function()
    WoW.dispatch("PLAYER_LOGIN")
    session()
end)
H.eq(registered(), "PLAYER_LOGIN", "a Warrior's login registers no other event")
H.eq(table.concat(calls, " "), "", "a Warrior's login and events reach nothing")
H.eq(said, "", "and say nothing")
H.eq(PriestlyAccountDB, nil, "no shared settings are written")
H.eq(PriestlyDB, nil, "nor a table of its own")
H.eq(WoW.settings.Priestly, nil, "no options page")
H.eq(T.ui:IsVisible(), false, "no window")

------------------------------------------------------------
-- The same Warrior beside a Priest's settings, with an old table of its own
------------------------------------------------------------

-- Configured on this character by a per-character release: on a Priest it would
-- seed the shared settings, or be offered once and marked.
local function oldTable() return { frameAlpha = 0.5, trackPets = false, flavor = "forever", visible = false } end

for _, case in ipairs({
    { "no shared settings", nil },
    { "a Priest's shared settings", { frameAlpha = 0.7, autoBuyCandles = true, candleTarget = 80 } },
}) do
    PriestlyAccountDB, PriestlyDB = case[2], oldTable()
    local account, own = dump(PriestlyAccountDB), dump(PriestlyDB)
    as("Tanky Person", "WARRIOR")
    said = chatFrom(function()
        WoW.dispatch("PLAYER_LOGIN")
        session()
    end)
    H.eq(registered(), "PLAYER_LOGIN", case[1] .. ": still only login is registered")
    H.eq(table.concat(calls, " "), "", case[1] .. ": still nothing runs")
    H.eq(said, "", case[1] .. ": nothing is said or offered")
    H.eq(dump(PriestlyAccountDB), account, case[1] .. ": the shared table is untouched")
    H.eq(dump(PriestlyDB), own, case[1] .. ": the Warrior's old table is neither taken, marked nor wiped")

    for _, cmd in ipairs({ "", "show", "hide", "config", "adopt", "reset", "pos", "test", "test 8", "help" }) do
        said = chatFrom(function() SlashCmdList["PRIESTLY"](cmd) end)
        H.check(said:find("does nothing on this character", 1, true) and not said:find(" | ", 1, true),
            case[1] .. ": /priestly " .. cmd .. " says so in one line: " .. said)
    end
    H.eq(table.concat(calls, " "), "", case[1] .. ": and no command does anything")
    H.eq(dump(PriestlyAccountDB) .. dump(PriestlyDB), account .. own, case[1] .. ": or writes anything")
end
H.eq(WoW.settings.Priestly, nil, "still no options page")

------------------------------------------------------------
-- Then the Priest: everything as it was
------------------------------------------------------------

PriestlyAccountDB = { frameAlpha = 0.7, autoBuyCandles = false, candleTarget = 80 }
PriestlyDB = nil
as("Karuzo Elegia", "PRIEST")
said = chatFrom(function() WoW.dispatch("PLAYER_LOGIN") end)
WoW.flushTimers()
WoW.flushTimers()
H.eq(PriestlyAccountDB.frameAlpha, 0.7, "the Priest's settings are the ones it saved")
H.eq(PriestlyAccountDB.trackPets, true, "with the defaults filled in")
H.check(WoW.settings.Priestly ~= nil, "the options pages are registered")
H.eq(T.ui:IsVisible(), true, "the window opens in a group")
H.check(said:find("Auto-opens when you join a group", 1, true), "and the login line says so: " .. said)

-- A Priest is registered for everything the source names, the refusal events included.
do
    local names = { "PLAYER_LOGIN" }
    for name in pairs(wanted) do if name ~= "PLAYER_LOGIN" then names[#names + 1] = name end end
    table.sort(names)
    H.eq(registered(), table.concat(names, " "), "a Priest's login registers every event")
end

calls = {}
session()
local seen = {}
for _, name in ipairs(calls) do seen[name] = true end
for _, name in ipairs({ "ui:OnCombatEnd", "ui:RefusalEvent", "vis:ReadyCheck", "vis:GroupJoined",
    "vis:RosterChanged", "vis:ContentChanged", "engine:PruneCache", "engine:AuraEventIsRelevant",
    "ns.RestockReagents", "ns.ReportRestock" }) do
    H.check(seen[name], "a Priest's events reach " .. name)
end
H.check(type(PriestlyAccountDB.svLoadCheck) == "table", "entering the world writes the load-check marker")

-- A Priest with an old table of its own still seeds the shared settings.
PriestlyAccountDB, PriestlyDB = nil, oldTable()
as("Karuzo Elegia", "PRIEST")
WoW.dispatch("PLAYER_LOGIN")
H.eq(PriestlyAccountDB.frameAlpha, 0.5, "a Priest's old settings are still carried over")

-- The defaults run once a login, not three times.
local runs, real = 0, Priestly_EnsureDefaults
Priestly_EnsureDefaults = function(...) runs = runs + 1; return real(...) end
WoW.dispatch("PLAYER_LOGIN")
Priestly_EnsureDefaults = real
H.eq(runs, 1, "one login handler fills in the defaults, once")

------------------------------------------------------------
-- The options pages fail, or their file didn't load: the window still starts
------------------------------------------------------------

local realOptions = T.ns.RegisterOptions
for _, case in ipairs({
    { "the pages raise", function() error("settings broke") end, "settings broke" },
    { "PriestlyOptions.lua didn't load", nil, "RegisterOptions" },
}) do
    T.ui:Close()
    PriestlyAccountDB, PriestlyDB = nil, nil
    as("Karuzo Elegia", "PRIEST")
    T.ns.RegisterOptions = case[2]
    WoW.errors = {}
    said = chatFrom(function() WoW.dispatch("PLAYER_LOGIN") end)
    WoW.flushTimers()
    WoW.flushTimers()
    H.eq(#WoW.errors, 1, case[1] .. ": the error is reported once")
    H.check(tostring(WoW.errors[1]):find(case[3], 1, true), case[1] .. ": as it was raised: " .. tostring(WoW.errors[1]))
    H.eq(T.ui:IsVisible(), true, case[1] .. ": the window still opens")
    H.check(said:find("Auto-opens when you join a group", 1, true), case[1] .. ": and login finishes")
end
T.ns.RegisterOptions = realOptions

H.done("test_class_gate")
