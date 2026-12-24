local ADDON_NAME, ns = ...
local type, pairs, ipairs, tostring, tonumber, pcall, select = type, pairs, ipairs, tostring, tonumber, pcall, select
local Kit = ns.Kit

local Auras = {}
ns.Auras = Auras

local restrictedAt
function Auras.Restricted()
    local now = ns.Now()
    if restrictedAt == now then return true end
    local secrets = _G.C_Secrets
    local fn = type(secrets) == "table" and secrets.ShouldAurasBeSecret
    local restricted
    if type(fn) == "function" then
        local ok, r = pcall(fn)
        if not ok or Kit.IsSecret(r) then
            restricted = true
        else
            restricted = r and true or false
        end
    else
        restricted = Kit.InCombat()
    end
    if restricted then restrictedAt = now end
    return restricted
end

function Auras.ForgetRestriction()
    restrictedAt = nil
end

local function indexSecret(unit, i, filter)
    local secrets = _G.C_Secrets
    local fn = type(secrets) == "table" and secrets.ShouldUnitAuraIndexBeSecret
    if type(fn) ~= "function" then return false end
    local ok, r = pcall(fn, unit, i, filter)
    if not ok or Kit.IsSecret(r) then return true end
    return r and true or false
end

local function auraByIndex(unit, i, filter)
    local fn = ns.Api("C_UnitAuras", "GetAuraDataByIndex")
    if not fn then return nil end
    local ok, aura = pcall(fn, unit, i, filter)
    if not ok or aura == nil or Kit.IsSecret(aura) or type(aura) ~= "table" then return nil end
    return aura
end

local function bool(fn, ...) return Kit.Bool(ns.Ask(fn, ...)) end

function Auras.DisplayName(unit)
    local ok, name, second = pcall(UnitName, unit)
    if not ok then return nil end
    name, second = Kit.Str(name), Kit.Str(second)
    if not name or name == "" then return nil end
    if second and second ~= "" then
        local realm = Kit.Str(ns.Ask(GetRealmName))
        local normalized = Kit.Str(ns.Ask(GetNormalizedRealmName))
        if second ~= realm and second ~= normalized then name = name .. " " .. second end
    end
    return name
end

function Auras.IsPlayerOrSummon(unit)
    if bool(UnitIsPlayer, unit) then return true end
    return bool(UnitPlayerControlled, unit) == true
end

function Auras.UnitConnected(unit)
    if bool(UnitIsPlayer, unit) == false then return true end
    local c = bool(UnitIsConnected, unit)
    if c == nil then return true end
    return c
end

function Auras.TargetEligible()
    if bool(UnitExists, "target") ~= true then return false end
    if bool(UnitCanAttack, "player", "target") then return false end
    if bool(UnitIsFriend, "player", "target") == false then return false end
    if bool(UnitInParty, "target") or bool(UnitInRaid, "target") then return false end
    return true
end

function Auras.ReadUnit(unit, state)
    state.unit = unit
    local exists = bool(UnitExists, unit)
    if exists == nil then exists = state.exists or false end
    state.exists = exists
    if not exists then
        state.name, state.guid = nil, nil
        return state
    end
    local guid = Kit.Str(ns.Ask(UnitGUID, unit))
    if guid then
        if state.guid and state.guid ~= guid then state.changed = true end
        state.guid = guid
    end
    state.name = Auras.DisplayName(unit) or state.name or unit
    local level = Kit.Num(ns.Ask(UnitLevel, unit))
    if level then state.level = level end
    local ok, classLocale, classFile = pcall(UnitClass, unit)
    if ok then
        state.classLocale = Kit.Str(classLocale) or state.classLocale
        state.classFile = Kit.Str(classFile) or state.classFile
    end
    state.isPlayer = bool(UnitIsPlayer, unit) == true

    state.powerType = (not state.isPlayer) and Kit.Num(ns.Ask(UnitPowerType, unit)) or nil
    state.isSelf = (unit == "player") or bool(UnitIsUnit, unit, "player") == true
    state.connected = Auras.UnitConnected(unit)
    local dead = bool(UnitIsDeadOrGhost, unit)
    if dead ~= nil then state.dead = dead end
    local ghost = bool(UnitIsGhost, unit)
    if ghost ~= nil then state.ghost = ghost end
    local incRes = bool(_G.UnitHasIncomingResurrection, unit)
    if incRes ~= nil then state.incomingRes = incRes end
    local role = Kit.Str(ns.Ask(_G.UnitGroupRolesAssigned, unit))
    local mainTank = bool(_G.GetPartyAssignment, "MAINTANK", unit) == true
    state.groupRole = role
    state.isAssignedTank = (role == "TANK") or mainTank

    state.charmed = (not state.isSelf) and bool(UnitCanAttack, "player", unit) == true or false

    state.pvpRisk = Auras.IsPvPRisk(unit)
    return state
end

function Auras.IsPvPRisk(unit)
    if ns.Setting("pvpContagionGuard") == false then return false end
    if not unit or unit == "player" or bool(UnitIsUnit, unit, "player") == true then return false end
    local selfPvP = bool(UnitIsPVP, "player") == true or bool(IsPVPTimerRunning) == true
    if selfPvP then return false end
    return bool(UnitIsPVP, unit) == true or bool(UnitIsPVPFreeForAll, unit) == true
end

Auras.ownEst = Auras.ownEst or {}

function Auras.SnapshotPlayerBuffs(defs, out)
    local now = ns.Now()
    local est = Auras.ownEst
    for _, def in ipairs(defs or {}) do
        if out.present[def.key] == true then
            local left = out.minLeft[def.key]
            if type(left) == "number" and left > 0 and left < math.huge then
                est[def.key] = { expires = now + left, duration = def.duration or left, alerted = left <= 10 }
            else
                est[def.key] = nil
            end
        else
            est[def.key] = nil
        end
    end
end

function Auras.OnPlayerCastSucceeded(spellID)
    if not spellID then return false end
    local defs = ns.Book and ns.Book.LearnedBuffs and ns.Book.LearnedBuffs() or nil
    if not defs then return false end
    local now = ns.Now()
    for _, def in ipairs(defs) do
        local hit = (def.ids and def.ids[spellID])
            or (def.groupSpellIDs and def.groupSpellIDs[spellID])
            or (def.highestSingle and def.highestSingle.id == spellID)
            or (def.highestGroup and def.highestGroup.id == spellID)
        if hit then
            local dur = tonumber(def.duration)
            if not dur or dur <= 0 then
                dur = (def.groupSpellIDs and def.groupSpellIDs[spellID]) and 1800 or 600
            end
            Auras.ownEst[def.key] = { expires = now + dur, duration = dur, alerted = false }
            return true
        end
    end
    return false
end

function Auras.CheckCombatOwnExpiry(now)
    if ns.Setting("combatBuffEstimate") == false then return nil end
    if not (Auras.Restricted() or Kit.InCombat()) then return nil end
    now = now or ns.Now()
    local playerState = ns.Planner and ns.Planner.states and ns.Planner.states.player
    local warned
    for key, rec in pairs(Auras.ownEst) do
        local rem = rec.expires - now
        if rem <= 0 then
            if playerState then
                playerState.expiring[key] = true
                playerState.minLeft[key] = 0
            end
            Auras.ownEst[key] = nil
        elseif rem <= 10 then
            if playerState then
                playerState.expiring[key] = true
                playerState.minLeft[key] = rem
            end
            if not rec.alerted then
                rec.alerted = true
                local def = ns.Book and ns.Book.Buff and ns.Book.Buff(key)
                local label = (def and (def.displayName or def.name or def.key)) or key
                warned = warned or {}
                warned[#warned + 1] = { key = key, name = label, rem = rem }
                if _G.UIErrorsFrame and type(_G.UIErrorsFrame.AddMessage) == "function" then
                    local fmt = ns.L and ns:L("MSG_BUFF_EXPIRING")
                    if not fmt or fmt == "MSG_BUFF_EXPIRING" then
                        local loc = ns.GetActiveLocaleCode and ns:GetActiveLocaleCode() or "enUS"
                        fmt = (loc == "koKR") and "%s 만료 임박 (%d초)" or "%s expiring soon (%ds)"
                    end
                    local msg = string.format(fmt, label, math.ceil(rem))
                    pcall(_G.UIErrorsFrame.AddMessage, _G.UIErrorsFrame, msg, 1.0, 0.78, 0.20)
                end
            end
        end
    end
    return warned
end

local scratch = {}

local function wipeTable(t) for k in pairs(t) do t[k] = nil end return t end

local function isMineAura(unit, aura, playerGUID)
    local src = aura.sourceUnit
    if not Kit.IsSecret(src) and type(src) == "string" then
        if src == "player" or src == "pet" then return true end
        if src ~= "" then return false end
    end
    local instID = Kit.Num(aura.auraInstanceID)
    if instID then
        local getCaster = ns.Api("C_UnitAuras", "GetAuraCasterGUID")
        if getCaster and playerGUID then
            local cg = Kit.Str(ns.Ask(getCaster, unit, instID))
            if cg and cg ~= "" then return cg == playerGUID end
        end
        local isFiltered = ns.Api("C_UnitAuras", "IsAuraFilteredOutByInstanceID")
        if isFiltered then
            local filtered = bool(isFiltered, unit, instID, "HELPFUL|PLAYER")
            if filtered ~= nil then return not filtered end
        end
    end
    return false
end

local function readMainHandImbue()
    if type(_G.GetWeaponEnchantInfo) ~= "function" then return false, nil end
    local ok, hasMH, mhExp = pcall(_G.GetWeaponEnchantInfo)
    if not ok or Kit.IsSecret(hasMH) then return false, nil end
    if Kit.Bool(hasMH) == true then
        local ms = Kit.Num(mhExp)
        return true, (ms and ms > 0) and (ms / 1000) or math.huge
    end
    return false, nil
end

function Auras.ReadBuffs(unit, defs, out)
    out.present = wipeTable(out.present or {})
    out.expiring = wipeTable(out.expiring or {})
    out.minLeft = wipeTable(out.minLeft or {})
    out.bestRankLvl = wipeTable(out.bestRankLvl or {})
    out.mineMain = nil
    out.otherMain = wipeTable(out.otherMain or {})
    out.mineTactical = false
    out.hasTankAura = false
    out.wellFed = false
    out.hasFlask = false
    if Auras.Restricted() then return false end
    local seen = wipeTable(scratch)
    local complete = true
    local playerGUID = Kit.Str(ns.Ask(UnitGUID, "player"))
    local tankSet = ns.TANK_AURAS or {}
    local tacticalSet = ns.TACTICAL_BLESSINGS or {}
    local foodSet = ns.WELL_FED_AURAS or {}
    local flaskSet = ns.FLASK_AURAS or {}
    for i = 1, 40 do
        if indexSecret(unit, i, "HELPFUL") then complete = false break end
        local aura = auraByIndex(unit, i, "HELPFUL")
        if not aura then break end
        local id = Kit.Num(aura.spellId)
        if not id then complete = false break end
        local mine = isMineAura(unit, aura, playerGUID)
        local expires = Kit.Num(aura.expirationTime)
        local charges = Kit.Num(aura.applications) or 0
        local icon = ns.Plain(aura.icon)
        if tankSet[id] then out.hasTankAura = true end
        if mine and tacticalSet[id] then out.mineTactical = true end
        if foodSet[id] or icon == 136000 then out.wellFed = true end
        if flaskSet[id] then out.hasFlask = true end
        local prev = seen[id]
        if not prev then
            seen[id] = { mine = mine, expires = expires, charges = charges }
        else
            prev.mine = prev.mine or mine
            if charges > (prev.charges or 0) then prev.charges = charges end

            if not expires or expires == 0 or (prev.expires and expires > prev.expires) then prev.expires = expires end
        end
    end
    if not complete then return false end
    out.isTank = out.isAssignedTank or out.hasTankAura or false
    local now = ns.Now()
    local minutes = tonumber(ns.Setting("expiringMinutes")) or 0
    local readyExpand = (ns.Setting("readyCheckExpand") ~= false)
        and ns.Engine and type(ns.Engine.readyCheckUntil) == "number" and now < ns.Engine.readyCheckUntil
    local mhActive, mhLeft
    for _, def in ipairs(defs) do
        local found, mine, best, lowCharges = false, false, nil, false
        if def.isWeaponImbue then
            if unit == "player" then
                if mhActive == nil then mhActive, mhLeft = readMainHandImbue() end
                if mhActive then
                    found, mine, best = true, true, mhLeft or math.huge
                end
            end
        else
            local bestRankLvl
            local rankMap = def.rankLvlById
            for id in pairs(def.ids) do
                local s = seen[id]
                if s then
                    found = true
                    mine = mine or s.mine
                    local left = (s.expires and s.expires > 0) and (s.expires - now) or math.huge
                    if not best or left > best then best = left end
                    if rankMap and rankMap[id] and (not bestRankLvl or rankMap[id] > bestRankLvl) then
                        bestRankLvl = rankMap[id]
                    end
                    if def.minCharges and (s.charges or 0) > 0 and s.charges <= def.minCharges then
                        lowCharges = true
                    end
                end
            end
            if bestRankLvl then out.bestRankLvl[def.key] = bestRankLvl end
        end
        if def.isMainBlessing then

            local coveredByOurs = (found and mine) or out.mineTactical
            out.present[def.key] = coveredByOurs
            out.otherMain[def.key] = found and not mine
            if found and mine then out.mineMain = def.key end
        else
            out.present[def.key] = found
        end
        if found and best then
            out.minLeft[def.key] = best
            if lowCharges then
                out.expiring[def.key] = true
            elseif (minutes > 0 or readyExpand) and best ~= math.huge then
                local limit = minutes * 60
                if def.duration then limit = math.min(limit, def.duration * 0.3) end
                if readyExpand and def.duration then
                    limit = math.max(limit, math.min(300, def.duration * 0.5))
                end
                if limit > 0 then out.expiring[def.key] = best < limit end
            end
        end
    end
    if unit == "player" then Auras.SnapshotPlayerBuffs(defs, out) end
    return true
end

local SLEEPING_BAG_ITEM = 211527
local SLEEPING_BAG_BUFF = 429959
local SLEEPING_BAG_RESTING = 429960
local SLEEPING_BAG_MAX_STACKS = 3
ns.SLEEPING_BAG_ITEM_ID = SLEEPING_BAG_ITEM

local function bagOnlyItemCount(itemID)
    local fn = ns.Api("C_Item", "GetItemCount", "GetItemCount")
    if not fn then return 0 end
    local ok, cnt = pcall(fn, itemID, false, false, false, false)
    if not ok then ok, cnt = pcall(fn, itemID, false) end
    cnt = ok and Kit.Num(cnt) or 0
    return cnt or 0
end
Auras.BagItemCount = bagOnlyItemCount

local playerBuffIDs = {}
function Auras.PlayerBuffIDs()
    if Auras.Restricted() then return nil end
    wipeTable(playerBuffIDs)
    for i = 1, 40 do
        if indexSecret("player", i, "HELPFUL") then return nil end
        local aura = auraByIndex("player", i, "HELPFUL")
        if not aura then break end
        local id = Kit.Num(aura.spellId)
        if id then playerBuffIDs[id] = true end
    end
    return playerBuffIDs
end

function Auras.SleepingBagState()
    local maxXP = Kit.Num(ns.Ask(_G.UnitXPMax, "player"))
    local maxLevel = (maxXP ~= nil and maxXP == 0)
    local bagCount = bagOnlyItemCount(SLEEPING_BAG_ITEM)
    local inBag = bagCount > 0
    local active, resting, stacks, remaining = false, false, 0, nil
    if not Auras.Restricted() then
        local now = ns.Now()
        for i = 1, 40 do
            if indexSecret("player", i, "HELPFUL") then break end
            local aura = auraByIndex("player", i, "HELPFUL")
            if not aura then break end
            local id = Kit.Num(aura.spellId)
            if id == SLEEPING_BAG_BUFF then
                active = true
                local st = Kit.Num(aura.applications)
                stacks = (st and st > 0) and math.floor(st) or 1
                local exp = Kit.Num(aura.expirationTime)
                if exp and exp > 0 then remaining = math.max(0, exp - now) end
            elseif id == SLEEPING_BAG_RESTING then
                resting = true
            end
        end
    end
    local warnSec = math.max(300, (tonumber(ns.Setting("expiringMinutes")) or 3) * 60)
    local needsRefresh = inBag and (not maxLevel) and (not resting)
        and ((not active) or stacks < SLEEPING_BAG_MAX_STACKS or (remaining ~= nil and remaining <= warnSec))
    local state = {
        inBag = inBag, bagCount = bagCount, active = active, resting = resting,
        stacks = stacks, remaining = remaining, maxLevel = maxLevel, needsRefresh = needsRefresh,
    }
    Auras.sleepingBag = state
    return state
end

local sleepBtn
function Auras.UpdateSleepingBagBanner()
    if ns.Reminders then ns.Reminders.Queue() end
    local state = Auras.SleepingBagState()
    local wantShow = (ns.Setting("sleepingBagReminder") ~= false) and state.needsRefresh == true
    if not ns.Protectable() then
        Kit.AfterCombat("BayzUI-BuffDispel.sleepBag", Auras.UpdateSleepingBagBanner)
        return state
    end
    if not wantShow then
        if sleepBtn and sleepBtn:IsShown() then sleepBtn:Hide() end
        return state
    end
    if not sleepBtn then
        local parent = (ns.Board and ns.Board.frame) or UIParent
        local btn = CreateFrame("Button", "BayzUIBuffDispelSleepingBagBtn", parent, "SecureActionButtonTemplate,BackdropTemplate")
        btn:SetSize(148, 22)
        btn:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", 0, -4)
        btn:RegisterForClicks("LeftButtonUp")
        btn:SetAttribute("useOnKeyDown", false)
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("macrotext", "/use item:" .. tostring(SLEEPING_BAG_ITEM))
        local look = rawget(_G, "BayzUILook")
        if look and look.Panel then
            look.Panel(btn, "card")
        elseif btn.SetBackdrop then
            btn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            btn:SetBackdropColor(0.08, 0.12, 0.16, 0.92)
            btn:SetBackdropBorderColor(0.88, 0.68, 0.24, 0.95)
        end
        local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("CENTER", 0, 0)
        btn.txt = txt
        btn:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(ns:L("SLEEP_BAG_TITLE"), 1, 0.85, 0.25, 1, true)
                GameTooltip:AddLine(ns:L("SLEEP_BAG_TIP"), 0.85, 0.90, 0.95, true)
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        sleepBtn = btn
    end
    sleepBtn.txt:SetText(string.format(ns:L("SLEEP_BAG_BTN"), state.stacks or 0, SLEEPING_BAG_MAX_STACKS))
    sleepBtn:Show()
    return state
end

local neverCleanseCache, neverCleanseRef1, neverCleanseRef2
local neverCleanseGen, neverCleanseBuiltGen = 1, 0

function Auras.InvalidateNeverCleanse()
    neverCleanseGen = neverCleanseGen + 1
    neverCleanseCache = nil
end

function Auras.NeverCleanseGen()
    return neverCleanseGen
end

function Auras.NeverCleanseSet()
    local db = ns.DB()
    local t1 = db and db.neverCleanse or nil
    local t2 = db and db.neverCleanseSpells or nil
    if neverCleanseCache and neverCleanseBuiltGen == neverCleanseGen
        and neverCleanseRef1 == t1 and neverCleanseRef2 == t2 then
        return neverCleanseCache
    end
    local set = {}
    for id in pairs(ns.NEVER_CLEANSE_SPELLS or {}) do set[id] = true end
    if type(t1) == "table" then
        for id, on in pairs(t1) do
            local n = tonumber(id)
            if n and on then set[n] = true end
        end
    end
    if type(t2) == "table" then
        for id, on in pairs(t2) do
            local n = tonumber(id)
            if n and on then set[n] = true end
        end
    end
    neverCleanseCache = set
    neverCleanseRef1, neverCleanseRef2 = t1, t2
    neverCleanseBuiltGen = neverCleanseGen
    return set
end

local function refreshNeverCleanseDisplays()
    if ns.Engine and ns.Engine.MarkAll then ns.Engine.MarkAll() end
    if ns.Board and ns.Board.RefreshAuraDisplays then
        ns.Board.RefreshAuraDisplays()
    elseif ns.Board and ns.Board.RefreshAll then
        ns.Board.RefreshAll()
    end
end

function Auras.AddNeverCleanse(spellID)
    local id = Kit.Num(spellID)
    if not id or id <= 0 or math.floor(id) ~= id then return false end
    local db = ns.DB()
    if not db then return false end
    if type(db.neverCleanse) ~= "table" then db.neverCleanse = {} end
    db.neverCleanse[id] = true
    Auras.InvalidateNeverCleanse()
    refreshNeverCleanseDisplays()
    return true
end

function Auras.RemoveNeverCleanse(spellID)
    local id = Kit.Num(spellID)
    if not id then return false end
    local db = ns.DB()
    if not db then return false end
    local removed = false
    if type(db.neverCleanse) == "table" and db.neverCleanse[id] ~= nil then
        db.neverCleanse[id] = nil
        removed = true
    end
    if type(db.neverCleanseSpells) == "table" and db.neverCleanseSpells[id] ~= nil then
        db.neverCleanseSpells[id] = nil
        removed = true
    end
    if removed then
        Auras.InvalidateNeverCleanse()
        refreshNeverCleanseDisplays()
    end
    return removed
end

function Auras.ListNeverCleanse()
    local set = Auras.NeverCleanseSet()
    local builtin = ns.NEVER_CLEANSE_SPELLS or {}
    local list = {}
    for id in pairs(set) do
        local name, icon
        if ns.Book and ns.Book.Info then
            local n, _, ic = ns.Book.Info(id)
            name, icon = n, ic
        end
        if not name then
            name = ns.Ask(ns.Api("C_Spell", "GetSpellName", "GetSpellInfo"), id)
        end
        if not icon then
            icon = ns.Ask(ns.Api("C_Spell", "GetSpellTexture", "GetSpellTexture"), id) or 134400
        end
        list[#list + 1] = { id = id, name = name, icon = icon, builtin = builtin[id] == true }
    end
    table.sort(list, function(a, b)
        if a.builtin ~= b.builtin then return not a.builtin end
        return a.id < b.id
    end)
    return list
end

local function debuffSort(a, b)
    local types = ns.DEBUFF_TYPES
    local oa = (types and types[a.dispelType] and types[a.dispelType].order) or 9
    local ob = (types and types[b.dispelType] and types[b.dispelType].order) or 9
    return oa < ob
end

function Auras.ReadDebuffs(unit, types, out)
    out.debuffs = wipeTable(out.debuffs or {})
    out.topDebuff, out.abolishing, out.cureSpell = nil, nil, nil
    if Auras.Restricted() then return false end
    local never = Auras.NeverCleanseSet()
    local blockedTypes = {}
    local rawDebuffs = {}
    for i = 1, 40 do
        if indexSecret(unit, i, "HARMFUL") then return false end
        local aura = auraByIndex(unit, i, "HARMFUL")
        if not aura then break end
        local dtype = Kit.Str(aura.dispelName)
        local spellId = Kit.Num(aura.spellId)
        if spellId and never[spellId] then
            if dtype then blockedTypes[dtype] = true end
        else
            local entry = dtype and types[dtype]
            if entry then
                rawDebuffs[#rawDebuffs + 1] = {
                    name = Kit.Str(aura.name) or "?", icon = ns.Plain(aura.icon), count = Kit.Num(aura.applications) or 0,
                    dispelType = dtype, spellId = spellId, cure = entry,
                }
            end
        end
    end
    for _, d in ipairs(rawDebuffs) do
        local unsafe = false
        if d.cure and d.cure.cures then
            for t in pairs(d.cure.cures) do
                if blockedTypes[t] then unsafe = true break end
            end
        end
        if not unsafe then
            out.debuffs[#out.debuffs + 1] = d
        end
    end
    if #out.debuffs > 1 then
        table.sort(out.debuffs, debuffSort)
    end
    local helpful
    for _, d in ipairs(out.debuffs) do
        local cure = d.cure
        local abolishing = false
        if cure.abolishAuraID then
            helpful = helpful or {}
            if helpful[cure.abolishAuraID] == nil then
                local found = false
                for i = 1, 40 do
                    local aura = auraByIndex(unit, i, "HELPFUL")
                    if not aura then break end
                    if Kit.Num(aura.spellId) == cure.abolishAuraID then found = true break end
                end
                helpful[cure.abolishAuraID] = found
            end
            abolishing = helpful[cure.abolishAuraID]
        end
        if abolishing then
            out.abolishing = out.abolishing or d
        elseif not out.topDebuff then
            out.topDebuff = d
            out.cureSpell = cure
        end
    end
    return true
end

function Auras.Range(spellID, unit)
    if spellID then
        local fn = ns.Api("C_Spell", "IsSpellInRange")
        if fn then
            local ok, r = pcall(fn, spellID, unit)
            if ok then
                if Kit.IsSecret(r) then return r, true end
                if r ~= nil then return r and true or false, false end
            end
        end
    end
    if unit == "player" or unit == "pet" then return true, false end
    local ok, inRange, checked = pcall(UnitInRange or function() return nil end, unit)
    if ok then
        if Kit.IsSecret(inRange) then return inRange, true end
        if Kit.Bool(checked) == true and inRange ~= nil then return inRange and true or false, false end
    end
    local visible = ns.Ask(UnitIsVisible, unit)
    if visible == nil then return true, false end
    return visible and true or false, false
end
