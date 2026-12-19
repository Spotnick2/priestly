------------------------------------------------------------
-- family_parity.lua - one scripted session over existing saved data, written
-- as text, for tests/test_family.lua (#151).
--
-- It uses only what Priestly had before it adopted Buffy's recipe: the
-- Priestly_* hooks, the client's events, and the _test seam's DEFS,
-- RefreshSpellData, ActiveDefs, MembersFor, CandleItems and FooterItems. So the
-- same session runs on the code before #151 and after it. test_family.lua holds
-- the text it gave on 431d444, the last commit before #151, and checks the
-- adopted code gives the same, byte for byte: the same reads from the same saved
-- data, the same chat, and the same saved tables written back. Saved data that
-- comes out identical is what a rollback (reverting #151) reads.
--
-- What #151 changes on purpose is kept out of the session, and checked on its
-- own in test_family.lua: an instance matched by its map ID where its name never
-- matched, an invalid shadowMode, and the footer's "group Prayers".
--
--   local run = dofile("tests/family_parity.lua")
--   local text = run(T, TC, H)      -- the two test seams and the harness
------------------------------------------------------------

-- Every value in a stable order: keys sorted, numbers with %.17g.
local function serialize(v, indent)
    indent = indent or ""
    local t = type(v)
    if t == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b)
            if type(a) == "number" and type(b) == "number" then return a < b end
            return tostring(a) < tostring(b)
        end)
        if #keys == 0 then return "{}" end
        local out = { "{" }
        for _, k in ipairs(keys) do
            out[#out + 1] = indent .. "  " .. tostring(k) .. " = " .. serialize(v[k], indent .. "  ")
        end
        out[#out + 1] = indent .. "}"
        return table.concat(out, "\n")
    elseif t == "number" then
        return string.format("%.17g", v)
    elseif t == "string" then
        return string.format("%q", v)
    end
    return tostring(v)
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

-- The 31 instances as v2.2.0 seeded them, written out here rather than read from
-- the addon: the fixture is what a file on disk holds, whatever the code says.
local SEEDED = {}
for name in ([[The Barrow Deeps|Onyxia's Lair|The Hall of Thanes|Ruins of Lordaeron|Wailing Caverns|The Deadmines|The Stockade|Excavation Site: Wetlands|Blackfathom Deeps|City of Dalaran|Gnomeregan|Razorfen Kraul|The Drowned City|Krol'Dok Stronghold|Uldaman|Maraudon|Alcaz Prison|Blackrock Depths|Blackrock Spire|Blackmaw Hold|Shaper's Terrace]]):gmatch("[^|]+") do
    SEEDED[name] = false
end
for name in ([[Hyjal Summit|Ragefire Chasm|Shadowfang Keep|Scarlet Monastery|Razorfen Downs|Zul'Farrak|The Temple of Atal'Hakkar|Dire Maul|Scholomance|Stratholme]]):gmatch("[^|]+") do
    SEEDED[name] = true
end
local function instances(changes)
    local out = copy(SEEDED)
    for name, tracked in pairs(changes or {}) do out[name] = tracked end
    return out
end

local function with(base, changes)
    for k, v in pairs(changes) do base[k] = v end
    return base
end
local function defaults(changes)
    return with({
        trackFort = true, trackSpirit = true, shadowMode = "detect", showSolo = false,
        trackPets = true, frameAlpha = 0.96, frameScale = 1, popoverSide = "auto",
        lockFrame = false, showClickHints = true, flavor = "forever", shadowInstances = instances(),
    }, changes or {})
end

-- What a player's saved tables hold before the update. `account` is
-- PriestlyAccountDB, `character` PriestlyDB, `check` PriestlySVCheck.
local FIXTURES = {
    -- A v2.2.0 account nobody changed anything on, with the load check's marker,
    -- durations learned under this Interface and a moved window.
    { name = "v2.2.0 account",
      account = defaults({
          pos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 412.5, y = -233 },
          learnedDurations = { interface = "16001", ["Power Word: Fortitude"] = 3600.003, ["Shadow Protection"] = 600 },
          svLoadCheck = { build = "71091", loads = true, stamp = "2026-12-10 12:35:44" },
          seededFrom = "Karuzo Elegia",
      }),
      character = { visible = true, svLoadCheck = { build = "71091", loads = true, stamp = "2026-12-10 12:35:44" } } },
    -- Every setting away from its default, the window closed by the player.
    { name = "changed settings",
      account = defaults({
          trackFort = false, trackSpirit = false, shadowMode = "instance", showSolo = true,
          trackPets = false, frameAlpha = 0.55, frameScale = 1.5, popoverSide = "left",
          lockFrame = true, showClickHints = false, playerChose = true,
          shadowInstances = instances({ ["Scholomance"] = false, ["Onyxia's Lair"] = true }),
      }),
      character = { visible = false } },
    -- Only a per-character profile, from the releases before the settings were
    -- shared: it seeds the account, and chat says whose settings they are.
    { name = "per-character profile", account = nil,
      character = defaults({
          frameAlpha = 0.5, shadowMode = "always", visible = false,
          pos = { point = "CENTER", relPoint = "CENTER", x = 10, y = 20 },
          shadowInstances = instances({ ["The Barrow Deeps"] = true, ["Gnomeregan"] = true }),
      }),
      check = { svLoadCheck = { build = "70009", loads = true, stamp = "2026-09-25 01:00:00" } } },
    -- An account already set up by hand, and a second character with settings of
    -- its own: nothing is taken, /priestly adopt is offered, then run.
    { name = "second character, adopting", adopt = true,
      account = defaults({ frameAlpha = 0.3, playerChose = true }),
      character = defaults({ trackSpirit = false, popoverSide = "right" }) },
    -- A TBC-era profile: no flavor, that client's instances, build-keyed durations.
    { name = "TBC profile",
      account = { trackFort = true, shadowMode = "instance", frameAlpha = 0.8,
          shadowInstances = { ["Karazhan"] = true, ["Scholomance"] = false },
          learnedDurations = { build = "65000", ["Power Word: Fortitude"] = 1800 } } },
    -- A leftover shadowInBG, which Priestly doesn't offer: it changes nothing and
    -- stays where it is.
    { name = "leftover shadowInBG",
      account = defaults({ shadowMode = "instance", shadowInBG = true }),
      character = { visible = true } },
    -- The first login: no saved data at all.
    { name = "first login" },
}

-- A party with a warrior, a mage's pet and a hunter's, which no Prayer covers.
local function party()
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
    WoW.SetUnit("party2", { name = "Mirel Dawnsong", guid = "P2", class = "MAGE" })
    WoW.SetUnit("partypet2", { name = "Water Elemental", guid = "PET2" })
    WoW.groupMembers = 3
    return {
        { unit = "player", name = "Karuzo Elegia", class = "PRIEST" },
        { unit = "party1", name = "Sten Thornbeard", class = "WARRIOR" },
        { unit = "party2", name = "Mirel Dawnsong", class = "MAGE" },
        { unit = "partypet2", name = "Water Elemental", class = "PET_MAGE" },
        { unit = "pet", name = "Wolf", class = "PET_HUNTER" },
        { unit = "partypet1", name = "Felguard", class = "PET_WARLOCK" },
    }
end

local function units(list)
    local out = {}
    for _, m in ipairs(list or {}) do out[#out + 1] = m.unit end
    table.sort(out)
    return table.concat(out, ",")
end

local function rows(T, members)
    local out = {}
    for _, d in ipairs(T.ActiveDefs({ members }, { 1 })) do out[#out + 1] = d.id end
    return table.concat(out, ",")
end

-- Walk into each place and read the rows there. The zone event is how both the
-- old detector and the new rule hear about it. Name and map ID agree here, as
-- they do for a name the client really uses.
local PLACES = {
    { "Eastern Kingdoms", "none", 0 },
    { "Scholomance", "party", 289 },
    { "Onyxia's Lair", "raid", 249 },
    { "Warsong Gulch", "pvp", 489 },
}
local function travel(T, members)
    local out = {}
    for _, place in ipairs(PLACES) do
        WoW.instanceName, WoW.instanceType, WoW.instanceMapID = place[1], place[2], place[3]
        WoW.dispatch("ZONE_CHANGED_NEW_AREA")
        out[place[1]] = rows(T, members)
    end
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "", nil, 0
    WoW.dispatch("ZONE_CHANGED_NEW_AREA")
    return out
end

local function reads(T, members)
    local covers, candles, footer = {}, {}, {}
    for _, d in ipairs(T.DEFS) do covers[d.id] = units(T.MembersFor(d, members)) end
    for _, id in ipairs(T.CandleItems()) do candles[#candles + 1] = tostring(id) end
    for _, item in ipairs(T.FooterItems()) do
        local shades = {}
        for _, count in ipairs({ 0, 25, 50 }) do
            shades[#shades + 1] = string.format("%.2f/%.2f/%.2f", item.color(count))
        end
        footer[#footer + 1] = item.itemID .. " " .. tostring(item.icon) .. " " .. table.concat(shades, " ")
    end
    WoW.ClearAuras("party1")
    local without = travel(T, members)
    WoW.SetAura("party1", "Shadow Protection", 600, 300)
    local withShadow = travel(T, members)
    WoW.ClearAuras("party1")
    return {
        fort = Priestly_IsBuffEnabled("fort"),
        spirit = Priestly_IsBuffEnabled("spirit"),
        shadow = Priestly_IsBuffEnabled("shadow"),
        trackPets = Priestly_TrackPets(),
        showSolo = Priestly_ShowSolo(),
        alpha = Priestly_GetFrameAlpha(),
        scale = Priestly_GetFrameScale(),
        locked = Priestly_FrameLocked(),
        clickHints = Priestly_ShowClickHints(),
        popoverSide = Priestly_PopoverSide(),
        visible = Priestly_WindowVisible(),
        covers = covers,
        candles = table.concat(candles, ","),
        footer = footer,
        fortDuration = Priestly_GetLearnedDuration("Power Word: Fortitude"),
        rows = without,
        rowsWithShadowUp = withShadow,
    }
end

-- Settings added since the record (#162, #122). The session leaves them out of what it
-- writes down, so the record still says what it did on 431d444: everything that
-- was there then reads and saves the same. test_config.lua tests these.
local ADDED = { buffDuration = true, groupMode = true, groupMinCount = true,
    autoBuyCandles = true, candleTarget = true }

return function(T, TC, H)
    local out = {}
    for _, fixture in ipairs(FIXTURES) do
        WoW.reset()
        WoW.inCombat = false
        PriestlyAccountDB = copy(fixture.account)
        PriestlyDB = copy(fixture.character)
        PriestlySVCheck = copy(fixture.check)
        local reported = {}
        local realHook = Priestly_OnConfigChanged
        Priestly_OnConfigChanged = function(key)
            if not ADDED[key] then reported[#reported + 1] = key end
        end
        local before = #WoW.messages

        local members = party()
        H.TeachSpells({ "FORT_SINGLE", "SPIRIT_SINGLE", "SHADOW_SINGLE" })
        WoW.Know(H.SPELL.FORT_GROUP, H.NAME.FORT_GROUP, "Rank 1")
        WoW.Know(H.SPELL.SHADOW_GROUP, H.NAME.SHADOW_GROUP, "Rank 1")
        WoW.Know(1706, "Levitate")
        Priestly_EnsureDefaults()
        T.RefreshSpellData()
        table.sort(reported)
        local atLogin = { reported = table.concat(reported, ","), reads = reads(T, members) }

        local adopted
        if fixture.adopt then
            adopted = Priestly_AdoptCharacterSettings()
            atLogin.afterAdopt = reads(T, members)
        end

        -- A session: the player changes the Shadow mode, ticks an instance,
        -- turns Fortitude on, and a Fortitude lands, teaching its duration.
        Priestly_SetConfig("shadowMode", "instance")
        Priestly_SetShadowInstance("Onyxia's Lair", true)
        Priestly_SetConfig("trackFort", true)
        Priestly_LearnDuration("Power Word: Fortitude", 1800)
        local after = reads(T, members)
        Priestly_SetConfig("shadowMode", "always")
        local always = reads(T, members).rows

        Priestly_OnConfigChanged = realHook
        local said = {}
        for i = before + 1, #WoW.messages do said[#said + 1] = WoW.messages[i] end
        local savedAccount = copy(PriestlyAccountDB)
        for key in pairs(ADDED) do savedAccount[key] = nil end
        out[#out + 1] = "== " .. fixture.name .. "\n" .. serialize({
            atLogin = atLogin, adopted = adopted, after = after, always = always, said = said,
            savedAccount = savedAccount, savedCharacter = PriestlyDB, savedCheck = PriestlySVCheck,
        })
    end
    -- The instance list itself: every entry's saved key, default, category and
    -- advice, in the order the options panel shows them.
    local list = {}
    for i, e in ipairs(TC.INSTANCE_DB) do
        list[i] = table.concat({ e.key or e.name, e.category, tostring(e.default), e.tooltip }, " / ")
    end
    out[#out + 1] = "== instance list\n" .. serialize(list)
    return table.concat(out, "\n") .. "\n"
end
