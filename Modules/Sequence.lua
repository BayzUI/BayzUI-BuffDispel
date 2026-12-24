local ADDON_NAME, ns = ...
local type, pairs, ipairs, tostring, tonumber, pcall = type, pairs, ipairs, tostring, tonumber, pcall
local Kit = ns.Kit

local Sequence = {}
ns.Sequence = Sequence

local MAX_TEXT = 255

local TAG_LETTERS = "abcdefghijklmnopqrsuvwxyz"
local tagSerial = 0
local stepCache = {}
local CLICK_WINDOW = 0.5
local CAST_MAX = 10
local clickCell, clickTime

function Sequence.NextTag()
    tagSerial = tagSerial + 1
    local n, tag, base = tagSerial, "", #TAG_LETTERS
    repeat
        local digit = n % base
        tag = TAG_LETTERS:sub(digit + 1, digit + 1) .. tag
        n = math.floor(n / base)
    until n == 0
    return tag
end

function Sequence.ClearSpellCache()
    for k in pairs(stepCache) do stepCache[k] = nil end
end

local function readID(fn, id)
    local v = ns.Ask(fn, id)
    return type(v) == "number" and v or nil
end

function Sequence.CastMatchesStep(stepID, castID)
    if not stepID or not castID then return false end
    if stepID == castID then return true end
    local book = _G.C_SpellBook
    if type(book) ~= "table" then return false end
    return stepID == readID(book.FindSpellOverrideByID, castID) or stepID == readID(book.FindBaseSpellByID, castID)
end

local function stepSpellID(text)
    local cached = stepCache[text]
    if cached ~= nil then return cached or nil end
    local lower = string.lower(text)
    local found = false
    local getItem = ns.Api("C_Item", "GetItemInfo")
    local isItem = false
    if getItem then
        local ok, name = pcall(getItem, lower)
        isItem = ok and (Kit.IsSecret(name) or name ~= nil)
    end
    if not isItem then
        local id = ns.Ask(ns.Api("C_Spell", "GetSpellIDForSpellIdentifier"), lower)
        if type(id) == "number" then found = id end
    end
    stepCache[text] = found
    return found or nil
end

local function stepFor(choice)
    local rank = choice and choice.rank
    local want = rank and rank.id
    if not want then return nil end
    for _, text in ipairs({ choice.castText or false, rank.castText or false }) do

        if type(text) == "string" and text ~= "" and not text:find("[,;%[%]\r\n]") then
            local id = stepSpellID(text)
            if id and Sequence.CastMatchesStep(id, want) then return text, id end
        end
    end
    return nil
end

function Sequence.Drop(cell)
    cell.seq = nil
end

function Sequence.Prepare(cell, unit, name, order, isTarget)
    if not (unit and type(order) == "table" and order[1] and order[2]) then
        Sequence.Drop(cell)
        return nil
    end
    local reset = isTarget and "combat/target" or "combat"
    local parts = { unit, tostring(name), reset }
    for _, c in ipairs(order) do
        parts[#parts + 1] = tostring(c.castText) .. "#" .. tostring(c.rank and c.rank.id)
    end
    local input = table.concat(parts, "\031")
    local seq = cell.seq
    if seq and seq.input == input then
        for i, step in ipairs(seq.steps) do step.choice = order[i] or step.choice end
        return seq.body, seq
    end
    Sequence.Drop(cell)
    local steps, texts = {}, {}
    for _, c in ipairs(order) do
        local text, id = stepFor(c)
        if not text then break end
        steps[#steps + 1] = { choice = c, text = text, spellID = id }
        texts[#texts + 1] = text
    end
    if #steps < 2 then return nil end
    local tag = Sequence.NextTag()
    local key
    repeat
        key = "reset=" .. reset .. "/" .. tag .. " " .. table.concat(texts, ", ")

        if #("/castsequence [@raidpet40,help,nodead] " .. key) <= MAX_TEXT then break end
        steps[#steps] = nil
        texts[#texts] = nil
    until #steps < 2
    if #steps < 2 then return nil end

    local parse = _G.SecureCmdOptionParse
    if type(parse) == "function" then
        local ok, parsed = pcall(parse, "[@player] " .. key)
        if ok and not Kit.IsSecret(parsed) and type(parsed) == "string" and parsed ~= key then
            return nil
        end
    end
    seq = { input = input, key = key, body = " " .. key, steps = steps, ran = false, step = 1, isTarget = isTarget }
    cell.seq = seq
    return seq.body, seq
end

function Sequence.StepIndex(cell)
    local seq = cell and cell.seq
    if not seq then return nil end
    local index = 1
    if seq.ran then
        index = seq.step or 1
        local ask = _G.QueryCastSequence
        if type(ask) == "function" then
            local v = ns.Ask(ask, seq.key)
            if type(v) == "number" then index = v end
        end
    end
    if index < 1 or index > #seq.steps then index = 1 end
    return index
end

function Sequence.CurrentChoice(cell)
    local i = Sequence.StepIndex(cell)
    local step = i and cell.seq.steps[i]
    return step and step.choice or nil
end

function Sequence.NextText(cell)
    local i = Sequence.StepIndex(cell)
    if not i then return nil end
    local names = {}
    local steps = cell.seq.steps
    for later = i + 1, #steps do
        local c = steps[later].choice
        names[#names + 1] = (c and (c.display or c.castText)) or steps[later].text
    end
    if #names == 0 then return nil end
    return table.concat(names, ", ")
end

function Sequence.NoteClick(cell)
    clickCell, clickTime = cell, ns.Now()
    if cell and cell.seq then cell.seq.ran = true end
end

local function isClickedStep(cell, spellID)
    if not (cell and spellID and cell.seq) then return false end
    local i = Sequence.StepIndex(cell)
    local step = i and cell.seq.steps[i]
    return step ~= nil and Sequence.CastMatchesStep(step.spellID, spellID)
end

function Sequence.OnSent(castGUID, spellID)
    local cell = clickCell
    clickCell = nil
    if not castGUID or ns.Now() - (clickTime or 0) > CLICK_WINDOW then return end
    if isClickedStep(cell, spellID) then
        cell.seq.ownCast, cell.seq.ownCastAt = castGUID, ns.Now()
    end
end

function Sequence.OnEnded(castGUID, spellID)
    if isClickedStep(clickCell, spellID) then clickCell = nil end
    if not castGUID then return end
    for cell in ns.Cells.EachBuffCell() do
        if cell.seq and cell.seq.ownCast == castGUID then cell.seq.ownCast = nil end
    end
end

function Sequence.OnSucceeded(castID, castGUID)
    local canRestart = not Kit.InCombat()
    local any = false
    for cell in ns.Cells.EachBuffCell() do
        local seq = cell.seq
        if seq then
            local own = castGUID ~= nil and seq.ownCast == castGUID
            if own then seq.ownCast = nil end
            if seq.ran then
                any = true
                cell.bzRedraw = true
                local i = seq.step or 1
                local step = seq.steps[i]
                if castID and step and Sequence.CastMatchesStep(step.spellID, castID) then
                    if canRestart and not own then
                        Sequence.Drop(cell)
                        ns.Cells.Dirty()
                    elseif i >= #seq.steps then
                        seq.step, seq.ran = 1, false
                    else
                        seq.step = i + 1
                    end
                end
            end
        end
    end
    return any
end

function Sequence.RestartIdle()
    if Kit.InCombat() then return end
    local now = ns.Now()
    for cell in ns.Cells.EachBuffCell() do
        local seq = cell.seq
        if seq and seq.ran and Sequence.StepIndex(cell) == 1 then
            local onItsWay = seq.ownCast and (now - (seq.ownCastAt or 0)) < CAST_MAX
            if not onItsWay then Sequence.Drop(cell) end
        end
    end
end

function Sequence.Reset(targetOnly)
    local any = false
    for cell in ns.Cells.EachBuffCell() do
        local seq = cell.seq
        if seq and (not targetOnly or seq.isTarget) then
            if seq.ran then
                any = true
                cell.bzRedraw = true
            end
            seq.ran, seq.step = false, 1
        end
    end
    return any
end

local GENERAL_MACROS = {
    { name = "BayzBD_Main", body = "#showtooltip\n/click BayzUIBuffDispelMainTap LeftButton 1" },
    { name = "BayzBD_Target", body = "#showtooltip\n/click BayzUIBuffDispelTargetTap LeftButton 1" },
}

function Sequence.CreateGeneralMacros()
    if Kit.InCombat() then
        ns.Print(ns:L("MSG_COMBAT_BLOCKED"))
        return 0, 0, "combat"
    end
    local getIndex = _G.GetMacroIndexByName
    local createMacro = _G.CreateMacro
    local editMacro = _G.EditMacro
    local getNum = _G.GetNumMacros
    if type(createMacro) ~= "function" or type(editMacro) ~= "function" then
        return 0, 0, "unavailable"
    end
    if ns.Cells and ns.Cells.SyncMacroProxies then ns.Cells.SyncMacroProxies() end
    local maxGlobal = tonumber(_G.MAX_ACCOUNT_MACROS) or 120
    local numGlobal = 0
    if type(getNum) == "function" then
        local ok, g = pcall(getNum)
        numGlobal = ok and Kit.Num(g) or 0
    end
    local created, updated = 0, 0
    for _, spec in ipairs(GENERAL_MACROS) do
        local idx = type(getIndex) == "function" and Kit.Num(ns.Ask(getIndex, spec.name)) or 0
        if idx and idx > 0 then
            local ok = pcall(editMacro, idx, spec.name, "INV_MISC_QUESTIONMARK", spec.body)
            if ok then updated = updated + 1 end
        elseif numGlobal < maxGlobal then
            local ok, newIdx = pcall(createMacro, spec.name, "INV_MISC_QUESTIONMARK", spec.body, false)
            if ok and newIdx then
                created = created + 1
                numGlobal = numGlobal + 1
            end
        else
            ns.Print(ns:L("MSG_MACROS_FULL"))
            return created, updated, "full"
        end
    end
    ns.Print(string.format(ns:L("MSG_MACROS_READY"), created, updated))
    return created, updated, nil
end
