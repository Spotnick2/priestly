-- ============================================================================
-- Family/Instances.lua  -  the instances a class can track "in selected
-- instances", by their stable identity (Buffy #87, docs/FAMILY.md).
--
-- Identity only: each class keeps its own recommendations and tooltips, keyed
-- by `key` (Family/Priest.lua, Family/Mage.lua).
--   key    the saved choice's key, and the checkbox label unless `label` is
--          set. Never change one: a player's saved choice lives under it.
--   label  optional display text, when the shown name should differ from key.
--   mapID  the instance map ID, the 8th value of GetInstanceInfo(). The host
--          matches on it, so a localized or renamed instance still finds its
--          choice. An entry without one is matched by name, as a fallback.
--
-- Evidence for the IDs:
--   * all 31: the client's Map table at 1.60.1.71346 (wago.tools, through
--     References/Tools/Wago/wago.py), each an InstanceType 1 (dungeon) or 2
--     (raid) row, compared by name on 2026-12-10;
--   * Ruins of Lordaeron 2999: also measured live (Priestly's
--     docs/FOREVER-PROBE.md, GetInstanceInfo in the instance).
-- Awaiting identity evidence (matched by name only): none.
--
-- Five keys differ from the client's own names, which is why matching by name
-- never found them: The Deadmines (Map "Deadmines"), The Stockade ("Stormwind
-- Stockade"), The Temple of Atal'Hakkar ("Sunken Temple"), Krol'Dok
-- Stronghold ("Krol'dok Stronghold"), Shaper's Terrace ("The Shaper's
-- Terrace").
-- ============================================================================

local _, ns = ...
local F = ns.family
if not F then return end   -- Family/Family.lua didn't load: the host reports it (#101).

F.instances = {
    { key = "The Barrow Deeps",          mapID = 3052, category = "Raids" },
    { key = "Hyjal Summit",              mapID = 2981, category = "Raids" },
    { key = "Onyxia's Lair",             mapID = 249,  category = "Raids" },

    { key = "Ragefire Chasm",            mapID = 389,  category = "Dungeons" },
    { key = "The Hall of Thanes",        mapID = 3065, category = "Dungeons" },
    { key = "Ruins of Lordaeron",        mapID = 2999, category = "Dungeons" },
    { key = "Wailing Caverns",           mapID = 43,   category = "Dungeons" },
    { key = "The Deadmines",             mapID = 36,   category = "Dungeons" },
    { key = "Shadowfang Keep",           mapID = 33,   category = "Dungeons" },
    { key = "The Stockade",              mapID = 34,   category = "Dungeons" },
    { key = "Excavation Site: Wetlands", mapID = 2998, category = "Dungeons" },
    { key = "Blackfathom Deeps",         mapID = 48,   category = "Dungeons" },
    { key = "City of Dalaran",           mapID = 2959, category = "Dungeons" },
    { key = "Scarlet Monastery",         mapID = 189,  category = "Dungeons" },
    { key = "Gnomeregan",                mapID = 90,   category = "Dungeons" },
    { key = "Razorfen Kraul",            mapID = 47,   category = "Dungeons" },
    { key = "The Drowned City",          mapID = 2970, category = "Dungeons" },
    { key = "Krol'Dok Stronghold",       mapID = 3039, category = "Dungeons" },
    { key = "Razorfen Downs",            mapID = 129,  category = "Dungeons" },
    { key = "Uldaman",                   mapID = 70,   category = "Dungeons" },
    { key = "Zul'Farrak",                mapID = 209,  category = "Dungeons" },
    { key = "Maraudon",                  mapID = 349,  category = "Dungeons" },
    { key = "Alcaz Prison",              mapID = 2994, category = "Dungeons" },
    { key = "The Temple of Atal'Hakkar", mapID = 109,  category = "Dungeons" },
    { key = "Blackrock Depths",          mapID = 230,  category = "Dungeons" },
    { key = "Blackrock Spire",           mapID = 229,  category = "Dungeons" },
    { key = "Blackmaw Hold",             mapID = 2974, category = "Dungeons" },
    { key = "Dire Maul",                 mapID = 429,  category = "Dungeons" },
    { key = "Scholomance",               mapID = 289,  category = "Dungeons" },
    { key = "Stratholme",                mapID = 329,  category = "Dungeons" },
    { key = "Shaper's Terrace",          mapID = 3001, category = "Dungeons" },
}
