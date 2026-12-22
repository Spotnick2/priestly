-- ============================================================================
-- Family/Family.lua  -  the shared class source's entry point (docs/FAMILY.md, #85).
--
-- Everything under Family/ is authored in Buffy and copied unchanged into
-- Priestly, Magely and Wildly, which pin the Buffy commit they copied. So a
-- Family/ file:
--   * never reads or writes an addon's global or a saved variable (it calls
--     the client's own API, such as GetInstanceInfo or UnitExists);
--   * registers only in the private table the client hands every file of one
--     addon (the 2nd vararg), so Buffy's copy and a standalone's copy never meet;
--   * exposes factories: each call builds fresh definitions and state for the
--     host that calls it.
--
-- A host (Buffy, or a standalone's adapter) checks F.API before using any
-- recipe. It changes only when the recipe interface breaks. A host also checks
-- that what it uses is there (F.recipes.MAGE, F.ShowRule, F.AuraAction):
-- they are added without breaking anything, so F.API doesn't change for them.
--
-- Besides the recipes, this file holds the rules every class with modes shares:
-- F.Mode, F.ShowRule (the engine's isVisible), F.AuraMayReopen (#96) and
-- F.AuraAction, what an aura change means for the window (#128), and
-- F.PlanRestock, what a vendor visit buys (#130). F.ReagentFree says whether the player's
-- group buffs spend nothing (#18).
-- ============================================================================

local _, ns = ...
local F = ns.family or {}
ns.family = F

F.API = 1
F.recipes = F.recipes or {}

-- Whether the player's class spells need no vendor reagent: the Reagent Economy perk ("Your
-- class abilities no longer require reagents purchaseable from vendors"). With it, no reagent
-- in the bags must not turn the group buff into a single. 1225503 is the perk with that text;
-- the other seven spells of that name in the client's tables (71542) have none. PortalRoulette
-- tests all eight too. NOT MEASURED on a character with the perk: that one of them reads as
-- known (priestly #5). IsPlayerSpell would add nothing: the client's is C_SpellBook.IsSpellKnown,
-- which KnowsSpell calls (Blizzard_DeprecatedSpellBook, 71542). Restocking doesn't read it yet.
local REAGENT_ECONOMY_IDS = { 1225503, 1262636, 1262638, 1262643, 1262647, 1262650, 1262654, 1262662 }
function F.ReagentFree(host)
    for _, id in ipairs(REAGENT_ECONOMY_IDS) do
        if host.API.KnowsSpell(id) then return true end
    end
    return false
end

-- ─── The visibility rule every class with modes shares (Mage first) ─────────
--
-- A host passes, besides Get and IsBuffEnabled:
--   host.ReadAura(unit, names)   its engine's aura read (late-bound: the engine
--                                exists only after the recipe is built)
--   host.WantsOpen()             its visibility controller's WantsOpen
--   host.UnknownInstance(name, mapID)   says, in the host's own words, that an
--                                instance isn't in the list (optional)
-- Both functions below are pure rules over those: no state but the rule's own
-- set of instances already reported, and no saved write.

local MODES = { always = true, detect = true, instance = true }

-- The mode a buff follows: its saved value, or the class default for anything
-- else (Magely reads an invalid mode that way; Buffy repairs it at init, so it
-- is the same there). nil: the buff has no mode and always shows, once the
-- engine has found it learned and enabled. ShowRule and AuraMayReopen both read
-- it here, so the two can never disagree about a buff's mode.
local function Mode(host, C, def)
    local key = C.modeKeys and C.modeKeys[def.id]
    if not key then return nil end
    local mode = host.Get(key)
    if MODES[mode] then return mode end
    return C.defaults and C.defaults[key]
end
F.Mode = Mode

-- Does this unit carry the buff? A read the client refuses (combat aura
-- secrecy) counts as yes: it isn't evidence that nobody has it. Before the
-- engine has resolved the names (spells not refreshed yet), nothing matches.
local function Detected(host, unit, names)
    if not names then return false end
    local state = host.ReadAura(unit, names)
    return state == "HAS" or state == "BLOCKED"
end

-- The engine's isVisible for class C: always, when detected on the group, or in
-- the instances ticked for it; in a battleground too for a buff in C.bgKeys whose
-- setting is on. Each call builds a rule with its own set of
-- reported instances, so two hosts (Buffy and a standalone) never share it.
function F.ShowRule(host, C)
    local reported = {}
    return function(def, groups, ord)
        local mode = Mode(host, C, def)
        if mode == nil or mode == "always" then return true end
        -- A buff the class may show in every battleground (C.bgKeys: the Priest's
        -- Shadow Protection), whatever its mode, when the host stores that setting
        -- and it's on. A host that doesn't store it gets nil here: no override.
        local bgKey = C.bgKeys and C.bgKeys[def.id]
        if bgKey and host.Get(bgKey) == true then
            local _, kind = GetInstanceInfo()
            if kind == "pvp" then return true end
        end
        if mode == "detect" then
            for _, group in ipairs(ord or {}) do
                for _, member in ipairs((groups and groups[group]) or {}) do
                    if Detected(host, member.unit, def.names) then return true end
                end
            end
            return false
        end
        -- Outdoors GetInstanceInfo names the continent, so the kind decides.
        local name, kind, _, _, _, _, _, mapID = GetInstanceInfo()
        if not name or name == "" or kind == "none" then return false end
        local entry
        -- By map ID, which survives a localized or renamed instance (Buffy #87).
        -- By name only for an entry still awaiting its ID: an entry with an ID
        -- is never taken by name, so a familiar name with another ID is not a match.
        for _, candidate in ipairs(C.instances or {}) do
            if mapID and mapID ~= 0 and candidate.mapID == mapID then entry = candidate; break end
        end
        if not entry then
            for _, candidate in ipairs(C.instances or {}) do
                if candidate.mapID == nil and candidate.key == name then entry = candidate; break end
            end
        end
        if not entry then
            if (kind == "party" or kind == "raid") and not reported[name] then
                reported[name] = true
                if host.UnknownInstance then host.UnknownInstance(name, mapID) end
            end
            return false
        end
        local saved = host.Get(def.id .. "Instances")
        return type(saved) == "table" and saved[entry.key] == true
    end
end

-- Could this aura change reopen a window that closed itself for want of rows
-- (Buffy #96, as priestly#152)? Only if a learned, enabled buff in detect mode
-- is now on the unit whose aura changed. A removal or a change elsewhere can't
-- give the window a row, and an updated or removed aura can't be named, so the
-- engine passes every one as relevant: on a hidden window that still WantsOpen,
-- each would be a full rebuild. A manual close or no group stops it before any
-- aura is read. In combat the host latches and asks again after the fight.
-- A recipe without C.reopenForAura (Druid) has nothing to reopen for, and
-- neither the host's visibility nor its aura read is called.
--
-- One buff has to meet every condition: a buff in detect mode that's absent
-- doesn't count because another, disabled one is present (Codex on #128).
-- unit nil: is there such a buff at all, without reading any aura (combat).
local function MayReopen(host, C, unit)
    if not C.reopenForAura or not host.WantsOpen() then return false end
    for _, def in ipairs(C.defs) do
        if (def.hasSingle or def.hasGroup) and Mode(host, C, def) == "detect"
            and host.IsBuffEnabled(def.id)
            and (unit == nil or Detected(host, unit, def.names)) then
            return true
        end
    end
    return false
end

function F.AuraMayReopen(host, C, unit)
    return unit ~= nil and MayReopen(host, C, unit)
end

-- What a relevant aura change means for the window (#128). The host calls its
-- engine's AuraEventIsRelevant first (it clears remembered cast refusals, so it
-- runs whatever the window does), then acts on the answer:
--   "refresh"  the window is shown: refresh it (ui:ScheduleRefresh)
--   "latch"    hidden, in combat, and a learned, enabled buff is in detect mode:
--              remember to ask once after the fight, after ui:OnCombatEnd(). No
--              aura is read in combat. A buff learned, enabled or switched to
--              detect during the fight gets its rebuild from that change
--              (spells, settings), and the library keeps a show combat blocked.
--   "reopen"   hidden, out of combat, and F.AuraMayReopen: vis:ContentChanged()
--   nil        nothing to do. A latch already set stays set.
function F.AuraAction(host, C, unit, visible, inCombat)
    if visible then return "refresh" end
    if inCombat then
        return MayReopen(host, C, nil) and "latch" or nil
    end
    return F.AuraMayReopen(host, C, unit) and "reopen" or nil
end

-- ─── What a vendor visit buys (#130) ────────────────────────────────────────
--
-- F.PlanRestock(visit) decides what to buy and how many, and in which calls. It
-- reads nothing and buys nothing: the host gathers the facts, makes the calls,
-- keeps its pending records and says what arrived. Pure, so every host plans
-- the same purchase from the same facts.
--
--   visit.target   how many of each item the host wants in the bags
--   visit.money    copper, or nil when unknown (a secret: LibGroupBuffs r49
--                  API.Money). Unknown buys nothing.
--   visit.offers   in vendor order, one per item the host wants and isn't
--                  already waiting for:
--     index        the vendor's index
--     itemID
--     info         the vendor's item info (API.MerchantItem): stackCount (the
--                  pack), price, numAvailable (-1 unlimited), isPurchasable,
--                  hasExtendedCost, currencyID
--     count        how many are in the bags now
--     partial, empty, stackSize   the bag room's parts (API.BagRoom): room in
--                  the item's own partial stacks, ordinary empty slots (the same
--                  slots for every item) and the item's stack size. partial nil:
--                  unknown, so the item isn't bought.
--     maxPerCall   the vendor's per-purchase limit (API.MerchantItemMaxStack),
--                  or nil: then the item's stack size
--
-- Returns a list, in vendor order, of { index, itemID, quantity, calls }: calls
-- are the BuyMerchantItem quantities, each at most the limit, in whole packs.
-- One call over the limit buys nothing ("Internal Bag Error"); several calls of
-- up to it in one visit all deliver (Buffy ACCEPTANCE, runs #892, #895, #899).
-- Money and empty slots are spent across the items in order, so two items can't
-- both count the same slot or the same copper. An item is planned once.
function F.PlanRestock(visit)
    local plan = {}
    local money = visit and visit.money
    if type(money) ~= "number" or type(visit.target) ~= "number" then return plan end
    local emptyLeft
    local planned = {}
    for _, o in ipairs(visit.offers or {}) do
        local info = o.info
        local pack = info and info.stackCount or 1
        local price = info and info.price
        local stock = info and info.numAvailable
        if emptyLeft == nil and type(o.empty) == "number" then emptyLeft = o.empty end
        if o.itemID and not planned[o.itemID] and info and info.isPurchasable
            and not info.hasExtendedCost and not info.currencyID
            and type(pack) == "number" and pack > 0 and type(price) == "number" and price > 0
            and type(stock) == "number" and (stock == -1 or stock >= pack)
            and type(o.count) == "number" and type(o.partial) == "number"
            and type(o.stackSize) == "number" and o.stackSize > 0 then
            local stackSize = o.stackSize
            local room = o.partial + (emptyLeft or 0) * stackSize
            local quantity = math.min(visit.target - o.count, room, math.floor(money / price) * pack)
            if stock >= 0 then quantity = math.min(quantity, stock) end
            quantity = math.floor(quantity / pack) * pack
            local limit = (type(o.maxPerCall) == "number" and o.maxPerCall > 0 and o.maxPerCall) or stackSize
            local per = math.floor(limit / pack) * pack
            if quantity > 0 and per > 0 then
                local calls, left = {}, quantity
                while left > 0 do
                    local n = math.min(per, left)
                    calls[#calls + 1] = n
                    left = left - n
                end
                plan[#plan + 1] = { index = o.index, itemID = o.itemID, quantity = quantity, calls = calls }
                planned[o.itemID] = true
                money = money - (quantity / pack) * price
                local overflow = quantity - o.partial
                if overflow > 0 then
                    emptyLeft = (emptyLeft or 0) - math.ceil(overflow / stackSize)
                end
            end
        end
    end
    return plan
end
