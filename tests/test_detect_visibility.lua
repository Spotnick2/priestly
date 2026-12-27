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

------------------------------------------------------------
-- What latches in combat, and what one latch costs (F.AuraAction, Buffy #128)
------------------------------------------------------------

-- Counts rebuild requests from a hidden, settled window.
local function counted(mode)
    setup(mode)
    local counter = { opens = 0 }
    local real = T.ui.Open
    T.ui.Open = function(...) counter.opens = counter.opens + 1; return real(...) end
    counter.stop = function() T.ui.Open = real end
    return counter
end
local function aurasInCombat(n)
    H.secrecy(true)
    WoW.SetAura("player", "Shadow Protection", 600, 600)
    for i = 1, n do
        WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { i } })
    end
    settle()
end
local function endCombat()
    H.secrecy(false)
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    settle()
end

local c = counted("detect")
aurasInCombat(5)
H.eq(c.opens, 0, "five auras in combat ask nothing during the fight")
endCombat()
H.eq(c.opens, 1, "and once after it")
H.eq(T.ui:IsVisible(), true, "which opens the window")
c.stop()

c = counted("instance")
aurasInCombat(5)
endCombat()
H.eq(c.opens, 0, "no buff in detect mode: nothing to ask after the fight")
H.eq(T.ui:IsVisible(), false, "and the window stays hidden")
c.stop()

-- Detect mode, but a spell this priest hasn't learned can't give a row. It used
-- to latch on the mode alone.
c = counted("detect")
WoW.knownSpells[H.SPELL.SHADOW_SINGLE] = nil
WoW.dispatch("SPELLS_CHANGED")
settle()
c.opens = 0
aurasInCombat(5)
endCombat()
H.eq(c.opens, 0, "an unlearned Shadow Protection latches nothing")
c.stop()

setup("detect")
aurasInCombat(2)
T.CloseUI(true)
endCombat()
H.eq(T.ui:IsVisible(), false, "a close by hand during the fight wins over the latch")

-- The latch stays through a later aura that asks nothing (nil doesn't clear it).
setup("detect")
aurasInCombat(1)
Priestly_SetConfig("shadowMode", "instance")
WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 9 } })
Priestly_SetConfig("shadowMode", "detect")
settle()
endCombat()
H.eq(T.ui:IsVisible(), true, "a latch set earlier survives an aura that asks nothing")

-- Detect mode turned on in combat, after an aura that didn't latch: the
-- setting's own rebuild opens the window after the fight.
setup("instance")
aurasInCombat(1)
Priestly_SetConfig("shadowMode", "detect")
Priestly_ForceRebuild()   -- what the options page does after the write
settle()
endCombat()
H.eq(T.ui:IsVisible(), true, "detect mode set in combat opens the window after it")

-- A shown window is refreshed, not asked to open again, in combat or out.
setup("always")
H.eq(T.ui:IsVisible(), true, "always: the window is shown")
local refreshes, reopens = 0, 0
local realRefresh, realAsk = T.ui.ScheduleRefresh, T.ui.Open
T.ui.ScheduleRefresh = function(...) refreshes = refreshes + 1; return realRefresh(...) end
T.ui.Open = function(...) reopens = reopens + 1; return realAsk(...) end
WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 1 } })
H.eq(refreshes, 1, "an aura refreshes a shown window")
H.secrecy(true)
WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 2 } })
H.secrecy(false)
H.eq(refreshes, 2, "in combat too")
H.eq(reopens, 0, "and never asks it to open again")
T.ui.ScheduleRefresh, T.ui.Open = realRefresh, realAsk
settle()

------------------------------------------------------------
-- A read the client refuses isn't a detection (#180, Buffy #163)
--
-- A boss pull closes the aura reads just before the lockdown. The rebuild in
-- between took a refused read for the buff and showed a Shadow Protection row
-- nobody needed for the whole fight. Ported from Buffy's test (5319415).
------------------------------------------------------------

local function shadowRow()
    for _, r in ipairs(T.rows()) do
        if r._active and r._def.id == "shadow" then return true end
    end
    return false
end
local function readsClosed(closed) WoW.secret, WoW.auraReadsThrow = closed, closed end
-- A party of two in detect mode, with nothing remembered from the case before.
-- `only`: Shadow Protection is the one tracked buff, so without it there is no window.
local function party(only, before)
    WoW.reset()
    WoW.inCombat = false
    readsClosed(false)
    T.CloseUI(false)
    T.engine.cache, T.engine.castSeen = {}, nil
    PriestlyAccountDB, PriestlyDB = nil, nil
    Priestly_EnsureDefaults()
    Priestly_SetConfig("trackFort", not only)
    Priestly_SetConfig("trackSpirit", not only)
    Priestly_SetConfig("shadowMode", "always")      -- away and back: the rule forgets
    Priestly_SetConfig("shadowMode", "detect")
    H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE", "SHADOW_SINGLE" })
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
    WoW.groupMembers = 2
    if before then before() end
    WoW.dispatch("PLAYER_LOGIN")
    WoW.dispatch("GROUP_ROSTER_UPDATE")
    WoW.flushTimers(1)
end
-- The priest's own cast, as the client reports it, with no aura event.
local casts = 0
local function cast(key)
    casts = casts + 1
    WoW.dispatch("UNIT_SPELLCAST_SENT", "player", "Sten Thornbeard", "Own-" .. casts, H.SPELL[key])
    WoW.dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", "Own-" .. casts, H.SPELL[key])
end
local function fightEnds()
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers(1)
end

party()
H.eq(shadowRow(), false, "nobody has Shadow Protection: no row")
readsClosed(true)
T.UpdateUI()
H.eq(shadowRow(), false, "a boss pull closes the reads before the lockdown: still no row")
WoW.inCombat = true
WoW.dispatch("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 1 } })
WoW.flushTimers(1)
fightEnds()
H.eq(shadowRow(), false, "after the fight, reads still closed: still no row")
cast("SHADOW_SINGLE")
WoW.flushTimers(1)
H.eq(shadowRow(), true, "the priest's own cast meanwhile gives it a row")

party(false, function() WoW.SetAura("party1", "Shadow Protection", 600, 600) end)
H.eq(shadowRow(), true, "a member has it: a row")
readsClosed(true)
T.UpdateUI()
H.eq(shadowRow(), true, "the reads close: the row stays")
readsClosed(false)
WoW.ClearAuras("party1")
T.UpdateUI()
H.eq(shadowRow(), false, "readable again, and gone: no row")

party(false, function() readsClosed(true) end)
H.eq(shadowRow(), true, "never read, as after a /reload in the fight: a row, as before")

-- A dispelled Prayer doesn't outlive a shorter single cast after it, and the row goes
-- when that cast's estimate ends, which no event announces.
party(false, function() WoW.SetAura("party1", "Prayer of Shadow Protection", 1200, 1200) end)
H.eq(shadowRow(), true, "the Prayer on a member: a row")
WoW.ClearAuras("party1")
T.UpdateUI()
H.eq(shadowRow(), false, "dispelled: no row")
readsClosed(true)
cast("SHADOW_SINGLE")
WoW.flushTimers(1)
H.eq(shadowRow(), true, "a single cast after the dispel: a row")
WoW.flushTimers(700)
WoW.flushTimers(1)
H.eq(shadowRow(), false, "its estimate over: no row, with no event")

-- A window that closed itself for want of rows comes back for the priest's own cast.
party(true)
H.eq(T.ui:IsVisible(), false, "only Shadow Protection tracked and nobody has it: hidden")
readsClosed(true)
cast("FORT_SINGLE")
WoW.flushTimers(1)
H.eq(T.ui:IsVisible(), false, "another spell doesn't bring it back")
cast("SHADOW_SINGLE")
WoW.flushTimers(1)
H.eq(T.ui:IsVisible(), true, "the priest's own Shadow Protection does")

party(true)
readsClosed(true)
WoW.inCombat = true
cast("SHADOW_SINGLE")
WoW.flushTimers(1)
H.eq(T.ui:IsVisible(), false, "cast in combat: still hidden")
fightEnds()
H.eq(T.ui:IsVisible(), true, "and back after the fight")
H.eq(#WoW.combatWrites, 0, "with no secure write in combat")

party(true)
T.CloseUI(true)
readsClosed(true)
cast("SHADOW_SINGLE")
WoW.flushTimers(1)
H.eq(T.ui:IsVisible(), false, "a window the player closed stays closed")

-- Somebody else's Shadow Protection, read as it lands on a hidden window's group, isn't
-- lost when a pull closes the reads before the rebuild it asked for (our review of #180).
party(true)
H.eq(T.ui:IsVisible(), false, "hidden, nobody has it")
WoW.SetAura("party1", "Shadow Protection", 600, 600)
WoW.dispatch("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 3 } })
readsClosed(true)
WoW.flushTimers(1)
H.eq(T.ui:IsVisible(), true, "gained just before the pull: the window opens")
H.eq(shadowRow(), true, "with its row")

-- During a test the cast asks nothing; the end rebuilds the real window.
party(true)
readsClosed(true)
SlashCmdList["PRIESTLY"]("test")
local asks, realOpening = 0, T.ui.Open
T.ui.Open = function(...) asks = asks + 1; return realOpening(...) end
cast("SHADOW_SINGLE")
WoW.flushTimers(1)
T.ui.Open = realOpening
H.eq(asks, 0, "a cast during a test leaves the test window alone")
SlashCmdList["PRIESTLY"]("test off")
WoW.flushTimers(1)
H.eq(shadowRow(), true, "and its row is there once the test ends")

-- Detect, Always, Detect in combat: no rebuild in between, so the setting itself must
-- drop the old answer.
party()
H.eq(shadowRow(), false, "nobody has it: no row")
readsClosed(true)
WoW.inCombat = true
Priestly_SetConfig("shadowMode", "always")
Priestly_SetConfig("shadowMode", "detect")
fightEnds()
H.eq(shadowRow(), true, "the mode changed and back: the old answer is gone")
readsClosed(false)

H.done("test_detect_visibility")
