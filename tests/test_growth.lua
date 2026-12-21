------------------------------------------------------------
-- test_growth.lua - the edge of the window that stays put as rows come and go
-- (#120). The library moves the frame (LibGroupBuffs' own tests cover that);
-- this checks what Priestly passes it and what it does to a saved position.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_growth.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")

local function settle()
    WoW.flushTimers()
    WoW.flushTimers()
end

-- Where an anchor puts the frame's edges, measured from its anchor point on the
-- screen: left, top, bottom.
local function edges(point, x, y, width, height)
    local fx = point:find("LEFT") and 0 or point:find("RIGHT") and 1 or 0.5
    local fy = point:find("TOP") and 1 or point:find("BOTTOM") and 0 or 0.5
    return x - fx * width, y + (1 - fy) * height, y - fy * height
end

-- One session in a party whose Shadow Protection row comes and goes with
-- shadowMode. The addon loads once a process, so a /reload is the window with no
-- place of its own yet: closed, unanchored, and not remembered as placed.
local T = H.loadAddon()
local main
local function session(account)
    WoW.inCombat = false
    T.ui:Close()
    if T.mainFrame() then T.mainFrame():ClearAllPoints() end
    T.ui.moved = false
    WoW.reset()
    PriestlyAccountDB, PriestlyDB = account, nil
    H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE", "SHADOW_SINGLE" })
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
    WoW.groupMembers = 2
    WoW.dispatch("PLAYER_LOGIN")
    settle()
    main = T.mainFrame()
end
local function where()
    local point, _, relPoint, x, y = main:GetPoint()
    local left, top, bottom = edges(point, x, y, main:GetWidth(), main:GetHeight())
    return left, top, bottom, relPoint
end
local function set(key, value)
    Priestly._testOptions.host.SetConfig(key, value)
    settle()
end
local function same(a, b, why) H.near(a, b, 0.001, why) end

------------------------------------------------------------
-- Upgrading: a position saved by its centre, or by any other point
------------------------------------------------------------

for _, scale in ipairs({ 1, 1.5 }) do
    for _, direction in ipairs({ "down", "up" }) do
        for _, p in ipairs({ { "CENTER", "CENTER", 40, -60 }, { "RIGHT", "RIGHT", -120, 30 },
            { "TOP", "TOP", 5, -200 }, { "BOTTOMRIGHT", "BOTTOMRIGHT", -20, 90 } })
        do
            local name = p[1] .. ", " .. direction .. ", at " .. scale .. ": "
            session({ pos = { point = p[1], relPoint = p[2], x = p[3], y = p[4] },
                shadowMode = "detect", frameScale = scale, growDirection = direction })
            local left, top, bottom, relPoint = where()
            local wasLeft, wasTop, wasBottom = edges(p[1], p[3], p[4], main:GetWidth(), main:GetHeight())
            same(left, wasLeft, name .. "the window opens where it was saved, across")
            same(top, wasTop, name .. "its top too")
            same(bottom, wasBottom, name .. "and its bottom")
            H.eq(relPoint, p[2], name .. "against the same part of the screen")
            local saved = PriestlyAccountDB.pos
            H.eq(saved.point, direction == "up" and "BOTTOMLEFT" or "TOPLEFT", name .. "saved by the edge that stays")

            -- A row more: one edge moves.
            local height = main:GetHeight()
            set("shadowMode", "always")
            H.check(main:GetHeight() > height, name .. "Shadow Protection adds a row")
            local _, top2, bottom2 = where()
            if direction == "down" then
                same(top2, top, name .. "the top stays")
                H.check(bottom2 < bottom, name .. "and the bottom moves down")
            else
                same(bottom2, bottom, name .. "the bottom stays")
                H.check(top2 > top, name .. "and the top moves up")
            end

            -- A /reload, with the extra row still there.
            session(PriestlyAccountDB)
            local _, top3, bottom3 = where()
            same(direction == "down" and top3 or bottom3, direction == "down" and top or bottom,
                name .. "the same edge after a /reload")
        end
    end
end

------------------------------------------------------------
-- Turning it round, minimizing, dragging, resetting
------------------------------------------------------------

session({ pos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 0 }, shadowMode = "always" })
H.eq(PriestlyAccountDB.growDirection, "down", "an older account grows down")
local _, top, bottom = where()
set("growDirection", "up")
local _, top2, bottom2 = where()
same(top2, top, "changing it moves nothing")
same(bottom2, bottom, "either way")
T.ui:SetMinimized(true)
settle()
same(select(3, where()), bottom, "minimized, the bottom stays")
T.ui:SetMinimized(false)
settle()
same(select(2, where()), top, "and restoring brings the same window back")

T.ui:DragStart()
main:ClearAllPoints()
main:SetPoint("RIGHT", UIParent, "RIGHT", -50, 10)
local left
left, top, bottom = where()
T.ui:DragStop()
H.eq(PriestlyAccountDB.pos.point, "BOTTOMLEFT", "a drag is saved by the edge that stays")
local left2
left2, top2, bottom2 = where()
same(left2, left, "without moving what was dropped")
same(bottom2, bottom, "on either axis")

SlashCmdList["PRIESTLY"]("reset")
H.eq(PriestlyAccountDB.pos, nil, "/priestly reset forgets the position")
_, _, bottom = where()
set("shadowMode", "detect")
same(select(3, where()), bottom, "and the edge still holds from the default spot")
H.eq(PriestlyAccountDB.pos, nil, "which isn't saved as a choice")

-- In combat nothing moves until the fight ends.
WoW.inCombat = true
_, top, bottom = where()
set("growDirection", "down")
set("shadowMode", "always")
_, top2, bottom2 = where()
same(top2, top, "in combat the window stays as it is")
same(bottom2, bottom, "both edges")
WoW.inCombat = false
WoW.dispatch("PLAYER_REGEN_ENABLED")
settle()
_, top2, bottom2 = where()
same(top2, top, "after the fight the top is the edge that stays")
H.check(bottom2 < bottom, "and the new row goes below")
H.eq(#WoW.blockedCalls + #WoW.combatWrites, 0, "with no protected action in combat")

H.done("test_growth")
