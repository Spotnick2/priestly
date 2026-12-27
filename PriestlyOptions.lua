-- ============================================================================
-- PriestlyOptions.lua  -  Priestly's pages in Esc > Options > AddOns (#162)
--
-- The widgets, the Priest's sheet and the "Edit instances" dialog are Buffy's
-- (Family/Settings.lua, ClassSheet.lua, InstancePicker.lua; Buffy
-- docs/FAMILY.md, "The shared settings layer"), so Priestly shows the same
-- sheet Buffy does. This file is what stays Priestly's: which pages there are,
-- their words, the rows Buffy's sheet doesn't have, and what each change does
-- to the window.
--
-- Two pages: "Priestly" (the sheet, and what a left click in a group casts) and
-- "Window". They only read through the host and write through it, so every
-- write still goes through Priestly_SetConfig / Priestly_SetShadowInstance
-- (PriestlyConfig.lua). They hold no secure frame and cast nothing.
-- ============================================================================

local _, ns = ...

-- Said in chat already, by PriestlyCompat.lua or PriestlyFamily.lua.
if not Priestly.API or not ns.priest then return end

local F, PRIEST, host = ns.family, ns.priest, ns.host

-- ─── What a page writes through ─────────────────────────────────────────────

-- One rebuild per change, which re-reads every setting. Out of combat it
-- redraws the window, coalesced by the library, so saving twenty instances is
-- one rebuild. In combat nothing about the rows can change - they are secure
-- buttons - so a change made mid-fight takes effect when the library rebuilds
-- the visible window at combat end.
local function Rebuild()
    if Priestly_ForceRebuild then Priestly_ForceRebuild() end
end

-- What a change needs besides the rebuild. Each hook is Priestly.lua's, looked
-- up guarded: the pages must save a setting even if the window failed to load.
local function ApplyAlpha()
    if Priestly_ApplyAlpha then Priestly_ApplyAlpha() end
end
-- The left click's spell is chosen at every pick; what a refresh renews is the
-- target already wired to the button for combat.
local function RefreshClicks()
    if Priestly_ScheduleRefresh then Priestly_ScheduleRefresh() end
end
-- Read at the next vendor: nothing in the window depends on it.
local function Nothing() end
local EFFECTS = {
    autoBuyCandles = Nothing,
    candleTarget  = Nothing,
    frameAlpha    = ApplyAlpha,
    buffDuration  = RefreshClicks,
    groupMode     = RefreshClicks,
    groupMinCount = RefreshClicks,
    showSolo      = function(value)
        if Priestly_OnSoloToggle then Priestly_OnSoloToggle(value) end
        Rebuild()
    end,
}

-- Complete writes: the value, then what the window does about it.
function host.SetConfig(key, value)
    Priestly_SetConfig(key, value)
    local effect = EFFECTS[key] or Rebuild
    effect(value)
end
-- `id` is the buff's; only Shadow Protection has instances.
function host.SetInstance(id, key, on)
    if id ~= "shadow" then return end
    Priestly_SetShadowInstance(key, on)
    Rebuild()
end
-- The shared sheet leaves out a control whose key isn't stored. The same list
-- host.Get answers from, so a page never shows a setting it can't read.
function host.Stores(key) return ns.supported[key] == true end
host.title = "Priestly"
host.scope = "Settings are shared by all your priests. Whether the window is open is saved per character."
host.icon = PRIEST.icon

local O = F.Settings(host)
local categories = {}       -- the Settings categories: main, window

-- ─── The "Priestly" page ────────────────────────────────────────────────────

local GROUP_TIP = "What a left click on a buff's row casts once you know its group Prayer. Solo, it "
    .. "casts the single buff, except Shadow Protection, whose longer Prayer it still casts when "
    .. "this setting allows it. A right click casts the single buff.\n"
    .. "With none of the Prayer's candles in your bags, the left click casts the single buff.\n"
    .. "When only members too low level for the Prayer are missing the buff, it casts the single buff on "
    .. "one of them within range, without a candle.\n"
    .. "If you know a Prayer but not its single buff, both clicks cast the Prayer, for a candle, "
    .. "whatever you choose here."
local MIN_TIP = "With fewer than this, the left click casts the single buff instead, without a candle. "
    .. "Only members within the single buff's range (30 yards) whose buffs can be read count: those "
    .. "missing the buff, those with under 10 minutes of it left, and, for Shadow Protection, those who "
    .. "only have the shorter single. The Prayer may reach someone farther away, who isn't counted."
-- Skip covers only the row's own click, and a dead or offline member's button
-- casts nothing: so neither "always casts" nor "any left click" (Codex on
-- Buffy #133, Wildly #96 and Magely #109).
local SKIP_TIP = "On: a left click on a buff's row casts the Prayer only when someone is missing the buff or "
    .. "has under 10 minutes of it left. Shadow Protection's 20-minute Prayer is also cast when the group "
    .. "only has the 10-minute single. Off: it recasts whenever you click, for a candle each time.\n"
    .. "With none of the Prayer's candles in your bags, the click casts the single buff, even when nobody "
    .. "needs it.\n"
    .. "This covers only the row's own left click. A left click on a member in the list casts on them "
    .. "when they can take the buff, and spends a candle when that cast is the Prayer."

local RESTOCK_TIP = "Opening a vendor who sells them buys the candles your Prayers use, up to the target "
    .. "for each type. Off by default: it spends your gold.\n"
    .. "A Prayer's candles are bought while its buff is turned on; Prayer of Shadow Protection's "
    .. "whenever you know it. It stops at what you can pay for and what fits in your bags.\n"
    .. "While Buffy is loaded, Priestly buys nothing, even with Buffy's own restocking off."

-- The vendor's rows (#122). The keys and the words for them are the recipe's.
local function RestockRows(page, col, list)
    local restock = PRIEST.restock
    local function On() return host.Get(restock.enabledKey) == true end
    O.Section(col, "Vendor restocking")
    local box = O.Group(col)
    page.autoBuy = O.Check(box, restock.enabledKey, restock.label,
        { tooltip = RESTOCK_TIP, onChange = function() page.Relayout() end })
    page.target = O.Slider(box, restock.targetKey, restock.targetLabel, {
        min = 1, max = 200, steps = 199, default = 80,
        format = function(v) return tostring(math.floor(v + 0.5)) end,
        shown = On,
    })
    page.buffyNote = O.Desc(box, "Buffy is loaded, so Priestly buys nothing. Buffy has its own restocking "
        .. "option.", { separator = false, gap = 0, shown = function() return On() and ns.BuffyLoaded() == true end })
    list[#list + 1] = page.autoBuy
    list[#list + 1] = page.target
end

-- Priestly's own rows under the Priest's sheet: the window's inputs since
-- LibGroupBuffs r44 and r45 (Priestly.lua passes them as buffDuration and
-- groupMin).
local function CastingRows(page)
    return function(col, list)
        local function Relayout() page.Relayout() end
        local function Minimum() return host.Get("groupMode") == "min" end
        local function GroupForm() return host.Get("groupMode") ~= "never" end
        O.Section(col, "Left click in a group")
        local box = O.Group(col)
        page.groupMode = O.Dropdown(box, "groupMode", "Group Prayers", {
            { "always", "Whenever you click" },
            { "min", "When enough members need it" },
            { "never", "Never, single buffs only" },
        }, { tooltip = GROUP_TIP, onChange = Relayout, width = 220 })
        -- Only for a priest it applies to: the choice doesn't hold these back.
        page.prayerOnlyNote = O.Desc(box, function()
            return "You don't know the single buff for " .. (ns.PrayersWithoutSingle() or "a Prayer")
                .. ". Clicks there still cast the Prayer, for a candle."
        end, { separator = false, gap = 0, shown = function()
            return host.Get("groupMode") ~= "always" and ns.PrayersWithoutSingle() ~= nil
        end })
        page.groupMinCount = O.Slider(box, "groupMinCount", "Members who must need it", {
            min = 1, max = 40, steps = 39, default = 3,
            format = function(v) return tostring(math.floor(v + 0.5)) end,
            shown = Minimum,
        })
        page.minNote = O.Desc(box, MIN_TIP, { separator = false, gap = 0, shown = Minimum })
        page.buffDuration = O.Check(box, "buffDuration", "Skip unnecessary group recasts",
            { tooltip = SKIP_TIP, shown = GroupForm })
        O.Desc(box, "In combat, a change here reaches the buttons after the fight.")
        list[#list + 1] = page.groupMode
        list[#list + 1] = page.groupMinCount
        list[#list + 1] = page.buffDuration
        RestockRows(page, col, list)
    end
end

local function BuildMainPage()
    return O.NewPage("Priestly", function(page, content)
        page.picker = F.InstancePicker(O, host, PRIEST, page)
        -- Save writes only the ticks that changed. Pressing it is a choice even
        -- when none did ("Use recommended" on a fresh account), and one that
        -- another priest's old settings must not replace at their login.
        local save = page.picker.Save
        function page.picker.Save()
            if page.picker.stage then Priestly_RememberChoice() end
            save()
        end
        local build = F.ClassSheet(O, host, PRIEST, { picker = page.picker, extra = CastingRows(page) })
        return build(page, content)
    end, { title = "Priestly " .. Priestly.API.AddonVersion("Priestly"), noClass = true })
end

-- ─── The "Window" page ──────────────────────────────────────────────────────

local function Percent(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

local function BuildWindowPage()
    return O.NewPage("Window", function(page, content)
        local list = {}
        local col = O.Column(content)
        col.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)

        O.Section(col, "Visibility and controls")
        local controls = O.Group(col)
        for _, c in ipairs({
            { "showSolo", "Show while solo", "Keep the window open outside a party or raid. "
                .. "/priestly hide still closes it." },
            { "lockFrame", "Lock window position", "Stop the window from being dragged by its header. "
                .. "/priestly reset still recentres it, so a locked window can always be recovered." },
            { "showClickHints", "Show click hints", "Hovering a row says what each mouse button "
                .. "will cast, and on whom." },
        }) do
            list[#list + 1] = O.Check(controls, c[1], c[2], { tooltip = c[3] })
        end

        O.Section(col, "Layout")
        local layout = O.Group(col)
        list[#list + 1] = O.Dropdown(layout, "popoverSide", "Member list", {
            { "auto", "Automatic" }, { "left", "Left" }, { "right", "Right" },
        }, { tooltip = "The side of the window a group's member list opens on. Automatic picks the "
            .. "side with room." })
        list[#list + 1] = O.Dropdown(layout, "growDirection", "Window growth", {
            { "down", "Down" }, { "up", "Up" },
        }, { tooltip = "Down keeps the top of the window in place as rows come and go; Up keeps the bottom "
            .. "in place. A change made in combat applies after the fight." })
        -- A new size waits for the end of a fight: the window parents secure
        -- buttons, so the library can't resize it in combat.
        list[#list + 1] = O.Slider(layout, "frameScale", "Size",
            { min = 0.70, max = 2, steps = 26, default = 1, format = Percent })
        list[#list + 1] = O.Slider(layout, "frameAlpha", "Opacity",
            { min = 0.20, max = 1, steps = 16, default = 0.96, format = Percent })

        function page.Refresh() O.RefreshControls(list) end
        return function(width) return col:Layout(width) end
    end, { noClass = true })
end

-- ─── Registration and the way in ────────────────────────────────────────────

-- The pages build themselves on their first show. Retail's Settings framework
-- only: InterfaceOptions_AddCategory belongs to the UI this client replaced.
-- Priestly.lua calls this at a Priest's login, once the saved tables are ready;
-- another class gets no page (#163).
function ns.RegisterOptions()
    if categories.main or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local main = Settings.RegisterCanvasLayoutCategory(BuildMainPage(), "Priestly")
    Settings.RegisterAddOnCategory(main)
    categories.main = main
    if Settings.RegisterCanvasLayoutSubcategory then
        categories.window = Settings.RegisterCanvasLayoutSubcategory(main, BuildWindowPage(), "Window")
    end
end

-- The settings changed under an open page (/priestly adopt): show what is saved
-- now. A page that is closed reads them when it next opens. The instance dialog
-- is closed, because it holds ticks staged from the old list.
function ns.RefreshOptions()
    for _, page in pairs(O.pages) do
        if page.picker and page.picker.stage then page.picker.Close() end
        if page.built and page:IsVisible() then
            page.Refresh()
            page.Relayout()
        end
    end
end

-- With the Settings window already open, the page is selected in place:
-- OpenToCategory reopens the window, which drops a change still waiting for
-- Apply (a graphics setting, say). SelectCategory is Blizzard's own path for
-- that (Blizzard_SettingsPanel.lua:841).
function Priestly_OpenConfig()
    local panel = rawget(_G, "SettingsPanel")
    if categories.main and panel and panel:IsShown() and type(panel.SelectCategory) == "function" then
        panel:SelectCategory(categories.main)
    elseif categories.main and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(categories.main:GetID())
    elseif DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(
            "|cff99ddff[Priestly]|r Options are in Game Menu > Options > AddOns > Priestly.")
    end
end

-- ─── Test seam ───────────────────────────────────────────────────────────────

Priestly._testOptions = { O = O, host = host, categories = categories }
