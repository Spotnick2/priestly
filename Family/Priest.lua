-- ============================================================================
-- Family/Priest.lua  -  the Priest recipe (docs/FAMILY.md; priestly #151, part 1).
--
-- Authored in Buffy, copied unchanged into Priestly. A factory: every call
-- builds fresh definitions, defaults and instance rows for the host that calls
-- it, because LibGroupBuffs' engine writes into the definitions it is given
-- (names, hasSingle, hasGroup) when spells refresh.
--
-- The host passes:
--   host.Get(key)            a setting's current value
--   host.IsBuffEnabled(id)   whether a buff's row is turned on
--   host.API                 LibGroupBuffs' compat table (looked up at call time)
-- When Shadow Protection shows is F.ShowRule's (Family/Family.lua), over
-- C.modeKeys, C.bgKeys and C.instances. Saved data, its scope and every write
-- stay the host's: a host that doesn't store shadowInBG returns nil for it.
-- ============================================================================

local _, ns = ...
local F = ns.family
-- A partial install without Family/Family.lua: register nothing, and let the
-- host report the missing recipe in its own words, without a Lua error here (#101).
if not F or type(F.recipes) ~= "table" then return end

-- What a Priest recommends per instance, keyed by Family/Instances.lua's key.
-- Read-only data, shared by every call; the rows built from it are not.
local RECOMMEND = {
    ["The Barrow Deeps"] = { default = false,
      tooltip = "10 player. NEW in Forever. No Shadow damage seen on any of its five encounters in the "
      .. "logs checked: Frost (Well of Sorrow, Chillhowl), Nature (Khalith the Dreadspinner), Arcane "
      .. "(Amethrax)." },
    ["Hyjal Summit"] = { default = true,
      tooltip = "20 player. NEW in Forever. Kathris the Haunted deals almost only Shadow damage, and "
      .. "Anara Chillwind about a fifth; the other encounters little or none. Note this is Forever's "
      .. "own raid, not the TBC one of the same name." },
    ["Onyxia's Lair"] = { default = false,
      tooltip = "40 player. Primarily Fire damage (Breath, Fireball)." },

    ["Ragefire Chasm"] = { default = true,
      tooltip = "Levels 13-18. Jergosh the Invoker casts Shadow Bolt and Curse of Weakness." },
    ["The Hall of Thanes"] = { default = false,
      tooltip = "Levels 13-18. NEW in Forever. Encounters are not catalogued yet." },
    ["Ruins of Lordaeron"] = { default = false,
      tooltip = "Levels 15-20. NEW in Forever. Encounters are not catalogued yet." },
    ["Wailing Caverns"] = { default = false,
      tooltip = "Levels 15-25. Primarily Nature and poison damage." },
    ["The Deadmines"] = { default = false,
      tooltip = "Levels 18-23. Primarily physical and Fire damage." },
    ["Shadowfang Keep"] = { default = true,
      tooltip = "Levels 22-30. Arugal (Shadow Bolt, Void Bolt), Wolf Master Nandos, and shadow casters "
      .. "throughout." },
    ["The Stockade"] = { default = false,
      tooltip = "Levels 22-30. Primarily physical damage." },
    ["Excavation Site: Wetlands"] = { default = false,
      tooltip = "Levels 24-29. NEW in Forever. Encounters are not catalogued yet." },
    ["Blackfathom Deeps"] = { default = false,
      tooltip = "Levels 24-32. Twilight Lord Kelris casts Mind Blast; the rest is Nature and Frost." },
    ["City of Dalaran"] = { default = false,
      tooltip = "Levels 28-33. NEW in Forever. Encounters are not catalogued yet." },
    ["Scarlet Monastery"] = { default = true,
      tooltip = "Levels 28-45, all four wings. Bloodmage Thalnos (Shadow Bolt) in the Graveyard; the "
      .. "Armory and Cathedral are physical. One entry because GetInstanceInfo() reports every "
      .. "wing under the same name." },
    ["Gnomeregan"] = { default = false,
      tooltip = "Levels 29-38. Primarily Nature, Fire and mechanical damage." },
    ["Razorfen Kraul"] = { default = false,
      tooltip = "Levels 30-40. Primarily Nature and poison damage." },
    ["The Drowned City"] = { default = false,
      tooltip = "Levels 35-40. NEW in Forever. Encounters are not catalogued yet." },
    ["Krol'Dok Stronghold"] = { default = false,
      tooltip = "Levels 40-45. NEW in Forever. Encounters are not catalogued yet." },
    ["Razorfen Downs"] = { default = true,
      tooltip = "Levels 40-50. Amnennar the Coldbringer deals Shadow and Frost damage; the rest is Nature." },
    ["Uldaman"] = { default = false,
      tooltip = "Levels 42-52. Primarily physical, Nature and Arcane damage." },
    ["Zul'Farrak"] = { default = true,
      tooltip = "Levels 44-54. Witch Doctor Zum'rah casts Shadow Bolt; the rest is Nature and physical." },
    ["Maraudon"] = { default = false,
      tooltip = "Levels 45-57, all entrances. Princess Theradras has a Shadow component; the rest is "
      .. "Nature. One entry: GetInstanceInfo() does not distinguish the entrances." },
    ["Alcaz Prison"] = { default = false,
      tooltip = "Levels 48-53. NEW in Forever. Encounters are not catalogued yet." },
    ["The Temple of Atal'Hakkar"] = { default = true,
      tooltip = "Levels 50-60. Shade of Eranikus (Shadow Bolt Volley), Jammal'an the Prophet (Shadow "
      .. "Bolt). Known to players as the Sunken Temple." },
    ["Blackrock Depths"] = { default = false,
      tooltip = "Levels 52-60. Ambassador Flamelash and scattered shadow casters. Generally not required." },
    ["Blackrock Spire"] = { default = false,
      tooltip = "Levels 55-60, Lower and Upper. Some shadow casters, generally not required. One entry "
      .. "because both halves share an instance name." },
    ["Blackmaw Hold"] = { default = false,
      tooltip = "Levels 55-60. NEW in Forever. Encounters are not catalogued yet." },
    ["Dire Maul"] = { default = true,
      tooltip = "Levels 58-60, all wings. Immol'thar (Shadow Bolt, Portal of Immol'thar); the West wing "
      .. "warlocks cast Shadow throughout." },
    ["Scholomance"] = { default = true,
      tooltip = "Levels 58-60. Darkmaster Gandling, Rattlegore, and heavy shadow trash throughout." },
    ["Stratholme"] = { default = true,
      tooltip = "Levels 58-60, both sides. Baron Rivendare (Shadow Bolt), Baroness Anastari (Shadow Bolt), "
      .. "undead shadow casters throughout." },
    ["Shaper's Terrace"] = { default = false,
      tooltip = "Levels 58-60. NEW in Forever. Encounters are not catalogued yet." },
}

F.recipes.PRIEST = function(host)
    local API = host.API
    local C = {}
    local function KnowsSpell(...) return API.KnowsSpell(...) end
    local function ItemIcon(...) return API.ItemIcon(...) end
    -- snglRanks, grpRanks: each rank's { spell ID, level }, lowest first (SpellLevels, build
    -- 71619). LibGroupBuffs r54 casts the highest known rank that lands on a low-level member
    -- (LibGroupBuffs #169); an older one ignores them.
    local DEFS = {
        {
            id          = "fort",
            grpID       = 21562,
            snglID      = 1243,
            grp         = "Prayer of Fortitude",
            sngl        = "Power Word: Fortitude",
            fallbackIcon= "Interface\\Icons\\Spell_Holy_WordFortitude",
            duration    = 3600,
            snglRanks   = { { 1243, 1 }, { 1244, 12 }, { 1245, 24 }, { 2791, 36 }, { 10937, 48 }, { 10938, 60 } },
            grpRanks    = { { 21562, 48 }, { 21564, 60 } },
        },
        {
            id          = "spirit",
            grpID       = 27681,
            snglID      = 14752,
            grp         = "Prayer of Spirit",
            sngl        = "Divine Spirit",
            fallbackIcon= "Interface\\Icons\\Spell_Holy_PrayerOfSpirit",
            duration    = 3600,
            snglRanks   = { { 14752, 30 }, { 14818, 40 }, { 14819, 50 }, { 27841, 60 } },
            grpRanks    = { { 27681, 60 } },
        },
        {
            id          = "shadow",
            grpID       = 27683,
            snglID      = 976,
            grp         = "Prayer of Shadow Protection",
            sngl        = "Shadow Protection",
            fallbackIcon= "Interface\\Icons\\Spell_Holy_PrayerOfShadowProtection",
            duration    = 600,
            snglRanks   = { { 976, 30 }, { 10957, 42 }, { 10958, 56 } },
            grpRanks    = { { 27683, 56 } },
            -- Prayer of Shadow Protection lasts 20 minutes, twice the single's 10
            -- (tooltips and SpellDuration at 71346): the only family buff whose
            -- group form outlasts its single, so the only one LibGroupBuffs
            -- offers over members holding the single (r43, #121).
            grpDuration = 1200,
            visibility  = "shadow",   -- also gated by the Shadow Protection mode
        },
    }
    local DEFAULTS = {
        trackFort       = true,
        trackSpirit     = true,
        shadowMode      = "detect",   -- "always" | "detect" | "instance"
        shadowInBG      = false,
        showSolo        = false,
        trackPets       = true,
        frameAlpha      = 0.96,
        growDirection   = "down",
        popoverSide     = "auto",     -- "auto" | "left" | "right"
        lockFrame       = false,
        showClickHints  = true,
        showReagents    = true,
        autoBuyCandles  = false,
        candleTarget    = 80,
    }
    DEFAULTS.frameScale = 1
    C.defs, C.defaults = DEFS, DEFAULTS
    local PRIEST_ICON = "Interface\\Icons\\ClassIcon_Priest"
    local HOLY_CANDLE_ID, SACRED_CANDLE_ID, LIGHT_FEATHER_ID = 17028, 17029, 17056
    -- Forever refuses class buffs on hunter and warlock pets, which scale from
    -- their master instead (forever-bugs #27, closed as intended): Fortitude
    -- (Priestly #106), Divine Spirit (owner report, 2026-11-21) and Shadow
    -- Protection (the owner expects the same; not yet tried) neither count nor
    -- target them. Other pet types are unchanged until measured.
    local PET_FILTERED = { fort = true, spirit = true, shadow = true }
    local function EligibleMembers(def, members)
        if not PET_FILTERED[def.id] then return members end
        local out = {}
        for _, member in ipairs(members) do
            if member.class ~= "PET_HUNTER" and member.class ~= "PET_WARLOCK" then
                out[#out + 1] = member
            end
        end
        return out
    end

    local SPEC_ICON_SPELLS = {
        { id = 15473, icon = "Interface\\Icons\\Spell_Shadow_ShadowWordPain" },   -- Shadowform
        { id = 10060, icon = "Interface\\Icons\\Spell_Holy_WordFortitude" },      -- Power Infusion
        { id = 724,   icon = "Interface\\Icons\\Spell_Holy_SummonLightwell" },    -- Lightwell
    }

    local function GetSpecIcon()
        for _, s in ipairs(SPEC_ICON_SPELLS) do
            if KnowsSpell(s.id) then return s.icon end
        end
        return PRIEST_ICON
    end

    -- Highest rank of Prayer of Fortitude known: 0 if none, nil if the client
    -- described it in words we could not read, and how it was known (API.GetSpellRank).
    -- Gated on the name, not hasGroup, and read even while Fortitude is untracked
    -- (C.refresh): the library clears its record of an unreadable rank only when asked
    -- about the spell.
    local function GetPrayerRank()
        local fort = DEFS[1]
        if not fort.grp then return 0, "absent" end
        return API.GetSpellRank(fort.grp)
    end

    -- Prayer of Fortitude's raid rank IDs, lowest first (SpellName and Spell, build 71542;
    -- 450086, also "Prayer of Fortitude", is a party-only spell). Each rank is its own spell,
    -- and a lower rank stays known after a higher one is learned (measured,
    -- PORTING-TBC-TO-FOREVER.md "Spell ranks").
    local FORT_RANK_IDS = { 21562, 21564 }

    -- Fortitude's rank when it's certain, or nil: the spellbook's text read it ("read") and
    -- the highest rank known by ID is that same rank. "unranked" answers 1 for a Prayer with
    -- no rank text, and a "Rank 1" entry beside an empty one reads 1 too (r49 checks the
    -- number first): either could be a rank 2, whose candle is another one (Codex P2s on
    -- Wildly #103 and Buffy #146).
    -- From GetPrayerRank's two answers.
    local function TrustedFortRank(rank, how)
        local byID = 0
        for r, id in ipairs(FORT_RANK_IDS) do
            if KnowsSpell(id) then byID = r end
        end
        if how ~= "read" or rank ~= byID then return nil end
        return rank
    end

    -- The candles the group Prayers spend. forPurchase (the restock): Fortitude's rank picks
    -- a candle only when it's certain, since Holy Candles bought for a rank 2 are gold spent
    -- on the wrong one, and reads it live. The footer spends nothing: it keeps the rank as
    -- C.refresh read it, since every window rebuild lists it and finding a rank walks the
    -- whole spellbook (Codex on Buffy #160).
    local g_PrayerRank
    local function CandleItems(forPurchase)
        local items = {}
        local fortRank = g_PrayerRank
        if forPurchase == true then fortRank = TrustedFortRank(GetPrayerRank()) end
        local trackFort = host.IsBuffEnabled("fort")
        if trackFort and fortRank == 1 then items[#items + 1] = HOLY_CANDLE_ID end
        -- Only Fortitude's rank picks the candle (rank 1 Holy, rank 2 Sacred). Spirit
        -- and Shadow Protection use Sacred at every rank, so knowing them is enough,
        -- and an unreadable rank text can't drop their candle (#91).
        if (trackFort and fortRank and fortRank > 1)
            or (host.IsBuffEnabled("spirit") and KnowsSpell(DEFS[2].grpID))
            or KnowsSpell(DEFS[3].grpID) then
            items[#items + 1] = SACRED_CANDLE_ID
        end
        return items
    end

    local LEVITATE_ID = 1706

    local function FooterItems()
        local items = {}
        for _, candleID in ipairs(CandleItems()) do
            items[#items + 1] = {
                itemID = candleID, icon = ItemIcon(candleID), usedBy = "group Prayers",
                color = function(count)
                    if count >= 50 then return 0.20, 1.00, 0.20 end
                    if count >= 25 then return 1.00, 0.88, 0.10 end
                    return 1.00, 0.22, 0.10
                end,
            }
        end
        if KnowsSpell(LEVITATE_ID) then
            items[#items + 1] = {
                itemID = LIGHT_FEATHER_ID, icon = ItemIcon(LIGHT_FEATHER_ID), usedBy = "Levitate",
                color = function(count)
                    if count > 0 then return 1.00, 1.00, 1.00 end
                    return 0.50, 0.50, 0.50
                end,
            }
        end
        return items
    end

    C.membersFor = EligibleMembers
    C.appearance = function() return { icon = GetSpecIcon() } end
    C.footerItems = FooterItems
    C.candleItems = function() return CandleItems() end
    C.restock = {
        enabledKey = "autoBuyCandles", targetKey = "candleTarget",
        label = "Buy candles at vendors to reach target", targetLabel = "Candle target per type",
        items = function() return CandleItems(true) end,
        names = { [HOLY_CANDLE_ID] = "Holy Candles", [SACRED_CANDLE_ID] = "Sacred Candles" },
    }
    -- The reagent a group cast spends, for a host's settings (Buffy's Casting & Reagents
    -- examples). Which candle depends on the Prayer and its rank (CandleItems), so it's said
    -- generically.
    C.groupReagent = function()
        return { name = "candle", icon = ItemIcon(SACRED_CANDLE_ID), note = "Holy or Sacred, by Prayer and rank" }
    end
    -- How many of the candle this Prayer spends are in the bags, for LibGroupBuffs'
    -- groupReagentCount (r52, Buffy #18): exactly 0 makes the left click cast the single.
    -- nil = unknown, or none is spent: no change. The library asks several times a rebuild, so
    -- which candle is C.refresh's work: finding a rank walks the whole spellbook (Wildly #116).
    local countedCandle = {}
    C.groupReagentCount = function(def)
        local candle = def.hasGroup and countedCandle[def.id]
        if not candle then return nil end
        return API.CountItem(candle)
    end
    C.previewFooterItems = function()
        return {
            { itemID = HOLY_CANDLE_ID, icon = ItemIcon(HOLY_CANDLE_ID), usedBy = "Prayer of Fortitude" },
            { itemID = LIGHT_FEATHER_ID, icon = ItemIcon(LIGHT_FEATHER_ID), usedBy = "Levitate" },
        }
    end
    C.refresh = function()
        local rank, how = GetPrayerRank()
        g_PrayerRank = rank
        countedCandle = {}
        if F.ReagentFree(host) then return end
        countedCandle.fort = ({ HOLY_CANDLE_ID, SACRED_CANDLE_ID })[TrustedFortRank(rank, how) or 0]
        countedCandle.spirit, countedCandle.shadow = SACRED_CANDLE_ID, SACRED_CANDLE_ID
    end
    C.icon = PRIEST_ICON
    C.enabledKeys = { fort = "trackFort", spirit = "trackSpirit" }
    C.modeKeys = { shadow = "shadowMode" }
    -- The buffs hunter and warlock pets never take (EligibleMembers), and the
    -- buff whose "always in battlegrounds" setting F.ShowRule and the settings
    -- sheet read, when the host stores it.
    C.petFiltered = PET_FILTERED
    C.bgKeys = { shadow = "shadowInBG" }
    C.reopenForAura = true
    -- One row per instance in Family/Instances.lua (Buffy #87): the registry holds
    -- identity (key, mapID, category), this file only the Priest's recommendation.
    -- A host seeds shadowInstances[entry.key] from entry.default. A partial install
    -- without the registry gets an empty list here; the host reports the missing
    -- file in its own words.
    C.instances = {}
    local REGISTRY = F.instances
    if type(REGISTRY) == "table" then
        for _, inst in ipairs(REGISTRY) do
            local rec = RECOMMEND[inst.key]
            if rec then
                C.instances[#C.instances + 1] = { key = inst.key, label = inst.label, mapID = inst.mapID,
                    category = inst.category, default = rec.default, tooltip = rec.tooltip }
            end
        end
    end
    return C
end
