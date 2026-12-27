------------------------------------------------------------
-- wow_stubs.lua - Priestly's layer over the SHARED stub.
--
-- The client surface itself lives in LibGroupBuffs (tests/wow_stubs.lua), the
-- same way tests/config_scan.lua does: every absence and refusal measured on
-- this client is measured once, for three addons. Priestly kept its own copy
-- until the glass material arrived needing mask, slice and status-bar methods
-- in all three at once - which is the drift that copy was always going to
-- cause (LibGroupBuffs#21).
--
-- What stays here is what is Priestly's alone: the globals it owns, the ones
-- its probe deliberately looks for, and the Encounter Journal functions no
-- other addon in the family calls.
--
--     dofile("tests/wow_stubs.lua")     -- FIRST, in every test file
--     WoW.reset()
------------------------------------------------------------

-- Same rule as tests/harness.lua, which is not loaded yet when this runs.
local LIBRARY = os.getenv("LIBGROUPBUFFS") or "../LibGroupBuffs"
local shared = LIBRARY .. "/tests/wow_stubs.lua"
local chunk = loadfile(shared)
if not chunk then
    error("Priestly's tests need LibGroupBuffs checked out next to this repository "
        .. "(../LibGroupBuffs) or LIBGROUPBUFFS set to its path: " .. shared .. " not found", 0)
end
chunk()

-- A priest of 60. A unit set without a level gets this one, so every rank lands on it: a
-- test about low-level members gives them theirs (LibGroupBuffs r54, #180).
WoW.SetPlayerDefaults({ name = "Priestly Testcase", class = "PRIEST", level = 60 })

------------------------------------------------------------
-- The Encounter Journal
--
-- Only Priestly reads it, and only the probe: it is how the instance list
-- would be verified against the client instead of against hand-typed names
-- (issue #12). Modelled as absent by default, because on this client
-- EJ_SelectTier throws while EJ_GetInstanceByIndex works - the case the probe
-- exists to survive.
------------------------------------------------------------

-- The shared stub's reset() knows nothing about the journal, so these are
-- re-applied by wrapping it: a test that sets three tiers and then resets
-- would otherwise hand the next section a client that still has them.
local sharedReset = WoW.reset
function WoW.reset()
    sharedReset()
    WoW.ejNumTiers     = 0          -- what this client actually reports
    WoW.ejSelectThrows = false
    WoW.ejDungeons     = {}         -- { { id =, name = }, ... }
    WoW.ejRaids        = {}
end
WoW.reset()

function EJ_GetNumTiers() return WoW.ejNumTiers or 0 end
function EJ_SelectTier(tier)
    if WoW.ejSelectThrows then error("EJ_SelectTier is not available", 2) end
    WoW.ejSelectedTier = tier
end
function EJ_GetTierInfo(tier) return "Tier " .. tostring(tier) end
function EJ_GetInstanceByIndex(index, isRaid)
    local list = (isRaid and WoW.ejRaids) or WoW.ejDungeons
    local entry = list and list[index]
    if not entry then return nil end
    return entry.id, entry.name
end

------------------------------------------------------------
-- Globals that legitimately start out nil
--
-- Reading one is an error unless it is named here: the stub is the list of
-- APIs confirmed to exist on this client, and an unstubbed read is either a
-- typo or an API that quietly went away. These are Priestly's own.
------------------------------------------------------------

-- Recorded as well as allowed, so tests/test_bridge.lua can check this list
-- against the guards in the source. Every `if Priestly_X then` in the addon
-- is there because the config file can fail to load; a name missing from here
-- turns that guard into a stub error, and the branch it guards can never be
-- tested.
WoW.hostGlobals = {}
local sharedAllow = WoW.allowGlobal
function WoW.allowGlobal(...)
    for i = 1, select("#", ...) do WoW.hostGlobals[(select(i, ...))] = true end
    return sharedAllow(...)
end

WoW.allowGlobal(
    -- The addon and its saved tables. PriestlyAccountDB is the settings store;
    -- PriestlyDB is the per-character one, absent for anyone who never ran the
    -- releases that used it - exactly the read the migration must survive.
    -- PriestlySVCheck is read once so the account scope inherits its
    -- load-check latch.
    "Priestly", "PriestlyAccountDB", "PriestlyDB", "PriestlySVCheck",
    -- The hooks PriestlyConfig.lua defines and Priestly.lua reads GUARDED
    -- (`if Priestly_OpenConfig then`), because the config file can fail to
    -- load on its own. A test that exercises that branch must be able to read
    -- them as nil, which is the whole point of the guard.
    "Priestly_ScheduleRefresh", "Priestly_ForceRebuild", "Priestly_ApplyAlpha",
    "Priestly_OnSoloToggle", "Priestly_LearnDuration", "Priestly_GetLearnedDuration",
    "Priestly_EnsureDefaults", "Priestly_ShowSolo", "Priestly_TrackPets",
    "Priestly_IsBuffEnabled", "Priestly_GetFrameAlpha",
    "Priestly_OpenConfig", "Priestly_SetConfig", "Priestly_FrameLocked",
    "Priestly_GetFrameScale",
    "Priestly_PopoverSide", "Priestly_ShowClickHints", "Priestly_WindowVisible",
    "Priestly_BuffDuration", "Priestly_GroupMin", "Priestly_GrowDirection",
    -- The probe's saved variables and frames, which start nil like any others.
    "PriestlyProbeDB", "PriestlyProbePersist", "PriestlyProbeChar",
    "PriestlyProbeBench",
    "PriestlyProbeBenchA", "PriestlyProbeBenchB", "PriestlyProbeBenchC",
    -- Globals the probe deliberately tests for the presence of.
    "C_EncounterJournal", "EJ_GetNumTiers", "EJ_SelectTier",
    "EJ_GetTierInfo", "EJ_GetInstanceByIndex",
    "C_CVar", "GetCVarBool", "GetCVar", "SetCVar", "RegisterCVar", "GetCVarInfo"
)

------------------------------------------------------------
-- Which addons are loaded (#122: Priestly buys nothing while Buffy is)
--
-- IsAddOnLoaded(name) -> loadedOrLoading, loaded, as the API dump declares it;
-- the shared stub has only GetAddOnMetadata. An addon counts once its
-- ADDON_LOADED is dispatched, which is how LibGroupBuffs' coexist.lua loads the
-- real Buffy beside Priestly; a test can also write WoW.loadedAddons itself.
------------------------------------------------------------

WoW.loadedAddons = {}
do
    local dispatch = WoW.dispatch
    function WoW.dispatch(event, name, ...)
        if event == "ADDON_LOADED" and name then WoW.loadedAddons[name] = true end
        return dispatch(event, name, ...)
    end
end
C_AddOns.IsAddOnLoaded = function(name)
    local loaded = WoW.loadedAddons[name] == true
    return loaded, loaded
end

------------------------------------------------------------
-- WowTestKit #158: the client's error handler, which the kit doesn't stub.
-- An error handed to it is kept in WoW.errors, and the code that caught it goes on.
------------------------------------------------------------

WoW.errors = {}
local function recordError(err) WoW.errors[#WoW.errors + 1] = tostring(err) end
rawset(_G, "geterrorhandler", function() return recordError end)

------------------------------------------------------------
-- WowTestKit #155: the Settings window and the two templates the options pages
-- use (#162), which neither the kit nor the shared stub models yet. Copied from
-- Buffy's tests/harness.lua at ebbbc5c; remove it when the kit has them.
------------------------------------------------------------

-- The parts of Blizzard's Settings panel and templates the options pages use (#116), from
-- wow-ui-source, branch forever, 1.60.1 (71346). The library's stub has only the category
-- registration and OpenToCategory (wow_stubs.lua:738); these extend it.
-- - SettingsPanel: DisplayLayout (Blizzard_SettingsPanel.lua:933) parents a canvas to the
--   SettingsCanvas and shows it; ClearCurrentCategoryCanvas (:918) detaches and hides the
--   outgoing one; SelectCategory (:841) switches in place; OpenToCategory (:313) opens the
--   panel first, whose Open wipes the pending changes (:305-326, :587-590): counted in
--   WoW.settings.wipes.
-- - MinimalSliderWithSteppersTemplate (Blizzard_SharedXML/Shared/Slider/MinimalSlider.lua,
--   MinimalSliderTemplates.xml:34): .Slider, .Back, .Forward and the mixin's Init (:126, steps
--   are intervals), SetEnabled (:185), SetValue (:202) and RegisterCallback (CallbackRegistry.lua
--   :112, the callback gets owner, value).
-- - WowStyle1DropdownTemplate (Blizzard_Menu/Mainline/MenuTemplates.xml:3, DropdownButtonMixin,
--   DropdownButton.lua:237 SetupMenu, :255 GenerateMenu): the generator runs on a description
--   that records its radios; H.choices / H.pick read and click them.
-- Mixin methods are set on the frame itself, as a mixin's are, so the methods check sees only
-- the widget API they call.
local function installSettings()
    local S = { categories = {}, wipes = 0, selected = {} }
    WoW.settings = S
    SettingsPanel = CreateFrame("Frame", "SettingsPanel", UIParent)
    SettingsPanel:Hide()
    local canvas = CreateFrame("Frame", nil, SettingsPanel)
    local function display(cat)
        if S.current == cat then return end
        local old = S.current and S.current.frame
        if old then old:SetParent(nil); old:ClearAllPoints(); old:Hide() end
        S.current = cat
        if cat and cat.frame then
            cat.frame:SetParent(canvas)
            cat.frame:ClearAllPoints()
            cat.frame:SetAllPoints(canvas)
            cat.frame:Show()
        end
    end
    local function register(frame, name, parent)
        local id = 100 + #S.categories
        local cat = { frame = frame, name = name, parent = parent, GetID = function() return id end }
        S.categories[#S.categories + 1] = cat
        S[name] = cat
        return cat
    end
    Settings.RegisterCanvasLayoutCategory = function(frame, name) return register(frame, name) end
    Settings.RegisterCanvasLayoutSubcategory = function(parent, frame, name) return register(frame, name, parent) end
    Settings.OpenToCategory = function(id)
        WoW.settingsOpenedTo = id
        S.wipes = S.wipes + 1
        SettingsPanel:Show()
        for _, cat in ipairs(S.categories) do if cat:GetID() == id then display(cat) end end
    end
    rawset(SettingsPanel, "SelectCategory", function(_, cat)
        S.selected[#S.selected + 1] = cat
        display(cat)
    end)
    -- The game menu's Escape registry (Blizzard_GameMenuEsc.lua:76-107) is present, as in the
    -- client, and refuses: an addon that registers there taints every Escape after it
    -- (SpellStopCasting, SpellStopTargeting and ClearTarget forbidden, #121). Kept, not removed,
    -- so a registration behind a rawget guard still fails a test instead of being skipped.
    GameMenuEscPriority = { Dialog = 1, Menu = 2, Casting = 4, FrameworkPre = 5, Framework = 6,
        FrameworkPost = 7, AddOn = 8, AddOnPost = 9, AddOnPost2 = 10, World = 11 }
    RegisterGameMenuEscHandler = function()
        error("an addon must not register a game-menu Escape handler (Buffy #121)", 2)
    end
    MinimalSliderWithSteppersMixin = { Event = { OnValueChanged = "OnValueChanged" } }
    WoW.templates.MinimalSliderWithSteppersTemplate = function(w)
        w.Slider = CreateFrame("Slider", nil, w, "MinimalSliderTemplate")
        w.Back, w.Forward = CreateFrame("Button", nil, w), CreateFrame("Button", nil, w)
        local callbacks = {}
        rawset(w, "RegisterCallback", function(_, event, fn, owner) callbacks[event] = { fn, owner } end)
        rawset(w, "Init", function(self, value, lo, hi, steps)
            self.Slider:SetMinMaxValues(lo, hi)
            self.Slider:SetValueStep((hi - lo) / steps)
            self.Slider:SetValue(value)
            self.steps = steps
            self.Slider:SetScript("OnValueChanged", function(_, v)
                local c = callbacks.OnValueChanged
                if c then c[1](c[2], v) end
            end)
        end)
        rawset(w, "SetEnabled", function(self, on)
            self.sliderEnabled = on
            self.Slider:SetEnabled(on); self.Back:SetEnabled(on); self.Forward:SetEnabled(on)
        end)
        rawset(w, "SetValue", function(self, v) self.Slider:SetValue(v) end)
    end
    WoW.templates.WowStyle1DropdownTemplate = function(w)
        -- The template's own hover handlers (ButtonStateBehaviorMixin's OnEnter / OnLeave set and
        -- clear `over`, which drives the arrow's atlas), so a test sees whether they're kept.
        w:SetScript("OnEnter", function(self) self.over = true end)
        w:SetScript("OnLeave", function(self) self.over = false end)
        rawset(w, "SetupMenu", function(self, gen)
            self.menuGenerator = gen
            if self:IsShown() then self:GenerateMenu() end
        end)
        rawset(w, "GenerateMenu", function(self)
            local root = { radios = {} }
            function root:CreateRadio(text, isSelected, setSelected)
                self.radios[#self.radios + 1] = { text = text, isSelected = isSelected, setSelected = setSelected }
            end
            self.menuGenerator(self, root)
            self.menu = root
            self.generated = (self.generated or 0) + 1
            for _, r in ipairs(root.radios) do if r.isSelected() then self.selectedText = r.text end end
        end)
    end
end
installSettings()
-- Real widget methods the pages call that the shared stub's window never does.
WoW.allowMethod("SetNormalTexture", "SetPushedTexture", "SetHighlightTexture", "SetCheckedTexture")
