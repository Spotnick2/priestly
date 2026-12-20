------------------------------------------------------------
-- test_merchant.lua - buying candles at a vendor (#122, PriestlyRestock.lua).
--
-- Buffy's tests/test_merchant.lua (e8f0f9a), ported. What to buy is Buffy's
-- F.PlanRestock over LibGroupBuffs r49's facts; what is Priestly's is the
-- setting, the calls, the one pending record per candle, the report, and
-- buying nothing while Buffy is loaded.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_merchant.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T = H.loadAddon()
local ns = T.ns

local HOLY, SACRED = 17028, 17029

local function item(itemID, price, stock, pack)
    return { itemID = itemID, price = price or 100, numAvailable = stock or -1, stackCount = pack or 1,
        isPurchasable = true }
end
local function shop(...) WoW.merchantItems = { item(...) } end
local function open() WoW.dispatch("MERCHANT_SHOW") end
local function bags() WoW.dispatch("BAG_UPDATE_DELAYED") end

-- What was asked for, in all calls, and each call's size.
local function total(itemID)
    local n = 0
    for _, p in ipairs(WoW.purchases) do
        local sold = WoW.merchantItems[p.index]
        if itemID == nil or (sold and sold.itemID == itemID) then n = n + p.quantity end
    end
    return n
end
local function calls()
    local q = {}
    for _, p in ipairs(WoW.purchases) do q[#q + 1] = p.quantity end
    return table.concat(q, ",")
end
local function reports()
    local n = 0
    for _, m in ipairs(WoW.messages) do if m:find("Restock:", 1, true) then n = n + 1 end end
    return n
end
local function said(text)
    for _, m in ipairs(WoW.messages) do if m:find(text, 1, true) then return true end end
    return false
end

-- A priest at a Holy Candle vendor, 20 in the bags, with buying turned on.
-- `known` is the Prayers: { key, rank } as H.SPELL names them.
local function setup(known, settings, class)
    WoW.flushTimers()           -- settle what the last section left
    WoW.reset()
    WoW.loadedAddons = {}
    PriestlyAccountDB, PriestlyDB = nil, nil
    Priestly_EnsureDefaults()
    Priestly_SetConfig("autoBuyCandles", true)
    for key, value in pairs(settings or {}) do Priestly_SetConfig(key, value) end
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = class or "PRIEST" })
    for _, k in ipairs(known or { { "FORT_GROUP", "Rank 1" } }) do
        WoW.Know(H.SPELL[k[1]], H.NAME[k[1]], k[2] or "Rank 1")
    end
    T.RefreshSpellData()
    WoW.dispatch("PLAYER_LOGIN")
    WoW.flushTimers()
    shop(HOLY)
    WoW.money, WoW.itemCounts = 100000, { [HOLY] = 20 }
    WoW.messages, WoW.purchases = {}, {}
end
local FORT_GROUP_2 = 21564   -- Prayer of Fortitude rank 2: a spell of its own, as in the client
local BOTH = { { "FORT_GROUP", "Rank 1" }, { "SHADOW_GROUP", "Rank 1" } }

-- Another class never buys, whatever is saved. First in this file: a session has
-- one character, and a Priest's login registers the vendor event (#163).
setup(nil, nil, "MAGE")
open()
H.eq(#WoW.purchases, 0, "a mage buys no candle")

------------------------------------------------------------
-- Opt-in, and only the candles this priest's Prayers use
------------------------------------------------------------

setup(nil, { autoBuyCandles = false })
open()
H.eq(#WoW.purchases, 0, "off: nothing is bought")
PriestlyAccountDB = nil
Priestly_EnsureDefaults()
H.eq(PriestlyAccountDB.autoBuyCandles, false, "and off is the default")
H.eq(PriestlyAccountDB.candleTarget, 80, "with a target of 80")
open()
H.eq(#WoW.purchases, 0, "so a fresh install buys nothing")

setup({})
open()
H.eq(#WoW.purchases, 0, "no Prayer learned: no candle")
setup()
open()
H.eq(total(HOLY), 60, "Prayer of Fortitude rank 1: Holy Candles, up to the target")
setup({ { "FORT_GROUP", "Rank 2" } })
WoW.Know(FORT_GROUP_2, H.NAME.FORT_GROUP, "Rank 2")
open()
H.eq(#WoW.purchases, 0, "rank 2 uses no Holy Candle")
shop(SACRED)
open()
H.eq(total(SACRED), 80, "it uses Sacred ones")
setup({ { "FORT_GROUP", "Rang zwei" } })
WoW.merchantItems = { item(HOLY), item(SACRED) }
open()
H.eq(#WoW.purchases, 0, "a rank the client words some other way: neither is guessed")

-- An empty rank text: the library answers 1 for it, which can't be told from a
-- rank 2 whose text was empty (Codex on Wildly #103, Buffy #146). The footer
-- spends nothing and keeps that 1.
setup({ { "FORT_GROUP", "" } })
WoW.merchantItems = { item(HOLY), item(SACRED) }
open()
H.eq(#WoW.purchases, 0, "an empty rank text buys neither candle")
H.eq(T.CandleItems()[1], HOLY, "and the footer still shows Holy Candles")
setup({ { "FORT_GROUP", "" }, { "SPIRIT_GROUP", "Rank 1" } })
WoW.merchantItems = { item(HOLY), item(SACRED) }
open()
H.eq(total(HOLY) .. "," .. total(SACRED), "0,80", "Spirit's Sacred Candles don't wait for Fortitude's rank")
-- A readable rank beside an empty one, in either order: the empty one may be
-- the higher (Codex on Buffy #146).
for _, entries in ipairs({ { { 21562, "Rank 1" }, { FORT_GROUP_2, "" } },
                            { { FORT_GROUP_2, "" }, { 21562, "Rank 1" } } }) do
    setup({})
    for _, e in ipairs(entries) do WoW.Know(e[1], H.NAME.FORT_GROUP, e[2]) end
    WoW.dispatch("SPELLS_CHANGED")
    WoW.merchantItems = { item(HOLY), item(SACRED) }
    open()
    H.eq(T.CandleItems()[1], HOLY, "'" .. entries[1][2] .. "' first: the footer reads rank 1")
    H.eq(#WoW.purchases, 0, "'" .. entries[1][2] .. "' first: neither candle is bought")
end
setup({ { "SPIRIT_GROUP" } })
shop(SACRED)
open()
H.eq(total(SACRED), 80, "Prayer of Spirit: Sacred Candles")
setup(nil, { trackFort = false })
open()
H.eq(#WoW.purchases, 0, "Fortitude turned off: its candle isn't bought")
setup({ { "SPIRIT_GROUP" } }, { trackSpirit = false })
shop(SACRED)
open()
H.eq(#WoW.purchases, 0, "nor Spirit's")
setup({ { "SHADOW_GROUP" } }, { shadowMode = "instance" })
shop(SACRED)
open()
H.eq(total(SACRED), 80, "Prayer of Shadow Protection's is, whenever it is known")
setup()
shop(17056)
open()
H.eq(#WoW.purchases, 0, "a vendor without candles sells nothing to Priestly")
setup(nil, { candleTarget = 25 })
open()
H.eq(total(HOLY), 5, "the target is the player's")

------------------------------------------------------------
-- What limits a purchase
------------------------------------------------------------

setup()
WoW.itemCounts[HOLY] = 80
open()
H.eq(#WoW.purchases, 0, "already at the target")
setup()
WoW.money = 550
open()
H.eq(total(), 5, "what the gold pays for")
setup()
WoW.money = 0
open()
H.eq(#WoW.purchases, 0, "no gold")
setup()
shop(HOLY, 100, 7)
open()
H.eq(total(), 7, "what the vendor has")
setup()
shop(HOLY, 100, 0)
open()
H.eq(#WoW.purchases, 0, "sold out")
setup()
WoW.itemCounts[HOLY], WoW.bagFree[0] = 80, 0
Priestly_SetConfig("candleTarget", 200)
open()
H.eq(#WoW.purchases, 0, "full bags")
setup()
WoW.merchantItems[1].hasExtendedCost = true
open()
H.eq(#WoW.purchases, 0, "a price that isn't only gold")
setup()
WoW.merchantItems[1].isPurchasable = false
open()
H.eq(#WoW.purchases, 0, "not for sale to this character")
setup()
WoW.itemCounts[HOLY] = 72
shop(HOLY, 200, 15, 5)
open()
H.eq(total(), 5, "whole packs, never over the target")

-- Facts the client doesn't give buy nothing.
for name, field in pairs({ gold = "Money", ["bag room"] = "BagRoom" }) do
    setup()
    local real = Priestly.API[field]
    Priestly.API[field] = function() return nil end
    open()
    Priestly.API[field] = real
    H.eq(#WoW.purchases, 0, "unknown " .. name .. " buys nothing")
end

-- Two candles share the gold and the empty slots.
setup(BOTH)
WoW.merchantItems, WoW.money = { item(HOLY), item(SACRED) }, 1000
open()
H.eq(total(HOLY) .. "," .. total(SACRED), "10,0", "one purse: the first candle takes the gold")
setup(BOTH)
WoW.merchantItems, WoW.bagFree[0] = { item(HOLY), item(SACRED) }, 1
open()
H.eq(total(HOLY) .. "," .. total(SACRED), "20,0", "one empty slot: 20 Holy, no Sacred")

------------------------------------------------------------
-- Calls of at most the vendor's limit (one over it buys nothing: Buffy run #892)
------------------------------------------------------------

setup()
open()
H.eq(calls(), "20,20,20", "60 in calls of the vendor's 20")
setup()
shop(HOLY, 500, -1, 5)
WoW.merchantItems[1].maxStack, WoW.itemCounts[HOLY] = 18, 33
open()
H.eq(calls(), "15,15,15", "packs of 5 under a limit of 18")
setup()
shop(HOLY, 500, -1, 5)
WoW.merchantItems[1].maxStack = 4
open()
H.eq(calls(), "", "a limit under one pack: no call")
setup()
WoW.merchantItems[1].maxStack = false
open()
H.eq(calls(), "20,20,20", "no limit given: the candle's stack size")

-- A call that raises a Lua error ends the purchase; the record is for what was
-- asked before it.
do
    setup()
    local real, n = BuyMerchantItem, 0
    BuyMerchantItem = function(index, quantity)
        n = n + 1
        if n == 2 then error("refused") end
        return real(index, quantity)
    end
    open()
    BuyMerchantItem = real
    H.eq(calls(), "20", "no call after one that raised an error")
    WoW.itemCounts[HOLY] = 40
    bags()
    H.check(said("Restock: 20 more Holy Candles in your bags."), "and the 20 asked for are reported")
end

------------------------------------------------------------
-- One record per candle: no second purchase, one honest report
------------------------------------------------------------

setup()
open()
open()
H.eq(total(), 60, "opening the vendor again while it is on its way buys no more")
bags()
open()
H.eq(total(), 60, "nor after a bag update about something else")
H.eq(reports(), 0, "and nothing is claimed yet")
WoW.itemCounts[HOLY] = 60
bags()
H.eq(reports(), 0, "40 of 60 arrived: not yet")
WoW.itemCounts[HOLY] = 80
bags()
H.check(said("[Priestly]|r Restock: 60 more Holy Candles in your bags."), "said once all 60 are in the bags")
bags()
WoW.flushTimers()
H.eq(reports(), 1, "and only once")
open()
H.eq(total(), 60, "at the target, the next visit buys nothing")

setup()
open()
WoW.itemCounts[HOLY] = 50
bags()
WoW.flushTimers()
H.check(said("Restock: 30 more Holy Candles in your bags."), "at the timeout, what did arrive")
setup()
open()
WoW.flushTimers()
H.eq(reports(), 0, "nothing arrived: nothing said")
open()
H.eq(total(), 120, "and the next visit may try again")

setup()
open()
WoW.itemCounts[HOLY] = 85
bags()
H.check(said("Restock: 65 more Holy Candles in your bags."), "60 bought and 5 by hand: the bags' gain")
H.check(not said("Bought"), "never said to be bought by Priestly")

-- 40 of the 60 arrived and 20 were bought by hand: the client can't tell them
-- apart, so the record settles on the bags' 60 and "Bought 60" would be wrong.
setup()
open()
WoW.itemCounts[HOLY] = 20 + 40 + 20
bags()
H.check(said("Restock: 60 more Holy Candles in your bags."), "40 bought and 20 by hand: 60 more in the bags")
H.check(not said("Bought"), "not Bought 60")
H.eq(reports(), 1, "said once")

-- An older purchase's timer doesn't settle a newer one.
setup()
open()
WoW.itemCounts[HOLY] = 80
bags()
WoW.flushTimers(3)
WoW.itemCounts[HOLY] = 40
WoW.messages, WoW.purchases = {}, {}
open()
H.eq(total(), 40, "a second purchase 3 s later")
WoW.flushTimers(7.5)        -- 10.5 s after the first, 7.5 s after the second
open()
H.eq(total(), 40, "the first one's timer left its record")
H.eq(reports(), 0, "and said nothing for it")
WoW.itemCounts[HOLY] = 80
bags()
H.check(said("Restock: 40 more Holy Candles in your bags."), "reported when it arrives")

-- Two candles settle apart.
setup(BOTH)
WoW.merchantItems = { item(HOLY), item(SACRED) }
open()
H.eq(total(HOLY) .. "," .. total(SACRED), "60,80", "both are bought")
WoW.itemCounts[SACRED] = 80
bags()
H.check(said("Restock: 80 more Sacred Candles in your bags.") and not said("Holy Candles"), "Sacred arrived, Holy has not")
WoW.itemCounts[HOLY] = 80
bags()
H.check(said("Restock: 60 more Holy Candles in your bags."), "then Holy")
WoW.flushTimers()
H.eq(reports(), 2, "one report each")

------------------------------------------------------------
-- Buffy always: while it is loaded, Priestly buys nothing
------------------------------------------------------------

setup()
WoW.loadedAddons.Buffy = true
open()
H.eq(#WoW.purchases, 0, "Buffy loaded: Priestly buys nothing")
H.eq(PriestlyAccountDB.autoBuyCandles, true, "and keeps its setting")
H.eq(#WoW.messages, 0, "without a word at every vendor")
WoW.loadedAddons.Buffy = nil
open()
H.eq(total(), 60, "without Buffy it buys again: asked at each visit")

-- A purchase made before Buffy loaded is still reported.
WoW.loadedAddons.Buffy = true
WoW.itemCounts[HOLY] = 80
bags()
H.check(said("Restock: 60 more Holy Candles in your bags."), "a purchase already made is still reported")

-- A client that can't say whether Buffy is loaded: not a licence to spend.
for name, broken in pairs({
    ["an error"] = function() error("no") end,
    ["no such function"] = false,
    ["no answer"] = function() end,
    ["a number"] = function() return 0 end,
}) do
    setup()
    local real = C_AddOns.IsAddOnLoaded
    C_AddOns.IsAddOnLoaded = broken or nil
    open()
    C_AddOns.IsAddOnLoaded = real
    H.eq(#WoW.purchases, 0, name .. " from the client buys nothing")
end

H.done("test_merchant")
