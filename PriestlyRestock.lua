-- ============================================================================
-- PriestlyRestock.lua  -  Buying candles at a vendor (#122)
--
-- Opt-in: nothing is bought until "Buy candles at vendors" is ticked. Buffy's
-- buyer (Buffy.lua, "A vendor visit (#130)"), with the same split of work:
-- LibGroupBuffs r49 reads the facts, Buffy's F.PlanRestock (Family/Family.lua)
-- decides what to buy and in which calls, and this file makes the calls, keeps
-- one pending record per candle and says what the bags gained.
--
-- "Buffy always" (the owner, Buffy #130): while Buffy is loaded Priestly buys
-- nothing, even with Buffy's own restock off, so two addons never restock the
-- same candle. The setting stays as it is for when Buffy isn't loaded.
--
-- Priestly.lua calls it from MERCHANT_SHOW and BAG_UPDATE_DELAYED.
-- ============================================================================

local _, ns = ...

-- Said in chat already, by PriestlyCompat.lua or PriestlyFamily.lua.
if not Priestly.API or not ns.priest then return end

local API, host, restock = Priestly.API, ns.host, ns.priest.restock
local PlanRestock = ns.family.PlanRestock

-- How long a purchase may take to reach the bags before whatever did arrive is
-- reported and the candle may be bought again.
local TIMEOUT = 10

-- [itemID] = { before, requested }: what has been asked for and hasn't settled.
-- Also the guard against buying twice.
local pending = {}

-- true, false, or nil when the client doesn't say.
function ns.BuffyLoaded()
    if not (C_AddOns and C_AddOns.IsAddOnLoaded) then return nil end
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "Buffy")
    if not ok or type(loaded) ~= "boolean" then return nil end
    return loaded
end

-- Settles once everything asked for has arrived, or at the timeout with what
-- did. Until then a bag update (any bag, any reason) leaves the record be. Says
-- what the bags gained, never "Bought": the client doesn't say which purchase an
-- item came from, so candles bought by hand meanwhile count too (Codex on Magely
-- #114; the family's wording).
local function Settle(itemID, record, timedOut)
    local gained = API.CountItem(itemID) - record.before
    if gained < record.requested and not timedOut then return end
    pending[itemID] = nil
    if gained > 0 and DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r Restock: " .. gained .. " more "
            .. (restock.names[itemID] or "candles") .. " in your bags.")
    end
end

function ns.ReportRestock()
    for itemID, record in pairs(pending) do Settle(itemID, record, false) end
end

function ns.RestockReagents()
    if host.Get(restock.enabledKey) ~= true then return end
    -- Not "loaded" only when the client says so: unknown buys nothing.
    if ns.BuffyLoaded() ~= false then return end
    local wanted = {}
    for _, itemID in ipairs(restock.items()) do wanted[itemID] = true end
    local offers = {}
    for index = 1, API.MerchantItemCount() do
        local itemID, info = API.MerchantItem(index)
        if itemID and wanted[itemID] and not pending[itemID] then
            local partial, empty, stackSize = API.BagRoom(itemID)
            offers[#offers + 1] = { index = index, itemID = itemID, info = info,
                count = API.CountItem(itemID), partial = partial, empty = empty, stackSize = stackSize,
                maxPerCall = API.MerchantItemMaxStack(index) }
        end
    end
    if #offers == 0 then return end
    -- No target saved is no target: the plan is empty.
    local plan = PlanRestock({ target = host.Get(restock.targetKey), money = API.Money(), offers = offers })
    for _, item in ipairs(plan) do
        local itemID, before, asked = item.itemID, API.CountItem(item.itemID), 0
        -- A call that raises a Lua error ends this candle's purchase. A refusal
        -- the client reports afterwards doesn't: the record settles on what arrives.
        for _, n in ipairs(item.calls) do
            if not API.BuyMerchantItem(item.index, n) then break end
            asked = asked + n
        end
        if asked > 0 then
            local record = { before = before, requested = asked }
            pending[itemID] = record
            -- This purchase's own timeout: one whose record has settled, or was
            -- replaced by a newer purchase, does nothing.
            C_Timer.After(TIMEOUT, function()
                if pending[itemID] == record then Settle(itemID, record, true) end
            end)
        end
    end
end
