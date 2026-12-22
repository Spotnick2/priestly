-- Fortitude's row must stop aiming at a member the client refuses it on.
-- A world buff (Might of Stormwind, Warchief's Blessing) or Camp Benefits can
-- make a Fortitude cast fail with "A more powerful spell is already active".
-- The row's automatic target used to stay on that member, so every click
-- failed and nobody else got buffed (LibGroupBuffs #95). Whether one blocks
-- depends on the caster's rank, so it can't be listed; the library learns it
-- from the client's refusal instead (r39, #97), from the events Priestly
-- forwards. The sequence is the measured one: SENT, FAILED with its castGUID,
-- then UI error 57 with SPELL_FAILED_AURA_BOUNCED. The library tracks no
-- click: SENT names the target and the rank, so a cast from the window, an
-- action bar or a macro teaches it alike.
--
-- The same events teach it the player's own casts, which is where the grey
-- timer comes from while buffs can't be read (r51, #176).
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_refusal.lua
dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T = H.loadAddon()

-- Priestly answers no event before a Priest has logged in (#163).
WoW.dispatch("PLAYER_LOGIN")

local BOUNCED = "A more powerful spell is already active"

local function setup(known)
    WoW.reset()
    PriestlyAccountDB = nil
    Priestly_EnsureDefaults()
    H.TeachSpells(known)
    T.RefreshSpellData()
    rawset(_G, "SPELL_FAILED_AURA_BOUNCED", BOUNCED)
    WoW.groupMembers = 3
    WoW.SetUnit("player", { name = "Priest", guid = "P", class = "PRIEST" })
    WoW.SetUnit("party1", { name = "Warrior", guid = "W", class = "WARRIOR" })
    WoW.SetUnit("party2", { name = "Mage", guid = "M", class = "MAGE" })
    WoW.SetAura("player", H.NAME.FORT_SINGLE, 3600, 3000, H.SPELL.FORT_SINGLE)
end

local function fortRow()
    T.UpdateUI()
    for _, row in ipairs(T.rows()) do
        if row._active and row._def.id == "fort" then return row end
    end
end

local cast = 0
local function refuse(target)
    cast = cast + 1
    local guid = "Cast-" .. cast
    WoW.dispatch("UNIT_SPELLCAST_SENT", "player", target, guid, H.SPELL.FORT_SINGLE)
    WoW.dispatch("UNIT_SPELLCAST_FAILED", "player", guid, H.SPELL.FORT_SINGLE)
    WoW.dispatch("UI_ERROR_MESSAGE", 57, BOUNCED)
end

H.check(T.ui.RefusalEvents ~= nil, "the library has refusal memory (r39)")

-- The single-target click is the one that skips: the left click without
-- Prayer, the right click with it.
for _, case in ipairs({
    { known = { "FORT_SINGLE" }, button = "LeftButton", attr = "unit1", label = "single only, left click" },
    { known = { "FORT_SINGLE", "FORT_GROUP" }, button = "RightButton", attr = "unit2", label = "with Prayer, right click" },
}) do
    setup(case.known)
    local row = fortRow()
    H.check(row ~= nil, case.label .. ": the Fortitude row is shown")
    if row and T.ui.RefusalEvents then
        T.ui:RowPreClick(row, case.button)
        H.eq(row:GetAttribute(case.attr), "party1", case.label .. ": the click aims at the first member missing it")
        refuse("Warrior")
        H.check(T.engine:RefusalOf("party1", row._def) ~= nil,
            case.label .. ": Priestly's forwarded events teach the library the refusal")
        -- The next click, more than a second later: only its PreClick pick
        -- skips the refused member, so the attribute is read straight after it.
        WoW.now = WoW.now + 2
        T.ui:RowPreClick(row, case.button)
        H.eq(row:GetAttribute(case.attr), "party2", case.label .. ": the next click aims past the refused member")
        local stats = T.GroupStat(row._members, row._def)
        H.eq(stats.nMiss, 2, case.label .. ": the refused member still counts as missing")
        -- Combat clears every refusal (a click in combat uses the aim wired
        -- before it). Priestly forwards the combat events too.
        WoW.dispatch("PLAYER_REGEN_DISABLED")
        H.eq(T.engine:RefusalOf("party1", row._def), nil, case.label .. ": entering combat forgets the refusal")
        WoW.dispatch("PLAYER_REGEN_ENABLED")
    end
end

-- A pet leaving prunes the engine, which drops its refusals (#97), so one
-- back within 30 s isn't skipped for a refusal it no longer has.
do
    local pruned, real = 0, T.engine.PruneCache
    T.engine.PruneCache = function(...) pruned = pruned + 1; return real(...) end
    WoW.dispatch("UNIT_PET", "party1")
    T.engine.PruneCache = real
    H.eq(pruned, 1, "UNIT_PET prunes the engine")
end

-- The reported case (#176): Mor Grayhoof leaves buffs hidden out of combat, and
-- Shadow Protection stayed on "?" after each cast. Now the row and the member
-- list show a grey time counted from the cast, and a real reading replaces it.
for _, case in ipairs({
    { spell = "SHADOW_SINGLE", target = "Warrior", label = "the single buff" },
    { spell = "SHADOW_GROUP", label = "the Prayer" },
}) do
    setup({ "SHADOW_SINGLE", "SHADOW_GROUP" })
    Priestly_SetConfig("shadowMode", "always")
    T.engine:ClearRefusals()
    T.engine.cache, T.engine.castSeen = {}, nil
    WoW.secret, WoW.auraReadsThrow = true, true     -- not H.secrecy: this is out of combat
    local function shadowRow()
        T.UpdateUI()
        for _, row in ipairs(T.rows()) do
            if row._active and row._def.id == "shadow" then return row end
        end
    end
    local grey = LibStub("LibGroupBuffs-1.0").UI.STATE_COLOUR.ESTIMATED
    local row = shadowRow()
    H.check(row ~= nil, case.label .. ": Shadow Protection has its row")
    H.eq(row.missAll:GetText(), "?", case.label .. ": never read, so a ? before the cast")
    WoW.dispatch("UNIT_SPELLCAST_SENT", "player", case.target, "Shadow-" .. case.spell, H.SPELL[case.spell])
    WoW.dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", "Shadow-" .. case.spell, H.SPELL[case.spell])
    row = shadowRow()
    H.check(row.timer:IsShown() and (row.timer:GetText() or ""):find("%d"), case.label .. ": then a time: "
        .. tostring(row.timer:GetText()))
    local stats = T.GroupStat(row._members, row._def)
    H.eq(stats.nEst, case.target and 1 or 3, case.label .. ": for whoever it went out to")
    H.eq(stats.nMiss, 0, case.label .. ": with nobody called missing")
    H.check(stats.allHave == false, case.label .. ": nor everybody buffed")
    local r, g, b = row.timer:GetTextColor()
    H.eq(string.format("%.2f %.2f %.2f", r, g, b), string.format("%.2f %.2f %.2f", unpack(grey)),
        case.label .. ": in grey")
    WoW.secret, WoW.auraReadsThrow = false, false
    row = shadowRow()
    H.eq(T.GroupStat(row._members, row._def).nEst, 0, case.label .. ": a real reading ends the estimate")
end

-- With nobody ever read, one member buffed by hand is the only one with a time.
-- The row's clicks must reach the others, still on "?", before coming back to
-- them: r51 repeated the cast on the member just buffed (Codex on #177,
-- LibGroupBuffs #163, fixed in r52).
for _, click in ipairs({
    { known = { "SHADOW_SINGLE" }, button = "LeftButton", attribute = "unit1", label = "left click, no Prayer" },
    { known = { "SHADOW_SINGLE", "SHADOW_GROUP" }, button = "RightButton", attribute = "unit2",
        label = "right click, Prayer known" },
}) do
    for _, order in ipairs({
        { "player", "party1", "party2", "player" },
        { "party1", "player", "party2", "party1" },
        { "party2", "player", "party1", "party2" },
    }) do
        setup(click.known)
        Priestly_SetConfig("shadowMode", "always")
        T.engine:ClearRefusals()
        T.engine.cache, T.engine.castSeen = {}, nil
        WoW.secret, WoW.auraReadsThrow = true, true
        local function shadowRow()
            T.UpdateUI()
            for _, row in ipairs(T.rows()) do
                if row._active and row._def.id == "shadow" then return row end
            end
        end
        local names = { player = "Priest", party1 = "Warrior", party2 = "Mage" }
        local function castOn(unit)
            cast = cast + 1
            local guid = "Cast-" .. cast
            WoW.dispatch("UNIT_SPELLCAST_SENT", "player", names[unit], guid, H.SPELL.SHADOW_SINGLE)
            WoW.dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", guid, H.SPELL.SHADOW_SINGLE)
            WoW.now = WoW.now + 2
        end
        shadowRow()
        castOn(order[1])
        local aims = { order[1] }
        for i = 2, #order do
            local row = shadowRow()
            T.ui:RowPreClick(row, click.button)
            aims[i] = tostring(row:GetAttribute(click.attribute))
            if not names[aims[i]] then break end
            castOn(aims[i])
            T.ui:RowPostClick(row, click.button)
        end
        H.eq(table.concat(aims, " "), table.concat(order, " "),
            click.label .. ": after " .. order[1] .. " by hand, the row reaches the others first")
    end
end
WoW.secret, WoW.auraReadsThrow = false, false

-- The limits the README gives for that order, and what a member shows once
-- the time runs out (Codex on #177).
do
    local function shadowRow()
        T.UpdateUI()
        for _, row in ipairs(T.rows()) do
            if row._active and row._def.id == "shadow" then return row end
        end
    end
    local function start()
        setup({ "SHADOW_SINGLE" })
        Priestly_SetConfig("shadowMode", "always")
        T.engine:ClearRefusals()
        T.engine.cache, T.engine.castSeen = {}, nil
    end
    local function hide() WoW.secret, WoW.auraReadsThrow = true, true end
    local function castOn(name)
        cast = cast + 1
        WoW.dispatch("UNIT_SPELLCAST_SENT", "player", name, "Cast-" .. cast, H.SPELL.SHADOW_SINGLE)
        WoW.dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. cast, H.SPELL.SHADOW_SINGLE)
    end
    local function aim(row)
        T.ui:RowPreClick(row, "LeftButton")
        return row:GetAttribute("unit1")
    end

    start(); hide()
    H.eq(aim(shadowRow()), "player", "before the fight, the row aims at the first member")
    WoW.inCombat = true
    castOn("Priest")
    H.eq(aim(shadowRow()), "player", "in combat it keeps that target, just buffed or not")
    WoW.inCombat = false
    H.eq(aim(shadowRow()), "party1", "and after the fight it moves on")

    start()
    local def = shadowRow()._def
    T.engine.cache = {}
    WoW.SetAura("party1", H.NAME.SHADOW_SINGLE, 600, 100, H.SPELL.SHADOW_SINGLE)
    T.BuffRem("party1", def)        -- the only member ever read
    hide()
    castOn("Priest")
    H.eq(aim(shadowRow()), "party1", "a shorter time from a reading goes before a member on ?")

    start(); hide(); shadowRow()
    castOn("Warrior")
    local function shown()
        local row = shadowRow()
        T.UpdatePopover(row, row._members, row._def)
        for _, pr in ipairs(T.popRows()) do
            if pr._active and pr._unit == "party1" then
                return pr.timeTxt:GetText(), string.format("%.2f %.2f %.2f", pr.timeTxt:GetTextColor())
            end
        end
    end
    H.check((shown() or ""):find("%d"), "the member list shows the estimated time: " .. tostring(shown()))
    WoW.now = WoW.now + 7200
    local text, colour = shown()
    H.eq(text, "MISS", "once it runs out, MISS and not ?")
    H.eq(colour, string.format("%.2f %.2f %.2f",
        unpack(LibStub("LibGroupBuffs-1.0").UI.STATE_COLOUR.REMEMBERED)), "in the muted colour")

    -- A pet's name isn't unique, so a single cast on one is credited to nobody.
    -- A Prayer names no target: it reaches the pets with everyone else.
    for _, form in ipairs({ "SHADOW_SINGLE", "SHADOW_GROUP" }) do
        setup({ "SHADOW_SINGLE", "SHADOW_GROUP" })
        Priestly_SetConfig("shadowMode", "always")
        T.engine.cache, T.engine.castSeen = {}, nil
        WoW.SetUnit("partypet2", { name = "Water Elemental", guid = "Pet-WE" })
        hide(); T.UpdateUI()
        cast = cast + 1
        local target = form == "SHADOW_SINGLE" and "Water Elemental" or "Priest"
        WoW.dispatch("UNIT_SPELLCAST_SENT", "player", target, "Cast-" .. cast, H.SPELL[form])
        WoW.dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. cast, H.SPELL[form])
        T.UpdateUI()
        local listed
        for _, row in ipairs(T.rows()) do
            for _, m in ipairs(row._active and row._def.id == "shadow" and row._members or {}) do
                listed = listed or m.unit == "partypet2"
            end
        end
        H.check(listed, form .. ": the mage's pet is listed")
        local time = T.BuffRem("partypet2", def)
        H.eq(time > 0, form == "SHADOW_GROUP", form .. ": whether the pet gets an estimated time")
        WoW.units.partypet2 = nil
    end
    WoW.secret, WoW.auraReadsThrow = false, false
end

H.done("test_refusal")
