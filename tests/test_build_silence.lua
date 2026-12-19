------------------------------------------------------------
-- test_build_silence.lua - no build check (#146). A new client build with the
-- same Interface is a diff, checked centrally (the root CLAUDE.md's rule), so
-- nothing in game announces it, and nothing records it. LibGroupBuffs r40
-- retired the library's build watch (LibGroupBuffs#101): Settings takes no
-- measuredOnBuild, and no "newBuild" report is sent.
--
-- The seenBuild a development copy saved up to v2.1.3 (#77) is removed once,
-- as Buffy, Wildly and Magely remove theirs.
--
-- Its own file, so the chat is empty from the first line the addon could
-- print, its own load included.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_build_silence.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")

-- A development copy, the only kind the old notice spoke to (the version
-- Tools/deploy.ps1 writes), on a build that isn't the stub's default.
C_AddOns.GetAddOnMetadata = function(_, key)
    if key == "Version" then return "dev" end
    return nil
end
local NEW_BUILD = "70999"
WoW.build = NEW_BUILD
PriestlyAccountDB, PriestlyDB = nil, nil

H.loadAddon()
H.eq(Priestly.API.AddonVersion("Priestly"), "dev", "the copy is a development copy")
H.check(select(2, GetBuildInfo()) == NEW_BUILD, "on the new build")

-- The whole sequence, read once: the load above, a real login, a zone change,
-- then a /reload (PLAYER_LOGIN fires on it too).
WoW.dispatch("PLAYER_LOGIN")
WoW.dispatch("PLAYER_ENTERING_WORLD", true, false)
WoW.dispatch("ZONE_CHANGED_NEW_AREA")
WoW.dispatch("PLAYER_ENTERING_WORLD", false, false)
WoW.dispatch("PLAYER_LOGIN")
WoW.dispatch("PLAYER_ENTERING_WORLD", false, true)
WoW.flushTimers(60)

local chat = table.concat(WoW.messages, " | ")
H.check(not chat:lower():find("build", 1, true) and not chat:find(NEW_BUILD, 1, true),
    "a development copy on a new build says nothing about it, at login, zoning or /reload: " .. chat)
H.check(PriestlyAccountDB ~= nil, "the login ran: the account table exists")
H.eq(PriestlyAccountDB.seenBuild, nil, "and no build is written to it")

-- Nothing is left of r39's workaround: no newBuild filter, and no build
-- handed to the library's Settings.
H.eq(Priestly.reportFilters.newBuild, nil, "no newBuild filter: the library never sends that report")
local config = H.readFile("PriestlyConfig.lua") or ""
H.check(config ~= "" and not config:find("measuredOnBuild", 1, true),
    "PriestlyConfig.lua hands the library no measuredOnBuild")

-- ─── The old seenBuild is removed once ───────────────────────────────────────
local changed = {}
local previousHook = Priestly_OnConfigChanged
Priestly_OnConfigChanged = function(key) changed[#changed + 1] = key end

local function Reported(key)
    for _, k in ipairs(changed) do if k == key then return true end end
    return false
end

-- A profile a v2.1.3 development copy saved, next to settings that must stay.
local printedBefore = #WoW.messages
PriestlyAccountDB.seenBuild = "70959"
PriestlyAccountDB.frameAlpha = 0.55
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.seenBuild, nil, "a saved seenBuild is removed at login")
H.check(Reported("seenBuild"), "and the removal is reported through the change hook")
H.eq(PriestlyAccountDB.frameAlpha, 0.55, "the player's own settings are left alone")

-- Once: the next login finds nothing to remove, and says nothing about it.
changed = {}
Priestly_EnsureDefaults()
H.check(not Reported("seenBuild"), "the next login has nothing to remove and reports nothing")
H.eq(PriestlyAccountDB.seenBuild, nil, "and writes no seenBuild back")

H.eq(#WoW.messages, printedBefore, "the removal prints nothing")
Priestly_OnConfigChanged = previousHook

H.done("test_build_silence")
