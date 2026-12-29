------------------------------------------------------------
-- test_options.lua - Priestly's two options pages (#162): built, read, and every
-- control used the way a player does.
--
-- The widgets, the Priest's sheet and the instance dialog are Buffy's
-- (Family/Settings.lua, ClassSheet.lua, InstancePicker.lua) and tested there.
-- What is tested here is Priestly's side: which pages and controls there are,
-- that each writes the PriestlyAccountDB key it names through the one write path, what
-- the window is asked to do about it, and that Priestly's settings and another
-- addon's, built from the same files, never touch each other.
--
-- The hooks Priestly.lua defines - Priestly_ForceRebuild and friends - are
-- replaced by spies: what the host does with them is test_frames' and
-- test_visibility's.
--
--   & 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_options.lua
------------------------------------------------------------

dofile("tests/wow_stubs.lua")
local H = dofile("tests/harness.lua")
local T, TC = H.loadAddon()
local TO = Priestly._testOptions
local O, controls = TO.O, TO.O.controls
local INSTANCES = TC.INSTANCE_DB
local SHADOW = T.DEFS[3]

local function showsHere() return T.IsVisible(SHADOW, {}, {}) end

WoW.reset()
PriestlyAccountDB, PriestlyDB = nil, nil
H.TeachSpells({ "FORT_SINGLE", "FORT_GROUP", "SPIRIT_SINGLE", "SHADOW_SINGLE" })
T.RefreshSpellData()

-- Before login there is no page: the way in says where the options are.
local before = #WoW.messages
H.check(pcall(Priestly_OpenConfig), "Priestly_OpenConfig runs before the pages are registered")
H.check(#WoW.messages > before and WoW.messages[#WoW.messages]:find("AddOns", 1, true) ~= nil,
    "and says where to find the options rather than doing nothing")

WoW.dispatch("PLAYER_LOGIN")
WoW.flushTimers()

local calls, changed = {}, {}
local HOOKS = { "Priestly_ForceRebuild", "Priestly_OnSoloToggle", "Priestly_ApplyAlpha", "Priestly_ScheduleRefresh" }
local realHooks = {}
for _, name in ipairs(HOOKS) do
    realHooks[name] = rawget(_G, name)
    _G[name] = function(...) calls[#calls + 1] = { name = name, args = { ... } } end
end
local realChanged = Priestly_OnConfigChanged
Priestly_OnConfigChanged = function(key) changed[#changed + 1] = key end

-- What one action did: the hooks asked for and the keys written, as text.
local function during(fn)
    local c, w = #calls, #changed
    fn()
    local hooks, keys = {}, {}
    for i = c + 1, #calls do hooks[#hooks + 1] = (calls[i].name:gsub("^Priestly_", "")) end
    for i = w + 1, #changed do keys[#keys + 1] = changed[i] end
    return table.concat(hooks, ","), table.concat(keys, ",")
end

------------------------------------------------------------
-- The pages: registered at login, built when first shown
------------------------------------------------------------

H.check(WoW.settings.Priestly ~= nil, "the Priestly page is registered at login")
H.eq(WoW.settings.Window and WoW.settings.Window.parent, WoW.settings.Priestly, "with Window under it")
H.eq(#WoW.settings.categories, 2, "and nothing else")
WoW.dispatch("PLAYER_LOGIN")
H.eq(#WoW.settings.categories, 2, "a second login event registers nothing twice")
H.check(not O.pages.Priestly.built and not O.pages.Window.built, "neither is built before it is shown")

Priestly_OpenConfig()
WoW.flushTimers()
H.eq(WoW.settingsOpenedTo, TO.categories.main:GetID(), "/priestly config opens the Priestly page")
H.check(O.pages.Priestly.built and O.pages.Priestly:IsShown(), "which builds and shows")
H.check(not O.pages.Window.built, "alone")
local main = O.pages.Priestly
H.check(main.header.title:GetText():find("Priestly", 1, true) ~= nil, "titled Priestly")
H.eq(main.header.sub:GetText(), TO.host.scope, "saying whose settings they are")

-- With Settings already open, the page is selected in place: reopening would
-- drop a change another page still holds for Apply.
H.openSettings("Window")
local wipes = WoW.settings.wipes
Priestly_OpenConfig()
WoW.flushTimers()
H.eq(WoW.settings.wipes, wipes, "with Settings open, /priestly config does not reopen it")
H.check(O.pages.Priestly:IsShown() and not O.pages.Window:IsShown(), "it switches to the Priestly page")

------------------------------------------------------------
-- Every setting has one control, and every control a stored setting
------------------------------------------------------------

for key in pairs(Priestly._testConfig.DEFAULTS) do
    H.check(controls[key] ~= nil, key .. " has a control")
end
for key in pairs(controls) do
    H.check(Priestly._testConfig.DEFAULTS[key] ~= nil, key .. "'s control is for a setting Priestly stores")
    H.check(TO.host.Stores(key), "and Priestly says so: " .. key)
end
H.check(TO.host.Stores("shadowInstances"), "the instance choices are stored too: the dialog's")
-- Keys the shared sheet can ask for that Priestly doesn't save, even with an old
-- value lying in PriestlyAccountDB.
PriestlyAccountDB.thornsMode, PriestlyAccountDB.showReagents = "self", false
for _, key in ipairs({ "thornsMode", "showReagents", "visible", "pos", "svLoadCheck" }) do
    H.eq(TO.host.Stores(key), false, key .. " is not one of Priestly's settings")
end
PriestlyAccountDB.thornsMode, PriestlyAccountDB.showReagents = nil, nil

------------------------------------------------------------
-- Checkboxes
--
-- The client toggles a checkbox before OnClick fires, so the test does too.
------------------------------------------------------------

for key, hooks in pairs({
    trackFort = "ForceRebuild", trackSpirit = "ForceRebuild",
    shadowInBG = "ForceRebuild", trackPets = "ForceRebuild", lockFrame = "ForceRebuild", showClickHints = "ForceRebuild",
    showSolo = "OnSoloToggle,ForceRebuild", buffDuration = "ScheduleRefresh", autoBuyCandles = "",
}) do
    local box = controls[key]
    H.eq(box:GetChecked(), PriestlyAccountDB[key], key .. "'s box shows the saved value")
    for _, state in ipairs({ not PriestlyAccountDB[key], PriestlyAccountDB[key] }) do
        local asked, wrote = during(function() H.tick(box, state) end)
        H.eq(PriestlyAccountDB[key], state, key .. " follows its box to " .. tostring(state))
        H.eq(wrote, key, "through the one write path")
        H.eq(asked, hooks, "and the window is asked for what it needs")
    end
end
during(function() H.tick(controls.showSolo, true) end)
H.eq(calls[#calls - 1].args[1], true, "ticking solo tells the window to show")

------------------------------------------------------------
-- When Shadow Protection appears
------------------------------------------------------------

local mode = controls.shadowMode
for _, m in ipairs({ { "always", "Always" }, { "instance", "In selected instances" },
    { "detect", "When detected on a group member" } })
do
    local asked, wrote = during(function() H.check(WoW.pick(mode, m[2]), "the menu offers: " .. m[2]) end)
    H.eq(PriestlyAccountDB.shadowMode, m[1], "Shadow Protection takes the mode " .. m[1])
    H.eq(wrote, "shadowMode", "through the write path")
    H.eq(asked, "ForceRebuild", "and the window rebuilds")
    local _, selected = WoW.choices(mode)
    H.eq(selected, m[2], "and the menu shows it")
end
H.eq(#WoW.choices(mode), 3, "and no fourth mode")

-- "In selected instances" brings the summary and the way to the dialog.
local card = main.sheet.cards.shadow
H.eq(card.edit:IsVisible(), false, "no Edit instances while it is detected")
WoW.pick(mode, "In selected instances")
H.eq(card.edit:IsVisible(), true, "it appears with the mode")
H.check(card.summary:GetText():find("dungeon", 1, true) ~= nil, "with how many are ticked: " .. card.summary:GetText())
H.check(card.bg ~= nil and card.bg == controls.shadowInBG and card.bg:IsVisible(),
    "with the battleground box on its card (#119), in this mode too")

------------------------------------------------------------
-- The instances, in the dialog: nothing is written before Save
------------------------------------------------------------

local picker = main.picker
local function row(key)
    for _, r in ipairs(picker.shown) do if r.entry.key == key then return r end end
end
card.edit._scripts.OnClick(card.edit)
H.eq(picker.frame:IsShown(), true, "Edit instances opens the dialog")
H.eq(#picker.shown, 31, "with Forever's 31 instances")
H.eq(#INSTANCES, 31, "the recipe's list")
for _, r in ipairs(picker.shown) do
    H.eq(r:GetChecked(), PriestlyAccountDB.shadowInstances[r.entry.key] == true, r.entry.key .. " shows its saved tick")
end
local tip = row("Scholomance")
tip._scripts.OnEnter(tip)
H.check(WoW.tooltipText():find(tip.entry.tooltip, 1, true) ~= nil, "hovering an instance gives its advice")
tip._scripts.OnLeave(tip)

local function enter(name, kind, id) WoW.instanceName, WoW.instanceType, WoW.instanceMapID = name, kind, id end
local function leave() enter("", nil, 0) end

enter("Onyxia's Lair", "raid", 249)
H.eq(showsHere(), false, "Onyxia's Lair starts without Shadow Protection")
local asked, wrote = during(function() H.tick(row("Onyxia's Lair"), true) end)
H.eq(asked .. wrote, "", "a tick alone writes nothing and asks for nothing")
H.eq(PriestlyAccountDB.shadowInstances["Onyxia's Lair"], false, "the saved choice is unchanged")
asked, wrote = during(function() picker.Save() end)
H.eq(PriestlyAccountDB.shadowInstances["Onyxia's Lair"], true, "Save writes the choice")
H.eq(wrote, "shadowInstances", "through the write path, once, for the one that changed")
H.eq(asked, "ForceRebuild", "and the window rebuilds")
H.eq(showsHere(), true, "so the row shows where the player stands")
H.eq(picker.frame:IsShown(), false, "and the dialog closes")

-- "Use recommended" replaces the old tab's Reset Defaults, and only on Save. A
-- name the list doesn't know is the player's and stays.
PriestlyAccountDB.shadowInstances["An Instance From Some Other Build"] = true
picker.Open(SHADOW, nil)
picker.UseRecommended()
picker.Close()
H.eq(PriestlyAccountDB.shadowInstances["Onyxia's Lair"], true, "Cancel keeps what was saved")
picker.Open(SHADOW, nil)
picker.UseRecommended()
picker.Save()
for _, entry in ipairs(INSTANCES) do
    H.eq(PriestlyAccountDB.shadowInstances[entry.key], entry.default, entry.key .. " is back to its recommendation")
end
H.eq(PriestlyAccountDB.shadowInstances["An Instance From Some Other Build"], true, "an unlisted name is not pruned")

-- Save is a choice even when every tick already matched, so a priest with old
-- settings who logs in later doesn't replace it. Opening and cancelling isn't.
PriestlyAccountDB[TC.CHOICE_MARKER] = nil
picker.Open(SHADOW, nil)
picker.UseRecommended()
picker.Close()
picker.Save()   -- closed: nothing is staged
H.eq(PriestlyAccountDB[TC.CHOICE_MARKER], nil, "cancelling is not a choice")
picker.Open(SHADOW, nil)
picker.UseRecommended()
H.eq(select(2, during(function() picker.Save() end)), "",
    "nothing changed, so nothing is written")
H.eq(PriestlyAccountDB[TC.CHOICE_MARKER], true, "but pressing Save is the player's choice")
-- Another buff's id writes nothing: only Shadow Protection has a list.
H.eq(select(2, during(function() TO.host.SetInstance("fort", "Scholomance", false) end)), "", "no other buff has instances")
leave()

------------------------------------------------------------
-- What a left click in a group casts (LibGroupBuffs r44, r45)
------------------------------------------------------------

H.eq(PriestlyAccountDB.groupMode, "always", "by default, whenever you click")
H.eq(controls.groupMinCount:IsVisible(), false, "so there is no number to set")
H.eq(controls.buffDuration:IsVisible(), true, "and skipping needless recasts is offered")
asked, wrote = during(function() WoW.pick(controls.groupMode, "When enough members need it") end)
H.eq(PriestlyAccountDB.groupMode, "min", "a minimum can be chosen")
H.eq(asked .. "/" .. wrote, "ScheduleRefresh/groupMode", "which re-aims the buttons")
H.eq(controls.groupMinCount:IsVisible(), true, "and brings its number")
H.eq(main.minNote:IsVisible(), true, "with who counts")
H.check(main.minNote:GetText():find("within the single buff's range (30 yards)", 1, true) ~= nil, "and whose range it is")
asked, wrote = during(function() H.slide(controls.groupMinCount, 5) end)
H.eq(PriestlyAccountDB.groupMinCount, 5, "the number is saved")
H.eq(asked .. "/" .. wrote, "ScheduleRefresh/groupMinCount", "and re-aims the buttons too")
H.eq(T.ui.host.groupMin(), 5, "the window reads the minimum")
WoW.pick(controls.groupMode, "Never, single buffs only")
H.eq(T.ui.host.groupMin(), 0, "never: the window is told 0")
H.eq(controls.buffDuration:IsVisible(), false, "and there is no group recast to skip")
H.eq(main.prayerOnlyNote:IsVisible(), false, "no exception to name while every Prayer has its single")
local spiritDef = T.DEFS[2]
local hadGroup, hadSingle, hadName = spiritDef.hasGroup, spiritDef.hasSingle, spiritDef.grp
spiritDef.hasGroup, spiritDef.hasSingle, spiritDef.grp = true, false, "Prayer of Spirit"
H.openSettings("Window")
H.openSettings("Priestly")
H.eq(main.prayerOnlyNote:IsVisible(), true, "a Prayer known without its single gets a note under Never")
H.check(main.prayerOnlyNote:GetText():find("Prayer of Spirit", 1, true) ~= nil, "which names it")
WoW.pick(controls.groupMode, "Whenever you click")
H.eq(main.prayerOnlyNote:IsVisible(), false, "and not where the Prayer is cast anyway")
spiritDef.hasGroup, spiritDef.hasSingle, spiritDef.grp = hadGroup, hadSingle, hadName
H.eq(T.ui.host.groupMin(), nil, "whenever: no minimum")
H.eq(T.ui.host.buffDuration(), false, "and recast at will")
H.tick(controls.buffDuration, true)
H.eq(T.ui.host.buffDuration(), true, "until skipping is ticked")
H.tick(controls.buffDuration, false)

------------------------------------------------------------
-- The Window page
------------------------------------------------------------

H.openSettings("Window")
H.check(O.pages.Window.built and O.pages.Window:IsShown(), "the Window page builds and shows")
for _, side in ipairs({ { "left", "Left" }, { "right", "Right" }, { "auto", "Automatic" } }) do
    asked, wrote = during(function() WoW.pick(controls.popoverSide, side[2]) end)
    H.eq(PriestlyAccountDB.popoverSide, side[1], "the member list opens: " .. side[1])
    H.eq(asked .. "/" .. wrote, "ForceRebuild/popoverSide", "for a list that is open now as well")
end

for _, way in ipairs({ { "up", "Up" }, { "down", "Down" } }) do
    asked, wrote = during(function() WoW.pick(controls.growDirection, way[2]) end)
    H.eq(PriestlyAccountDB.growDirection, way[1], "the window grows: " .. way[1])
    H.eq(asked .. "/" .. wrote, "ForceRebuild/growDirection", "and is rebuilt on its new edge")
    H.eq(T.ui.host.growDirection(), way[1], "which the window is told")
end

-- Showing the page writes nothing, even with a saved opacity between two steps.
H.eq(PriestlyAccountDB.frameAlpha, 0.96, "the default opacity is between two steps")
asked, wrote = during(function() H.openSettings("Priestly") H.openSettings("Window") end)
H.eq(wrote, "", "opening the pages writes nothing")
H.eq(PriestlyAccountDB.frameAlpha, 0.96, "and does not round it")
asked, wrote = during(function() H.slide(controls.frameAlpha, 0.5) end)
H.eq(PriestlyAccountDB.frameAlpha, 0.5, "the slider saves the opacity")
H.eq(asked .. "/" .. wrote, "ApplyAlpha/frameAlpha", "and applies it to the window")
H.slide(controls.frameAlpha, 0.73)
H.eq(PriestlyAccountDB.frameAlpha, 0.75, "an in-between value goes to a 5% step")
H.slide(controls.frameAlpha, 0.2)
H.eq(PriestlyAccountDB.frameAlpha, 0.2, "down to 20%")
H.slide(controls.frameAlpha, 1)
H.eq(PriestlyAccountDB.frameAlpha, 1, "and up to full")

-- The size, 70% to 200%: the window is drawn at it, so it rebuilds.
asked, wrote = during(function() H.slide(controls.frameScale, 1.35) end)
H.near(PriestlyAccountDB.frameScale, 1.35, 0.0001, "the slider saves the size")
H.eq(asked .. "/" .. wrote, "ForceRebuild/frameScale", "and rebuilds the window, which draws it")
H.near(T.ui:Scale(), 1.35, 0.0001, "at that size")
H.slide(controls.frameScale, 1.2237)
H.near(PriestlyAccountDB.frameScale, 1.20, 0.0001, "an in-between size goes to a 5% step")
H.slide(controls.frameScale, 0.7)
H.near(PriestlyAccountDB.frameScale, 0.7, 0.0001, "down to 70%")
H.slide(controls.frameScale, 2)
H.near(PriestlyAccountDB.frameScale, 2, 0.0001, "and up to 200%")
H.eq(PriestlyAccountDB.frameAlpha, 1, "without touching the opacity")
H.slide(controls.frameScale, 1)

-- A setting changed elsewhere shows when the page is opened again.
PriestlyAccountDB.lockFrame = not controls.lockFrame:GetChecked()
H.openSettings("Priestly") H.openSettings("Window")
H.eq(controls.lockFrame:GetChecked(), PriestlyAccountDB.lockFrame, "a page shows what is saved each time it opens")

-- Vendor restocking (#122): the target comes with the box, and a note says why
-- nothing is bought while Buffy is loaded.
H.openSettings("Priestly")
H.eq(controls.autoBuyCandles:GetChecked(), false, "buying candles starts off")
H.eq(controls.candleTarget:IsVisible(), false, "so there is no target to set")
H.tick(controls.autoBuyCandles, true)
H.eq(controls.candleTarget:IsVisible(), true, "ticking it brings the target")
H.eq(main.buffyNote:IsVisible(), false, "with no note while Buffy isn't loaded")
asked, wrote = during(function() H.slide(controls.candleTarget, 120) end)
H.eq(PriestlyAccountDB.candleTarget, 120, "the target is saved")
H.eq(asked .. "/" .. wrote, "/candleTarget", "and the window is left alone")
WoW.loadedAddons.Buffy = true
H.openSettings("Window")
H.openSettings("Priestly")
H.eq(main.buffyNote:IsVisible(), true, "with Buffy loaded, the page says Priestly buys nothing")
H.eq(controls.autoBuyCandles:GetChecked(), true, "and the choice is kept")
H.tick(controls.autoBuyCandles, false)
H.eq(main.buffyNote:IsVisible(), false, "nothing to explain when it is off")
WoW.loadedAddons.Buffy = nil
H.slide(controls.candleTarget, 80)

-- /priestly adopt with a page open: it shows the adopted settings at once, and an
-- open instance dialog closes, with nothing saved from its old ticks.
H.openSettings("Priestly")
PriestlyDB = { trackFort = false, shadowMode = "always", shadowInstances = { ["Uldaman"] = true } }
picker.Open(SHADOW, nil)
H.tick(controls.trackFort, true)
H.check(Priestly_AdoptCharacterSettings() > 0, "a character's old settings are adopted")
H.eq(controls.trackFort:GetChecked(), false, "the open page shows the adopted choice")
H.eq(controls.shadowMode:GetText(), "Always", "and the adopted mode")
H.eq(card.edit:IsVisible(), false, "laid out for it")
H.eq(picker.frame:IsShown(), false, "the instance dialog is closed")
H.eq(PriestlyAccountDB.shadowInstances["Uldaman"], true, "with the adopted ticks saved")
PriestlyDB = {}

------------------------------------------------------------
-- Zoning asks for a rebuild
--
-- Through ForceRebuild, never a plain refresh, which does nothing for a window
-- that closed for want of rows. (That it respects a player's close is
-- Priestly.lua's, tested in test_visibility.)
------------------------------------------------------------

PriestlyAccountDB.shadowMode = "instance"
enter("Stratholme", "party", 329)
PriestlyAccountDB.shadowInstances["Stratholme"] = true
H.eq(during(function() WoW.dispatch("ZONE_CHANGED_NEW_AREA") end), "ForceRebuild", "zoning in asks for a rebuild")
H.eq(showsHere(), true, "with Stratholme noticed")
leave()
H.eq(during(function() WoW.dispatch("PLAYER_ENTERING_WORLD", false, false) end), "ForceRebuild", "so does leaving")
H.eq(showsHere(), false, "noticed too")

------------------------------------------------------------
-- Two addons, the same files: neither touches the other
--
-- Buffy ships the same three settings files. Loaded into a private table of
-- their own with a host of their own, as the client does for another addon.
------------------------------------------------------------

local theirs, theirWrites = { family = nil }, {}
for _, file in ipairs(H.tocFiles()) do
    if file:find("^Family/") then assert(loadfile(file))("Buffy", theirs) end
end
local store = {}
for k, v in pairs(PriestlyAccountDB) do store[k] = v end
store.shadowInstances = { ["Uldaman"] = true }
local otherHost = { title = "Buffy", scope = "Theirs.", API = Priestly.API,
    Get = function(key) return store[key] end, IsBuffEnabled = function() return true end,
    Stores = function(key) return store[key] ~= nil end,
    SetConfig = function(key, v) store[key] = v theirWrites[#theirWrites + 1] = key end,
    SetInstance = function(id, key, on) store[id .. "Instances"][key] = on theirWrites[#theirWrites + 1] = id end }
local otherO = theirs.family.Settings(otherHost)
local otherC = theirs.family.recipes.PRIEST(otherHost)
local otherPicker
local otherPage = otherO.NewPage("Buffs", function(page, content)
    otherPicker = theirs.family.InstancePicker(otherO, otherHost, otherC, page)
    return theirs.family.ClassSheet(otherO, otherHost, otherC, { picker = otherPicker })(page, content)
end)
otherPage:Show()
WoW.flushTimers()
H.check(otherO.controls.trackFort ~= controls.trackFort, "the two addons have their own controls")
asked, wrote = during(function()
    H.tick(otherO.controls.trackFort, not store.trackFort)
end)
H.eq(asked .. wrote, "", "a tick in the other addon's page reaches nothing of Priestly's")
H.eq(table.concat(theirWrites, ","), "trackFort", "only its own")
H.tick(controls.trackSpirit, not PriestlyAccountDB.trackSpirit)
H.eq(#theirWrites, 1, "and a tick in Priestly's reaches nothing of theirs")
H.tick(controls.trackSpirit, not PriestlyAccountDB.trackSpirit)
-- Both dialogs open: Escape in one's search box closes that one. Neither
-- registers with the game menu's Escape, which the stub refuses with an error
-- (an addon's registration taints it: Buffy #121).
H.openSettings("Priestly")
picker.Open(SHADOW, nil)
otherPicker.Open(otherC.defs[3], nil)
picker.search._scripts.OnEscapePressed(picker.search)
H.eq(picker.frame:IsShown(), false, "Escape in Priestly's search box closes Priestly's dialog")
H.eq(otherPicker.frame:IsShown(), true, "and leaves the other addon's open")
otherPicker.Close()
-- Leaving the page drops an open dialog, and what it had staged.
picker.Open(SHADOW, nil)
H.tick(row("Uldaman"), not PriestlyAccountDB.shadowInstances["Uldaman"])
local uldaman = PriestlyAccountDB.shadowInstances["Uldaman"]
H.openSettings("Window")
H.eq(picker.frame:IsShown(), false, "another page closes the dialog")
H.eq(PriestlyAccountDB.shadowInstances["Uldaman"], uldaman, "and saves nothing")

------------------------------------------------------------
-- Without Priestly.lua's hooks at all
--
-- If Priestly.lua failed to load, the settings still save: each hook is looked
-- up guarded.
------------------------------------------------------------

for _, name in ipairs(HOOKS) do _G[name] = nil end
for _, key in ipairs({ "trackFort", "showSolo", "buffDuration" }) do
    local want = not PriestlyAccountDB[key]
    H.check(pcall(H.tick, controls[key], want), key .. "'s box works with no window")
    H.eq(PriestlyAccountDB[key], want, "and saves")
end
H.check(pcall(H.slide, controls.frameAlpha, 0.6), "so does the opacity slider")
H.eq(PriestlyAccountDB.frameAlpha, 0.6, "and saves")
H.check(pcall(TO.host.SetInstance, "shadow", "Uldaman", true), "and an instance")
H.check(pcall(WoW.dispatch, "ZONE_CHANGED_NEW_AREA"), "and zoning does not need the window either")
for name, fn in pairs(realHooks) do _G[name] = fn end
Priestly_OnConfigChanged = realChanged

H.done("test_options")
