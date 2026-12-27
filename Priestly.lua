-- ============================================================================
-- Priestly Forever  –  Pally Power–style Priest buff manager
-- World of Warcraft: Forever 1.60.1  ·  /priestly [show|hide|test|help]
--
-- Every removed/moved API goes through Priestly.API (PriestlyCompat.lua).
--
-- Main frame rows (per group, per buff):
--   [Icon] [██████████████  2  27:54]   ← left-click = group Prayer, or the
--                                          single buff when no Prayer exists,
--                                          when solo, or when the player's
--                                          settings say so (#162)
--                                        ← right-click = single on 1st missing
--                                        ← mouseover = popover
--
-- Popover (left panel, on mouseover):
--   [PrayerIcon]  Prayer of Fortitude
--   ──────────────────────────────────
--   R [ClassIcon] Name           27:54  ← left-click = group Prayer on them
--   R [ClassIcon] Name            MISS  ← right-click = single buff
--   R [ClassIcon] Name           19:40  ← grey: estimated from your own cast
--   R [ClassIcon] Name               ?  ← aura unreadable (combat secrecy)
-- ============================================================================

local _, ns = ...
local addonName = "Priestly"

-- ─── Compat layer (PriestlyCompat.lua, loaded first) ─────────────────────────
local API = Priestly.API

-- PriestlyCompat.lua has already said in chat why Priestly cannot start if the
-- shared library is missing. Stop here rather than building half an addon and
-- failing further down, far from the cause.
if not API then return end

-- Buffy's Priest recipe (Family/Priest.lua, built for Priestly by
-- PriestlyFamily.lua, #151): the buffs, who each row covers, the candles and
-- the feather, the spec icon and the instance list. PriestlyFamily.lua has
-- already said so in chat if it is missing.
local PRIEST = ns.priest
if not PRIEST then return end
local F, host = ns.family, ns.host
local DEFS = PRIEST.defs

local VERSION = API.AddonVersion(addonName)

-- ─── Sizes ───────────────────────────────────────────────────────────────────
-- The window is LibGroupBuffs' UI.lua; it sizes its own pools from the worst
-- roster the engine can produce. Priestly decides one number: how many members
-- a popover lists, which is also how many pets share a pet row.
local MAX_MEMBERS = 8

-- ─── The buff engine (LibGroupBuffs-1.0's Engine.lua) ─────────────────────
--
-- Aura reads and the combat-secrecy cache, durations, the roster, group stats,
-- target picking, click mapping and UNIT_AURA filtering are shared with Wildly
-- and Magely. Priestly supplies the recipe's definitions, member filter and
-- visibility rule, its own config, and where learned durations are stored. The
-- recipe's `duration` is only a seed: the engine learns the real one from live
-- auras. The UI below calls the engine through these thin locals, which look
-- the method up at call time so a newer embedded copy of the library is the one
-- that runs.

-- When Shadow Protection shows: always, when somebody has it, or in the
-- instances ticked for it (Family/Family.lua). Built once, because it remembers
-- which unknown instances it has reported and, in detect mode, who last had the
-- buff: a read the client refuses, as at a boss pull, keeps that answer (#180).
-- ForgetDetected(key) drops it when that setting changes.
local IsVisible, ForgetDetected = F.ShowRule(host, PRIEST)

local engine = Priestly.GB.Engine({
    defs       = DEFS,
    bucketSize = MAX_MEMBERS,           -- pets are split into popover-sized buckets
    showSolo      = function() return Priestly_ShowSolo() end,
    trackPets     = function() return Priestly_TrackPets() end,
    membersFor    = PRIEST.membersFor,
    isBuffEnabled = function(defId) return Priestly_IsBuffEnabled(defId) end,
    isVisible     = IsVisible,
    learnDuration   = function(spell, secs) Priestly_LearnDuration(spell, secs) end,
    learnedDuration = function(spell) return Priestly_GetLearnedDuration(spell) end,
})
-- The recipe's rules read auras through this engine (PriestlyFamily.lua), so
-- they join the aura pass the window opens around a rebuild instead of walking
-- the roster a second time (#6).
ns.engine = engine

local ST_HAS     = Priestly.GB.STATES.HAS
local ST_MISSING = Priestly.GB.STATES.MISSING
local ST_UNKNOWN = Priestly.GB.STATES.UNKNOWN
local PET_GROUP  = Priestly.GB.PET_GROUP

-- Resolve localized names and what this priest knows. Rerun on SPELLS_CHANGED
-- and talent changes: what a priest knows changes as they level, and at the
-- current beta cap no priest can LEARN the group spells - though the client
-- still resolves their names by ID, so they are not unresolved (see above).
local function RefreshSpellData()
    engine:RefreshSpells()
    -- Reads Prayer of Fortitude's rank, tracked or not, so the library's record
    -- of an unreadable one is current for the report and the warning below.
    PRIEST.refresh()
end

local function ClickSpells(def) return engine:ClickSpells(def) end
local function BuffRem(unit, def) return engine:BuffRem(unit, def) end
local function DurationFor(...) return engine:DurationFor(...) end
local function PruneAuraCache() return engine:PruneCache() end
local function IsValidTarget(unit) return engine:IsValidTarget(unit) end
local function PickTarget(...) return engine:PickTarget(...) end
local function GatherGroups() return engine:GatherGroups() end
local function ActiveDefs(groups, ord) return engine:ActiveDefs(groups, ord) end
local function MembersFor(def, members) return engine:MembersFor(def, members) end
local function GroupStat(members, def) return engine:GroupStat(members, def) end
local function AuraEventIsRelevant(unit, updateInfo)
    return engine:AuraEventIsRelevant(unit, updateInfo)
end

-- ─── State ───────────────────────────────────────────────────────────────────
-- False until PLAYER_LOGIN has read the class, and for good on any other class,
-- where that is the only event Priestly ever registers (#163).
local g_IsPriest = false

-- The test window (/priestly test, #121), or nil: this session only, never saved.
--   exitPending   its end was asked in combat, so it ends when the fight does
--   joined        the client said we joined a group meanwhile
--   soloToggles   "Show while solo" was changed meanwhile: each value, in order
local preview
-- The slash commands about the real window typed in combat during a test, in order.
-- They run once the fight and the test are over.
local waitingCommands = {}

-- ─── What names are we actually matching? ────────────────────────────────────
--
-- Spell names come from the client, by ID, so they speak whatever language it
-- does. When that fails the name stays as the English literal in DEFS, which
-- matches no aura on a localized client - every member reads as unbuffed, and
-- the addon looks exactly like a raid with no buffs. That was reported once
-- from CurseForge and never diagnosed, because nothing Priestly said named
-- the problem (#21).
--
-- So `/priestly help` prints what it is matching on. A "not working" report
-- then arrives carrying its own answer, without the reporter having to know
-- what to look for.
-- Asked at print time, never captured. The library upgrades IN PLACE: a
-- sibling addon shipping a newer copy replaces the methods this addon is
-- already running, so a version read at load would name the copy that lost.
-- That is the same rule AGENTS.md states for functions, and the line exists
-- to tell a bug report which code actually ran.
-- LibStub's number, not the instance's GB.MINOR: a newer copy registers with
-- LibStub before any of its code runs, and its code upgrades this one section
-- by section, while GB.MINOR is written only near its end. A copy that threw
-- partway is still the code that is (partly) running, so the report names it
-- - and says it is incomplete, next to the last copy that did finish
-- (lib.ready), because a bare number would read the same as a healthy one.
local function LiveLibraryMinor()
    local lib, live = LibStub("LibGroupBuffs-1.0", true)
    if not live then return "?" end
    if lib.ready ~= live then
        return tostring(live) .. " (incomplete; r" .. tostring(lib.ready) .. " complete)"
    end
    return live
end

local FROM_NOTE = {
    resolved   = "",
    remembered = " (remembered)",
    fallback   = " |cffff6666(UNRESOLVED - English name)|r",
    unknown    = " (provenance unknown)",
}

function Priestly_PrintSpellReport()
    if not DEFAULT_CHAT_FRAME then return end
    -- Asked for here, before the report is built. Whether a rank could be read
    -- is recorded as a side effect of reading it, and a solo priest whose candle
    -- vanished, who opens no window and types /priestly help to find out why,
    -- must not get a report with nothing in it about the rank.
    PRIEST.refresh()
    local report = engine:SpellReport()
    local API = Priestly.API
    DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r Spell names, as this client gave them:")
    DEFAULT_CHAT_FRAME:AddMessage(string.format("  locale %s, game build %s, Priestly %s, library r%s",
        tostring(report.locale), tostring(API.ClientBuild and API.ClientBuild() or "?"),
        tostring(API.AddonVersion and API.AddonVersion("Priestly") or "?"),
        tostring(LiveLibraryMinor())))
    for _, entry in ipairs(report) do
        for _, form in ipairs(entry.forms) do
            DEFAULT_CHAT_FRAME:AddMessage(string.format("  %-7s %-6s %s%s%s",
                entry.id, form.role, tostring(form.name),
                FROM_NOTE[form.from] or "", form.known and "" or " - not learned"))
        end
    end
    if report.ranks then
        for _, r in ipairs(report.ranks) do
            DEFAULT_CHAT_FRAME:AddMessage(string.format(
                "  |cffff6666rank unreadable|r  %s  - the client says \"%s\", "
                .. "which carries no number Priestly can read",
                tostring(r.name), tostring(r.subtext)))
        end
        if Priestly_IsBuffEnabled and not Priestly_IsBuffEnabled("fort") then
            DEFAULT_CHAT_FRAME:AddMessage("  Prayer of Fortitude is turned off, "
                .. "so its candle is not counted anyway. Please report this "
                .. "with the line above.")
        else
            DEFAULT_CHAT_FRAME:AddMessage("  Rank decides which candle a Prayer "
                .. "burns, so its candle is not counted rather than counting "
                .. "the wrong one; candles your other Prayers burn still are. "
                .. "Please report this with the line above.")
        end
    end
    if (report.unresolved or 0) > 0 then
        DEFAULT_CHAT_FRAME:AddMessage("  |cffff6666" .. report.unresolved
            .. " name(s) could not be read from the client.|r Buffs Priestly cannot name are "
            .. "read as missing on everyone. Please report this with the lines above.")
    end
    -- r34: forms built by an older copy of the library, whose names may be
    -- either. Counted apart so they are said rather than hidden in a zero.
    -- Read with `or 0`: an older active copy has no such field.
    if (report.unknown or 0) > 0 then
        DEFAULT_CHAT_FRAME:AddMessage("  " .. report.unknown .. " name(s) of unknown origin "
            .. "(built by an older copy of the library, so English or this client's).")
    end
end

-- Said once a session, and only when something is actually broken by it: a
-- name still on its English fallback for a buff the player is tracking.
-- Deliberately not keyed on the locale - resolution can fail on an English
-- client too, and a German client whose names all resolved is fine.
local g_WarnedUnresolved = false
local g_WarnedRank = false

-- Said once a session when a rank could not be read, on the same footing as
-- an unresolved name. The reagent counter simply stops existing otherwise,
-- and "the footer disappeared" is no easier to act on than "the count looks
-- wrong" - the whole argument for not guessing the candle applies to not
-- staying quiet about it either.
local function WarnIfRankUnreadable()
    if g_WarnedRank or not DEFAULT_CHAT_FRAME then return end
    if not g_IsPriest then return end
    -- Fortitude's is the only rank that picks a candle, and an untracked
    -- Fortitude counts none whatever its rank. Not spent here, so turning it
    -- on later (Priestly_OnConfigChanged) still warns.
    if Priestly_IsBuffEnabled and not Priestly_IsBuffEnabled("fort") then return end
    -- Read now, as Priestly_PrintSpellReport does and for the same reason.
    PRIEST.refresh()
    local report = engine:SpellReport()
    if not report.ranks then return end
    g_WarnedRank = true
    DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r |cffff6666Could not read which rank "
        .. "of a group Prayer you know.|r Rank decides which candle it burns, so that candle "
        .. "is not counted rather than counting the wrong one. |cffffffff/priestly help|r "
        .. "has the details.")
end

local function WarnIfNamesUnresolved()
    if g_WarnedUnresolved or not DEFAULT_CHAT_FRAME then return end
    -- Before login there is no saved table, and Priestly_IsBuffEnabled answers
    -- "enabled" for everything: a character whose Spirit is switched off would
    -- spend the once-a-session warning before its own settings were readable.
    -- No event but login reaches here sooner (#163); this covers every other caller.
    if not g_IsPriest then return end
    local report = engine:SpellReport()
    for _, entry in ipairs(report) do
        for _, form in ipairs(entry.forms) do
            if form.from == "fallback" and Priestly_IsBuffEnabled
                and Priestly_IsBuffEnabled(entry.id) then
                g_WarnedUnresolved = true
                DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r |cffff6666Could not read "
                    .. "some spell names from the game client.|r Buffs it cannot name are shown "
                    .. "as missing on everyone. |cffffffff/priestly help|r has the details.")
                return
            end
        end
    end
end

-- Both warnings, from every path that had one. They are SEPARATE latches
-- and must be tried separately: nesting the rank check inside the name check
-- put it after that function's own early return, so a priest who had already
-- been warned about a name - and then learned a Prayer whose rank will not
-- read - was never told why their reagent counter vanished. One latch spent
-- must not spend the other.
local function WarnAboutSpells()
    WarnIfRankUnreadable()
    WarnIfNamesUnresolved()
end

-- Filling the extension point PriestlyConfig leaves empty. Turning a buff ON
-- is the other moment an unresolved name starts to matter: that row reads
-- MISS on everyone from then on, and without this nothing would explain it
-- for the rest of the session. Cheap, as that hook asks: the latch returns on
-- the first line once anything has been said.
function Priestly_OnConfigChanged(key)
    -- Every key, before anything can return: the rule keeps to its own.
    ForgetDetected(key)
    if key == "trackFort" or key == "trackSpirit" then WarnAboutSpells() end
end

-- Settings writes go through PriestlyConfig's single write path (issue #35).
-- Guarded like every other cross-file helper in this file: if PriestlyConfig
-- failed to load, a bare call would throw from a drag or a refresh instead of
-- quietly doing nothing.
local function SetConfig(key, value)
    if Priestly_SetConfig then Priestly_SetConfig(key, value) end
end

-- ─── The window (LibGroupBuffs-1.0's UI.lua) ─────────────────────────────────
--
-- Rows, popover, clicks, dragging, the ticker and what combat defers are shared
-- with Wildly and Magely. Priestly supplies its title and config, and the
-- recipe's spec icon and reagents. WHEN the window opens is the library's too,
-- through the policy object built below; the events and slash commands here
-- report what happened.
local ui = Priestly.GB.UI({
    engine  = engine,                   -- owner is the instance's: GB.UI fills it in
    title   = "|cff99ddffPriestly|r",
    version = VERSION,
    minimizable = true,
    appearance = PRIEST.appearance,
    unknownClassIcon = PRIEST.icon,
    footerItems = PRIEST.footerItems,
    previewFooterItems = PRIEST.previewFooterItems,
    alpha       = function() return Priestly_GetFrameAlpha and Priestly_GetFrameAlpha() or 0.96 end,
    scale       = function() return Priestly_GetFrameScale and Priestly_GetFrameScale() or 1.00 end,
    -- `Priestly_FrameLocked and` is not decoration: if PriestlyConfig fails to
    -- load, calling a nil global would throw - silently, errors are off by
    -- default here - and kill the drag. Short-circuiting leaves the window
    -- draggable, which is the safe way to be wrong.
    locked      = function() return Priestly_FrameLocked and Priestly_FrameLocked() or false end,
    popoverSide = function() return Priestly_PopoverSide and Priestly_PopoverSide() or "auto" end,
    growDirection = function() return Priestly_GrowDirection and Priestly_GrowDirection() or "down" end,
    showClickHints = function() return not Priestly_ShowClickHints or Priestly_ShowClickHints() end,
    -- What a left click on a row may cast in a group (#162). Asked at every
    -- pick, so a change applies to the next click out of combat.
    buffDuration = function() return Priestly_BuffDuration ~= nil and Priestly_BuffDuration() end,
    groupMin     = function() if Priestly_GroupMin then return Priestly_GroupMin() end end,
    -- With none of its candles left, that click casts the single buff (LibGroupBuffs
    -- r52, #178). The library rereads it on RefreshFooter, which BAG_UPDATE calls below.
    groupReagentCount = PRIEST.groupReagentCount,
    getPos = function()
        if not PriestlyAccountDB then return nil, "PriestlyAccountDB was nil" end
        if not PriestlyAccountDB.pos then return nil, "PriestlyAccountDB.pos was nil" end
        return PriestlyAccountDB.pos
    end,
    setPos     = function(pos) SetConfig("pos", pos) end,
    setVisible = function(visible) Priestly_SetWindowVisible(visible) end,
    onMinimizeDeferred = function(_, minimized)
        DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r The window "
            .. (minimized and "minimizes" or "restores") .. " when you leave combat.")
    end,
    -- The window parents secure buttons, so in combat the client refuses to
    -- hide it (docs/FOREVER-PROBE.md section 13). Every close the PLAYER asked
    -- for - the X button, /priestly hide - lands here, so neither looks
    -- ignored. Since r27 the window's own closes do too (the group emptied,
    -- the solo checkbox unticked), with `manual` false - in the library, for
    -- all three addons, rather than by marking the toggle manual, which would
    -- conflate "not while solo" with "not at all". The two are worded apart on
    -- purpose, as Magely and Wildly do: after an automatic close the player's
    -- X is answered again in the same fight, and the same line twice would
    -- read as a glitch (LibGroupBuffs#45).
    onCloseDeferred = function(_, manual)
        if manual then
            DEFAULT_CHAT_FRAME:AddMessage(
                "|cff99ddff[Priestly]|r The window closes when you leave combat.")
        else
            DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r Nothing to show here now:"
                .. " the window closes itself when you leave combat.")
        end
    end,
})

-- When the window opens itself, and when it must not. Priestly still owns its
-- events, its slash commands and its class; this decides what each of them
-- means for the window. It lived here, in Wildly and in Magely as three
-- near-identical copies, and every defect they produced was the same shape:
-- found in one addon, fixed there, and left standing in the others.
-- LibGroupBuffs#22 lists them - one place, rather than a tally in each file
-- that drifts out of step with the other two, which is how this file came to
-- claim six while the branch that wrote it had found seven.
local vis = Priestly.GB.Visibility({
    ui            = ui,
    isMyClass     = function() return g_IsPriest end,
    showSolo      = function() return Priestly_ShowSolo() end,
    getPreference = function() return Priestly_WindowVisible() end,
    setPreference = function(v) Priestly_SetWindowVisible(v) end,
})
ns.vis = vis     -- the recipe's reopen gate asks it first (PriestlyFamily.lua)

-- Refusal memory (LibGroupBuffs r39, #97). When the client refuses a buff cast
-- out of combat with "A more powerful spell is already active" (a world buff,
-- Camp Benefits), whether from the window, an action bar or a macro, the row's
-- click-time target skips that member for a while. The library learns it from these events, so each one goes to it
-- whole, from a frame of its own: the main handler passes on only two
-- arguments. A world buff can't simply be listed as covering Fortitude: a high
-- enough rank of Fortitude beats it, so only the client's refusal says.
local refusalFrame = CreateFrame("Frame")

-- Something may have given a hidden window a row: ask the policy now, or, in combat,
-- once after the fight. The latch is Priestly's own, and only PLAYER_REGEN_ENABLED
-- clears it. `action` is F.AuraAction's or F.CastAction's; nil asks nothing.
local auraVisibilityPending = false
local function AskToReopen(action)
    if action == "latch" then
        auraVisibilityPending = true
    elseif action == "reopen" then
        vis:ContentChanged()
    end
end

refusalFrame:SetScript("OnEvent", function(_, event, ...)
    ui:RefusalEvent(event, ...)
    -- While the client hides buffs, the priest's own cast is the only sign of Shadow
    -- Protection (#180, Buffy #163). After the library, which has just learned of the
    -- cast; it refreshes a visible window itself. A test's end rebuilds the real one.
    if event == "UNIT_SPELLCAST_SUCCEEDED" and not preview then
        local unit, _, spellID = ...
        AskToReopen(F.CastAction(host, PRIEST, unit, spellID, ui:IsVisible(), InCombatLockdown()))
    end
end)

-- ─── Global hooks for PriestlyConfig.lua and PriestlyOptions.lua ────────────────────────────────────

function Priestly_ScheduleRefresh()
    ui:ScheduleRefresh()
end

-- Something may have given the window rows, or taken them away: a setting, a
-- spell learned, zoning into an instance that is on the list. The library
-- decides what that means for a window that is open, one the player closed,
-- and one that closed itself for want of rows - three cases that took five
-- separate fixes across three addons to get right once.
function Priestly_ForceRebuild()
    vis:ContentChanged()
end

-- Called when the solo checkbox is toggled in config. The policy could close the
-- test window, so it hears of it when the test ends.
function Priestly_OnSoloToggle(enabled)
    if preview then
        preview.soloToggles[#preview.soloToggles + 1] = enabled == true
        return
    end
    vis:SoloToggled(enabled)
end

-- Apply frame alpha from config
function Priestly_ApplyAlpha()
    ui:ApplyAppearance()
end

-- ─── The test window (#121) ──────────────────────────────────────────────────
--
-- /priestly test: the window with five or eight full groups nobody is in, to
-- size it before a raid. The library draws it (ui:SetPreview) and leaves its rows
-- nothing to cast. What is here is Buffy's StartPreview and
-- EndPreview: meanwhile the live events are left alone (the event handler), and
-- the end puts back the real roster under the usual rules for opening. A setting
-- changed meanwhile redraws the test window through the hooks above.

local function Say(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r " .. text)
end

-- `command` is the slash command that ends the test, nil for `test off`. In combat it
-- waits with the exit, or a window the player asked to hide would come back.
-- PLAYER_REGEN_ENABLED runs what waits.
local function EndPreview(command)
    if not preview then return end
    -- The window parents secure buttons, so it can't change in combat.
    if InCombatLockdown() then
        preview.exitPending = true
        if command then waitingCommands[#waitingCommands + 1] = command end
        Say("The test window closes when you leave combat."
            .. (command and " |cffffffff" .. strtrim("/priestly " .. command) .. "|r runs then." or ""))
        return
    end
    ui:SetPreview(nil)      -- which also puts the real window back where it stood
    ui:Close()
    local ended = preview
    preview = nil
    -- What the events left alone would have done.
    PruneAuraCache()
    engine:ClearRefusals()
    RefreshSpellData()
    WarnAboutSpells()
    for _, enabled in ipairs(ended.soloToggles) do vis:SoloToggled(enabled) end
    if ended.joined then vis:GroupJoined() end
    vis:RosterChanged()
    -- At once, not on a timer: the command that ended the test may ask whether the
    -- real window is open.
    if vis:WantsOpen() then ui:Update() end
end

local function StartPreview(groups)
    if InCombatLockdown() then
        Say("The test window can only open outside combat.")
        return
    end
    preview = preview or { soloToggles = {} }
    ui:SetPreview(groups)
    ui:Update()
    Say("Test window: " .. groups .. " full groups. Its rows cast nothing. "
        .. "|cffffffff/priestly test off|r returns to your real group.")
end

-- ─── Events ──────────────────────────────────────────────────────────────────

-- RegisterEvent throws on an unknown event name on this client, so every
-- registration goes through the compat helper, which reports what it skipped
-- rather than leaving a handler silently dead.
local evtFrame = CreateFrame("Frame", "PriestlyEvents")
Priestly.RegisterEvents(evtFrame, "PLAYER_LOGIN")

-- Everything else waits for a Priest's login (#163): another class isn't called
-- for a single aura, cast or bag change, and no event can ask for a window
-- before ui:Init() has set it up. A new event goes here, never at file scope.
local function RegisterGameplayEvents()
    Priestly.RegisterEvents(evtFrame,
        "READY_CHECK",
        "UNIT_AURA",
        "UNIT_PET",
        "RAID_ROSTER_UPDATE",
        "GROUP_ROSTER_UPDATE",
        -- The client saying you JOINED, rather than us inferring it from the
        -- roster changing. It fires: Blizzard's own UI for this build registers
        -- and acts on it (Blizzard_DamageMeter/DamageMeter.lua:78,
        -- Blizzard_QuickJoin/QuickJoin.lua:19, in C:/Projects/WoW/wow-ui-source).
        -- The roster heuristic stays as the fallback anyway - it costs nothing
        -- and covers every join we can see for ourselves.
        "GROUP_JOINED",
        "PLAYER_TALENT_UPDATE",
        "ACTIVE_TALENT_GROUP_CHANGED",
        "PLAYER_REGEN_ENABLED",
        "BAG_UPDATE",
        "SPELLS_CHANGED",
        -- The candle restock (PriestlyRestock.lua, #122).
        "MERCHANT_SHOW",
        "BAG_UPDATE_DELAYED")
    Priestly.RegisterEvents(refusalFrame, unpack(ui:RefusalEvents()))
    ns.RegisterZoneEvents()     -- PriestlyConfig.lua
end

-- UNIT_AURA filtering is the engine's (AuraEventIsRelevant above): only group
-- units, and on a partial update only Priestly's own spells.

-- In detect mode an aura is what gives Shadow Protection its row, so a window
-- that closed itself for want of rows has to be asked again when one arrives
-- (#150): a scheduled refresh does nothing for a closed window. Through the
-- policy object, never ui:Open, so a manual close still wins.
--
-- What to do is Buffy's shared decision (F.AuraAction, Buffy #128): refresh a
-- shown window, ask again for a hidden one when a learned, enabled, detect-mode
-- buff is now on the unit whose aura changed, or, in combat, where nothing can
-- be read, remember to ask once after the fight (AskToReopen, above).

evtFrame:SetScript("OnEvent", function(self, event, arg1, arg2)
    if event == "PLAYER_LOGIN" then
        local _, cls = UnitClass("player")
        g_IsPriest = (cls == "PRIEST")
        -- On another class Priestly builds nothing, saves nothing and says
        -- nothing (#163): no defaults, and nothing taken from or marked in a
        -- table an older version left on this character.
        if not g_IsPriest then return end
        RegisterGameplayEvents()

        -- The only login handler: the saved tables first, then the options
        -- pages, which read them, then the window. An error in the pages, or a
        -- PriestlyOptions.lua that didn't load, is reported like any other and
        -- costs the pages only: the window still starts.
        Priestly_EnsureDefaults()
        xpcall(function() ns.RegisterOptions() end, geterrorhandler())
        -- Per character, not shared: see Priestly_SetWindowVisible.
        if Priestly_WindowVisible() == nil then Priestly_SetWindowVisible(true) end

        -- Resolve localized spell names and what this priest actually knows
        -- before anything reads DEFS.
        RefreshSpellData()
        -- After the first resolve, so it can only fire on a real failure.
        WarnAboutSpells()

        ui:Init()

        -- Apply configured opacity
        Priestly_ApplyAlpha()

        -- Auto-open if Priest and in a group (or solo mode) - unless the
        -- window was deliberately closed, which is a preference that should
        -- survive a reload.
        -- A new session, and the auto-open decision with it: in a group or
        -- solo mode, and never over a window the player closed.
        vis:Login()

        DEFAULT_CHAT_FRAME:AddMessage(
            "|cff99ddff[Priestly]|r Loaded. Auto-opens when you join a group. " ..
            "Type |cffffffff/priestly help|r for commands. " ..
            "Type |cffffffff/priestly config|r for options."
        )
        return
    end

    -- In the test window, only what doesn't touch the window goes on, and the end of a
    -- fight. EndPreview catches up on the rest.
    if preview and event ~= "PLAYER_REGEN_ENABLED" and event ~= "MERCHANT_SHOW"
        and event ~= "BAG_UPDATE_DELAYED" then
        if event == "GROUP_JOINED" then preview.joined = true end
        return
    end

    if event == "READY_CHECK" then
        vis:ReadyCheck()

    elseif event == "UNIT_AURA" then
        -- The engine first, whatever the window does: it also clears remembered
        -- cast refusals, and keeps the secret payload inside the library.
        if AuraEventIsRelevant(arg1, arg2) then
            local action = F.AuraAction(host, PRIEST, arg1, ui:IsVisible(), InCombatLockdown())
            if action == "refresh" then
                ui:ScheduleRefresh()
            else
                AskToReopen(action)
            end
        end

    elseif event == "UNIT_PET" then
        -- Pet summoned or dismissed: rebuild to add/remove pet rows. Prune
        -- first, so a pet that left drops its cache and any refusal the
        -- library holds for it (r39, #97): one back within 30 s starts clean.
        PruneAuraCache()
        ui:ScheduleRefresh()

    elseif event == "GROUP_JOINED" then
        vis:GroupJoined()

    elseif event == "RAID_ROSTER_UPDATE" or event == "GROUP_ROSTER_UPDATE" then
        -- Priestly's own cache first, then the decision: the library reads the
        -- roster to make it, so anything the host must invalidate has to be
        -- invalidated before the call, not after.
        PruneAuraCache()
        vis:RosterChanged()

    elseif event == "PLAYER_TALENT_UPDATE" or event == "SPELLS_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        -- Newly learned spells change which rows exist and how they cast.
        RefreshSpellData()
        -- A spell just learned may resolve where it did not before, or fail
        -- where it did not. Latched, so this can only ever speak once.
        WarnAboutSpells()
        ui:ApplyAppearance()      -- the spec icon
        -- A rebuild: what a respec or a new spell changes is which rows
        -- exist, and the library decides whether a closed window should come
        -- back for them. In combat an open window can only move its counts,
        -- and the rebuild follows the fight.
        if ui:IsVisible() and InCombatLockdown() then
            ui:RefreshFooter()
        else
            vis:ContentChanged()
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        if preview and preview.exitPending then EndPreview() end
        -- Unpark, then the rebuild combat deferred - including a show asked
        -- for while locked down.
        ui:OnCombatEnd()
        -- Candles spent or looted in the fight reach the clicks now: the rebuild above
        -- waits 0.2 s, and the next pull may come first (#178).
        if ui:IsVisible() then ui:RefreshFooter() end
        -- After it: it finishes a drag released in the fight, which saves a position,
        -- and a waiting reset must be the last word (#173).
        local commands = waitingCommands
        waitingCommands = {}
        for _, command in ipairs(commands) do SlashCmdList["PRIESTLY"](command) end
        -- Then a detect-mode aura that arrived in combat (#150).
        if auraVisibilityPending then
            auraVisibilityPending = false
            vis:ContentChanged()
        end

    elseif event == "BAG_UPDATE" then
        -- Here and now, never delayed: a fight that starts right after the last candle
        -- goes keeps whatever the clicks hold (#178).
        if ui:IsVisible() then ui:RefreshFooter() end

    elseif event == "MERCHANT_SHOW" then
        ns.RestockReagents()

    elseif event == "BAG_UPDATE_DELAYED" then
        ns.ReportRestock()
    end
end)

-- ─── Slash commands ──────────────────────────────────────────────────────────

-- The commands that aren't about the real window. Any other, an unknown word included,
-- opens, closes or moves it, or replaces its saved position (adopt).
local NOT_THE_WINDOW = { help = true, config = true, options = true, settings = true, opt = true,
    pos = true }

SLASH_PRIESTLY1 = "/priestly"
SlashCmdList["PRIESTLY"] = function(msg)
    local cmd = strtrim(msg or ""):lower()

    -- On another class there is no window to show and nothing to save.
    if not g_IsPriest then
        DEFAULT_CHAT_FRAME:AddMessage(
            "|cff99ddff[Priestly]|r Priestly manages Priest buffs; it does nothing on this character.")
        return
    end

    local test = cmd == "test" and "" or cmd:match("^test%s+(.*)$")
    if test then
        if test == "off" or (test == "" and preview) then EndPreview()
        elseif test == "" or test == "5" or test == "8" then StartPreview(tonumber(test) or 5)
        else Say("Use |cffffffff/priestly test 5|r, |cffffffff/priestly test 8|r or "
            .. "|cffffffff/priestly test off|r.") end
        return
    end
    -- Any other command ends the test first. In combat it can't end, so a command about
    -- the real window waits with it, and it says so; the others act at once, as they do
    -- without a test, and leave it up (#173).
    if preview and not (NOT_THE_WINDOW[cmd] and InCombatLockdown()) then
        EndPreview(cmd)
        if preview then return end
    end

    if cmd == "help" then
        local c = "|cff99ddff[Priestly]|r"
        DEFAULT_CHAT_FRAME:AddMessage(c .. " Commands:")
        DEFAULT_CHAT_FRAME:AddMessage("  |cffffffff/priestly|r            toggle window")
        DEFAULT_CHAT_FRAME:AddMessage("  |cffffffff/priestly show|r       force open")
        DEFAULT_CHAT_FRAME:AddMessage("  |cffffffff/priestly hide|r       close")
        DEFAULT_CHAT_FRAME:AddMessage("  |cffffffff/priestly config|r     open the options")
        DEFAULT_CHAT_FRAME:AddMessage("  |cffffffff/priestly reset|r      reset window position")
        DEFAULT_CHAT_FRAME:AddMessage(
            "  |cffffffff/priestly test|r       show the window with 5 full groups (test 8: eight; test off: end)")
        DEFAULT_CHAT_FRAME:AddMessage("  |cffffffff/priestly pos|r        why the window is where it is")
        DEFAULT_CHAT_FRAME:AddMessage(
            "  |cffffffff/priestly adopt|r      share THIS character's old settings with all")
        DEFAULT_CHAT_FRAME:AddMessage("  |cffffffff/priestly help|r       this message")
        -- Describe the mapping that is actually live: without the group
        -- Prayers (the whole current level range) left-click is single-target.
        local anyGroup = false
        for _, d in ipairs(DEFS) do
            if d.hasGroup then anyGroup = true break end
        end
        DEFAULT_CHAT_FRAME:AddMessage(c .. " Main frame rows:")
        if anyGroup then
            local min = Priestly_GroupMin and Priestly_GroupMin()
            local left = "group Prayer in a group; solo, the single buff (Shadow Protection: still the Prayer)"
            if min == 0 then
                left = "single buff (set to single buffs only)"
            elseif min then
                left = "group Prayer when " .. min .. " or more need it, else the single buff"
            end
            if min ~= 0 and Priestly_BuffDuration and Priestly_BuffDuration() then
                left = left .. "; nothing when nobody needs it"
            end
            DEFAULT_CHAT_FRAME:AddMessage("  Left-click   " .. left)
            DEFAULT_CHAT_FRAME:AddMessage("  Right-click  single buff first missing person")
            if min ~= 0 then
                DEFAULT_CHAT_FRAME:AddMessage("  No candle for a Prayer: left-click casts its single buff, "
                    .. "if you know it, even when nobody needs it")
            end
            DEFAULT_CHAT_FRAME:AddMessage("  Only low-level members missing it: left-click casts the single buff "
                .. "on one of them within range")
            local prayerOnly = ns.PrayersWithoutSingle()
            if prayerOnly then
                DEFAULT_CHAT_FRAME:AddMessage("  " .. prayerOnly .. ": both clicks cast the Prayer, for a candle, "
                    .. "because you don't know its single buff")
            end
        else
            DEFAULT_CHAT_FRAME:AddMessage("  Left-click   buff the first person missing it")
            DEFAULT_CHAT_FRAME:AddMessage("  Right-click  same (no group Prayer known yet)")
        end
        DEFAULT_CHAT_FRAME:AddMessage("  Low level    single buffs are cast at the highest rank the person can take")
        DEFAULT_CHAT_FRAME:AddMessage("  In combat    right-click goes first to someone who died and was revived, "
            .. "not hunters or pets")
        DEFAULT_CHAT_FRAME:AddMessage("  Mouseover    open per-member popover")
        DEFAULT_CHAT_FRAME:AddMessage("  Header -/+   minimize/restore (this session; waits for combat to end)")
        local vendor = "candles are not bought for you (you can turn it on in the options)"
        if host.Get("autoBuyCandles") == true then
            vendor = ns.BuffyLoaded() ~= false and "nothing is bought while Buffy is loaded"
                or "candles bought up to " .. tostring(host.Get("candleTarget")) .. " of each type your Prayers use"
        end
        DEFAULT_CHAT_FRAME:AddMessage("  At a vendor  " .. vendor)
        DEFAULT_CHAT_FRAME:AddMessage(c .. " Popover (left panel):")
        if anyGroup then
            local left = "buff that person (the Prayer where the row would cast it)"
            if Priestly_BuffDuration and Priestly_BuffDuration() then
                left = "buff that person even when the row skips it (a candle when that is the Prayer)"
            end
            DEFAULT_CHAT_FRAME:AddMessage("  Left-click   " .. left)
            DEFAULT_CHAT_FRAME:AddMessage("  Right-click  single buff that person")
        else
            DEFAULT_CHAT_FRAME:AddMessage("  Left/Right   buff that person")
        end
        DEFAULT_CHAT_FRAME:AddMessage("  R = green (in range) / yellow (out of range) / grey (offline)")
        DEFAULT_CHAT_FRAME:AddMessage("  Timer = green >50% / yellow 10-50% / red <10%")
        DEFAULT_CHAT_FRAME:AddMessage("  ? beside the class icon = spell range unknown")
        DEFAULT_CHAT_FRAME:AddMessage("  Grey timer = estimated from your own cast while buffs can't be read; "
            .. "a dispel can end it sooner")
        DEFAULT_CHAT_FRAME:AddMessage("  ? instead of a timer = buff state unreadable, with nothing to count from")
        DEFAULT_CHAT_FRAME:AddMessage("  Muted MISS = while buffs can't be read: last seen without it, "
            .. "or its time ran out")
        DEFAULT_CHAT_FRAME:AddMessage("  Number on a row = without the buff: red alive, muted red last seen without it, "
            .. "grey dead, white offline")
        DEFAULT_CHAT_FRAME:AddMessage("  LOW = too low level for every rank you know; DEAD = dead without the buff")
        -- LAST, and deliberately: the login warning sends people here to copy
        -- these lines, and a default chat frame shows about ten. Printed in
        -- the middle of the dump they scroll off behind the click legend.
        Priestly_PrintSpellReport()

    elseif cmd == "config" or cmd == "options" or cmd == "settings" or cmd == "opt" then
        if Priestly_OpenConfig then Priestly_OpenConfig() end

    elseif cmd == "adopt" then
        -- Settings are account-wide again as of 70009; the first character
        -- logged in after that change seeded them. This is how a player picks
        -- a different one afterwards.
        local applied = Priestly_AdoptCharacterSettings()
        if applied > 0 then
            DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r Now using this character's "
                .. "old settings on every character (" .. applied .. " applied).")
        else
            DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r Nothing to adopt: this "
                .. "character has no settings saved from before they became shared.")
        end

    elseif cmd == "reset" then
        if ui:ResetPosition() then
            DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r Window position reset.")
        else
            -- Re-anchoring the window is blocked in combat: it parents secure
            -- buttons (docs/FOREVER-PROBE.md section 13), so the move waits.
            DEFAULT_CHAT_FRAME:AddMessage(
                "|cff99ddff[Priestly]|r Window position reset - it moves when combat ends.")
        end
        -- Reset deliberately ignores the lock, so a locked window dragged
        -- somewhere unreachable can always be recovered. The trap is what
        -- comes next: the window is now centred AND still locked, so dragging
        -- it anywhere does nothing and every reload puts it back here. Without
        -- this line that reads exactly like "the position is not saved".
        if Priestly_FrameLocked() then
            DEFAULT_CHAT_FRAME:AddMessage(
                "|cff99ddff[Priestly]|r |cffffcc00The window is locked|r - untick " ..
                "|cffffffffLock window position|r in |cffffffff/priestly config|r to move it.")
        end

    elseif cmd == "pos" then
        -- Diagnostic for "the window does not remember where I put it".
        local p = PriestlyAccountDB and PriestlyAccountDB.pos
        DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Priestly]|r position diagnostic:")
        DEFAULT_CHAT_FRAME:AddMessage("  saved: " .. (p and string.format(
            "%s/%s  %.1f, %.1f", tostring(p.point), tostring(p.relPoint),
            tonumber(p.x) or 0/0, tonumber(p.y) or 0/0) or "|cffff6666nothing saved|r"))
        local restore = ui:RestoreInfo()
        DEFAULT_CHAT_FRAME:AddMessage("  last restore: " .. tostring(restore.log))
        if restore.skips > 0 then
            DEFAULT_CHAT_FRAME:AddMessage(string.format(
                "    (%d refresh%s since, which leave the position alone)",
                restore.skips, restore.skips == 1 and "" or "es"))
        end
        local main = ui:MainFrame()
        if main then
            local pt, rel, relPt, x, y = main:GetPoint()
            DEFAULT_CHAT_FRAME:AddMessage(string.format(
                "  frame now: %s/%s  %.1f, %.1f  (relativeTo %s)",
                tostring(pt), tostring(relPt), tonumber(x) or 0/0, tonumber(y) or 0/0,
                rel and (rel.GetName and rel:GetName() or "unnamed") or "nil"))
        else
            DEFAULT_CHAT_FRAME:AddMessage("  frame now: |cffff6666not built|r")
        end
        DEFAULT_CHAT_FRAME:AddMessage("  locked: " ..
            tostring(Priestly_FrameLocked and Priestly_FrameLocked() or false))

    elseif cmd == "hide" or cmd == "close" then
        ui:Close(true)      -- onCloseDeferred says so if combat refuses it

    elseif cmd == "show" then
        Priestly_SetWindowVisible(true)
        ui:Update()

    else
        if ui:IsVisible() then
            ui:Close(true)
        else
            Priestly_SetWindowVisible(true)
            ui:Update()
        end
    end
end

-- ─── Test seam ───────────────────────────────────────────────────────────────
-- Harmless in game; tests/ reaches the file-locals through this.

Priestly._test = {
    DEFS             = DEFS,
    RefreshSpellData = RefreshSpellData,
    ClickSpells      = ClickSpells,
    ActiveDefs       = ActiveDefs,
    GatherGroups     = GatherGroups,
    GroupStat        = GroupStat,
    BuffRem          = BuffRem,
    PickTarget       = PickTarget,
    DurationFor      = DurationFor,
    PruneAuraCache   = PruneAuraCache,
    IsValidTarget    = IsValidTarget,
    -- The once-a-session latches, so a test can exercise a warning without
    -- depending on which earlier section already spent it.
    ResetWarnings    = function() g_WarnedUnresolved, g_WarnedRank = false, false end,
    CandleItems      = PRIEST.candleItems,
    FooterItems      = PRIEST.footerItems,
    IsVisible        = IsVisible,
    ns               = ns,
    AuraEventIsRelevant = AuraEventIsRelevant,
    auraCache        = function() return engine.cache end,
    engine           = engine,
    ui               = ui,
    MembersFor       = MembersFor,
    states           = { HAS = ST_HAS, MISSING = ST_MISSING, UNKNOWN = ST_UNKNOWN },
    -- The library's formatting helpers, under the names the tests use.
    TimerColor       = function(...) return Priestly.GB.TimerColor(...) end,
    Pct              = function(...) return Priestly.GB.Pct(...) end,
    FmtTime          = function(...) return Priestly.GB.FmtTime(...) end,
    -- Whole-UI seam: tests drive a rebuild and then read the secure
    -- attributes off the rows to see what a click would actually cast.
    UpdateUI         = function() return ui:Update() end,
    UpdatePopover    = function(...) return ui:UpdatePopover(...) end,
    PopoverSide      = function(row) return ui:PopoverSide(row) end,
    ShowClickHint    = function(row) return ui:ShowClickHint(row) end,
    GroupLabel       = function(gNum) return ui:GroupLabel(gNum) end,
    rows             = function() return ui.rows end,
    popRows          = function() return ui.popRows end,
    mainFrame        = function() return ui.main end,
    popFrame         = function() return ui.pop end,
    eventFrame       = function() return evtFrame end,
    CloseUI          = function(...) return ui:Close(...) end,
    RefreshTimers    = function() return ui:RefreshTimers() end,
    RefreshFooter    = function() return ui:RefreshFooter() end,
    -- The footer's buttons are anonymous; find one by the item it shows.
    footerButton     = function(itemID)
        for _, btn in ipairs(ui.footerBtns) do
            if btn._itemID == itemID and btn:IsShown() then return btn end
        end
    end,
}
