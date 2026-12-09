------------------------------------------------------------
-- test_detect_visibility.lua - a window that closed itself for want of rows
-- comes back when a detect-mode aura gives it one (#150).
--
-- With Fortitude and Spirit untracked and Shadow Protection in detect mode,
-- the window has no row until someone has the buff, and closes itself. A
-- relevant UNIT_AURA used to call only ui:ScheduleRefresh(), which does
-- nothing for a closed window, so it stayed shut until some other event
-- asked the policy again. Ported from Buffy's tests/test_detect_visibility.lua
-- (b55379f), with the combat case for the priest.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_detect_visibility.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T = H.loadAddon()

local function settle()
    WoW.flushTimers()
    WoW.flushTimers()   -- a deferred UpdateUI can queue another
end

-- A solo priest who knows Shadow Protection, with only that row tracked, in
-- the given Shadow mode. Logs in, so the window gets its own closing decision.
local function setup(mode)
    WoW.reset()
    WoW.inCombat = false
    T.CloseUI(false)
    PriestlyAccountDB, PriestlyDB = nil, nil
    Priestly_EnsureDefaults()
    Priestly_SetConfig("showSolo", true)
    Priestly_SetConfig("trackFort", false)
    Priestly_SetConfig("trackSpirit", false)
    Priestly_SetConfig("shadowMode", mode or "detect")
    H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE", "SHADOW_SINGLE" })
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
    WoW.groupMembers = 0
    WoW.dispatch("PLAYER_LOGIN")
    settle()
end

------------------------------------------------------------
-- An aura reopens the window, and a manual close still wins
------------------------------------------------------------

setup()
H.eq(T.ui:IsVisible(), false, "hidden while nobody has Shadow Protection")
H.eq(Priestly_WindowVisible(), true, "a close for want of rows, not the player's")

WoW.SetAura("player", "Shadow Protection", 600, 600)
WoW.dispatch("UNIT_AURA", "player")
settle()
H.eq(T.ui:IsVisible(), true, "reopens when Shadow Protection appears")

T.CloseUI(true)
settle()
-- And asks the policy before reading anything: a closed window the player
-- shut cannot reopen, so the unit's auras are not walked for it.
local reads = 0
T.engine.ReadAura = function(self, ...)
    reads = reads + 1
    return getmetatable(self).__index.ReadAura(self, ...)
end
WoW.dispatch("UNIT_AURA", "player")
WoW.dispatch("UNIT_AURA", "player", { removedAuraInstanceIDs = { 9 } })
settle()
T.engine.ReadAura = nil
H.eq(T.ui:IsVisible(), false, "a detected aura respects the player's close")
H.eq(reads, 0, "and reads no aura for a window the player closed")

------------------------------------------------------------
-- An aura added in combat reopens the window once combat ends
--
-- Started from a fresh automatic close, with every login timer already run,
-- so no earlier queued open can satisfy the assertion.
------------------------------------------------------------

setup()
H.eq(T.ui:IsVisible(), false, "hidden before the fight")
H.secrecy(true)
WoW.SetAura("player", "Shadow Protection", 600, 600)
WoW.dispatch("UNIT_AURA", "player")
settle()
H.eq(T.ui:IsVisible(), false, "stays hidden while combat blocks aura reads")
H.eq(#WoW.combatWrites, 0, "no secure attribute writes in combat")
H.eq(#WoW.blockedCalls, 0, "no protected frame operation in combat")

H.secrecy(false)
WoW.dispatch("PLAYER_REGEN_ENABLED")
settle()
H.eq(T.ui:IsVisible(), true, "reopens for the aura added during combat")
H.eq(#WoW.combatWrites, 0, "and still wrote nothing in combat")

-- The latch is spent: a later combat end with no aura event does not reopen
-- a window the player has since closed.
T.CloseUI(true)
settle()
WoW.dispatch("PLAYER_REGEN_ENABLED")
settle()
H.eq(T.ui:IsVisible(), false, "a spent latch reopens nothing")

------------------------------------------------------------
-- An unrelated aura change asks nothing either
--
-- The engine's filter passes every removal and update, which arrive as
-- instance IDs. Each reopen request rebuilds the window and scans the roster
-- before it closes again, so only a unit that now has Shadow Protection asks
-- (PR #152 Codex review).
------------------------------------------------------------

setup()
H.eq(T.ui:IsVisible(), false, "hidden, and eligible to reopen")
local asked = 0
local realOpen0 = T.ui.Open
T.ui.Open = function(...) asked = asked + 1; return realOpen0(...) end
WoW.dispatch("UNIT_AURA", "player", { removedAuraInstanceIDs = { 7 } })
WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 8 } })
settle()
T.ui.Open = realOpen0
H.eq(asked, 0, "an unrelated aura removed or updated does not rebuild the window")
H.eq(T.ui:IsVisible(), false, "and the window stays hidden")

------------------------------------------------------------
-- Outside detect mode an aura cannot add a row, so it asks nothing
------------------------------------------------------------

setup("instance")
H.eq(T.ui:IsVisible(), false, "instance mode outside an instance: no rows, hidden")
local opens = 0
local realOpen = T.ui.Open
T.ui.Open = function(...) opens = opens + 1; return realOpen(...) end
WoW.SetAura("player", "Shadow Protection", 600, 600)
WoW.dispatch("UNIT_AURA", "player")
settle()
T.ui.Open = realOpen
H.eq(opens, 0, "an aura outside detect mode does not rebuild the window")
H.eq(T.ui:IsVisible(), false, "and the window stays hidden")

H.done("test_detect_visibility")
