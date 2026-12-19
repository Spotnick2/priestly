-- ============================================================================
-- Family/Settings.lua  -  the settings widgets every family addon's pages share
-- (Buffy #116, docs/FAMILY.md "The shared settings layer").
--
-- F.Settings(host) returns a fresh widget set for one host: its own controls,
-- pages and callbacks, so Buffy and a standalone loaded together share nothing.
-- Like every Family/ file it reads no addon global and no saved variable, and
-- names no frame: values come from host.Get, writes go through host.SetConfig,
-- and the adapter does whatever its writes need (a refresh, a rebuild).
--
-- The host gives:
--   host.Get(key)               the saved value
--   host.SetConfig(key, value)  the complete write, the adapter's effects included
--   host.title                  the product name in each page's title
--   host.scope                  the sentence under a page's title: where its
--                               settings are saved (the product's own words)
--   host.icon                   optional: the header's logo (a texture path)
--
-- The widgets lay out in columns (Column, Group); a page (NewPage) is a Settings
-- canvas, hidden at creation and built on its first show, with a scroll bar
-- only when the page doesn't fit. Measured in game on Buffy's Window page
-- (runs #739, #744, #748).
-- ============================================================================

local _, ns = ...
local F = ns.family
if not F then return end

local ACCENT = { 1, 0.82, 0 }          -- Blizzard's section gold (NORMAL_FONT_COLOR)
local BRONZE = { 0.62, 0.49, 0.28 }    -- a panel's border and its row separators
local LOCK = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"
local LABEL_ROOM = 110

------------------------------------------------------------
-- A column: items stacked top-down, laid out again for a width
------------------------------------------------------------
-- Each item is { region, height = number or function(width), gap, indent, fill, shown }.
-- Layout(width) places the shown ones, hides the others, gives the filling ones the width and
-- returns the height used. Nothing is created there, so a page can lay out on every show.
local Column = {}
Column.__index = Column
function Column:Add(region, height, opts)
    opts = opts or {}
    self.items[#self.items + 1] = { region = region, height = height, gap = opts.gap or 6,
        indent = opts.indent or 0, fill = opts.fill ~= false, shown = opts.shown }
    return region
end
function Column:Layout(width)
    local y, last = 0, nil
    for _, item in ipairs(self.items) do
        local r = item.region
        if item.shown == nil or item.shown() then
            local w = width - item.indent
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", self.frame, "TOPLEFT", item.indent, -y)
            if item.fill then r:SetWidth(w) end
            r:Show()
            local h = item.height
            if type(h) == "function" then h = h(w) end
            h = tonumber(h) or 0
            item.placed, item.top, item.bottom = true, y, y + h
            y = y + h + item.gap
            last = item
        else
            item.placed = false
            r:Hide()
        end
    end
    -- The column ends at its last item: the gap after it would only push the page past the
    -- view and bring a scroll bar for nothing (the critique on Buffy #117, 8 groups).
    if last then y = last.bottom end
    self.frame:SetSize(width, math.max(1, y))
    return y
end

-- A panel: a dark inset box with a bronze border, holding a column whose rows are split by
-- faint lines (the mockups on Buffy #117). It is a column itself, so every widget takes it.
-- Its rows carry their own spacing: no gap between them.
local Group = setmetatable({}, { __index = Column })
Group.__index = Group
function Group:Add(region, height, opts)
    local o = {}
    for k, v in pairs(opts or {}) do o[k] = v end
    o.gap = o.groupGap or 0
    Column.Add(self, region, height, o)
    local item = self.items[#self.items]
    if #self.items > 1 and o.separator ~= false then
        local sep = self.frame:CreateTexture(nil, "ARTWORK")
        sep:SetHeight(1)
        sep:SetColorTexture(BRONZE[1], BRONZE[2], BRONZE[3], 0.22)
        sep:Hide()
        item.separator = sep
    end
    return region
end

-- The height a font string needs at a width (the client measures; a stub may not).
local function TextHeight(fs, width, floor)
    fs:SetWidth(width)
    local h = fs:GetStringHeight()
    return math.max(floor or 12, type(h) == "number" and h or 0)
end

-- A control's tooltip: its label, then the explanation, wrapped. Hooked, never set: a
-- template's own handlers stay (WowStyle1DropdownTemplate's OnEnter / OnLeave drive its
-- arrow's hover state; Codex on Buffy #117). `text` may be a function, read on each hover.
local function Tooltip(owner, title, text)
    if not text then return end
    owner:HookScript("OnEnter", function(self)
        local body = type(text) == "function" and text() or text
        if not body then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(type(title) == "function" and title() or title)
        GameTooltip:AddLine(body, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A labelled control's row for a width: the label on the left and the control (and its value
-- text, `tail` wide with its gap) on the right when they fit, else the control under the label,
-- narrowed to the width (Codex on Buffy #117). Returns the row's height, which the row frame
-- takes (a frame with no height can't be laid out).
local function Row(holder, label, control, value, w, width, tail)
    local fits = w >= LABEL_ROOM + width + tail
    local cw = fits and width or math.max(60, math.min(width, w - tail))
    control:SetWidth(cw)
    control:ClearAllPoints()
    if value then value:ClearAllPoints() end
    label:ClearAllPoints()
    local h
    if fits then
        label:SetPoint("LEFT", holder, "LEFT", 0, 0)
        if value then
            value:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
            control:SetPoint("RIGHT", value, "LEFT", -6, 0)
        else
            control:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        end
        h = 38
    else
        label:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -6)
        control:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -26)
        if value then value:SetPoint("LEFT", control, "RIGHT", 6, 0) end
        h = 58
    end
    holder:SetHeight(h)
    holder.stacked = not fits
    return h
end

function F.Settings(host)
    local O = {
        host = host,
        controls = {},   -- every control by the saved key it shows
        pages = {},      -- the canvases by page key
        BRONZE = BRONZE,
        TextHeight = TextHeight,
        Tooltip = Tooltip,
        Row = Row,
        LABEL_ROOM = LABEL_ROOM,
    }

    function O.Column(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetSize(1, 1)
        return setmetatable({ frame = frame, items = {} }, Column)
    end

    function O.Group(col, opts)
        opts = opts or {}
        local box = CreateFrame("Frame", nil, col.frame)
        box.fill = box:CreateTexture(nil, "BACKGROUND")
        box.fill:SetAllPoints(box)
        box.fill:SetColorTexture(0, 0, 0, 0.35)
        box.edges = {}
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local t = box:CreateTexture(nil, "BORDER")
            t:SetColorTexture(BRONZE[1], BRONZE[2], BRONZE[3], 0.55)
            if side == "TOP" or side == "BOTTOM" then
                t:SetHeight(1)
                t:SetPoint(side .. "LEFT", box, side .. "LEFT", 0, 0)
                t:SetPoint(side .. "RIGHT", box, side .. "RIGHT", 0, 0)
            else
                t:SetWidth(1)
                t:SetPoint("TOP" .. side, box, "TOP" .. side, 0, 0)
                t:SetPoint("BOTTOM" .. side, box, "BOTTOM" .. side, 0, 0)
            end
            box.edges[#box.edges + 1] = t
        end
        local inner = setmetatable({ frame = CreateFrame("Frame", nil, box), items = {}, box = box,
            grouped = true }, Group)
        inner.frame:SetSize(1, 1)
        local padX, padY = opts.padX or 12, opts.padY or 4
        col:Add(box, function(w)
            local h = Column.Layout(inner, w - 2 * padX)
            inner.frame:ClearAllPoints()
            inner.frame:SetPoint("TOPLEFT", box, "TOPLEFT", padX, -padY)
            local prev
            for _, item in ipairs(inner.items) do
                local sep = item.separator
                if sep then sep:Hide() end
                if item.placed then
                    if prev and sep then
                        local y = math.floor((prev.bottom + item.top) / 2)
                        sep:ClearAllPoints()
                        sep:SetPoint("TOPLEFT", inner.frame, "TOPLEFT", 0, -y)
                        sep:SetPoint("TOPRIGHT", inner.frame, "TOPRIGHT", 0, -y)
                        sep:Show()
                    end
                    prev = item
                end
            end
            local total = h + 2 * padY
            box:SetHeight(total)
            return total
        end, { gap = opts.gap or 16, shown = opts.shown })
        return inner
    end

    -- The page header: the logo, the title, and the sentence under it: `sub`, after the
    -- character's class name (the client's own, with no plural made up from it; Codex F10 on
    -- Buffy #116) unless `noClass`.
    function O.Header(parent, title, sub, opts)
        opts = opts or {}
        local logo = parent:CreateTexture(nil, "ARTWORK")
        logo:SetTexture(opts.icon or host.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        logo:SetSize(44, 44)
        logo:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -10)
        local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        fs:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -2)
        fs:SetText(title)
        local line = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -4)
        line:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
        line:SetJustifyH("LEFT")
        local text = sub or host.scope or ""
        if not opts.noClass then
            local className = UnitClass("player")
            if className then text = className .. " \194\183 " .. text end
        end
        line:SetText(text)
        parent.header = { logo = logo, title = fs, sub = line }
    end

    -- A section heading with a rule to the column's right edge.
    function O.Section(col, text)
        local holder = CreateFrame("Frame", nil, col.frame)
        holder:SetHeight(24)
        local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        fs:SetPoint("LEFT", holder, "LEFT", 0, 0)
        fs:SetText(text)
        local line = holder:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.6)
        line:SetHeight(1)
        line:SetPoint("LEFT", fs, "RIGHT", 10, 0)
        line:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        holder.text = fs
        return col:Add(holder, 24, { gap = 8, shown = nil })
    end

    -- Wrapped explanatory text. `text` may be a function, read at every layout.
    function O.Desc(col, text, opts)
        opts = opts or {}
        local fs = col.frame:CreateFontString(nil, "OVERLAY", opts.font or "GameFontHighlightSmall")
        fs:SetJustifyH(opts.justify or "LEFT")
        if type(text) ~= "function" then fs:SetText(text) end
        return col:Add(fs, function(w)
            if type(text) == "function" then fs:SetText(text() or "") end
            return TextHeight(fs, w)
        end, { gap = opts.gap or 8, indent = opts.indent, shown = opts.shown, separator = opts.separator })
    end

    -- A checkbox bound to a saved key (or to get/set), with an optional tooltip.
    function O.Check(col, key, label, opts)
        opts = opts or {}
        local get = opts.get or function() return host.Get(key) == true end
        local set = opts.set or function(v) host.SetConfig(key, v) end
        -- In a panel a row is taller: its spacing is inside it, split by a line.
        local height = col.grouped and 34 or 26
        local holder = CreateFrame("Frame", nil, col.frame)
        holder:SetHeight(height)
        local cb = CreateFrame("CheckButton", nil, holder)
        cb:SetSize(24, 24)
        cb:SetPoint("LEFT", holder, "LEFT", 0, 0)
        cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
        cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
        cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
        local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
        fs:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        fs:SetJustifyH("LEFT")
        fs:SetText(label)
        cb.label, cb.text = label, fs
        cb:SetScript("OnClick", function(self)
            set(self:GetChecked() == true)
            if opts.onChange then opts.onChange() end
        end)
        Tooltip(cb, label, opts.tooltip)
        function cb.Refresh() cb:SetChecked(get() and true or false) end
        cb.Refresh()
        if key then O.controls[key] = cb end
        col:Add(holder, height, { gap = opts.gap or 2, indent = opts.indent, shown = opts.shown })
        return cb
    end

    -- A setting another addon manages: its label, a lock and a short note where the control
    -- would be (Opacity while following Glass UI), the explanation in its tooltip. The lock is
    -- the client's own (Blizzard_ProfessionsBook and the LFG frame draw it, 32x32 with the
    -- lock in 28x28).
    function O.Locked(col, label, note, tooltip, opts)
        opts = opts or {}
        local holder = CreateFrame("Frame", nil, col.frame)
        holder:SetHeight(38)
        holder:EnableMouse(true)
        local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetText(label)
        local lock = holder:CreateTexture(nil, "ARTWORK")
        lock:SetTexture(LOCK)
        lock:SetTexCoord(0, 28 / 32, 0, 28 / 32)
        lock:SetSize(16, 16)
        local text = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        text:SetText(note)
        Tooltip(holder, label, tooltip)
        holder.label, holder.lock, holder.note = fs, lock, text
        col:Add(holder, function(w)
            -- Measured unbounded: a width left from a stacked layout would wrap it.
            text:SetWidth(0)
            text:SetWordWrap(false)
            local need = 22 + (text:GetStringWidth() or 0)
            local fits = w >= LABEL_ROOM + need
            fs:ClearAllPoints()
            lock:ClearAllPoints()
            text:ClearAllPoints()
            local h
            if fits then
                fs:SetPoint("LEFT", holder, "LEFT", 0, 0)
                -- Where a slider would start, so it lines up with a slider above it.
                lock:SetPoint("LEFT", holder, "LEFT", math.max(LABEL_ROOM, w - 192), 0)
                text:SetPoint("LEFT", lock, "RIGHT", 6, 0)
                h = 38
            else
                -- Under the label, the note bounded by what the lock leaves and wrapped, the
                -- row as tall as its lines.
                fs:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -6)
                lock:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -26)
                text:SetWidth(math.max(1, w - 22))
                text:SetWordWrap(true)
                text:SetJustifyH("LEFT")
                text:SetPoint("TOPLEFT", lock, "TOPRIGHT", 6, -1)
                h = 26 + math.max(16, math.ceil(text:GetStringHeight() or 0)) + 8
            end
            holder:SetHeight(h)
            holder.stacked = not fits
            return h
        end, { shown = opts.shown })
        return holder
    end

    -- A labelled dropdown (Blizzard's WowStyle1DropdownTemplate) of { value, text } choices for
    -- a key. A saved value that isn't a choice reads as the first, which the adapter's init
    -- would have repaired to.
    function O.Dropdown(col, key, label, choices, opts)
        opts = opts or {}
        local holder = CreateFrame("Frame", nil, col.frame)
        holder:SetHeight(32)
        local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("LEFT", holder, "LEFT", 0, 0)
        fs:SetText(label)
        local dd = CreateFrame("DropdownButton", nil, holder, "WowStyle1DropdownTemplate")
        local width = opts.width or 160
        local function current()
            local v = host.Get(key)
            for _, c in ipairs(choices) do if c[1] == v then return v end end
            return choices[1][1]
        end
        dd:SetupMenu(function(_, root)
            for _, c in ipairs(choices) do
                root:CreateRadio(c[2], function() return current() == c[1] end, function()
                    host.SetConfig(key, c[1])
                    if opts.onChange then opts.onChange() end
                end)
            end
        end)
        Tooltip(dd, label, opts.tooltip)
        function dd.Refresh() dd:GenerateMenu() end
        dd.label = label
        O.controls[key] = dd
        col:Add(holder, function(w)
            return Row(holder, fs, dd, nil, w, width, 0)
        end, { gap = 4, shown = opts.shown })
        return dd
    end

    -- A labelled slider with steppers (Blizzard's MinimalSliderWithSteppersTemplate) for a
    -- number. opt: min, max, steps (intervals: Init's fourth argument, MinimalSlider.lua:126),
    -- default, format. A refresh sets the slider's value without writing it or rounding the
    -- saved one; only the player's change writes, snapped to a step. SetUsable(false) greys it,
    -- steppers included, and from then on a change writes nothing.
    function O.Slider(col, key, label, opt)
        local holder = CreateFrame("Frame", nil, col.frame)
        holder:SetHeight(32)
        local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("LEFT", holder, "LEFT", 0, 0)
        fs:SetText(label)
        local value = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        value:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        value:SetWidth(46)
        value:SetJustifyH("RIGHT")
        local s = CreateFrame("Frame", nil, holder, "MinimalSliderWithSteppersTemplate")
        s:SetHeight(20)
        local width = opt.width or 140
        local function saved()
            local v = host.Get(key)
            return type(v) == "number" and v or opt.default
        end
        local snap = opt.steps / (opt.max - opt.min)
        local quiet, enabled = false, true
        s:Init(saved(), opt.min, opt.max, opt.steps)
        value:SetText(opt.format(saved()))
        s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)
            if quiet or not enabled then return end
            v = math.floor(v * snap + 0.5) / snap
            host.SetConfig(key, v)
            value:SetText(opt.format(v))
            if opt.onChange then opt.onChange(v) end
        end, holder)
        function s.Refresh()
            quiet = true
            s:SetValue(saved())
            quiet = false
            value:SetText(opt.format(saved()))
        end
        function s.SetUsable(on)
            enabled = on and true or false
            s:SetEnabled(enabled)
            value:SetAlpha(enabled and 1 or 0.5)
        end
        s.label = label
        O.controls[key] = s
        col:Add(holder, function(w)
            return Row(holder, fs, s, value, w, width, 52)
        end, { gap = 4, shown = opt.shown })
        return s
    end

    -- A push button in a row, at its natural width (a panel's action, such as "Edit instances").
    function O.Button(col, text, onClick, opts)
        opts = opts or {}
        local holder = CreateFrame("Frame", nil, col.frame)
        holder:SetHeight(30)
        local b = CreateFrame("Button", nil, holder, "UIPanelButtonTemplate")
        b:SetText(text)
        b:SetHeight(22)
        b:SetPoint("LEFT", holder, "LEFT", opts.x or 0, 0)
        b:SetScript("OnClick", function(self) onClick(self) end)
        Tooltip(b, text, opts.tooltip)
        col:Add(holder, function()
            local w = b:GetFontString() and b:GetFontString():GetStringWidth() or 0
            b:SetWidth(math.max(opts.minWidth or 120, (w or 0) + 32))
            return 30
        end, { gap = opts.gap or 2, shown = opts.shown, separator = opts.separator,
            groupGap = opts.groupGap })
        holder.button = b
        return b
    end

    ------------------------------------------------------------
    -- A page: a canvas with the header and a scrolling body
    ------------------------------------------------------------
    -- build(page, content) runs once, on the first show, and returns layout(width) -> height.
    -- Every show after it refreshes the page and lays out again; so does a resize. Hidden at
    -- creation, or the first visit shows a blank page (PORTING-TBC-TO-FOREVER.md, "An Options
    -- page with sub-pages", measured on 70205). Anonymous: two addons' copies never collide.
    -- opts: title (default "<host.title> - <name>"), sub, noClass, icon.
    function O.NewPage(name, build, opts)
        opts = opts or {}
        local page = CreateFrame("Frame")
        page.name = name
        page.controls = O.controls
        page:Hide()
        local layout
        local function Relayout()
            -- A child's texture can resize the page while it's being built (SetNormalTexture
            -- fired OnSizeChanged mid-build in game, 71346): nothing to lay out until build returns.
            if not layout then return end
            local w = page:GetWidth()
            if type(w) ~= "number" or w < 100 then w = 640 end
            local inner = w - 16 - 36
            page.content:SetWidth(inner)
            -- A little room under the last panel's border; the scroll frame is already inset
            -- from the canvas's bottom.
            local h = math.max(1, layout(inner)) + 8
            page.content:SetHeight(h)
            -- The template's OnLoad shows the bar before scrollBarHideable can be set, and a
            -- range that stays 0 never fires the handler that would hide it: decide here too.
            local bar = page.scroll.ScrollBar
            local view = page.scroll:GetHeight()
            if bar and type(view) == "number" and view > 0 then
                local fits = h <= view
                bar:SetShown(not fits)
                if fits then page.scroll:SetVerticalScroll(0) end
            end
        end
        page:SetScript("OnShow", function(self)
            if not self.built then
                self.built = true
                -- A darker backing, so the world behind the Settings window doesn't compete
                -- with the text (the critique on Buffy #117).
                local backing = self:CreateTexture(nil, "BACKGROUND")
                backing:SetAllPoints(self)
                backing:SetColorTexture(0, 0, 0, 0.45)
                self.backing = backing
                O.Header(self, opts.title or ((host.title or "") .. " \226\128\147 " .. name),
                    opts.sub, { noClass = opts.noClass, icon = opts.icon })
                local scroll = CreateFrame("ScrollFrame", nil, self, "UIPanelScrollFrameTemplate")
                -- The bar only while there is something to scroll:
                -- ScrollFrame_OnScrollRangeChanged hides it at a zero range when this is set
                -- (SecureScrollTemplates.lua:64).
                scroll.scrollBarHideable = true
                scroll:SetPoint("TOPLEFT", self, "TOPLEFT", 16, -72)
                scroll:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -36, 12)
                local content = CreateFrame("Frame", nil, scroll)
                content:SetSize(1, 1)
                scroll:SetScrollChild(content)
                self.scroll, self.content = scroll, content
                layout = build(self, content)
            end
            if self.Refresh then self:Refresh() end
            Relayout()
            -- Again once the page is laid out: on its first show the canvas and the text don't
            -- have their sizes yet (GlassHouse's options page, #29).
            C_Timer.After(0, Relayout)
        end)
        page:SetScript("OnSizeChanged", function(self) if self.built then Relayout() end end)
        function page.Relayout() if page.built then Relayout() end end
        O.pages[name] = page
        return page
    end

    -- Every control in a list, refreshed from the saved values.
    function O.RefreshControls(list)
        for _, c in ipairs(list) do if c.Refresh then c.Refresh() end end
    end

    return O
end
