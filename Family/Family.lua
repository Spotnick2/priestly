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
-- that what it uses is there (F.recipes.MAGE, F.ShowRule, F.AuraMayReopen):
-- they are added without breaking anything, so F.API doesn't change for them.
--
-- Besides the recipes, this file holds the rules every class with modes shares:
-- F.Mode, F.ShowRule (the engine's isVisible) and F.AuraMayReopen (#96).
-- ============================================================================

local _, ns = ...
local F = ns.family or {}
ns.family = F

F.API = 1
F.recipes = F.recipes or {}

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
function F.AuraMayReopen(host, C, unit)
    if not host.WantsOpen() then return false end
    for _, def in ipairs(C.defs) do
        if (def.hasSingle or def.hasGroup) and Mode(host, C, def) == "detect"
            and host.IsBuffEnabled(def.id) and Detected(host, unit, def.names) then
            return true
        end
    end
    return false
end
