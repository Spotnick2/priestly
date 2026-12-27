------------------------------------------------------------
-- test_reagent_count.lua - with none of a Prayer's candles in the bags, the
-- left click casts the single buff (#178, Buffy #18, LibGroupBuffs r52 #159).
-- The recipe's own count is Buffy's to test in full; here, what it answers for
-- a priest, then Priestly's own rows, member list, events and test window.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_reagent_count.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T = H.loadAddon()
local ui = T.ui
local slash = SlashCmdList["PRIESTLY"]
local HOLY, SACRED = 17028, 17029
local FORT2 = 21564

WoW.dispatch("PLAYER_LOGIN")

-- A party of three with nobody buffed. `ranks` is { spell key = rank text }.
local function setup(ranks, bags, config)
    WoW.inCombat = false
    WoW.reset()
    PriestlyAccountDB = nil
    Priestly_EnsureDefaults()
    Priestly_SetConfig("shadowMode", "always")
    H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE", "SHADOW_SINGLE" })
    for key, rank in pairs(ranks) do WoW.Know(H.SPELL[key], H.NAME[key], rank) end
    for item, n in pairs(bags or {}) do WoW.itemCounts[item] = n end
    for key, value in pairs(config or {}) do PriestlyAccountDB[key] = value end
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
    WoW.SetUnit("party2", { name = "Mirel Dawnsong", guid = "P2", class = "MAGE" })
    for _, unit in ipairs({ "player", "party1", "party2" }) do WoW.range[unit] = true end
    WoW.groupMembers = 3
    WoW.dispatch("SPELLS_CHANGED")
    WoW.dispatch("GROUP_ROSTER_UPDATE")
    WoW.flushTimers()
    slash("show")
    WoW.flushTimers()
end
local function row(id)
    for _, r in ipairs(T.rows()) do if r._active and r._def.id == id then return r end end
end
local function wired(id) return row(id):GetAttribute("spell1") end
local function pressed(id)
    local r = row(id)
    r._scripts.PreClick(r, "LeftButton", true)
    return r:GetAttribute("spell1"), r:GetAttribute("unit1")
end
local function bags(item, n)
    WoW.itemCounts[item] = n
    WoW.dispatch("BAG_UPDATE", 0)       -- and no timer flushed
end

-- Which candle each Prayer needs, and when the answer isn't certain.
local ALL = { FORT_GROUP = "Rank 1", SPIRIT_GROUP = "Rank 1", SHADOW_GROUP = "Rank 1" }
setup(ALL, { [HOLY] = 1 })
H.eq(wired("fort"), H.NAME.FORT_GROUP, "Holy Candles: Fortitude rank 1 keeps its Prayer")
H.eq(wired("spirit"), H.NAME.SPIRIT_SINGLE, "Spirit burns Sacred ones: the single")
H.eq(wired("shadow"), H.NAME.SHADOW_SINGLE, "and so does Shadow Protection")
setup(ALL, { [SACRED] = 1 })
H.eq(wired("fort"), H.NAME.FORT_SINGLE, "only Sacred Candles: Fortitude rank 1 casts its single")
H.eq(wired("spirit"), H.NAME.SPIRIT_GROUP, "Spirit keeps its Prayer")
H.eq(wired("shadow"), H.NAME.SHADOW_GROUP, "Shadow Protection too")
setup({ FORT_GROUP = "" })
H.eq(wired("fort"), H.NAME.FORT_GROUP, "a Fortitude rank it can't read changes nothing")
setup(ALL)
WoW.Know(FORT2, H.NAME.FORT_GROUP, "Rank 2")
WoW.dispatch("SPELLS_CHANGED")
WoW.flushTimers()
H.eq(wired("fort"), H.NAME.FORT_SINGLE, "Fortitude rank 2, no candle: the single")
bags(SACRED, 1)
H.eq(wired("fort"), H.NAME.FORT_GROUP, "and it burns a Sacred one")
setup(ALL)
WoW.Know(1225503, "Reagent Economy")
WoW.dispatch("SPELLS_CHANGED")
WoW.flushTimers()
H.eq(wired("fort"), H.NAME.FORT_GROUP, "with the Reagent Economy perk, a Prayer needs no candle")
H.eq(wired("shadow"), H.NAME.SHADOW_GROUP, "none of them does")

-- Spent and bought again, on the row and in the open member list.
setup(ALL, { [HOLY] = 1, [SACRED] = 1 })
local fort = row("fort")
fort._scripts.OnEnter(fort)
local member = T.popRows()[1]
H.eq(member:GetAttribute("spell1"), H.NAME.FORT_GROUP, "one left: the member list casts the Prayer")
bags(HOLY, 0)
H.eq(wired("fort"), H.NAME.FORT_SINGLE, "the last one spent: the single, in the same event")
H.eq(member:GetAttribute("spell1"), H.NAME.FORT_SINGLE, "in the open member list too")
H.eq(wired("spirit"), H.NAME.SPIRIT_GROUP, "a Prayer with candles left isn't touched")
fort._scripts.OnEnter(fort)
H.check(WoW.tooltipText():find("No reagent for Prayer of Fortitude in your bags", 1, true),
    "the row's tooltip says why: " .. WoW.tooltipText())
bags(HOLY, 5)
H.eq(wired("fort"), H.NAME.FORT_GROUP, "bought again: the Prayer")

-- A fight keeps what the button held.
bags(HOLY, 0)
WoW.inCombat = true
WoW.dispatch("PLAYER_REGEN_DISABLED")
H.eq(pressed("fort"), H.NAME.FORT_SINGLE, "a pull right after the last candle: the single")
bags(HOLY, 5)
H.eq(pressed("fort"), H.NAME.FORT_SINGLE, "looted in combat: still the single")
WoW.inCombat = false
WoW.dispatch("PLAYER_REGEN_ENABLED")
WoW.flushTimers()
H.eq(wired("fort"), H.NAME.FORT_GROUP, "after the fight: the Prayer")
WoW.inCombat = true
WoW.dispatch("PLAYER_REGEN_DISABLED")
bags(HOLY, 0)
H.eq(pressed("fort"), H.NAME.FORT_GROUP, "spent in combat: the button keeps the Prayer")
WoW.inCombat = false
WoW.dispatch("PLAYER_REGEN_ENABLED")
WoW.flushTimers()
H.eq(wired("fort"), H.NAME.FORT_SINGLE, "and the single after it")

-- The next pull can come before the 0.2 s rebuild that follows a fight: no timer flushed.
local function fight(during)
    WoW.inCombat = true
    WoW.dispatch("PLAYER_REGEN_DISABLED")
    during()
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.inCombat = true
    WoW.dispatch("PLAYER_REGEN_DISABLED")
    local spell = pressed("fort")
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers()
    return spell
end
H.eq(fight(function() bags(HOLY, 5) end), H.NAME.FORT_GROUP, "looted, then pulled again at once: the Prayer")
H.eq(fight(function() bags(HOLY, 0) end), H.NAME.FORT_SINGLE, "spent, then pulled again at once: the single")

-- What changes while the window is closed, or during a test, is caught up on.
slash("hide")
bags(HOLY, 5)
slash("show")
H.eq(wired("fort"), H.NAME.FORT_GROUP, "bought while closed: the Prayer once it opens")
slash("test")
bags(HOLY, 0)
for _, r in ipairs(T.rows()) do
    H.check(not (r._active and r:GetAttribute("spell1")), "a test row still casts nothing")
end
slash("test off")
WoW.flushTimers()
H.eq(wired("fort"), H.NAME.FORT_SINGLE, "spent during a test: the single once it ends")

-- The other choices for the left click, as the options page words them.
local function everyoneHas(key)
    for _, unit in ipairs({ "player", "party1", "party2" }) do WoW.SetAura(unit, H.NAME[key], 3600, 3000) end
end
setup(ALL, { [HOLY] = 5 }, { buffDuration = true })
everyoneHas("FORT_GROUP")
H.eq(pressed("fort"), nil, "Skip on, nobody needs it: nothing to cast")
bags(HOLY, 0)
local spell, unit = pressed("fort")
H.eq(spell, H.NAME.FORT_SINGLE, "Skip on, nobody needs it, no candle: the single all the same")
H.check(unit ~= nil, "on somebody: " .. tostring(unit))
setup(ALL, { [HOLY] = 5 }, { groupMode = "never" })
H.eq(pressed("fort"), H.NAME.FORT_SINGLE, "single buffs only, with candles")
setup(ALL, nil, { groupMode = "min", groupMinCount = 2 })
H.eq(pressed("fort"), H.NAME.FORT_SINGLE, "enough members need it, but no candle: the single")

-- A Prayer known without its single has nothing to fall back on.
setup({ FORT_GROUP = "Rank 1" })
WoW.knownSpells[H.SPELL.FORT_SINGLE] = nil
WoW.dispatch("SPELLS_CHANGED")
WoW.flushTimers()
H.eq(row("fort")._def.hasSingle, false, "the single isn't known")
H.eq(wired("fort"), H.NAME.FORT_GROUP, "so the click keeps the Prayer")

-- Solo, Shadow Protection's left click is its Prayer: not without a candle.
for _, n in ipairs({ 1, 0 }) do
    setup(ALL, { [SACRED] = n }, { showSolo = true })
    WoW.units.party1, WoW.units.party2, WoW.groupMembers = nil, nil, 0
    T.UpdateUI()
    H.eq(wired("shadow"), n == 1 and H.NAME.SHADOW_GROUP or H.NAME.SHADOW_SINGLE,
        "solo, Shadow Protection with " .. n .. " candle")
end

-- /priestly help says it whenever a left click can cast a Prayer.
local function help(config)
    setup(ALL, nil, config)
    local before = #WoW.messages
    slash("help")
    return table.concat(WoW.messages, " | ", before + 1, #WoW.messages)
end
local LINE = "No candle for a Prayer: left-click casts its single buff, if you know it, even when nobody needs it"
H.check(help():find(LINE, 1, true), "help says what happens without a candle")
H.check(help({ buffDuration = true }):find(LINE, 1, true), "with the skip on too")
H.check(not help({ groupMode = "never" }):find(LINE, 1, true), "but not under single buffs only")

H.done("test_reagent_count")
