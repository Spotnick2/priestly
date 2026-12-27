------------------------------------------------------------
-- test_low_level.lua - members too low for the highest rank, the dead, and the
-- revived, on Priestly's own rows (#180; LibGroupBuffs r53 to r55, #166, #169).
--
-- The library tests the rules. Here: the Priest recipe's rank lists reach it,
-- and what a priest sees and casts.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_low_level.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T = H.loadAddon()
WoW.dispatch("PLAYER_LOGIN")
local HOLY, SACRED = 17028, 17029

-- Each list as the recipe gives it: how many ranks, starting at the buff's own spell.
for id, want in pairs({ fort = { 6, 2 }, spirit = { 4, 1 }, shadow = { 3, 1 } }) do
    local def
    for _, d in ipairs(T.DEFS) do if d.id == id then def = d end end
    H.eq(#def.snglRanks, want[1], id .. ": ranks of the single buff")
    H.eq(#def.grpRanks, want[2], id .. ": ranks of the Prayer")
    H.eq(def.snglRanks[1][1], def.snglID, id .. ": from the single's first rank")
    H.eq(def.grpRanks[1][1], def.grpID, id .. ": and the Prayer's")
end

-- A priest of 60 with every rank, buffed, and warriors of these levels.
local function setup(levels, prayers)
    WoW.inCombat = false
    WoW.secret, WoW.auraReadsThrow = false, false
    WoW.reset()
    WoW.useKeyDown = false
    T.engine.cache = {}
    PriestlyAccountDB = nil
    Priestly_EnsureDefaults()
    H.TeachSpells({})
    for _, d in ipairs(T.DEFS) do
        if d.id ~= "shadow" then
            for i, r in ipairs(d.snglRanks) do WoW.Know(r[1], d.sngl, "Rank " .. i) end
            if prayers then for i, r in ipairs(d.grpRanks) do WoW.Know(r[1], d.grp, "Rank " .. i) end end
        end
    end
    WoW.itemCounts[HOLY], WoW.itemCounts[SACRED] = 5, 5
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST", level = 60 })
    WoW.SetAura("player", H.NAME.FORT_SINGLE, 3600, 3000, H.SPELL.FORT_SINGLE)
    WoW.SetAura("player", H.NAME.SPIRIT_SINGLE, 3600, 3000, H.SPELL.SPIRIT_SINGLE)
    local names = { "Sten Thornbeard", "Mirel Dawnsong" }
    WoW.range.player = true
    for i, level in ipairs(levels) do
        WoW.SetUnit("party" .. i, { name = names[i], guid = "P" .. i, class = "WARRIOR", level = level })
        WoW.range["party" .. i] = true
    end
    WoW.groupMembers = #levels + 1
    WoW.dispatch("SPELLS_CHANGED")
    WoW.dispatch("GROUP_ROSTER_UPDATE")
    WoW.flushTimers()
    SlashCmdList["PRIESTLY"]("show")
    WoW.flushTimers()
end
local function row(id)
    for _, r in ipairs(T.rows()) do if r._active and r._def.id == id then return r end end
end
local function pressed(id, button)
    local r, n = row(id), button == "LeftButton" and 1 or 2
    r._scripts.PreClick(r, button, true)
    return r:GetAttribute("spell" .. n), r:GetAttribute("unit" .. n)
end
local function said(id, unit)      -- the member list's word for them
    local r = row(id)
    r._scripts.OnEnter(r)
    for _, pr in ipairs(T.popRows()) do
        if pr._active and pr._unit == unit then return pr.timeTxt:GetText() end
    end
end

-- Fortitude's ranks are learned at 1, 12, 24, 36, 48 and 60. A level 21 takes up to 31.
setup({ 21 })
local spell, unit = pressed("fort", "RightButton")
H.eq(unit, "party1", "right click: on the level 21")
H.eq(spell, 1245, "at Fortitude rank 3, not the highest")
H.eq(pressed("fort", "LeftButton"), 1245, "without the Prayer, the left click too")
setup({ 60 })
H.eq(pressed("fort", "RightButton"), H.NAME.FORT_SINGLE, "on a level 60, the highest rank, by name")

-- With the Prayer: only a low-level member missing it gets the single buff.
setup({ 21 }, true)
spell, unit = pressed("fort", "LeftButton")
H.eq(spell, 1245, "left click, only a level 21 missing it: the single buff, no candle")
H.eq(unit, "party1", "on them")
-- Only while they are within the single buff's range: one far away doesn't hold the Prayer off.
WoW.range.party1 = false
H.eq(pressed("fort", "LeftButton"), H.NAME.FORT_GROUP, "out of range: the Prayer, for a candle")
Priestly_SetConfig("buffDuration", true)
H.eq(pressed("fort", "LeftButton"), nil, "with needless recasts skipped: nothing")
WoW.range.party1 = true
H.eq(pressed("fort", "LeftButton"), 1245, "back in range: the single buff again")
setup({ 60, 21 }, true)
spell, unit = pressed("fort", "LeftButton")
H.eq(spell, H.NAME.FORT_GROUP, "somebody high enough misses it too: the Prayer")
H.eq(unit, "party1", "aimed at them, not at the level 21")

-- Divine Spirit starts at 30: out of a level 10's reach.
setup({ 10 })
H.eq(said("spirit", "party1"), "LOW", "too low for every rank: LOW")
H.check(not row("spirit").missCount:IsShown(), "and not counted as missing")
H.eq(said("fort", "party1"), "MISS", "Fortitude has a rank for them")

-- The dead, by colour, apart from the living.
setup({ 60, 60 })
WoW.SetUnit("party2", { name = "Mirel Dawnsong", guid = "P2", class = "WARRIOR", level = 60, dead = true })
T.UpdateUI()
local red, grey = row("fort").missCount:GetText():match("^|cff(%x+)1|r |cff(%x+)1|r$")
H.check(red and grey and red ~= grey, "one alive and one dead without it: two counts, two colours")
H.eq(said("fort", "party2"), "DEAD", "and the member list says who is dead")

-- Dead in the fight, then revived: the right click goes to them.
setup({ 60, 60 })
local wired = row("fort"):GetAttribute("unit2")
local other = wired == "party1" and "party2" or "party1"
WoW.dispatch("PLAYER_REGEN_DISABLED")
WoW.secret, WoW.auraReadsThrow, WoW.inCombat = true, true, true
WoW.tick(0.25)
local function alive(yes)
    local n = other == "party1" and 1 or 2
    WoW.SetUnit(other, { name = n == 1 and "Sten Thornbeard" or "Mirel Dawnsong", guid = "P" .. n,
        class = "WARRIOR", level = 60, dead = not yes })
    WoW.tick(0.25)
end
local function rightClick()
    WoW.secureActions = {}
    WoW.click(row("fort"), "RightButton", true)
    WoW.click(row("fort"), "RightButton", false)
    local a = WoW.secureActions[1]
    return a and a.unit, a and a.spell
end
alive(false)
H.eq(rightClick(), wired, "somebody dies: the right click is as it was")
alive(true)
local at, with = rightClick()
H.eq(at, other, "revived: the right click goes to them")
H.eq(with, H.NAME.FORT_SINGLE, "with the single buff")
H.eq(rightClick(), other, "a second click too, in case the first didn't land")
H.eq(rightClick(), wired, "then it is as it was")
H.eq(#WoW.combatWrites, 0, "and Priestly wrote no attribute in combat")

H.done("test_low_level")
