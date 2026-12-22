------------------------------------------------------------
-- test_preview.lua - the test window, /priestly test (#121), ported from
-- Buffy's test_preview.lua: five or eight full groups nobody is in, no row that
-- casts, nothing saved, and the real window back under its usual rules.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_preview.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T = H.loadAddon()
local ui = T.ui
local slash = SlashCmdList["PRIESTLY"]

local function settle()
    WoW.flushTimers()
    WoW.flushTimers()
end
local function saidBy(fn)
    local before = #WoW.messages
    fn()
    return table.concat(WoW.messages, " | ", before + 1, #WoW.messages)
end

-- A priest's login, alone or with `others` in the party.
local function login(others, account, character)
    WoW.inCombat = false
    slash("test off")
    ui:Close()
    WoW.reset()
    PriestlyAccountDB, PriestlyDB = account, character
    H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP", "SPIRIT_SINGLE", "SHADOW_SINGLE" })
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
    for i = 1, others or 0 do
        WoW.SetUnit("party" .. i, { name = "Friend " .. i, guid = "P" .. i, class = "MAGE" })
    end
    WoW.groupMembers = (others or 0) > 0 and others + 1 or 0
    WoW.dispatch("PLAYER_LOGIN")
    settle()
end

-- What the window shows: "fort 5, spirit 5", and every unit named on it.
local function shown()
    local rows, units = 0, {}
    for _, r in ipairs(ui.rows) do
        if r._active then
            rows = rows + 1
            for _, m in ipairs(r._members) do units[m.unit] = true end
        end
    end
    return rows, units
end
local function hasFakes()
    local _, units = shown()
    for unit in pairs(units) do if unit:find("preview", 1, true) then return true end end
    return false
end

-- Every secure attribute a click could use, over both pools.
local ATTRS = { "type1", "spell1", "unit1", "type2", "spell2", "unit2" }
local function armed()
    local found = {}
    for _, pool in ipairs({ ui.rows, ui.popRows }) do
        for i, button in ipairs(pool) do
            for _, attr in ipairs(ATTRS) do
                if button:GetAttribute(attr) ~= nil then found[#found + 1] = i .. ":" .. attr end
            end
        end
    end
    return table.concat(found, " ")
end

-- The saved tables as text: equal text, nothing written.
local function dump(value)
    if type(value) ~= "table" then return tostring(value) end
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = tostring(key) end
    table.sort(keys)
    for i, key in ipairs(keys) do keys[i] = key .. "=" .. dump(value[key]) end
    return "{" .. table.concat(keys, ",") .. "}"
end
local function saved() return dump(PriestlyAccountDB) .. dump(PriestlyDB) end

login(0)

------------------------------------------------------------
-- Alone, with no window open
------------------------------------------------------------

H.eq(ui:IsVisible(), false, "alone, no window")
local before = saved()
local said = saidBy(function() slash("test") end)
settle()
H.check(ui:IsPreview() and ui:IsVisible() and T.mainFrame():IsShown(), "/priestly test opens the test window")
H.check(said:find("5 full groups", 1, true) and said:find("/priestly test off", 1, true),
    "and says how to leave it: " .. said)
H.eq((shown()), 15, "five groups, a row per buff, known or not")
H.eq(hasFakes(), true, "of people nobody grouped with")
H.eq(armed(), "", "and no row can cast")
local footer = 0
for _, btn in ipairs(ui.footerBtns) do if btn:IsShown() then footer = footer + 1 end end
H.eq(footer, 2, "with a sample of the candle and feather counters")

slash("test 8")
H.eq((shown()), 24, "/priestly test 8 shows eight")
slash("test 5")
H.eq((shown()), 15, "and test 5 goes back to five")

-- Hovering, opening the member list and clicking: what a player does in it.
for _, r in ipairs(ui.rows) do
    if r._active then
        for _, script in ipairs({ "OnEnter", "PreClick", "PostClick", "OnLeave" }) do
            if r._scripts[script] then r._scripts[script](r, "LeftButton", true) end
        end
    end
end
ui:UpdatePopover(ui.rows[1], ui.rows[1]._members, ui.rows[1]._def)
for _, pr in ipairs(ui.popRows) do
    if pr._active and pr._scripts.PreClick then pr._scripts.PreClick(pr, "LeftButton", true) end
end
H.eq(armed(), "", "hovering and clicking arm nothing, in the rows or the member list")

-- The events of a session change nothing in it.
for _, event in ipairs({ { "UNIT_AURA", "player", { isFullUpdate = true } }, { "SPELLS_CHANGED" }, { "READY_CHECK" },
    { "GROUP_ROSTER_UPDATE" }, { "BAG_UPDATE", 0 }, { "UNIT_PET", "player" }, { "ZONE_CHANGED_NEW_AREA" },
    { "PLAYER_ENTERING_WORLD", false, false } })
do
    WoW.dispatch(unpack(event))
    settle()
    H.check(ui:IsVisible() and T.mainFrame():IsShown() and (shown()) == 15 and hasFakes() and armed() == "",
        event[1] .. " leaves the test window as it is")
end
H.eq(saved(), before, "nothing is saved by any of it")
H.check(saidBy(function() slash("test 6") end):find("/priestly test 8", 1, true), "another number says what to type")
H.eq((shown()), 15, "and changes nothing")

slash("test off")
settle()
H.check(not ui:IsPreview() and not ui:IsVisible() and not T.mainFrame():IsShown(), "test off: no window again, alone")
H.eq(saved(), before, "and still nothing is saved")
H.eq(saidBy(function() slash("test off") end), "", "test off with no test does nothing")
slash("test")
slash("test")
H.check(not ui:IsPreview(), "a second /priestly test ends it too")

------------------------------------------------------------
-- In a group: the real window comes back, castable
------------------------------------------------------------

login(2)
local rows = shown()
local live = armed()
H.check(rows > 0 and live ~= "", "the group's window, with rows that cast")
slash("test 8")
H.eq(armed(), "", "the test takes every cast off the buttons")
slash("test off")
settle()
H.eq((shown()), rows, "test off brings the group's rows back")
H.eq(hasFakes(), false, "with nobody invented among them")
H.eq(armed(), live, "casting as before")

-- Closed by hand: the test doesn't reopen it.
slash("hide")
slash("test")
H.eq(ui:IsVisible(), true, "a closed window can still be tested")
slash("test off")
settle()
H.eq(ui:IsVisible(), false, "and stays closed afterwards")
H.eq(Priestly_WindowVisible(), false, "as this character left it")

-- Members coming and going leave a closed window closed, joining a group doesn't.
slash("test")
WoW.SetUnit("party3", { name = "Friend 3", guid = "P3", class = "MAGE" })
WoW.groupMembers = 4
WoW.dispatch("GROUP_ROSTER_UPDATE")
slash("test off")
settle()
H.eq(ui:IsVisible(), false, "someone joining the group during a test leaves it closed")
slash("test")
WoW.dispatch("GROUP_JOINED")
WoW.dispatch("GROUP_ROSTER_UPDATE")
H.eq(hasFakes(), true, "joining a group during a test doesn't disturb it")
slash("test 8")     -- another size is the same test: what happened in it still counts
slash("test off")
settle()
H.check(ui:IsVisible() and not hasFakes(), "and the window opens on that group when the test ends")
H.eq(Priestly_WindowVisible(), true, "as joining always does")

-- Leaving the group during the test.
slash("test")
WoW.groupMembers = 0
WoW.dispatch("GROUP_ROSTER_UPDATE")
slash("test off")
settle()
H.check(not ui:IsVisible() and not T.mainFrame():IsShown(), "the group left meanwhile: no window")

------------------------------------------------------------
-- Other commands, settings, and spells learned meanwhile
------------------------------------------------------------

login(2)
for _, cmd in ipairs({ "help", "config", "pos", "show" }) do
    slash("test")
    slash(cmd)
    settle()
    H.check(not ui:IsPreview() and ui:IsVisible() and not hasFakes(),
        "/priestly " .. cmd .. " ends the test first, then does its work")
end
slash("test")
slash("hide")
settle()
H.check(not ui:IsPreview() and not ui:IsVisible(), "/priestly hide ends it and closes the window")
H.eq(Priestly_WindowVisible(), false, "for good, as always")
slash("show")

-- The bare command toggles the real window, as it is without the test: in a group,
-- alone, and after what changed during the test.
local function toggled(others, setup, during, account)
    login(others, account)
    setup()
    settle()
    slash("test")
    if during then during() end
    slash("")
    settle()
    H.check(not ui:IsPreview() and not (ui:IsVisible() and hasFakes()), "a bare /priestly ends the test")
    H.eq(T.mainFrame():IsShown(), ui:IsVisible(), "and the frame agrees with the state")
    return ui:IsVisible()
end
local function nothing() end
local function hide() slash("hide") end
H.eq(toggled(2, nothing), false, "a bare /priestly in a test closes a window that was open")
H.eq(Priestly_WindowVisible(), false, "for good, like any toggle")
H.eq(toggled(2, hide), true, "and opens one that was closed")
H.eq(toggled(0, nothing, nil, { showSolo = true }), false, "alone, with Show while solo, it closes the window")
H.eq(toggled(0, hide, nil, { showSolo = true }), true, "or opens it")
H.eq(toggled(0, nothing), false, "alone without it there is none to open")
H.eq(toggled(2, hide, function()
    WoW.dispatch("GROUP_JOINED")
    WoW.dispatch("GROUP_ROSTER_UPDATE")
end), false, "a group joined during the test opens the window, so the toggle closes it")
H.eq(toggled(2, nothing, function()
    WoW.groupMembers = 0
    WoW.dispatch("GROUP_ROSTER_UPDATE")
end), false, "the group left during the test: no window")
H.eq(Priestly_WindowVisible(), true, "and the toggle, finding none, asked for one")
login(2)

local host = Priestly._testOptions.host
slash("test")
host.SetConfig("frameScale", 1.5)
host.SetConfig("frameAlpha", 0.5)
host.SetConfig("trackSpirit", false)
settle()
H.check(ui:IsPreview() and (shown()) == 15 and armed() == "", "a setting changed meanwhile redraws the test window")
H.near(T.mainFrame():GetScale(), 1.5, 0.001, "at its new size")
slash("test off")
settle()
for _, r in ipairs(ui.rows) do
    if r._active then H.check(r._def.id ~= "spirit", "and the real window has the new settings") end
end

-- "Show while solo" opens or closes the window: the test window must survive it,
-- and the choice count once it ends.
login(0, nil, { visible = false })
slash("test")
host.SetConfig("showSolo", true)
settle()
H.check(ui:IsPreview() and (shown()) == 15, "ticking Show while solo leaves the test window up")
H.eq(Priestly_WindowVisible(), false, "and waits")
slash("test off")
settle()
H.check(ui:IsVisible() and not hasFakes(), "then opens the real one")
H.eq(Priestly_WindowVisible(), true, "as ticking it does")
slash("test")
host.SetConfig("showSolo", false)
settle()
H.check(ui:IsPreview() and ui:IsVisible(), "unticking it doesn't close the test window")
slash("test off")
settle()
H.eq(ui:IsVisible(), false, "but closes the real one")

-- Alone with the option already on: the solo window comes back.
login(0, { showSolo = true })
H.eq(ui:IsVisible(), true, "alone, with Show while solo, there is a window")
slash("test")
slash("test off")
settle()
H.check(ui:IsVisible() and not hasFakes(), "and it comes back after a test")

-- A vendor is still a vendor.
do
    local ns, visits = T.ns, {}
    local restock, report = ns.RestockReagents, ns.ReportRestock
    ns.RestockReagents = function() visits[#visits + 1] = "restock" end
    ns.ReportRestock = function() visits[#visits + 1] = "report" end
    slash("test")
    WoW.dispatch("MERCHANT_SHOW")
    WoW.dispatch("BAG_UPDATE_DELAYED")
    slash("test off")
    ns.RestockReagents, ns.ReportRestock = restock, report
    H.eq(table.concat(visits, " "), "restock report", "candles are bought and reported during a test")
end

-- What the dropped events would have cleared: readings over an hour old, and a
-- refusal whose blocking buff may have ended.
login(2)
H.check(T.auraCache().P2 ~= nil, "a member's buffs are remembered")
slash("test")
WoW.groupMembers = 2
WoW.units.party2 = nil
WoW.dispatch("GROUP_ROSTER_UPDATE")
WoW.now = WoW.now + 3700
T.engine.refusals = { byKey = { P1 = {} }, casts = {} }
slash("test off")
H.eq(T.auraCache().P2, nil, "an old reading of someone who left is dropped when the test ends")
H.eq(T.engine.refusals, nil, "and so are refused casts")
settle()

login(2)
slash("test")
WoW.Know(H.SPELL.SPIRIT_GROUP, H.NAME.SPIRIT_GROUP, "Rank 1")
WoW.itemCounts[17029] = 5
WoW.dispatch("SPELLS_CHANGED")
slash("test off")
settle()
local spirit
for _, r in ipairs(ui.rows) do if r._active and r._def.id == "spirit" then spirit = r end end
H.eq(spirit and spirit:GetAttribute("spell1"), H.NAME.SPIRIT_GROUP, "a Prayer learned during a test is cast after it")

------------------------------------------------------------
-- Combat: it can't start, it can't end yet, and nothing protected is touched
------------------------------------------------------------

login(2)
WoW.inCombat = true
said = saidBy(function() slash("test") end)
H.check(not ui:IsPreview() and said:find("outside combat", 1, true), "it doesn't start in combat, and says so: " .. said)
WoW.inCombat = false
slash("test")
WoW.inCombat = true
WoW.dispatch("PLAYER_REGEN_DISABLED")
for _, cmd in ipairs({ "test off", "hide", "reset" }) do
    said = saidBy(function() slash(cmd) end)
    H.check(ui:IsPreview() and said:find("when you leave combat", 1, true), cmd .. " in combat waits, and says so: " .. said)
end
H.check(Priestly_WindowVisible() ~= false, "and none has done anything yet")
WoW.dispatch("GROUP_ROSTER_UPDATE")
settle()
H.eq(armed(), "", "nothing is armed in the fight")
WoW.inCombat = false
WoW.dispatch("PLAYER_REGEN_ENABLED")
settle()
H.check(not ui:IsPreview() and not ui:IsVisible(), "and what was asked is done when it ends")

-- What each command does once the fight ends. `commands` are typed in it, in order.
local function afterFight(commands, setup)
    login(2, { pos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 300, y = -200 } })
    if setup then setup() settle() end
    slash("test")
    WoW.inCombat = true
    WoW.dispatch("PLAYER_REGEN_DISABLED")
    local reply = saidBy(function() for _, cmd in ipairs(commands) do slash(cmd) end end)
    settle()
    H.check(ui:IsPreview(), table.concat(commands, ", ") .. ": the test window stays up in the fight")
    WoW.inCombat = false
    local after = saidBy(function() WoW.dispatch("PLAYER_REGEN_ENABLED") settle() end)
    H.check(not ui:IsPreview() and not (ui:IsVisible() and hasFakes()), table.concat(commands, ", ") .. ": and goes when it ends")
    H.eq(T.mainFrame():IsShown(), ui:IsVisible(), "with the frame as the state says")
    return ui:IsVisible(), after, reply
end
local reply
H.eq((afterFight({ "test off" })), true, "test off in combat: the real window is back after the fight")
H.check(armed() ~= "", "and casts")
H.eq((afterFight({ "test off" }, hide)), false, "or stays closed, if it was")
_, _, reply = afterFight({ "test off" })
H.eq(reply:find("runs then", 1, true), nil, "and nothing else is announced: " .. reply)
rows, said, reply = afterFight({ "hide" })
H.eq(rows, false, "hide in combat: the window is closed after the fight")
H.eq(Priestly_WindowVisible(), false, "and stays so")
H.check(reply:find("/priestly hide|r runs then", 1, true), "as it said: " .. reply)
H.eq((afterFight({ "hide", "test off" })), false, "test off after it changes nothing to that")
H.eq((afterFight({ "show" }, hide)), true, "show in combat: a closed window is open after it")
H.eq((afterFight({ "" })), false, "the bare command: an open window is closed")
H.eq((afterFight({ "" }, hide)), true, "and a closed one open")
rows, said = afterFight({ "reset" })
H.check(rows and said:find("Window position reset.", 1, true), "reset in combat: done after it, and said: " .. said)
local reset = dump(PriestlyAccountDB.pos)
login(2, { pos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 300, y = -200 } })
slash("reset")
settle()
H.eq(reset, dump(PriestlyAccountDB.pos), "with the position a reset leaves")
rows, said = afterFight({ "reset", "hide" })
H.check(not rows and said:find("Window position reset.", 1, true), "two commands both count")
H.eq((afterFight({ "nonsense" })), false, "an unknown word toggles the window, so it waits too")

-- A drag released in the fight is finished by the library when it ends, and saves a
-- position. A waiting reset comes after that, so it is the one that holds (#173).
local function dragged(command)
    login(2, { pos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 300, y = -200 } })
    ui:DragStart()
    slash("test")
    WoW.inCombat = true
    ui:DragStop()
    slash(command)
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    settle()
    H.check(not ui:IsPreview(), command .. " and a drag released in the fight: the test ends")
    return dump(PriestlyAccountDB.pos)
end
H.check(dragged("test off") ~= "nil", "the drag has a position to save")
H.eq(dragged("reset"), reset, "and a reset typed in the fight holds")

-- The other commands aren't about the real window: in combat they act at once, as
-- without a test, leave it up, and leave nothing for after the fight (#173).
do
    local openConfig, opened = Priestly_OpenConfig, 0
    Priestly_OpenConfig = function() opened = opened + 1 end
    login(2)
    slash("test")
    WoW.inCombat = true
    said = saidBy(function()
        for _, cmd in ipairs({ "help", "pos", "config", "options", "settings", "opt" }) do slash(cmd) end
    end)
    H.check(said:find("Commands:", 1, true) and said:find("position diagnostic", 1, true),
        "help and pos in combat during a test print at once")
    H.eq(opened, 4, "the options open at once, by each name")
    H.eq(said:find("when you leave combat", 1, true), nil, "with no word of waiting")
    WoW.inCombat = false
    said = saidBy(function() WoW.dispatch("PLAYER_REGEN_ENABLED") settle() end)
    H.eq(said, "", "nothing is said again after the fight")
    H.eq(opened, 4, "or done again")
    H.check(ui:IsPreview() and (shown()) == 15, "and the test goes on")
    Priestly_OpenConfig = openConfig
end

-- adopt replaces the saved position too, so it is a command about the window: run
-- during the test, the rebuild after it would save the real window's own place over
-- the adopted one, for a growth changed meanwhile or a drag (Codex P2 on #174).
local OLD = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 700, y = -90 }
local function adopting(during, fight)
    ui:Close()
    T.mainFrame():ClearAllPoints()      -- a fresh session: the window has no place yet
    ui.moved = false
    login(2, { pos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 300, y = -200 }, growDirection = "down",
        frameAlpha = 0.5 }, { pos = OLD, frameAlpha = 0.7 })
    H.eq(PriestlyAccountDB.pos.x, 300, "the account's own position, before it adopts")
    if during == "drag" then ui:DragStart() end
    slash("test")
    if during == "growth" then host.SetConfig("growDirection", "up") end
    if fight then
        WoW.inCombat = true
        if during == "drag" then ui:DragStop() end
        said = saidBy(function() slash("adopt") end)
        H.check(ui:IsPreview() and said:find("/priestly adopt|r runs then", 1, true), "adopt waits: " .. said)
        H.eq(PriestlyAccountDB.frameAlpha, 0.5, "and has changed nothing yet")
        WoW.inCombat = false
        said = saidBy(function() WoW.dispatch("PLAYER_REGEN_ENABLED") settle() end)
    else
        said = saidBy(function() slash("adopt") settle() end)
    end
    H.check(not ui:IsPreview() and said:find("old settings on every character", 1, true), "then adopts: " .. said)
    H.eq(PriestlyAccountDB.frameAlpha, 0.7, "the old settings")
    slash("test off")       -- had the test gone on, its end must not lose them either
    settle()
    H.eq(dump(PriestlyAccountDB.pos), dump(OLD), "and the old position, "
        .. (fight and "in a fight" or "out of combat") .. ", with " .. during)
end
for _, during in ipairs({ "nothing", "growth" }) do adopting(during, false) end
for _, during in ipairs({ "nothing", "growth", "drag" }) do adopting(during, true) end
login(2)

-- A fight during a test nobody asked to end: it goes on, with what changed in it.
slash("test")
WoW.inCombat = true
host.SetConfig("frameScale", 1.2)
settle()
WoW.inCombat = false
WoW.dispatch("PLAYER_REGEN_ENABLED")
settle()
H.check(ui:IsPreview() and (shown()) == 15, "a fight doesn't end the test")
H.near(T.mainFrame():GetScale(), 1.2, 0.001, "and a setting changed in it applies after")
slash("test off")
settle()
H.eq(#WoW.combatWrites, 0, "no secure attribute was written in combat")
H.eq(#WoW.blockedCalls, 0, "and nothing protected was touched")

------------------------------------------------------------
-- The saved position: the test window never rewrites it (#120)
------------------------------------------------------------

-- Saved before the window had a fixed edge, by its centre. The library turns it
-- into the fixed edge's from the size on screen, and eight groups' isn't it.
local pos = { point = "CENTER", relPoint = "CENTER", x = 40, y = -60 }
login(0, { pos = pos })
slash("test 8")
settle()
slash("test off")
settle()
H.eq(dump(PriestlyAccountDB.pos), dump(pos), "a position saved by an older version is left as it was")

-- And the real window opens where it would have without the test, in every way: a
-- position saved by its centre, by an edge, or none, growing either way, after one
-- test or two. Each case is a fresh session, in which the window has not opened yet.
local function firstOpening(tests, position, direction)
    ui:Close()
    if T.mainFrame() then T.mainFrame():ClearAllPoints() end
    ui.moved = false
    login(0, { pos = position and { point = position[1], relPoint = position[2], x = position[3], y = position[4] },
        growDirection = direction })
    for _ = 1, tests do
        slash("test 8")
        settle()
        slash("test off")
        settle()
    end
    WoW.SetUnit("party1", { name = "Friend", guid = "P1", class = "MAGE" })
    WoW.groupMembers = 2
    WoW.dispatch("GROUP_JOINED")
    WoW.dispatch("GROUP_ROSTER_UPDATE")
    settle()
    local point, _, relPoint, x, y = T.mainFrame():GetPoint()
    return string.format("%s %s %.2f %.2f saved %s", point, relPoint, x, y, dump(PriestlyAccountDB.pos))
end
for _, position in ipairs({ { "CENTER", "CENTER", 40, -60 }, { "TOPLEFT", "TOPLEFT", 300, -200 }, false }) do
    for _, direction in ipairs({ "down", "up" }) do
        local without = firstOpening(0, position, direction)
        for tests = 1, 2 do
            H.eq(firstOpening(tests, position, direction), without,
                "the first opening after " .. tests .. " test(s), " .. (position and position[1] or "no position")
                .. ", " .. direction .. ", is the one without")
        end
    end
end

-- Once the real window has opened, a test leaves its place alone, the edge that
-- stays included: a row more since it opened, with no saved position to go back to.
H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP", "SPIRIT_SINGLE", "SHADOW_SINGLE" })
host.SetConfig("shadowMode", "always")
settle()
local function place()
    local point, _, relPoint, x, y = T.mainFrame():GetPoint()
    return string.format("%s %s %.2f %.2f", point, relPoint, x, y)
end
local was = place()
slash("test 8")
slash("test off")
settle()
H.eq(place(), was, "a test over an open window brings it back in place")

-- What moves the window does the same with a test around it as without: a growth
-- chosen meanwhile, in combat or not, and a reset typed in it, which ends it. From a
-- saved position and from none, at full height and minimized.
local function moved(tested, position, from, act, minimized)
    ui:SetMinimized(false)
    firstOpening(0, position, from)
    ui:SetMinimized(minimized)
    settle()
    if tested then slash("test 5") slash("test 8") settle() end
    act(tested)
    if tested then slash("test off") end
    settle()
    return place() .. string.format(" size %.2f saved %s", T.mainFrame():GetHeight(), dump(PriestlyAccountDB.pos))
end
local other = { down = "up", up = "down" }
for _, position in ipairs({ { "TOPLEFT", "TOPLEFT", 300, -200 }, false }) do
    for _, from in ipairs({ "down", "up" }) do
        for name, act in pairs({
            ["a new growth"] = function() host.SetConfig("growDirection", other[from]) end,
            ["a new growth in combat"] = function()
                WoW.inCombat = true
                host.SetConfig("growDirection", other[from])
                settle()
                WoW.inCombat = false
                WoW.dispatch("PLAYER_REGEN_ENABLED")
                settle()
            end,
            ["a new size"] = function() host.SetConfig("frameScale", 1.5) end,
            ["a reset"] = function() slash("reset") end,
            ["a reset while closed"] = function() slash("hide") slash("reset") slash("show") end,
        }) do
            for _, minimized in ipairs({ false, true }) do
                local with = moved(true, position, from, act, minimized)
                H.eq(with, moved(false, position, from, act, minimized), name .. " during a test, from " .. from
                    .. (position and "" or ", no position saved") .. (minimized and ", minimized" or "")
                    .. ": the window is where it would be without one")
            end
        end
        ui:SetMinimized(false)
    end
end

-- And a reset typed in a test run before the window ever opened.
local function resetFirst(tested)
    ui:Close()
    T.mainFrame():ClearAllPoints()
    T.mainFrame():SetSize(0, 0)
    ui.moved = false
    login(0, { pos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 300, y = -200 } })
    if tested then slash("test 5") slash("test 8") settle() end
    slash("reset")
    WoW.SetUnit("party1", { name = "Friend", guid = "P1", class = "MAGE" })
    WoW.groupMembers = 2
    WoW.dispatch("GROUP_JOINED")
    WoW.dispatch("GROUP_ROSTER_UPDATE")
    settle()
    return place() .. dump(PriestlyAccountDB.pos)
end
H.eq(resetFirst(true), resetFirst(false), "a reset in a test before the first opening is the same as without")

H.done("test_preview")
