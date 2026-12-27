-- ============================================================================
-- PriestlyFamily.lua  -  Priestly's host for Buffy's Priest recipe (#151).
--
-- The Family/ files are Buffy's, copied byte for byte at the commit family.pin
-- names (Buffy docs/FAMILY.md): never edit them here, re-export instead. They
-- own the Priest rules: the buffs, who each row covers, the candles and the
-- feather, the spec icon, the instance list, and when Shadow Protection shows.
-- Since #162 they also hold the options pages' widgets, the Priest's sheet and
-- the instance dialog. Priestly keeps its product: PriestlyAccountDB and
-- PriestlyDB, every write to them, its defaults, which options pages there are,
-- its window and its words.
--
-- This file builds the host the recipe reads settings through and calls the
-- recipe once. PriestlyConfig.lua and Priestly.lua find the result in the
-- addon's private table (ns.priest, ns.host), never in a global, so Buffy's
-- copy of the recipe and this one never meet when both addons are loaded.
-- ============================================================================

local _, ns = ...

-- PriestlyCompat.lua has already said in chat why Priestly cannot start if the
-- shared library is missing. Stop here, as the other files do.
if not Priestly.API then return end

local function Say(text)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r " .. text) end
end

-- What Priestly uses from Family/, named when it is missing. F.API changes only
-- when the recipe interface breaks, and recipes and rules are added without
-- raising it, so each one is checked too. The registry as well: without it the
-- recipe's instance list is empty, and the migration off the TBC line would
-- drop every saved instance as unknown.
local FAMILY_API = 1
local F = ns.family
local function MissingPart()
    if type(F) ~= "table" or type(F.recipes) ~= "table" then return "Family/Family.lua" end
    if F.API ~= FAMILY_API then
        return "recipe interface " .. FAMILY_API .. " (found " .. tostring(F.API) .. ")"
    end
    if type(F.Mode) ~= "function" or type(F.ShowRule) ~= "function"
        or type(F.AuraAction) ~= "function" or type(F.CastAction) ~= "function" then
        return "Family/Family.lua's visibility rules"
    end
    if type(F.PlanRestock) ~= "function" then return "Family/Family.lua's restock planner" end
    if type(F.ReagentFree) ~= "function" then return "Family/Family.lua's reagent rule" end
    if type(F.instances) ~= "table" then return "Family/Instances.lua" end
    if type(F.recipes.PRIEST) ~= "function" then return "Family/Priest.lua" end
    -- The options pages' files (PriestlyOptions.lua).
    for _, part in ipairs({ "Settings", "ClassSheet", "InstancePicker" }) do
        if type(F[part]) ~= "function" then return "Family/" .. part .. ".lua" end
    end
end

-- Only a broken package gets here. One line in chat, then PriestlyConfig.lua
-- and Priestly.lua stop at their first lines, as they do for a missing library.
local missing = MissingPart()
if missing then
    Say("|cffff6666Priestly cannot start:|r its Priest rules are incomplete: " .. missing
        .. " is missing. Reinstalling Priestly should fix it.")
    return
end

-- The settings Priestly offers, and so the only ones the recipe and the options
-- pages may read. The
-- recipe also knows settings Buffy has and Priestly does not (showReagents). A
-- saved table can still hold such a key (hand-edited, or from another version),
-- and answering with it would change something no Priestly control can change
-- back. So anything not listed here is nil, whatever the saved table holds. tests/test_family.lua
-- checks this list is DEFAULTS plus the instance list.
local SUPPORTED = {
    trackFort = true, trackSpirit = true,
    shadowMode = true, shadowInBG = true, shadowInstances = true,
    showSolo = true, trackPets = true, frameAlpha = true, frameScale = true,
    popoverSide = true, growDirection = true, lockFrame = true, showClickHints = true,
    buffDuration = true, groupMode = true, groupMinCount = true,
    autoBuyCandles = true, candleTarget = true,
}

-- Looked up when the recipe asks, because what they read comes later: the saved
-- table at login, Priestly_IsBuffEnabled from PriestlyConfig.lua, and the
-- engine and the window policy from Priestly.lua (ns.engine, ns.vis).
local host = {
    Get = function(key)
        local db = PriestlyAccountDB
        if type(db) ~= "table" or not SUPPORTED[key] then return nil end
        return db[key]
    end,
    IsBuffEnabled = function(id) return Priestly_IsBuffEnabled(id) end,
    API = Priestly.API,
    ReadAura = function(unit, names) return ns.engine:ReadAura(unit, names) end,
    WantsOpen = function() return ns.vis:WantsOpen() end,
    -- What detect mode reads instead of ReadAura, so it knows of the player's own cast
    -- while the client hides buffs, and the rebuild it asks for when that cast's
    -- estimate ends (#180, Buffy #163).
    BuffRem = function(unit, def) return ns.engine:BuffRem(unit, def) end,
    ScheduleRefresh = function() Priestly_ScheduleRefresh() end,
    -- The shared rule says it once per name a session, and only in "by instance"
    -- mode inside a dungeon or raid. The id as well as the name, because the id
    -- is the half that can be trusted: it is the same in every language.
    UnknownInstance = function(name, mapID)
        Say("does not recognise this instance: |cffffffff\"" .. tostring(name)
            .. "\"|r (id |cffffffff" .. tostring(mapID)
            .. "|r) - Shadow Protection's \"by instance\" mode cannot "
            .. "work here. Please report that id so it can be added.")
    end,
}

-- PriestlyOptions.lua adds what only the options pages use: the writes, with
-- what each does to the window, and the words.
ns.host = host
ns.priest = F.recipes.PRIEST(host)
ns.supported = SUPPORTED

-- The Prayers this priest knows without their single buff, by name, or nil.
-- Both clicks then carry the Prayer, and neither "single buffs only" nor the
-- minimum can hold it back: the library only swaps a Prayer for a single it
-- knows (LeftForm). The options and /priestly help say so (Codex on #165).
function ns.PrayersWithoutSingle()
    local names = {}
    for _, def in ipairs(ns.priest.defs) do
        if def.hasGroup and not def.hasSingle then names[#names + 1] = def.grp end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end
