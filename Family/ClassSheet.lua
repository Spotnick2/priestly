-- ============================================================================
-- Family/ClassSheet.lua  -  a class's Buffs sheet, built from its recipe's data
-- (Buffy #116, D3; docs/FAMILY.md "The shared settings layer").
--
-- One builder for every class: no per-class layout code. It reads the class
-- table C (defs, enabledKeys, modeKeys, thornsModes, petFiltered, bgKeys,
-- instances) and the host, and builds with the widgets F.Settings(host) made:
--   "Tracked buffs"     one row per buff with a Track key and no mode
--   "Situational buffs" a panel per buff with a mode: its Track box (if any),
--                       when it appears, the instances it's tracked in (with
--                       "Edit instances" when a picker is given), and a
--                       battleground row where the class has one
--   Thorns              its targets, for a class with thornsModes
--   "Targets"           eligible pets, and the pets the class's buffs skip
-- A control whose key the host doesn't store is left out (host.Stores), so a
-- standalone shows only what it saves. The adapter adds its own content after
-- these with opts.extra(column, list).
--
-- F.ClassSheet(O, host, C, opts) returns build(page, content), for O.NewPage.
--   opts.picker   an instance picker (F.InstancePicker), or nil
--   opts.extra    function(col, list): the adapter's rows under the sheet
-- ============================================================================

local _, ns = ...
local F = ns.family
if not F then return end

local MODES = {
    { "always", "Always" },
    { "detect", "When detected on a group member" },
    { "instance", "In selected instances" },
}
-- Thorns' targets, by the values the Druid recipe's thornsModes lists.
local THORNS_TEXT = {
    default = "Automatic: tanks when assigned, otherwise yourself",
    tanks = "Tanks only",
    self = "Yourself",
    everyone = "Everyone",
    disabled = "Disabled",
}

-- How many of a buff's instances are ticked, by the registry's categories.
function F.InstanceCounts(host, C, id)
    local map = host.Get(id .. "Instances")
    local raids, dungeons = 0, 0
    if type(map) == "table" then
        for _, entry in ipairs(C.instances or {}) do
            if map[entry.key] == true then
                if entry.category == "Raids" then raids = raids + 1 else dungeons = dungeons + 1 end
            end
        end
    end
    return raids, dungeons
end

local function Plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

function F.ClassSheet(O, host, C, opts)
    opts = opts or {}
    local function Stores(key) return key ~= nil and host.Stores(key) == true end

    -- A buff's row: its Track box when it has a stored key, the spell's icon, its name and,
    -- under it, its group form's name.
    local function BuffRow(col, def, key, list, onChange)
        local holder = CreateFrame("Frame", nil, col.frame)
        holder:SetHeight(44)
        local x = 0
        local cb
        if key then
            cb = CreateFrame("CheckButton", nil, holder)
            cb:SetSize(24, 24)
            cb:SetPoint("LEFT", holder, "LEFT", 0, 0)
            cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
            cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
            cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
            cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
            cb.label = "Track " .. def.sngl
            cb:SetScript("OnClick", function(self)
                host.SetConfig(key, self:GetChecked() == true)
                if onChange then onChange() end
            end)
            function cb.Refresh() cb:SetChecked(host.Get(key) == true) end
            cb.Refresh()
            O.controls[key] = cb
            list[#list + 1] = cb
            x = 30
        end
        local icon = holder:CreateTexture(nil, "ARTWORK")
        icon:SetSize(24, 24)
        icon:SetPoint("LEFT", holder, "LEFT", x, 0)
        local api = host.API
        icon:SetTexture(api and api.SpellIcon and api.SpellIcon(def.snglID or def.sngl, def.fallbackIcon)
            or def.fallbackIcon)
        local name = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        name:SetJustifyH("LEFT")
        name:SetText(def.sngl)
        local sub
        if def.grp then
            sub = holder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            sub:SetJustifyH("LEFT")
            sub:SetText(def.grp)
            name:SetPoint("BOTTOMLEFT", icon, "RIGHT", 8, 1)
            sub:SetPoint("TOPLEFT", icon, "RIGHT", 8, -2)
        else
            name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
        end
        holder.check, holder.icon, holder.name, holder.sub = cb, icon, name, sub
        col:Add(holder, 44)
        return holder
    end

    return function(page, content)
        local list = {}
        local col = O.Column(content)
        col.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        local function Relayout() if page.Relayout then page.Relayout() end end
        page.sheet = { rows = {}, cards = {} }

        -- Tracked buffs: a Track key and no mode (Thorns has neither: its own panel below).
        local tracked = {}
        for _, def in ipairs(C.defs) do
            local key = C.enabledKeys and C.enabledKeys[def.id]
            if key and not (C.modeKeys and C.modeKeys[def.id]) and Stores(key) then
                tracked[#tracked + 1] = { def = def, key = key }
            end
        end
        if #tracked > 0 then
            O.Section(col, "Tracked buffs")
            local box = O.Group(col)
            for _, t in ipairs(tracked) do
                page.sheet.rows[t.def.id] = BuffRow(box, t.def, t.key, list)
            end
            page.sheet.tracked = box
        end

        -- Situational buffs: a panel each.
        local situational = {}
        for _, def in ipairs(C.defs) do
            local modeKey = C.modeKeys and C.modeKeys[def.id]
            if modeKey and Stores(modeKey) then situational[#situational + 1] = def end
        end
        if #situational > 0 then O.Section(col, "Situational buffs") end
        for _, def in ipairs(situational) do
            local id, modeKey = def.id, C.modeKeys[def.id]
            local trackKey = C.enabledKeys and C.enabledKeys[id]
            if trackKey and not Stores(trackKey) then trackKey = nil end
            local function isTracked() return trackKey == nil or host.Get(trackKey) == true end
            local function inInstances() return isTracked() and host.Get(modeKey) == "instance" end
            local box = O.Group(col)
            local card = { box = box }
            card.row = BuffRow(box, def, trackKey, list, Relayout)
            card.mode = O.Dropdown(box, modeKey, "Appears", MODES,
                { shown = isTracked, onChange = Relayout, width = 220 })
            list[#list + 1] = card.mode
            local instKey = id .. "Instances"
            if #(C.instances or {}) > 0 and Stores(instKey) then
                card.summary = O.Desc(box, function()
                    local raids, dungeons = F.InstanceCounts(host, C, id)
                    return Plural(raids, "raid", "raids") .. " and "
                        .. Plural(dungeons, "dungeon", "dungeons") .. " selected"
                end, { font = "GameFontHighlight", shown = inInstances, gap = 0 })
                if opts.picker then
                    card.edit = O.Button(box, "Edit instances", function()
                        opts.picker.Open(def, Relayout)
                    end, { shown = inInstances, separator = false })
                end
            end
            local bgKey = C.bgKeys and C.bgKeys[id]
            if bgKey and Stores(bgKey) then
                card.bg = O.Check(box, bgKey, "Always show in battlegrounds",
                    { shown = isTracked, tooltip = "Whatever \"Appears\" says, " .. def.sngl
                        .. " shows in a battleground." })
                list[#list + 1] = card.bg
            end
            page.sheet.cards[id] = card
        end

        -- Thorns: who it targets.
        if C.thornsModes and Stores("thornsMode") then
            local def
            for _, d in ipairs(C.defs) do if d.id == "thorns" then def = d end end
            if def then
                local choices = {}
                for _, v in ipairs(C.thornsModes) do choices[#choices + 1] = { v, THORNS_TEXT[v] or v } end
                local box = O.Group(col)
                local card = { box = box }
                card.row = BuffRow(box, def, nil, list)
                card.mode = O.Dropdown(box, "thornsMode", "Targets", choices, { width = 220 })
                list[#list + 1] = card.mode
                page.sheet.cards.thorns = card
            end
        end

        -- Targets: eligible pets, and the pets the class's buffs skip.
        if Stores("trackPets") then
            O.Section(col, "Targets")
            local box = O.Group(col)
            list[#list + 1] = O.Check(box, "trackPets", "Include eligible pets")
            local skipped = {}
            for _, def in ipairs(C.defs) do
                if C.petFiltered and C.petFiltered[def.id] then skipped[#skipped + 1] = def.sngl end
            end
            local lines = {}
            if #skipped > 0 then
                lines[#lines + 1] = "Hunter and warlock pets never take " .. table.concat(skipped, ", ")
                    .. ": the game refuses it, so they're neither counted nor buffed."
            end
            if C.thornsModes then lines[#lines + 1] = "Thorns includes pets only with Everyone." end
            if #lines > 0 then
                page.sheet.petNote = O.Desc(box, table.concat(lines, " "), { separator = false })
            end
        end

        if opts.extra then opts.extra(col, list) end

        page.Refresh = function() O.RefreshControls(list) end
        page.sheet.list = list
        return function(width) return col:Layout(width) end
    end
end
