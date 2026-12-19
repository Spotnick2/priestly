-- ============================================================================
-- Family/InstancePicker.lua  -  the "Edit instances" dialog for a buff that
-- shows in selected instances (Buffy #116, D4; docs/FAMILY.md "The shared
-- settings layer").
--
-- One picker per settings canvas, for one buff at a time. It reads the class's
-- own instance list, C.instances (the registry's identity plus the class's
-- recommendations and encounter notes: Codex F1), never the registry alone.
--
-- Nothing is written until Save. Opening copies the buff's saved choices into
-- a stage; ticking, the filters and "Use recommended" change only the stage.
-- Save writes, through host.SetInstance(id, key, on), only the entries that
-- differ, over the whole list (entries the filter hides included), then
-- closes. Cancel, the X, the search box's Escape and the canvas hiding
-- (another page, another addon, Settings closing) discard the stage.
--
-- Never RegisterGameMenuEscHandler (#121): registering runs Blizzard's
-- insert and sort of the shared handler list in our tainted execution, and
-- every Escape after it had SpellStopCasting, SpellStopTargeting and
-- ClearTarget refused, blamed on Buffy. No priority, securecall or hook avoids
-- it. So a bare Escape is the game's: it closes Settings (or asks about a
-- pending change), and the canvas hiding discards the stage. Cancel, the X and
-- the search box's own Escape close the picker alone.
--
-- F.InstancePicker(O, host, C, canvas) returns the picker:
--   picker.Open(def, onSaved)  stage def's choices and show; onSaved runs after a Save
--   picker.Close()             discard and hide
--   picker.Save()              write what changed, then close. The Save button calls it
--                              through the table, so a host may wrap it (Priestly does, to
--                              count any Save as the player's choice; priestly #165)
--   picker.UseRecommended()    stage the class's recommendation for every instance
--   picker.SetFilter(f)        "all" | "Raids" | "Dungeons" | "selected"
-- ============================================================================

local _, ns = ...
local F = ns.family
if not F then return end

local W, H = 620, 470
local ROW_H = 24
local FILTERS = {
    { "all", "All" }, { "Raids", "Raids" }, { "Dungeons", "Dungeons" }, { "selected", "Selected" },
}

-- The recommendation for one instance and buff: the entry's own value under the buff's id
-- (the Mage's amplify / dampen), else its one default (the Priest's). An explicit false is kept.
local function Recommended(entry, id)
    local v = entry[id]
    if v == nil then v = entry.default end
    return v == true
end

function F.InstancePicker(O, host, C, canvas)
    local picker = { rows = {}, headings = {}, filter = "all", query = "" }
    local list = C.instances or {}

    local f = CreateFrame("Frame", nil, canvas)
    f:SetSize(W, H)
    f:SetPoint("CENTER", canvas, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:Hide()
    picker.frame = f
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    bg:SetColorTexture(0.04, 0.04, 0.05, 0.97)
    local edge = O.BRONZE
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetColorTexture(edge[1], edge[2], edge[3], 0.8)
        if side == "TOP" or side == "BOTTOM" then
            t:SetHeight(1); t:SetPoint(side .. "LEFT", f, side .. "LEFT"); t:SetPoint(side .. "RIGHT", f, side .. "RIGHT")
        else
            t:SetWidth(1); t:SetPoint("TOP" .. side, f, "TOP" .. side); t:SetPoint("BOTTOM" .. side, f, "BOTTOM" .. side)
        end
    end

    -- Title: the spell's icon and name, and the count, live from the stage.
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 0)
    local count = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    count:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    picker.title, picker.count, picker.icon = title, count, icon
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() picker.Close() end)
    picker.closeButton = close

    -- Search and filters.
    local search = CreateFrame("EditBox", nil, f, "SearchBoxTemplate")
    search:SetSize(200, 20)
    search:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -54)
    search:SetAutoFocus(false)
    search:HookScript("OnTextChanged", function(self)
        picker.query = string.lower(self:GetText() or "")
        picker.Refresh()
    end)
    search:HookScript("OnEscapePressed", function() picker.Close() end)
    picker.search = search
    picker.filterButtons = {}
    local prev
    for i = #FILTERS, 1, -1 do
        local spec = FILTERS[i]
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(84, 22)
        if prev then b:SetPoint("RIGHT", prev, "LEFT", -4, 0) else b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -53) end
        b:SetText(spec[2])
        b:SetScript("OnClick", function() picker.SetFilter(spec[1]) end)
        b.filter = spec[1]
        picker.filterButtons[spec[1]] = b
        prev = b
    end

    -- The list: two columns, Raids and Dungeons, each under its heading, in a scroll frame.
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -84)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -34, 52)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(W - 48, 10)
    scroll:SetScrollChild(content)
    picker.scroll, picker.content = scroll, content
    for i, cat in ipairs({ "Raids", "Dungeons" }) do
        local h = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h.category = cat
        picker.headings[i] = h
    end

    -- A pooled row: made once, rebound to an entry on every refresh. Its hooks are set once and
    -- read the bound entry, so a rebound row never shows a stale note (Codex F6).
    local function Row(i)
        local row = picker.rows[i]
        if row then return row end
        row = CreateFrame("CheckButton", nil, content)
        row:SetSize(24, 24)
        row:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        row:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
        row:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
        row:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.text:SetPoint("LEFT", row, "RIGHT", 4, 0)
        row.text:SetJustifyH("LEFT")
        row:SetScript("OnClick", function(self)
            if not (self.entry and picker.stage) then return end
            picker.stage[self.entry.key] = self:GetChecked() == true
            picker.UpdateCount()
            if picker.filter == "selected" then picker.Refresh() end
        end)
        row:SetScript("OnEnter", function(self)
            local e = self.entry
            if not (e and e.tooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(e.label or e.key)
            GameTooltip:AddLine(e.tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        picker.rows[i] = row
        return row
    end

    -- A pooled row the tooltip belongs to, rebound to another instance or put away: the note
    -- it shows is the old instance's (Codex P3 on #118). Hidden, then shown again for the new
    -- one while the row is still under the pointer.
    local function Retip(row, old)
        if row.entry == old or GameTooltip:GetOwner() ~= row then return end
        GameTooltip:Hide()
        if row.entry and row:IsShown() then row:GetScript("OnEnter")(row) end
    end

    -- Bottom: "Use recommended" on the left, Cancel and Save on the right.
    local rec = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    rec:SetSize(150, 24)
    rec:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 16)
    rec:SetText("Use recommended")
    rec:SetScript("OnClick", function() picker.UseRecommended() end)
    local save = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    save:SetSize(100, 24)
    save:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 16)
    save:SetText("Save")
    save:SetScript("OnClick", function() picker.Save() end)
    local cancel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    cancel:SetSize(100, 24)
    cancel:SetPoint("RIGHT", save, "LEFT", -6, 0)
    cancel:SetText("Cancel")
    cancel:SetScript("OnClick", function() picker.Close() end)
    picker.recommendButton, picker.saveButton, picker.cancelButton = rec, save, cancel

    local function Matches(entry)
        local label = entry.label or entry.key
        if picker.query ~= "" then
            local q = picker.query
            if not (string.find(string.lower(label), q, 1, true) or string.find(string.lower(entry.key), q, 1, true)) then
                return false
            end
        end
        if picker.filter == "selected" then return picker.stage[entry.key] == true end
        if picker.filter == "Raids" or picker.filter == "Dungeons" then return entry.category == picker.filter end
        return true
    end

    function picker.UpdateCount()
        local n = 0
        for _, entry in ipairs(list) do if picker.stage[entry.key] then n = n + 1 end end
        count:SetText(n .. " of " .. #list .. " instances selected")
        picker.selected = n
    end

    function picker.Refresh()
        if not picker.stage then return end
        for key, b in pairs(picker.filterButtons) do
            if key == picker.filter then b:LockHighlight() else b:UnlockHighlight() end
        end
        local half = (W - 48) / 2
        local used, deepest = 0, 0
        picker.shown = {}
        for col, heading in ipairs(picker.headings) do
            local cat = heading.category
            local entries = {}
            for _, entry in ipairs(list) do
                if entry.category == cat and Matches(entry) then entries[#entries + 1] = entry end
            end
            local total = 0
            for _, entry in ipairs(list) do if entry.category == cat then total = total + 1 end end
            local x = (col - 1) * half
            heading:ClearAllPoints()
            heading:SetPoint("TOPLEFT", content, "TOPLEFT", x + 4, 0)
            heading:SetText(cat .. " (" .. total .. ")")
            heading:SetShown(#entries > 0 or picker.filter == "all")
            local y = -22
            for _, entry in ipairs(entries) do
                used = used + 1
                local row = Row(used)
                local old = row.entry
                row.entry = entry
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
                row.text:SetWidth(half - 36)
                row.text:SetText(entry.label or entry.key)
                row:SetChecked(picker.stage[entry.key] == true)
                row:Show()
                Retip(row, old)
                picker.shown[#picker.shown + 1] = row
                y = y - ROW_H
            end
            deepest = math.max(deepest, -y)
        end
        for i = used + 1, #picker.rows do
            local row = picker.rows[i]
            local old = row.entry
            row.entry = nil
            row:Hide()
            Retip(row, old)
        end
        content:SetHeight(math.max(10, deepest))
        picker.UpdateCount()
    end

    function picker.SetFilter(filter)
        picker.filter = filter
        picker.Refresh()
    end

    function picker.Open(def, onSaved)
        local saved = host.Get(def.id .. "Instances")
        picker.def, picker.onSaved = def, onSaved
        picker.stage = {}
        for _, entry in ipairs(list) do
            picker.stage[entry.key] = type(saved) == "table" and saved[entry.key] == true
        end
        local api = host.API
        icon:SetTexture(api and api.SpellIcon and api.SpellIcon(def.snglID or def.sngl, def.fallbackIcon)
            or def.fallbackIcon)
        title:SetText(def.sngl)
        picker.filter, picker.query = "all", ""
        search:SetText("")
        scroll:SetVerticalScroll(0)
        f:Show()
        picker.Refresh()
    end

    function picker.Close()
        picker.stage, picker.def, picker.onSaved = nil, nil, nil
        f:Hide()
    end

    function picker.UseRecommended()
        if not picker.def then return end
        for _, entry in ipairs(list) do picker.stage[entry.key] = Recommended(entry, picker.def.id) end
        picker.Refresh()
    end

    function picker.Save()
        local def, stage, onSaved = picker.def, picker.stage, picker.onSaved
        if not (def and stage) then return end
        local saved = host.Get(def.id .. "Instances")
        local writes = 0
        for _, entry in ipairs(list) do
            local want = stage[entry.key] == true
            local have = type(saved) == "table" and saved[entry.key] == true
            if want ~= have then
                host.SetInstance(def.id, entry.key, want)
                writes = writes + 1
            end
        end
        picker.lastWrites = writes
        picker.Close()
        if onSaved then onSaved() end
    end

    -- Anything that hides the canvas discards: no picker left over a page it doesn't belong to.
    canvas:HookScript("OnHide", function() if f:IsShown() or picker.stage then picker.Close() end end)

    return picker
end
