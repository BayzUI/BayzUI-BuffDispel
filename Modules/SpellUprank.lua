local ADDON_NAME, ns = ...
local type, pairs, ipairs, tonumber, pcall, next = type, pairs, ipairs, tonumber, pcall, next
local Kit = ns.Kit

local Uprank = {}
ns.ActionBarRankUpdater = Uprank

local ACTION_SLOT_COUNT = 180
local queued = {}
local OWNER = {}

function Uprank.isEnabled()
    return ns.Setting("spellUprank") ~= false
end

function Uprank.spellName(spellID)
    local name = ns.Ask(ns.Api("C_Spell", "GetSpellName"), spellID)
    if type(name) == "string" then return name end
    return ns.Ask(_G.GetSpellInfo, spellID)
end

function Uprank.rankNumber(spellID)
    local sub = ns.Ask(ns.Api("C_Spell", "GetSpellSubtext", "GetSpellSubtext"), spellID)
    return type(sub) == "string" and tonumber(sub:match("(%d+)")) or nil
end

function Uprank.isKnown(spellID)
    if Kit.Bool(ns.Ask(_G.IsPlayerSpell, spellID)) then return true end
    if Kit.Bool(ns.Ask(ns.Api("C_SpellBook", "IsSpellKnown"), spellID)) then return true end
    return Kit.Bool(ns.Ask(_G.IsSpellKnown, spellID)) == true
end

function Uprank.slots()
    local list = {}
    for slot = 1, ACTION_SLOT_COUNT do list[#list + 1] = slot end
    local pad = _G.C_GamepadUI
    if type(pad) == "table" and type(pad.GetFirstGamepadActionStorageSlotIndex) == "function" then
        local first = Kit.Num(ns.Ask(pad.GetFirstGamepadActionStorageSlotIndex))
        local valid = pad.IsValidGamepadActionStorageSlotIndex
        if first and first > ACTION_SLOT_COUNT then
            for slot = first, first + 119 do
                if type(valid) == "function" and Kit.Bool(ns.Ask(valid, slot)) == false then break end
                list[#list + 1] = slot
            end
        end
    end
    return list
end

-- Only the rank that was the top one until now is replaced. Ranks below it were put on
-- the bars on purpose (a cheap heal, for example) and stay. `lowest` reaches further down
-- when several ranks were learned at once.
function Uprank.findLowerRankSlots(newID, lowest)
    local name = Uprank.spellName(newID)
    local newRank = Uprank.rankNumber(newID)
    if not name or not newRank then return {} end
    lowest = lowest or newRank - 1
    local found = {}
    for _, slot in ipairs(Uprank.slots()) do
        local ok, kind, id = pcall(GetActionInfo, slot)
        kind, id = ok and Kit.Str(kind) or nil, ok and Kit.Num(id) or nil
        if kind == "spell" and id and id ~= newID and Uprank.spellName(id) == name then
            local oldRank = Uprank.rankNumber(id)
            if oldRank and oldRank < newRank and oldRank >= lowest then found[#found + 1] = slot end
        end
    end
    return found, name, newRank
end

function Uprank.canEditBars()
    if Kit.InCombat() then return false end
    local ok, kind = pcall(GetCursorInfo)
    return not (ok and kind)
end

local function cursorMatchesSpell(newID)
    if type(_G.GetCursorInfo) ~= "function" then return false, nil end
    local okCur, curKind, curA, curB, curD = pcall(_G.GetCursorInfo)
    if not okCur then return false, nil end
    curKind = Kit.Str(curKind)
    if curKind ~= "spell" then return false, curKind end
    local curSpellID = Kit.Num(curD)
    if curSpellID ~= nil then
        return curSpellID == newID, curKind
    end
    local curSlot = Kit.Num(curA)
    if curSlot == newID then return true, curKind end
    if curSlot and type(curB) == "string" then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local si = ns.Ask(ns.Api("C_SpellBook", "GetSpellBookItemInfo"), curSlot, bank)
        if type(si) == "table" and Kit.Num(si.spellID) == newID then
            return true, curKind
        end
    end
    return false, curKind
end

function Uprank.applySpell(newID, lowest)
    if not Uprank.isKnown(newID) or not Uprank.canEditBars() then return 0 end
    local found, name, newRank = Uprank.findLowerRankSlots(newID, lowest)
    if #found == 0 then return 0 end
    local pickup = ns.Api("C_Spell", "PickupSpell", "PickupSpell")
    if type(pickup) ~= "function" then return 0 end
    local replaced = 0
    for _, slot in ipairs(found) do
        if Kit.InCombat() then break end
        pcall(ClearCursor)
        local okPick = pcall(pickup, newID)
        local matched, curKind = cursorMatchesSpell(newID)
        if okPick and matched then
            pcall(PlaceAction, slot)
            replaced = replaced + 1
            pcall(ClearCursor)
        elseif curKind ~= nil then
            pcall(ClearCursor)
        end
    end
    if replaced > 0 then
        ns.Print(string.format(ns:L("MSG_UPRANK"), name, replaced, newRank))
    end
    return replaced
end

function Uprank.flushQueue()
    if not Uprank.isEnabled() then
        queued = {}
        return
    end
    if not Uprank.canEditBars() then return end
    local pending = queued
    queued = {}
    local families = {}
    for spellID in pairs(pending) do
        local name, rank = Uprank.spellName(spellID), Uprank.rankNumber(spellID)
        if name and rank and Uprank.isKnown(spellID) then
            local family = families[name]
            if not family then
                families[name] = { top = spellID, topRank = rank, lowest = rank - 1 }
            else
                if rank > family.topRank then family.top, family.topRank = spellID, rank end
                if rank - 1 < family.lowest then family.lowest = rank - 1 end
            end
        end
    end
    for _, family in pairs(families) do Kit.SafeCall(Uprank.applySpell, family.top, family.lowest) end
end

function Uprank.onSpellLearned(spellID)
    spellID = Kit.Num(spellID)
    if not Uprank.isEnabled() or not spellID then return end
    queued[spellID] = true

    if C_Timer and C_Timer.After then C_Timer.After(0.5, Uprank.flushQueue) else Uprank.flushQueue() end
end

for _, event in ipairs({ "LEARNED_SPELL_IN_TAB", "LEARNED_SPELL_IN_SKILL_LINE" }) do
    Kit.On(OWNER, event, function(_, _, spellID) Uprank.onSpellLearned(spellID) end)
end
for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED" }) do
    Kit.On(OWNER, event, function()
        if next(queued) then Uprank.flushQueue() end
    end)
end
