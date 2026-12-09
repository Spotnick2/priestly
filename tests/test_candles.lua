------------------------------------------------------------
-- test_candles.lua - one candle per Prayer the priest knows (#49).
--
-- Every Prayer burns a candle: Fortitude rank 1 a Holy Candle (17028);
-- Fortitude rank 2+, Spirit and Shadow Protection a Sacred one (17029). The
-- footer used to decide from Fortitude's rank alone, so a priest at 56-59
-- (Shadow Prayer known, Fortitude still rank 1) saw Holy Candles counted while
-- the Shadow Prayer spent Sacred ones. Ported from Buffy's
-- tests/test_merchant.lua (b55379f), plus the cases Priestly's own rules add.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_candles.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T = H.loadAddon()

local HOLY, SACRED, FEATHER = 17028, 17029, 17056

-- `prayers` maps a Prayer key to the rank subtext its spellbook entry shows.
local function setup(prayers, config)
    WoW.reset()
    PriestlyAccountDB = nil
    Priestly_EnsureDefaults()
    for key, value in pairs(config or {}) do Priestly_SetConfig(key, value) end
    H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE", "SHADOW_SINGLE" })
    for key, subText in pairs(prayers or {}) do
        WoW.Know(H.SPELL[key], H.NAME[key], subText)
    end
    T.RefreshSpellData()
end

local function candles()
    local ids = {}
    for _, id in ipairs(T.CandleItems()) do ids[#ids + 1] = tostring(id) end
    return table.concat(ids, ",")
end

setup()
H.eq(candles(), "", "no Prayer known, no candle")

-- Buffy's case: the level 56-59 priest.
setup({ FORT_GROUP = "Rank 1", SHADOW_GROUP = "Rank 1" })
H.eq(candles(), HOLY .. "," .. SACRED, "Fortitude rank 1 and the Shadow Prayer need both candles")

-- And the footer draws both, then Levitate's feather.
WoW.Know(1706, "Levitate")
local footer = {}
for _, item in ipairs(T.FooterItems()) do footer[#footer + 1] = tostring(item.itemID) end
H.eq(table.concat(footer, ","), HOLY .. "," .. SACRED .. "," .. FEATHER,
    "the footer lists each candle once, then the feather")
WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
WoW.SetUnit("party1", { name = "Zoruka Mortalis", guid = "P1", class = "WARRIOR" })
WoW.groupMembers = 2
T.UpdateUI()
H.check(T.footerButton(HOLY) ~= nil and T.footerButton(SACRED) ~= nil,
    "and draws a button for each candle")

setup({ FORT_GROUP = "Rank 2" })
H.eq(candles(), tostring(SACRED), "Fortitude rank 2 needs only the Sacred Candle")

setup({ FORT_GROUP = "Rank 2", SHADOW_GROUP = "Rank 1", SPIRIT_GROUP = "Rank 1" })
H.eq(candles(), tostring(SACRED), "a candle three Prayers burn is listed once")

-- Fortitude and Spirit count only while their row is tracked, as in Buffy.
setup({ FORT_GROUP = "Rank 1" }, { trackFort = false })
H.eq(candles(), "", "an untracked Fortitude asks for no candle")

setup({ SPIRIT_GROUP = "Rank 1" }, { trackSpirit = false })
H.eq(candles(), "", "an untracked Spirit asks for no candle")

-- Spirit burns a Sacred Candle at any rank, so knowing it is the condition:
-- a subtext with no number in it must not hide the candle.
setup({ SPIRIT_GROUP = "Rang eins" })
H.eq(candles(), tostring(SACRED), "a tracked Spirit with an unreadable rank still needs Sacred")

-- Shadow has no "off": every mode can bring its row up.
for _, mode in ipairs({ "always", "detect", "instance" }) do
    setup({ SHADOW_GROUP = "Rank 1" }, { trackFort = false, trackSpirit = false, shadowMode = mode })
    H.eq(candles(), tostring(SACRED), "the Shadow Prayer needs Sacred in " .. mode .. " mode")
end

-- An unreadable Fortitude rank names no Fortitude candle (#64), but does not
-- take away the one another Prayer burns.
setup({ FORT_GROUP = "Rang zwei", SHADOW_GROUP = "Rank 1" })
H.eq(candles(), tostring(SACRED), "an unreadable Fortitude rank leaves the Shadow Prayer's candle")

-- The warning says the candle, not the whole counter, is missing.
T.ResetWarnings()
local before = #WoW.messages
Priestly_PrintSpellReport()
local said = table.concat(WoW.messages, " ", before + 1, #WoW.messages)
H.check(said:find("candles your other Prayers burn still are", 1, true),
    "/priestly help says the other candles are still counted: " .. said)

-- With Fortitude untracked its rank picks nothing, so an unreadable one is
-- not worth the once-a-session warning, and must not spend it: turning
-- Fortitude on later is when it matters (PR #152 Codex review).
setup({ FORT_GROUP = "Rang zwei" }, { trackFort = false })
T.ResetWarnings()
WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
before = #WoW.messages
WoW.dispatch("PLAYER_LOGIN")
said = table.concat(WoW.messages, " ", before + 1, #WoW.messages)
H.check(not said:find("which candle it burns", 1, true),
    "no rank warning at login while Fortitude is untracked: " .. said)

before = #WoW.messages
Priestly_PrintSpellReport()
said = table.concat(WoW.messages, " ", before + 1, #WoW.messages)
H.check(said:find("rank unreadable", 1, true), "/priestly help still names the rank: " .. said)
H.check(said:find("turned off, so its candle is not counted anyway", 1, true),
    "and says the candle would not be counted anyway: " .. said)

before = #WoW.messages
Priestly_SetConfig("trackFort", true)
said = table.concat(WoW.messages, " ", before + 1, #WoW.messages)
H.check(said:find("which candle it burns", 1, true),
    "turning Fortitude on is when the warning comes: " .. said)

H.done("test_candles")
