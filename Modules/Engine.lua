local ADDON_NAME, ns = ...
local type, pairs, ipairs, tostring, tonumber, pcall, select, next = type, pairs, ipairs, tostring, tonumber, pcall, select, next
local Kit = ns.Kit

local Engine = {}
ns.Engine = Engine

local frame = CreateFrame("Frame")
Engine.frame = frame

local UNIT_OWNER, RAID_OWNER, RAIDPET_OWNER = {}, {}, {}
local CAST_OWNER = {}
Engine.watched = {}
Engine.dirty = {}
Engine.started = false

function Engine.BoardUnits()
    local own, raid, raidPets = { "player", "pet", "target" }, {}, {}
    for i = 1, 4 do own[#own + 1] = "partypet" .. i end
    if Kit.Bool(ns.Ask(IsInRaid)) then
        for i = 1, 40 do
            raid[#raid + 1] = "raid" .. i
            raidPets[#raidPets + 1] = "raidpet" .. i
        end
    else
        for i = 1, 4 do own[#own + 1] = "party" .. i end
    end
    return own, raid, raidPets
end

local function onUnitEvent(_, event, unit)
    unit = Kit.Str(unit)
    if not unit then return end
    if event == "UNIT_IN_RANGE_UPDATE" then
        Engine.ForUnitCells(unit, function(cell) ns.Board.RefreshRange(cell) end)
        return
    end

    if event == "UNIT_AURA" and ns.Auras.Restricted() then return end
    Engine.Mark(unit)
end

local UNIT_EVENTS = { "UNIT_AURA", "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CONNECTION", "UNIT_FLAGS",
                      "UNIT_IN_RANGE_UPDATE", "UNIT_PHASE" }

function Engine.UpdateWatched()
    local own, raid, raidPets = Engine.BoardUnits()
    Engine.watched = {}
    for _, u in ipairs(own) do Engine.watched[u] = true end
    for _, u in ipairs(raid) do Engine.watched[u] = true end
    for _, u in ipairs(raidPets) do Engine.watched[u] = true end
    for _, event in ipairs(UNIT_EVENTS) do
        Kit.OnUnit(UNIT_OWNER, event, own, onUnitEvent)
        if raid[1] then
            Kit.OnUnit(RAID_OWNER, event, raid, onUnitEvent)
            Kit.OnUnit(RAIDPET_OWNER, event, raidPets, onUnitEvent)
        else
            Kit.Off(RAID_OWNER, event)
            Kit.Off(RAIDPET_OWNER, event)
        end
    end
end

local cellMap, cellMapAt
function Engine.CellsOf(unit)
    local now = ns.Now()
    if not cellMap or cellMapAt ~= now then
        cellMap, cellMapAt = {}, now
        for _, cell in ipairs(ns.Cells.list) do
            local u = ns.Cells.Unit(cell)
            if u then
                local list = cellMap[u]
                if not list then
                    list = {}
                    cellMap[u] = list
                end
                list[#list + 1] = cell
            end
        end
    end
    return cellMap[unit]
end

function Engine.ForgetCells()
    cellMap = nil
end

function Engine.ForUnitCells(unit, fn)
    for _, cell in ipairs(Engine.CellsOf(unit) or {}) do fn(cell) end
end

local function planSig(plan)
    local parts = { tostring(plan.resurrect and plan.resurrect.id or "-"), tostring(plan.restoreShift and plan.restoreShift.id or "-") }
    local function add(c) parts[#parts + 1] = c and tostring(c.castText) or "-" end
    add(plan.slot1); add(plan.slot2)
    for _, c in ipairs(plan.order or {}) do add(c) end
    parts[#parts + 1] = "|"
    for _, c in ipairs(plan.choices or {}) do add(c) end
    return table.concat(parts, ",")
end

function Engine.Rescan(unit, redraw)
    if not unit then return false end
    local state = ns.Planner.State(unit)
    ns.Auras.ReadUnit(unit, state)
    if unit == "target" then state.eligible = ns.Auras.TargetEligible() end
    if state.exists then
        local learned = ns.Book.LearnedBuffs()
        ns.Auras.ReadBuffs(unit, learned, state)
        local hadDebuff = state.topDebuff ~= nil and state.debuffInRange ~= false
        if ns.Auras.ReadDebuffs(unit, ns.Book.model.dispelTypes or {}, state) then
            local d = state.topDebuff
            if d then
                local raw, secret = ns.Auras.Range(d.cure and d.cure.id, unit)
                state.debuffInRange = (not secret) and raw or nil
                Engine.LearnSoundDebuff(d)
            end
            if d and state.debuffInRange ~= false and not hadDebuff then Engine.DebuffAlert() end
        end
        local slot = ns.Planner.SlotDef(1)
        local r = slot and slot.highestSingle
        local raw, secret = ns.Auras.Range(r and r.id, unit)
        state.buffInRange = (not secret) and raw or nil
    else
        state.topDebuff, state.abolishing = nil, nil
    end
    local plan = ns.Planner.Plan(unit, state)
    local sig = state.exists and planSig(plan) or "-"
    local changed = sig ~= state.planSig
    state.planSig = sig
    if redraw then
        Engine.ForUnitCells(unit, function(cell)
            ns.Board.RefreshCell(cell)
            ns.Board.RefreshTooltip(cell)
        end)
    end
    return changed
end

function Engine.Replan(unit)
    local state = ns.Planner.states[unit]
    if state then
        ns.Planner.Plan(unit, state)
        local sig = state.exists and planSig(state.plan) or "-"
        local changed = sig ~= state.planSig
        state.planSig = sig
        return changed
    end
    return false
end

local combatFlushQueued = false
local function runCombatFlush()
    combatFlushQueued = false
    Engine.Flush()
end

local function scheduleFlush()
    if Kit.InCombat() and C_Timer and type(C_Timer.After) == "function" then
        if combatFlushQueued then return end
        combatFlushQueued = true
        C_Timer.After(0.08, runCombatFlush)
        return
    end
    Kit.Defer("BayzUI-BuffDispel.flush", Engine.Flush)
end

function Engine.Mark(unit)
    if not Engine.watched[unit] then return end
    Engine.dirty[unit] = true
    scheduleFlush()
end

function Engine.MarkAll()
    local states = ns.Planner and ns.Planner.states
    for unit in pairs(Engine.watched) do
        local st = states and states[unit]
        if not (st and st.exists == false and (unit:find("^raid%d") or unit:find("^raidpet%d"))
            and Kit.Bool(ns.Ask(UnitExists, unit)) ~= true) then
            Engine.dirty[unit] = true
        end
    end
    scheduleFlush()
end

local function boardUnitsNow()
    local list = {}
    for unit in pairs(Engine.watched) do
        local s = ns.Planner.states[unit]
        if s and s.exists then list[#list + 1] = unit end
    end
    return list
end

function Engine.Flush()
    if not Engine.started then return end
    local changed = {}
    -- a full rebuild is waiting: it draws every cell itself
    local redraw = Kit.InCombat() or not ns.Cells.pendingAll
    local units = {}
    for unit in pairs(Engine.dirty) do units[#units + 1] = unit end
    Engine.dirty = {}
    for _, unit in ipairs(units) do
        if Engine.Rescan(unit, redraw) then changed[unit] = true end
    end

    if not Kit.InCombat() and ns.Planner.UpdateGroupBuffs(boardUnitsNow()) then
        for unit in pairs(Engine.watched) do
            local s = ns.Planner.states[unit]
            if s and s.exists and Engine.Replan(unit) then changed[unit] = true end
        end
    end

    if not Kit.InCombat() then
        if next(changed) then ns.Cells.Dirty(changed) end
        ns.Board.UpdateLabels()
    end
end

function Engine.RescanAll()
    for unit in pairs(Engine.watched) do Engine.Rescan(unit, false) end
    if not Kit.InCombat() and ns.Planner.UpdateGroupBuffs(boardUnitsNow()) then
        for unit in pairs(Engine.watched) do Engine.Replan(unit) end
    end
end

local lastAlert = 0
function Engine.ResolveSoundKitID(soundKey)
    local key = soundKey or ns.Setting("alertSound") or "RAID_WARNING"
    local sk = _G.SOUNDKIT
    for _, item in ipairs(ns.ALERT_SOUNDS or {}) do
        if item.key == key then
            return (type(sk) == "table" and sk[item.kit]) or item.fallback
        end
    end
    return (type(sk) == "table" and sk.RAID_WARNING) or 8959
end

function Engine.DebuffAlert()
    if ns.Setting("soundAlert") == false or Kit.InCombat() then return end
    local now = ns.Now()
    if now - lastAlert < 3 then return end
    lastAlert = now
    local kit = Engine.ResolveSoundKitID()
    local function play()
        if type(PlaySound) == "function" then pcall(PlaySound, kit, "Master") end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, play) else play() end
end

local SOUND_IDS_MAX, SOUND_HANDLES_MAX = 300, 1500
local SOUND_MIN_GAP = 1.5
local lastSoundUpdateAt = -10

function Engine.LearnSoundDebuff(d)
    local id = d and d.spellId
    local db = ns.DB()
    if not (id and db) then return end
    db.soundDebuffs = type(db.soundDebuffs) == "table" and db.soundDebuffs or {}
    local list = db.soundDebuffs
    if list[id] then return end
    local n = 0
    for _ in pairs(list) do n = n + 1 end
    if n >= SOUND_IDS_MAX then return end
    list[id] = d.dispelType
    Engine.soundsDirty = true
end

local function auraSoundUnits(db)
    if Kit.Bool(ns.Ask(IsInRaid)) == true then
        local out = {}
        local groups = type(db and db.raidGroups) == "table" and db.raidGroups or nil
        local getRoster = _G.GetRaidRosterInfo
        for i = 1, 40 do
            local u = "raid" .. i
            local exists = Kit.Bool(ns.Ask(UnitExists, u))
            if exists ~= false then
                local allowed = true
                if groups and type(getRoster) == "function" then
                    local ok, _, _, subgroup = pcall(getRoster, i)
                    subgroup = ok and Kit.Num(subgroup) or nil
                    if subgroup and groups[subgroup] == false then allowed = false end
                end
                if allowed then out[#out + 1] = u end
            end
        end
        if #out == 0 then
            local n = Kit.Num(ns.Ask(_G.GetNumGroupMembers)) or 0
            n = math.min(40, math.max(0, n))
            for i = 1, n do out[#out + 1] = "raid" .. i end
        end
        if #out > 0 then return out end
    end
    return { "player", "party1", "party2", "party3", "party4" }
end
Engine.AuraSoundUnits = auraSoundUnits

Engine.soundHandles = {}
function Engine.UpdateAuraSounds(force)
    local ua = _G.C_UnitAuras
    local add = type(ua) == "table" and ua.AddAuraSound
    local remove = type(ua) == "table" and ua.RemoveAuraSound
    local trigger = Enum and Enum.UnitAuraSoundTrigger and Enum.UnitAuraSoundTrigger.Added
    local want = ns.Setting("combatSoundAlert") == true and ns.Setting("soundAlert") ~= false
    if Engine.auraSoundBroken or not (add and remove and trigger) then return end
    if Kit.InCombat() or ns.Auras.Restricted() then return end
    local now = ns.Now()
    if not force and now > 0 and (now - lastSoundUpdateAt) < SOUND_MIN_GAP then
        if not Engine.soundRetryQueued and C_Timer and C_Timer.After then
            Engine.soundRetryQueued = true
            C_Timer.After(SOUND_MIN_GAP, function()
                Engine.soundRetryQueued = false
                if Engine.soundsDirty then Engine.UpdateAuraSounds(true) end
            end)
        end
        return
    end
    lastSoundUpdateAt = now
    local db = ns.DB() or {}
    local types = ns.Book.model.dispelTypes or {}
    local soundKitID = Engine.ResolveSoundKitID()
    if Engine.registeredSoundKit ~= nil and Engine.registeredSoundKit ~= soundKitID then
        for key, handle in pairs(Engine.soundHandles) do
            if handle ~= true then pcall(remove, handle) end
            Engine.soundHandles[key] = nil
        end
    end
    Engine.registeredSoundKit = soundKitID
    local units = auraSoundUnits(db)
    local keep = {}
    local count = 0
    if want then
        local capped = false
        for id, dtype in pairs(type(db.soundDebuffs) == "table" and db.soundDebuffs or {}) do
            if capped then break end
            if types[dtype] then
                for _, u in ipairs(units) do
                    count = count + 1
                    if count > SOUND_HANDLES_MAX then
                        capped = true
                        break
                    end
                    local key = u .. ":" .. tostring(id)
                    keep[key] = true
                    if not Engine.soundHandles[key] then
                        local ok, handle = pcall(add, trigger, {
                            unitToken = u, spellID = id, soundKitID = soundKitID,
                            outputChannel = "Master", throttleSeconds = 3,
                        })
                        if not ok then
                            Engine.auraSoundBroken = true
                            return
                        end
                        Engine.soundHandles[key] = handle or true
                    end
                end
            end
        end
    end

    for key, handle in pairs(Engine.soundHandles) do
        if not keep[key] then
            if handle ~= true then pcall(remove, handle) end
            Engine.soundHandles[key] = nil
        end
    end
    Engine.soundsDirty = false
end

-- Who is where, as one text; nil when a member can't be read (then everything is built again).
function Engine.RosterText()
    local own, raid, raidPets = Engine.BoardUnits()
    local parts = { raid[1] and "raid" or "group", tostring(ns.Cells.PetRoom()) }
    for _, list in ipairs({ own, raid, raidPets }) do
        for _, unit in ipairs(list) do
            if unit ~= "target" then
                local exists = Kit.Bool(ns.Ask(UnitExists, unit))
                local guid = exists and Kit.Str(ns.Ask(UnitGUID, unit)) or nil
                if exists == nil or (exists and not guid) then return nil end
                parts[#parts + 1] = guid or "-"
            end
        end
    end
    local info = _G.GetRaidRosterInfo
    if raid[1] and type(info) == "function" then
        for i = 1, #raid do
            local ok, _, _, subgroup = pcall(info, i)
            parts[#parts + 1] = tostring(ok and Kit.Num(subgroup) or nil)
        end
    end
    return table.concat(parts, ",")
end

local rosterText
local function rosterChanged(force)
    -- The game sends this event also when only a role, a zone or a connection changed: then the cells stay as they
    -- are and the members are read again.
    local text = Engine.RosterText()
    if force ~= true and text and text == rosterText then
        Engine.MarkAll()
        return
    end
    rosterText = text
    Engine.ForgetCells()
    Engine.UpdateWatched()
    for unit, s in pairs(ns.Planner.states) do
        if not Engine.watched[unit] then s.exists = false end
    end
    Engine.MarkAll()

    ns.Cells.Dirty()
    ns.Cells.ConfigureHeaders()
    ns.Board.Layout()
    Engine.soundsDirty = true
    if not Kit.InCombat() then Kit.Defer("BayzUI-BuffDispel.sounds", Engine.UpdateAuraSounds) end
end

function Engine.ModelChanged()
    ns.Sequence.ClearSpellCache()
    Engine.MarkAll()
    ns.Cells.Dirty()
    ns.Board.Layout()
    Engine.soundsDirty = true
end

function Engine.SpellsChanged()
    ns.Book.ForgetInfo()
    local changed = ns.Book.Rebuild()
    if changed then Engine.ModelChanged() end
    if ns.RefreshSettingsTexts then ns:RefreshSettingsTexts() end
end

function ns:OnSpellModelChanged()

end

local handlers = {}

handlers.ADDON_LOADED = function(name)
    if name == ADDON_NAME then ns:InitializeDatabase() end
end

handlers.PLAYER_LOGIN = function()
    Engine.Start()
end

handlers.PLAYER_ENTERING_WORLD = function()
    if not Engine.started then return end
    ns.Auras.ForgetRestriction()
    rosterChanged(true)
end

local function rosterEvent() rosterChanged() end

handlers.GROUP_ROSTER_UPDATE = function()
    Kit.Defer("BayzUI-BuffDispel.roster", rosterEvent)
end

handlers.UNIT_PET = function(unit)
    unit = Kit.Str(unit)
    if unit == "player" then

        Kit.Defer("BayzUI-BuffDispel.spells", Engine.SpellsChanged)
    end
    Kit.Defer("BayzUI-BuffDispel.roster", rosterEvent)
end

handlers.PLAYER_TARGET_CHANGED = function()
    if ns.Sequence.Reset(true) then Engine.Mark("target") end
    Engine.Mark("target")
end

local function spellsEvent()
    Kit.Defer("BayzUI-BuffDispel.spells", Engine.SpellsChanged)
end
handlers.SPELLS_CHANGED = spellsEvent
handlers.LEARNED_SPELL_IN_TAB = spellsEvent
handlers.LEARNED_SPELL_IN_SKILL_LINE = spellsEvent
handlers.TRAIT_CONFIG_UPDATED = spellsEvent
handlers.PLAYER_LEVEL_UP = function(level)
    if ns.TrainerSpells then ns.TrainerSpells.levelOverride = Kit.Num(level) end
    spellsEvent()
end

handlers.PLAYER_REGEN_DISABLED = function()
    Engine.combatStarting = true
    ns.Planner.shiftPending, ns.Planner.shiftSnapshot = nil, nil

    ns.Board.BeforeCombat()
    ns.Sequence.RestartIdle()
    if not Kit.InCombat() then
        if next(Engine.dirty) ~= nil then Engine.Flush() end
        Kit.CancelAfterCombat("BayzUI-BuffDispel.apply")
        if ns.Cells.pendingAll or next(ns.Cells.pendingUnits) ~= nil then
            ns.Cells.ApplyPending()
        end
    end
    Engine.combatStarting = false
    ns.Auras.ForgetRestriction()
    Engine.MarkAll()
end

handlers.READY_CHECK = function()
    Engine.readyCheckUntil = ns.Now() + 40
    if not Kit.InCombat() then
        Engine.MarkAll()
    end
end

handlers.READY_CHECK_FINISHED = function()
    Engine.readyCheckUntil = nil
    if not Kit.InCombat() then
        Engine.MarkAll()
    end
end

handlers.UPDATE_SHAPESHIFT_FORM = function()
    if not Kit.InCombat() and ns.Planner.OnShapeshiftChanged() then
        Engine.Mark("player")
    end
end

handlers.UNIT_INVENTORY_CHANGED = function(unit)
    if Kit.Str(unit) == "player" and not Kit.InCombat() then
        Engine.Mark("player")
    end
end

handlers.PLAYER_REGEN_ENABLED = function()
    if ns.Board and ns.Board.AfterCombat then ns.Board.AfterCombat() end
    ns.Board.Wake()
    ns.Sequence.Reset(false)
    ns.Auras.ForgetRestriction()
    Engine.MarkAll()
    ns.Cells.Dirty()
    ns.Board.Layout()
    if Engine.soundsDirty then Kit.Defer("BayzUI-BuffDispel.sounds", Engine.UpdateAuraSounds) end
    if ns.Auras and ns.Auras.UpdateSleepingBagBanner then pcall(ns.Auras.UpdateSleepingBagBanner) end
end

handlers.PLAYER_DEAD = function()
    ns.Sequence.Reset(false)
    Engine.MarkAll()
end

local cdCombatQueued = false
local function deferCooldowns()
    cdCombatQueued = false
    ns.Board.refreshAllCellCooldowns(true)
end

handlers.SPELL_UPDATE_COOLDOWN = function()
    local board = ns.Board and ns.Board.frame
    if not (board and board:IsShown()) then return end
    if Kit.InCombat() and C_Timer and type(C_Timer.After) == "function" then
        if cdCombatQueued then return end
        cdCombatQueued = true
        C_Timer.After(0.08, deferCooldowns)
        return
    end
    Kit.Defer("BayzUI-BuffDispel.cooldowns", deferCooldowns)
end

handlers.BAG_UPDATE_DELAYED = function()
    Kit.Defer("BayzUI-BuffDispel.bags", function()
        ns.Board.UpdateLabels()
        if ns.Auras and ns.Auras.UpdateSleepingBagBanner then pcall(ns.Auras.UpdateSleepingBagBanner) end
        if not Kit.InCombat() and ns.Planner.UpdateGroupBuffs(boardUnitsNow()) then
            local changed = {}
            for unit in pairs(Engine.watched) do
                if Engine.Replan(unit) then changed[unit] = true end
            end
            if next(changed) then ns.Cells.Dirty(changed) end
        end
    end)
end

handlers.UPDATE_BINDINGS = function()
    ns.Cells.Dirty()
end

local function restrictionEdge()
    ns.Auras.ForgetRestriction()
    Engine.MarkAll()
end
handlers.ADDON_RESTRICTION_STATE_CHANGED = restrictionEdge
handlers.ENCOUNTER_START = restrictionEdge
handlers.ENCOUNTER_END = restrictionEdge

local TARGET_ERRORS = { "SPELL_FAILED_BAD_TARGETS", "SPELL_FAILED_TARGET_NOT_PLAYER",
                        "SPELL_FAILED_TARGET_IS_PLAYER_CONTROLLED", "SPELL_FAILED_BAD_IMPLICIT_TARGETS" }
handlers.UI_ERROR_MESSAGE = function(_, message)
    if Kit.IsSecret(message) or type(message) ~= "string" then return end
    local low = _G.SPELL_FAILED_LOWLEVEL
    if type(low) == "string" and message == low then
        ns.Cells.OnLowLevelError()
        return
    end
    for _, key in ipairs(TARGET_ERRORS) do
        local text = _G[key]
        if type(text) == "string" and message == text then
            ns.Cells.OnTargetError()
            return
        end
    end
end

local function castEvent(_, event, unit, a, b, c)
    unit = Kit.Str(unit)
    if event == "UNIT_SPELLCAST_SENT" then
        if unit == "player" then ns.Sequence.OnSent(Kit.Str(b), Kit.Num(c)) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if unit == "player" and ns.Auras and ns.Auras.OnPlayerCastSucceeded then
            ns.Auras.OnPlayerCastSucceeded(Kit.Num(b))
        end
        if ns.Sequence.OnSucceeded(Kit.Num(b), Kit.Str(a)) then
            Kit.Defer("BayzUI-BuffDispel.seqRedraw", function()
                for _, cell in ipairs(ns.Cells.list) do
                    if cell.bzRedraw then
                        cell.bzRedraw = nil
                        ns.Board.RefreshCell(cell)
                        ns.Board.RefreshTooltip(cell)
                    end
                end
            end)
        end
    else
        ns.Sequence.OnEnded(Kit.Str(a), Kit.Num(b))
    end
end

for event, fn in pairs(handlers) do
    Kit.On(frame, event, function(_, _, ...) fn(...) end)
end

local ticker
local SLOW_BATCH = 16
local slowCursor = 1
local slowRead = {}

local function refreshBoardCell(cell)
    if ns.Board and ns.Board.RefreshCell then ns.Board.RefreshCell(cell) end
end

local function slowPass()
    local board = ns.Board.frame
    if not (Engine.started and board and board:IsVisible()) then return end
    local now = ns.Now()
    if ns.Auras and ns.Auras.CheckCombatOwnExpiry then
        local warned = ns.Auras.CheckCombatOwnExpiry(now)
        if warned and ns.Board and ns.Board.RefreshCell then
            Engine.ForUnitCells("player", refreshBoardCell)
        end
    end
    local list = ns.Cells.list
    local total = #list
    if total == 0 then return end
    for k in pairs(slowRead) do slowRead[k] = nil end
    local limit = (total > SLOW_BATCH) and SLOW_BATCH or total
    if slowCursor > total then slowCursor = 1 end
    local processed = 0
    local idx = slowCursor
    for _ = 1, total do
        local cell = list[idx]
        idx = (idx % total) + 1
        if cell and cell:IsVisible() then
            local unit = ns.Cells.Unit(cell)
            local state = unit and ns.Planner.states[unit]
            if state then
                local changed = slowRead[unit]
                if changed == nil then
                    if unit == "target" or (now - (state._slowReadAt or -10)) >= 1.5 then
                        local dead, connected, eligible = state.dead, state.connected, state.eligible
                        ns.Auras.ReadUnit(unit, state)
                        if unit == "target" then state.eligible = ns.Auras.TargetEligible() end
                        state._slowReadAt = now
                        changed = dead ~= state.dead or connected ~= state.connected or eligible ~= state.eligible
                        if changed then Engine.Mark(unit) end
                    else
                        changed = false
                    end
                    slowRead[unit] = changed
                end
                if not changed then ns.Board.RefreshRange(cell) end
            end
            processed = processed + 1
            if processed >= limit then break end
        end
    end
    slowCursor = idx
end

function Engine.Start()
    if Engine.started then return end
    ns:InitializeDatabase()
    local ok, err = pcall(function()
        ns.Book.Rebuild()
        Engine.UpdateWatched()
        Engine.started = true
        Engine.RescanAll()
        ns.Board.Build()
        ns.Cells.ApplyAll()
    end)
    if not ok then
        local h = geterrorhandler and geterrorhandler()
        if h then pcall(h, err) end
    end
    Engine.started = true
    for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
                             "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED" }) do
        Kit.OnUnit(CAST_OWNER, event, { "player", "pet" }, castEvent)
    end
    if C_Timer and C_Timer.NewTicker and not ticker then
        ticker = C_Timer.NewTicker(0.5, slowPass)
    end
    if ns.InitUI then ns:InitUI() end
    Kit.Dev.Register("BayzUI-BuffDispel", {
        api = 1,
        BoardCells = function() return ns.Board.DevRows() end,
        Windows = function()
            return { "BayzUIBuffDispelBoard", "BayzUIBuffDispelSettings", "BayzUIBuffDispelSpellsByLevel",
                     "BayzUIBuffDispelDonate", "BayzUIBuffDispelSpellbookPanel", "BayzUIBuffDispelNeverCleanse" }
        end,
        Slash = function() return { "BAYZUIBUFFDISPEL", "BAYZUITALENTBUILD" } end,
        Model = function()
            local m = ns.Book.model
            local buffs = {}
            for _, d in ipairs(m.buffs) do
                buffs[#buffs + 1] = { key = d.key, learned = d.isLearned, top = d.highestSingle and d.highestSingle.id,
                    group = d.highestGroup and d.highestGroup.id }
            end
            return { class = m.class, level = m.level, buffs = buffs,
                dispel1 = m.primary and m.primary.key, dispel2 = m.secondary and m.secondary.key,
                reagentEconomy = ns.Book.reagentEconomy, groupBuffs = ns.Planner.groupSig, gen = ns.Cells.gen }
        end,
    })
    Kit.Defer("BayzUI-BuffDispel.sounds", Engine.UpdateAuraSounds)
end

if Kit.Bool(ns.Ask(IsLoggedIn)) then
    Kit.Defer("BayzUI-BuffDispel.start", Engine.Start)
end
