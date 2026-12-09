------------------------------------------------------------
-- test_build_silence.lua - no build check (#146). A new client build with the
-- same Interface is a diff, checked centrally (the root CLAUDE.md's rule), so
-- nothing in game announces it, and nothing records it.
--
-- LibGroupBuffs r39 still reports kind "newBuild" at a real login on any
-- build but the host's measuredOnBuild. Priestly passes it a placeholder and
-- its newBuild filter drops the report (PriestlyConfig.lua), until the pin
-- moves past r39.
--
-- Its own file, so the chat is empty from the first line the addon could
-- print, its own load included.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_build_silence.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")

-- A development copy, the only kind the old notice spoke to (the version
-- Tools/deploy.ps1 writes), on a build that is neither the stub's default nor
-- the library's placeholder.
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

-- The filter on its own, for the report r39 sends.
H.eq(Priestly.reportFilters.newBuild("This version was tested on game build 0", "newBuild"), nil,
    "the newBuild report is dropped")

H.done("test_build_silence")
