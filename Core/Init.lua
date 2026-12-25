local ADDON_NAME, ns = ...
local type, pairs, ipairs, select, pcall, tostring = type, pairs, ipairs, select, pcall, tostring

local Kit = ns.Kit or _G.BayzUIKit
ns.Kit = Kit

ns.CHAT_PREFIX = "|cff5CE0B8BayzUI - Buff & Dispel:|r "
ns.SMALL_CELL_SIZE = 24
ns.REAGENT_LOW_STOCK = 5

ns.ALERT_SOUNDS = {
    { key = "RAID_WARNING",   kit = "RAID_WARNING",           fallback = 8959,  labelKey = "SOUND_RAID_WARNING" },
    { key = "READY_CHECK",    kit = "READY_CHECK",            fallback = 8960,  labelKey = "SOUND_READY_CHECK" },
    { key = "TELL_MESSAGE",   kit = "TELL_MESSAGE",           fallback = 3081,  labelKey = "SOUND_TELL_MESSAGE" },
    { key = "ALARM_CLOCK",    kit = "ALARM_CLOCK_WARNING_3",  fallback = 12867, labelKey = "SOUND_ALARM_CLOCK" },
    { key = "MAP_PING",       kit = "MAP_PING",               fallback = 3175,  labelKey = "SOUND_MAP_PING" },
    { key = "QUEST_COMPLETE", kit = "IG_QUEST_LIST_COMPLETE", fallback = 878,   labelKey = "SOUND_QUEST_COMPLETE" },
}

ns.DEFAULTS = {
    lang = "Auto",
    showBoard = true,
    lockBoard = false,
    showSolo = true,
    showTarget = true,
    keepTargetCell = true,
    showPets = true,
    soundAlert = true,
    combatSoundAlert = false,
    alertSound = "RAID_WARNING",
    stopcastDispel = true,
    smartBuff = true,
    trackSecondBuff = true,
    resurrectDead = true,
    thornsTankOnly = true,
    readyCheckExpand = true,
    smartShift = true,
    autoDownrank = true,
    spellUprank = true,
    levelUpSpellNotice = true,
    spellbookDock = true,
    spellbookDockCollapsed = false,
    groupBuffAuto = true,
    pvpContagionGuard = true,
    combatBuffEstimate = true,
    upgradeLowerRankBuff = true,
    sleepingBagReminder = true,
    manaGemReminder = true,
    scrollReminder = true,
    expiringMinutes = 3,
    growUp = false,
    raidSideBySide = true,
    fade = false,
    collapsedGroups = { buff = false, cleanse = false },
    cellSize = 30,
    raidCellSize = 24,
    columns = 5,
    opacity = 1.0,
    selectedBuffSlot1ByClass = {},
    selectedBuffSlot2ByClass = {},
    neverCleanse = {},
}

function ns.Plain(v)
    if v == nil or Kit.IsSecret(v) then return nil end
    return v
end

function ns.Ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok then return nil end
    return ns.Plain(v)
end

function ns.Api(space, name, legacy)
    local t = _G[space]
    local f = type(t) == "table" and t[name] or nil
    if type(f) ~= "function" and legacy then f = _G[legacy] end
    if type(f) == "function" then return f end
    return nil
end

function ns.Protectable()
    return not Kit.InCombat()
end

function ns.Now()
    local t = ns.Ask(GetTime)
    return type(t) == "number" and t or 0
end

function ns.Print(msg)
    if DEFAULT_CHAT_FRAME and type(msg) == "string" then
        DEFAULT_CHAT_FRAME:AddMessage(ns.CHAT_PREFIX .. msg)
    end
end

function ns.DB()
    local db = _G.BayzUI_BuffDispelDB
    if type(db) ~= "table" then return nil end
    return db
end

function ns.Setting(key)
    local db = ns.DB()
    local v = db and db[key]
    if v == nil then v = ns.DEFAULTS[key] end
    return v
end

function ns:GetCellSize()
    local db = ns.DB()
    if not db then return 30 end
    if ns.Ask(IsInRaid) then return db.raidCellSize or 24 end
    return db.cellSize or 30
end

function ns.PlayerClass()
    local ok, _, token = pcall(UnitClass, "player")
    token = ok and ns.Plain(token) or nil
    if type(token) == "string" then ns.playerClass = token end
    return ns.playerClass
end

ns.MIGRATIONS = {

    [1] = function(db)
        if not db.cellSizeMigrated36 then
            db.cellSizeMigrated36 = true
            if db.cellSize == 44 then
                db.cellSize = 36
                db.manualWidth, db.manualHeight = nil, nil
            end
        end
    end,

    [2] = function(db)
        if not db.cellSizeMigrated30 then
            db.cellSizeMigrated30 = true
            if db.cellSize == 36 then
                db.cellSize = 30
                db.manualWidth, db.manualHeight = nil, nil
            end
        end
    end,

    [3] = function(db)
        db.showCC = nil
        if type(db.collapsedGroups) == "table" then db.collapsedGroups.cc = nil end
        db.preferGroupBuff = nil
        db.unified = nil
    end,

    [4] = function(db)
        local order, seen = {}, {}
        if type(db.sectionOrder) == "table" then
            for _, key in ipairs(db.sectionOrder) do
                if (key == "buff" or key == "cleanse") and not seen[key] then
                    order[#order + 1] = key
                    seen[key] = true
                end
            end
        end
        for _, key in ipairs({ "buff", "cleanse" }) do
            if not seen[key] then order[#order + 1] = key end
        end
        db.sectionOrder = order
    end,

    [5] = function(db)
        local gone = { BLESS_SANCTUARY = true, EARTH_SHIELD = true, COMMANDING_SHOUT = true }
        for _, field in ipairs({ "selectedBuffSlot1ByClass", "selectedBuffSlot2ByClass" }) do
            local t = db[field]
            if type(t) == "table" then
                for class, key in pairs(t) do
                    if gone[key] then t[class] = "AUTO" end
                end
            end
        end
    end,
}

local function copyDefault(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = x end
    return t
end

-- First install only: accounts that already have saved settings keep theirs (db.firstLayout marks the new ones).
function ns.FirstLayout(db)
    db.boardPoint = { "TOP", "TOPRIGHT", -760, -1 }
end

function ns:InitializeDatabase()
    local db = _G.BayzUI_BuffDispelDB
    if type(db) ~= "table" then
        db = { firstLayout = 1, opacity = 0.3, spellbookDockCollapsed = true }
        ns.FirstLayout(db)
        _G.BayzUI_BuffDispelDB = db
    end
    for key, value in pairs(ns.DEFAULTS) do
        if db[key] == nil then db[key] = copyDefault(value) end
    end
    if type(db.collapsedGroups) ~= "table" then db.collapsedGroups = {} end
    if db.collapsedGroups.buff == nil then db.collapsedGroups.buff = false end
    if db.collapsedGroups.cleanse == nil then db.collapsedGroups.cleanse = false end
    for _, field in ipairs({ "selectedBuffSlot1ByClass", "selectedBuffSlot2ByClass" }) do
        if type(db[field]) ~= "table" then db[field] = {} end
    end
    if type(db.neverCleanse) ~= "table" then db.neverCleanse = {} end
    if type(db.neverCleanseSpells) == "table" then
        for id, on in pairs(db.neverCleanseSpells) do
            local n = tonumber(id)
            if n and on and db.neverCleanse[n] == nil then db.neverCleanse[n] = true end
        end
    end
    Kit.Migrate(db, ns.MIGRATIONS, "kitSteps")
    return db
end
