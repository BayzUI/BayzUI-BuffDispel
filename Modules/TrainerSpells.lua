local ADDON_NAME, ns = ...

local function bzTipsOn()
    local share = _G.BayzUI_Share
    if type(share) ~= "table" or type(share.TooltipLinesOn) ~= "function" then return true end
    local ok, on = pcall(share.TooltipLinesOn)
    return not ok or on ~= false
end

if not (_G.BayzUITooltipTagSizer and (tonumber(_G.BayzUITooltipTagSizer.version) or 0) >= 4) then
    local sizer = {}
    sizer.version = 4
    _G.BayzUITooltipTagSizer = sizer
    local smallFont
    local original = setmetatable({}, { __mode = "k" })
    local function tagFont()
        if not smallFont and CreateFont then
            smallFont = _G.BayzUITooltipTagFont or CreateFont("BayzUITooltipTagFont")
            smallFont:CopyFontObject(GameTooltipTextSmall or GameTooltipText)
            local path, _, flags = smallFont:GetFont()
            if path then smallFont:SetFont(path, 8, flags) end
        end
        return smallFont
    end
    local function isTag(text)
        if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return false end
        return text:find("^BayzUI %- ") ~= nil
    end

    local function setSize(fs, font)
        if not (font and font.GetFont and fs.SetFont) then return end
        local path, size, flags = font:GetFont()
        if path and size then fs:SetFont(path, size, flags or "") end
    end
    local function fit(fs, tag)
        if not fs then return end
        if tag then
            if not original[fs] then original[fs] = fs:GetFontObject() or GameTooltipText end
            if tagFont() then
                fs:SetFontObject(smallFont)
                setSize(fs, smallFont)
            end
            fs:SetTextColor(0.5, 0.5, 0.5)
        elseif original[fs] then
            fs:SetFontObject(original[fs])
            setSize(fs, original[fs])
            original[fs] = nil
        end
    end
    function sizer.Refit(tip)
        local name = tip and tip.GetName and tip:GetName()
        if type(name) ~= "string" then return end
        local ok, count = pcall(tip.NumLines, tip)
        if not ok or type(count) ~= "number" or (issecretvalue and issecretvalue(count)) then return end
        for i = 1, count do
            local right = _G[name .. "TextRight" .. i]
            if right then fit(right, isTag(right:GetText())) end

            local left = _G[name .. "TextLeft" .. i]
            if left then fit(left, i > 1 and isTag(left:GetText())) end
        end
    end
    local function restore(tip)
        local name = tip and tip.GetName and tip:GetName()
        if type(name) ~= "string" then return end
        local rightPrefix, leftPrefix = name .. "TextRight", name .. "TextLeft"
        for fs, font in pairs(original) do
            local fsName = fs.GetName and fs:GetName()
            if type(fsName) == "string" and (fsName:find(rightPrefix, 1, true) == 1 or fsName:find(leftPrefix, 1, true) == 1) then
                fs:SetFontObject(font)
                setSize(fs, font)
                original[fs] = nil
            end
        end
    end
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip, ShoppingTooltip1, ShoppingTooltip2 }) do
        if tip then
            pcall(hooksecurefunc, tip, "Show", function(self) pcall(sizer.Refit, self) end)
            pcall(tip.HookScript, tip, "OnTooltipCleared", function(self) pcall(restore, self) end)
        end
    end
end
local type, pairs, ipairs, tonumber, tostring, select, pcall = type, pairs, ipairs, tonumber, tostring, select, pcall
local Kit = ns.Kit

local TrainerSpells = ns.TrainerSpells or {}
ns.TrainerSpells = TrainerSpells

local function plain(val)
    if val == nil or Kit.IsSecret(val) then return nil end
    return val
end

local function rankNumber(rankText)
    if type(rankText) ~= "string" then return nil end
    return tonumber(rankText:match("(%d+)"))
end
TrainerSpells.RankNumber = rankNumber

-- Ranks no class trainer teaches: spellID = { book item, area IDs it comes from, quest = learned by a quest }.
-- No areas: nobody has been seen with the book in this game yet (checked 2026-12-29), so the rank stays out of the
-- lists until it is learned. Add areas only when the book was seen to drop there in this game
-- (28612, 29228, 31016, 31018: listed for open dungeons in the current item data, 2026-12-29).
local BOOK_SPELLS = {
    [1122] = { 9214, "361", quest = true },
    [10140] = { 0, "2557", quest = true },
    [18540] = { 4213, "4", quest = true },
    [19801] = { 16665, "16597" },
    [21562] = { 17413, "1477,1584" },
    [21564] = { 17414, "1583,2557,2017" },
    [21849] = { 17682, "1477,1584,1583,2017,2159" },
    [21850] = { 17683, "1584,1583,2017,2057" },
    [23028] = { 18600, "1584,1583,2557,2017,2057,2159" },
    [25286] = { 21297 },
    [25288] = { 21299 },
    [25289] = { 21298 },
    [25290] = { 21288 },
    [25291] = { 21289 },
    [25292] = { 21290 },
    [25295] = { 21306 },
    [25296] = { 21307 },
    [25297] = { 21294 },
    [25298] = { 21295 },
    [25299] = { 21296 },
    [25300] = { 21300 },
    [25302] = { 21303 },
    [25304] = { 21214 },
    [25306] = { 21279 },
    [25307] = { 21281 },
    [25309] = { 21282 },
    [25311] = { 21283 },
    [25314] = { 21284 },
    [25315] = { 21285 },
    [25316] = { 21287 },
    [25345] = { 21280 },
    [25357] = { 21291 },
    [25359] = { 21293 },
    [25361] = { 21292 },
    [27683] = { 22393, "1584,1583,2557,2017,2057" },
    [28271] = { 22739 },
    [28272] = { 4142, "16", quest = true },
    [28609] = { 22890 },
    [28610] = { 22891 },
    [28612] = { 22897, "2017" },
    [29228] = { 23320, "1583" },
    [31016] = { 24102, "1583" },
    [31018] = { 24101, "1583" },
}
TrainerSpells.BOOK_SPELLS = BOOK_SPELLS

local function trainerFn(name)
    local t = _G.C_Trainer
    if type(t) == "table" and type(t[name]) == "function" then return t[name] end
    local fn = _G[name]
    if type(fn) == "function" then return fn end
    return nil
end

local function callTrainer(name, ...)
    local fn = trainerFn(name)
    if not fn then return false end
    return pcall(fn, ...)
end

local SERVICE_TYPES = { available = true, unavailable = true, used = true, header = true }
TrainerSpells.SERVICE_TYPES = SERVICE_TYPES

local function readServiceInfo(index)
    local ok, a, b, c, d = callTrainer("GetTrainerServiceInfo", index)
    if not ok then return nil end
    local info
    if type(a) == "table" and not Kit.IsSecret(a) then
        info = {
            name = plain(a.name), rank = plain(a.rank or a.subText or a.nameSubtext),
            category = plain(a.category or a.serviceType or a.type),
            expanded = plain(a.isExpanded or a.expanded), spellID = plain(a.spellID),
        }
    else
        info = { name = plain(a), rank = plain(b), category = plain(c), expanded = plain(d) }
    end

    if type(info.rank) == "string" and SERVICE_TYPES[info.rank] and not SERVICE_TYPES[info.category] then
        info.expanded = info.category
        info.category = info.rank
        info.rank = nil
    end
    if type(info.rank) ~= "string" or info.rank == "" then info.rank = nil end
    return info
end

local function spellNameByID(spellID)
    local name = ns.Ask(ns.Api("C_Spell", "GetSpellName"), spellID)
    if type(name) == "string" and name ~= "" then return name end
    local fn = ns.Api("C_Spell", "GetSpellInfo")
    if fn then
        local ok, t = pcall(fn, spellID)
        if ok and type(t) == "table" and not Kit.IsSecret(t) then
            local n = plain(t.name)
            if type(n) == "string" and n ~= "" then return n end
        end
    end
    name = ns.Ask(_G.GetSpellInfo, spellID)
    if type(name) == "string" and name ~= "" then return name end
    return nil
end

local function spellSubtextByID(spellID)
    local sub = ns.Ask(ns.Api("C_Spell", "GetSpellSubtext", "GetSpellSubtext"), spellID)
    if type(sub) == "string" and sub ~= "" then return sub end
    return nil
end

local function spellIconByID(spellID)
    local icon = ns.Ask(ns.Api("C_Spell", "GetSpellTexture", "GetSpellTexture"), spellID)
    if type(icon) == "number" or (type(icon) == "string" and icon ~= "") then return icon end
    if type(_G.GetSpellInfo) == "function" then
        local ok, _, _, tex = pcall(_G.GetSpellInfo, spellID)
        tex = ok and plain(tex) or nil
        if type(tex) == "number" or (type(tex) == "string" and tex ~= "") then return tex end
    end
    return nil
end

local requestedLoad = {}
local function requestSpellLoad(spellID)
    if type(spellID) ~= "number" or requestedLoad[spellID] then return end
    local fn = ns.Api("C_Spell", "RequestLoadSpellData")
    if fn then
        requestedLoad[spellID] = true
        pcall(fn, spellID)
    end
end

local function isSpellKnownByID(spellID)
    if type(spellID) ~= "number" then return false end
    if Kit.Bool(ns.Ask(ns.Api("C_SpellBook", "IsSpellKnown"), spellID)) then return true end
    if Kit.Bool(ns.Ask(_G.IsPlayerSpell, spellID)) then return true end
    return Kit.Bool(ns.Ask(_G.IsSpellKnown, spellID)) == true
end

local function splitFields(s)
    local f, i, start = {}, 1, 1
    while true do
        local comma = s:find(",", start, true)
        if not comma then
            f[i] = s:sub(start)
            break
        end
        f[i] = s:sub(start, comma - 1)
        i = i + 1
        start = comma + 1
    end
    return f[1], f[2], f[3], f[4], f[5]
end

local parsedCatalog = {}
local function parseCatalog(classToken)
    if type(classToken) ~= "string" or classToken == "" then return nil end
    local cached = parsedCatalog[classToken]
    if cached ~= nil then return cached or nil end
    local raw = type(ns.TrainerCatalog) == "table" and ns.TrainerCatalog[classToken]
    if type(raw) ~= "string" or raw == "" then
        parsedCatalog[classToken] = false
        return nil
    end
    local list = {}
    for token in raw:gmatch("[^;]+") do
        local p1, p2, p3, p4, p5 = splitFields(token)
        local id, lv = tonumber(p1), tonumber(p2)
        if id and id > 0 and lv and lv >= 1 then
            local rk = tonumber(p3)
            local flt = (p4 and p4 ~= "") and p4 or nil
            local req = tonumber(p5)
            list[#list + 1] = {
                spellID = id,
                level = lv,
                rankNum = (rk and rk > 0) and rk or nil,
                filter = flt,
                reqTalent = (req and req > 0) and req or nil,
            }
        end
    end
    parsedCatalog[classToken] = list
    return list
end

local function playerFactionTag()
    if type(UnitFactionGroup) ~= "function" then return nil end
    local ok, faction = pcall(UnitFactionGroup, "player")
    faction = ok and plain(faction) or nil
    if faction == "Alliance" then return "A" end
    if faction == "Horde" then return "H" end
    return nil
end

local function playerRaceToken()
    if type(UnitRace) ~= "function" then return nil end
    local ok, _, raceFile = pcall(UnitRace, "player")
    raceFile = ok and plain(raceFile) or nil
    if type(raceFile) == "string" and raceFile ~= "" then return raceFile end
    return nil
end

local function matchesPlayerFilter(flt)
    if not flt then return true end
    if flt == "A" or flt == "H" then
        local fac = playerFactionTag()
        return (not fac) or fac == flt
    end
    local race = playerRaceToken()
    return (not race) or race == flt
end

local function nameRankKey(name, rank, rankNum)
    if type(name) ~= "string" or name == "" then return nil end
    local n = rankNum or rankNumber(rank)
    if n then return name .. "\001#" .. n end
    return name .. "\001" .. (type(rank) == "string" and rank or "")
end

local function spellExistsInClient(spellID)
    if type(spellID) ~= "number" then return true end
    if ns.Book and type(ns.Book.Exists) == "function" then
        return ns.Book.Exists(spellID)
    end
    local fn = ns.Api("C_Spell", "DoesSpellExist")
    if not fn then return true end
    local ok, r = pcall(fn, spellID)
    if not ok then return true end
    return Kit.Bool(r) ~= false
end

local function spellIDFromLink(link)
    link = plain(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("|Hspell:(%d+)") or link:match("^spell:(%d+)"))
end

local function resolveServiceSpellID(index, info)
    local candidates = {}
    if type(info.spellID) == "number" then candidates[#candidates + 1] = info.spellID end
    local okId, directID = callTrainer("GetTrainerServiceSpellID", index)
    if okId and type(plain(directID)) == "number" then candidates[#candidates + 1] = directID end
    local tipInfo = ns.Api("C_TooltipInfo", "GetTrainerService")
    if tipInfo then
        local okTip, data = pcall(tipInfo, index)
        if okTip and type(data) == "table" and not Kit.IsSecret(data) then
            local id = plain(data.id)
            if type(id) == "number" then candidates[#candidates + 1] = id end
        end
    end
    local okLink, link = callTrainer("GetTrainerServiceItemLink", index)
    if okLink then
        local id = spellIDFromLink(link)
        if id then candidates[#candidates + 1] = id end
    end
    for _, id in ipairs(candidates) do
        if id > 0 and spellNameByID(id) == info.name then return id end
    end
    return nil
end

function TrainerSpells.CharacterKey()
    local ok, name, realm = pcall(UnitName, "player")
    name = ok and plain(name) or "?"
    realm = ok and plain(realm) or nil
    if type(realm) ~= "string" or realm == "" then realm = plain(ns.Ask(GetRealmName)) or "" end
    return tostring(name) .. "-" .. tostring(realm)
end

local function getSavedClassData(classToken, myClass)
    local db = ns.DB()
    if not db or type(db.trainerSpells) ~= "table" then return nil end
    local data = classToken and db.trainerSpells[classToken]
    if type(data) == "table" and type(data.spells) == "table" and #data.spells > 0 then
        if not data.classChecked and classToken == myClass then
            if not TrainerSpells.LooksLikeClassList(data.spells) then
                db.trainerSpells[classToken] = nil
                return nil
            end
            data.classChecked = true
        end
        TrainerSpells.CleanEntries(data)
        return data
    end
    return nil
end

function TrainerSpells.GetClassData(classToken)
    local myClass = ns.PlayerClass()
    classToken = classToken or myClass
    if not classToken then return nil end

    local saved = getSavedClassData(classToken, myClass)
    local catalog = parseCatalog(classToken)
    if not saved and not catalog then return nil end

    local spells = {}
    local savedByID, savedByNR, usedSaved = {}, {}, {}
    if saved then
        for i, e in ipairs(saved.spells) do
            if type(e) == "table" then
                if type(e.spellID) == "number" and not savedByID[e.spellID] then
                    savedByID[e.spellID] = i
                end
                local nr = nameRankKey(e.name, e.rank, e.rankNum)
                if nr and not savedByNR[nr] then
                    savedByNR[nr] = i
                end
            end
        end
    end

    local isMyClass = (classToken == myClass)
    if catalog then
        for _, cat in ipairs(catalog) do
            if spellExistsInClient(cat.spellID) then
                local passFilter = (not isMyClass) or matchesPlayerFilter(cat.filter)
                if passFilter then
                    local name = spellNameByID(cat.spellID)
                    local sub = spellSubtextByID(cat.spellID)
                    local icon = spellIconByID(cat.spellID)
                    if not name then
                        requestSpellLoad(cat.spellID)
                    else
                        local rank = sub
                        if not rank and cat.rankNum then
                            rank = string.format(ns:L("SBL_RANK"), cat.rankNum)
                            requestSpellLoad(cat.spellID)
                        end
                        local mIdx = savedByID[cat.spellID]
                        if not mIdx then
                            local nr = nameRankKey(name, rank, cat.rankNum)
                            if nr then mIdx = savedByNR[nr] end
                        end
                        local m = mIdx and saved.spells[mIdx] or nil
                        local hasTalent = (not cat.reqTalent) or (not isMyClass)
                            or isSpellKnownByID(cat.reqTalent) or isSpellKnownByID(cat.spellID)
                        if m then
                            usedSaved[mIdx] = true
                            if hasTalent then
                                local mLvl = tonumber(m.level)
                                local level = (mLvl and mLvl > 1) and mLvl or cat.level
                                local cost = (m.cost ~= nil) and tonumber(m.cost) or nil
                                if cost == 0 and m.used then cost = nil end
                                spells[#spells + 1] = {
                                    spellID = cat.spellID,
                                    name = m.name or name,
                                    rank = m.rank or rank,
                                    rankNum = cat.rankNum or rankNumber(m.rank or rank),
                                    level = level,
                                    cost = cost,
                                    icon = m.icon or icon,
                                    skillLine = m.skillLine,
                                    used = m.used,
                                    reqTalent = cat.reqTalent,
                                    fromTrainer = true,
                                }
                            end
                        elseif hasTalent then
                            spells[#spells + 1] = {
                                spellID = cat.spellID,
                                name = name,
                                rank = rank,
                                rankNum = cat.rankNum,
                                level = cat.level,
                                cost = nil,
                                icon = icon,
                                reqTalent = cat.reqTalent,
                                builtIn = true,
                            }
                        end
                    end
                end
            end
        end
    end

    if saved then
        for i, e in ipairs(saved.spells) do
            if not usedSaved[i] and type(e) == "table" and type(e.name) == "string"
                and spellExistsInClient(e.spellID) then
                spells[#spells + 1] = e
            end
        end
    end

    if #spells == 0 then return nil end
    return {
        spells = spells,
        scannedAt = saved and saved.scannedAt or nil,
        scannedBy = saved and saved.scannedBy or nil,
        hasTrainerScan = saved ~= nil,
        fromCatalog = (saved == nil) and (catalog ~= nil),
        classChecked = true,
        cleaned = true,
    }
end

function TrainerSpells.HasData(classToken)
    local data = TrainerSpells.GetClassData(classToken)
    return type(data) == "table" and type(data.spells) == "table" and #data.spells > 0
end

local function classTabSpells()
    local ids, names = {}, {}
    local function add(name, spellID)
        name, spellID = plain(name), plain(spellID)
        if type(name) == "string" and name ~= "" then names[name] = true end
        if type(spellID) == "number" then ids[spellID] = true end
    end
    local book = _G.C_SpellBook
    if type(book) == "table" and type(book.GetNumSpellBookSkillLines) == "function"
        and type(book.GetSpellBookSkillLineInfo) == "function" and type(book.GetSpellBookItemInfo) == "function" then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local okLines, numLines = pcall(book.GetNumSpellBookSkillLines)
        numLines = (okLines and tonumber(plain(numLines))) or 0
        for lineIndex = 2, numLines do
            local okLine, line = pcall(book.GetSpellBookSkillLineInfo, lineIndex)
            if okLine and type(line) == "table" and line.itemIndexOffset and line.numSpellBookItems then
                for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                    local okInfo, info = pcall(book.GetSpellBookItemInfo, slot, bank)
                    if okInfo and type(info) == "table" then add(info.name, info.spellID) end
                end
            end
        end
    end
    return ids, names
end

function TrainerSpells.LooksLikeClassList(list)
    if type(list) ~= "table" then return false end
    local ids, names = classTabSpells()
    local catIDs
    if type(ns) == "table" and type(ns.PlayerClass) == "function" then
        local cat = parseCatalog(ns.PlayerClass())
        if cat then
            catIDs = {}
            for _, item in ipairs(cat) do catIDs[item.spellID] = true end
        end
    end
    if next(ids) == nil and next(names) == nil and not catIDs then return #list >= 15 end
    for _, entry in ipairs(list) do
        if type(entry) == "table" and (
            (entry.spellID and (ids[entry.spellID] or (catIDs and catIDs[entry.spellID])))
            or (entry.name and names[entry.name])
        ) then
            return true
        end
    end
    return false
end

function TrainerSpells.CleanEntries(data)
    if data.cleaned then return end
    for _, entry in ipairs(data.spells) do
        if type(entry) == "table" and type(entry.rank) == "string" and SERVICE_TYPES[entry.rank] then
            if entry.rank == "used" then entry.used = true end
            entry.rank = nil
            if entry.spellID then
                local sub = spellSubtextByID(entry.spellID)
                if type(sub) == "string" and sub ~= "" then entry.rank = sub end
            end
        end
    end
    data.cleaned = true
end

local FILTER_TYPES = { "available", "unavailable", "used" }
local trainerOpen = false

function TrainerSpells.IsClassTrainer()
    local fn = trainerFn("IsTradeskillTrainer")
    if fn then
        local ok, isTrade = pcall(fn)
        isTrade = ok and plain(isTrade)
        if isTrade and isTrade ~= 0 then return false end
    end
    return true
end

local function fullView()
    for _, t in ipairs(FILTER_TYPES) do
        local ok, value = callTrainer("GetTrainerServiceTypeFilter", t)
        value = ok and plain(value) or nil
        if not value or value == 0 then return false end
    end
    return true
end

function TrainerSpells.CollectServices()
    local okNum, numServices = callTrainer("GetNumTrainerServices")
    numServices = (okNum and tonumber(plain(numServices))) or 0
    local list, seen, folded = {}, {}, false
    local currentLine
    for index = 1, numServices do
        local info = readServiceInfo(index)
        if info and type(info.name) == "string" and info.name ~= "" then
            if info.category == "header" then
                currentLine = info.name
                if not info.expanded or info.expanded == 0 then folded = true end
            else
                local spellID = resolveServiceSpellID(index, info)
                local rankText = info.rank
                if not rankText and spellID then
                    local sub = spellSubtextByID(spellID)
                    if type(sub) == "string" and sub ~= "" then rankText = sub end
                end
                local key = spellID and ("#" .. spellID) or (info.name .. "\001" .. (rankText or ""))
                if not seen[key] then
                    seen[key] = true
                    local entry = { name = info.name, rank = rankText, spellID = spellID }
                    local okLv, lv = callTrainer("GetTrainerServiceLevelReq", index)
                    lv = okLv and tonumber(plain(lv)) or nil
                    entry.level = (lv and lv > 0) and lv or 1
                    local okCost, cost = callTrainer("GetTrainerServiceCost", index)
                    cost = okCost and tonumber(plain(cost)) or nil
                    if info.category == "used" and (not cost or cost <= 0) then
                        entry.cost = nil
                    else
                        entry.cost = cost or 0
                    end
                    local okIcon, icon = callTrainer("GetTrainerServiceIcon", index)
                    icon = okIcon and plain(icon) or nil
                    if type(icon) == "number" or type(icon) == "string" then entry.icon = icon end
                    local okLine, skillLine = callTrainer("GetTrainerServiceSkillLine", index)
                    skillLine = okLine and plain(skillLine) or nil
                    entry.skillLine = (type(skillLine) == "string" and skillLine ~= "") and skillLine or currentLine
                    if info.category == "used" then entry.used = true end
                    list[#list + 1] = entry
                end
            end
        end
    end
    return list, folded
end

local function entryKey(e)
    if e.spellID then return "#" .. e.spellID end
    return tostring(e.name) .. "\001" .. tostring(e.rank or "")
end

function TrainerSpells.MergeList(old, list, replace)
    local prevByKey = {}
    if type(old) == "table" then
        for _, e in ipairs(old) do
            if type(e) == "table" then prevByKey[entryKey(e)] = e end
        end
    end
    local function carryPrev(e)
        local prev = prevByKey[entryKey(e)]
        if prev then
            if e.cost == nil and type(prev.cost) == "number" and prev.cost > 0 then e.cost = prev.cost end
            if (tonumber(e.level) or 1) <= 1 and (tonumber(prev.level) or 1) > 1 then e.level = prev.level end
        end
        return e
    end
    if replace or type(old) ~= "table" then
        local out = {}
        for _, e in ipairs(list) do out[#out + 1] = carryPrev(e) end
        return out
    end
    local out, index = {}, {}
    for _, e in ipairs(old) do

        if type(e) == "table" and not (e.spellID and not spellExistsInClient(e.spellID)) then
            out[#out + 1] = e
            index[entryKey(e)] = #out
        end
    end
    for _, e in ipairs(list) do
        local k = entryKey(e)
        local at = index[k]
        local merged = carryPrev(e)
        if at then out[at] = merged else out[#out + 1] = merged end
    end
    return out
end

function TrainerSpells.ScanTrainer()
    if not trainerOpen or not TrainerSpells.IsClassTrainer() then return end
    if not trainerFn("GetNumTrainerServices") or not trainerFn("GetTrainerServiceInfo") then return end
    local db = ns.DB()
    if not db then return end
    local ok, list, folded = pcall(TrainerSpells.CollectServices)
    if not ok or type(list) ~= "table" or #list < 1 then return end

    if not TrainerSpells.LooksLikeClassList(list) then return end
    local class = ns.PlayerClass()
    if not class then return end
    db.trainerSpells = type(db.trainerSpells) == "table" and db.trainerSpells or {}
    local old = db.trainerSpells[class]
    local merged = TrainerSpells.MergeList(type(old) == "table" and old.spells or nil, list, fullView() and not folded)
    db.trainerSpells[class] = {
        scannedAt = time and time() or 0, scannedBy = TrainerSpells.CharacterKey(), spells = merged,
        classChecked = true, cleaned = true,
    }
    TrainerSpells.InvalidateKnown()
    if ns.RequestSpellsByLevelRefresh then ns:RequestSpellsByLevelRefresh() end
end

local function queueScan(delay)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay or 0.2, function() Kit.SafeCall(TrainerSpells.ScanTrainer) end)
    else
        Kit.SafeCall(TrainerSpells.ScanTrainer)
    end
end

local knownIndex
local JOB_KEY = "BayzUI-BuffDispel.knownIndex"

local function addKnown(index, name, subName, spellID)
    name = plain(name)
    if type(name) ~= "string" or name == "" then return end
    local rec = index[name]
    if not rec then
        rec = { ranks = {}, maxRank = 0 }
        index[name] = rec
    end
    subName = plain(subName)
    if (type(subName) ~= "string" or subName == "") and spellID then subName = spellSubtextByID(spellID) end
    if type(subName) == "string" and subName ~= "" then
        rec.ranks[subName] = true
        local num = rankNumber(subName)
        if num and num > rec.maxRank then rec.maxRank = num end
    end
end

local function buildKnownIndex()
    local index = {}
    local book = _G.C_SpellBook
    if type(book) == "table" and type(book.GetNumSpellBookSkillLines) == "function"
        and type(book.GetSpellBookSkillLineInfo) == "function" and type(book.GetSpellBookItemInfo) == "function" then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local itemTypes = Enum and Enum.SpellBookItemType
        local okLines, numLines = pcall(book.GetNumSpellBookSkillLines)
        numLines = (okLines and tonumber(plain(numLines))) or 0
        for lineIndex = 1, numLines do
            local okLine, line = pcall(book.GetSpellBookSkillLineInfo, lineIndex)
            if okLine and type(line) == "table" and line.itemIndexOffset and line.numSpellBookItems then
                for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                    local okInfo, info = pcall(book.GetSpellBookItemInfo, slot, bank)
                    if okInfo and type(info) == "table" then
                        local isFuture = itemTypes and itemTypes.FutureSpell and info.itemType == itemTypes.FutureSpell
                        local isFlyout = itemTypes and itemTypes.Flyout and info.itemType == itemTypes.Flyout
                        if not isFuture and not isFlyout then
                            local name, subName = plain(info.name), plain(info.subName)
                            if (not name or not subName) and type(book.GetSpellBookItemName) == "function" then
                                local okNm, n1, n2 = pcall(book.GetSpellBookItemName, slot, bank)
                                if okNm then
                                    name = name or plain(n1)
                                    subName = subName or plain(n2)
                                end
                            end
                            addKnown(index, name, subName, plain(info.spellID))
                        end
                    end
                    Kit.Pause()
                end
            end
        end
    end
    return index
end
TrainerSpells.BuildKnownIndex = buildKnownIndex

-- The game draws an open spell tooltip again several times a second: keep the class list for a moment.
local TIP_KEEP = 2
local tipData, tipDataAt

local function tooltipClassData()
    local now = GetTime()
    if not tipDataAt or now - tipDataAt >= TIP_KEEP then
        tipData, tipDataAt = TrainerSpells.GetClassData(), now
    end
    return tipData
end

function TrainerSpells.InvalidateKnown()
    tipData, tipDataAt = nil, nil
    Kit.CancelJob(JOB_KEY)
    Kit.Job(JOB_KEY, function()
        local index = buildKnownIndex()
        knownIndex = index
        if ns.RequestSpellsByLevelRefresh then ns:RequestSpellsByLevelRefresh() end
    end, { budget = 3, combatBudget = 1 })
end

local function getKnownIndex()
    return knownIndex or {}
end

function TrainerSpells.IsEntryLearned(entry, data)
    if type(entry) ~= "table" then return false end
    if entry.spellID and isSpellKnownByID(entry.spellID) then return true end
    local rec = entry.name and getKnownIndex()[entry.name] or nil
    if rec then
        if entry.rank and entry.rank ~= "" and rec.ranks[entry.rank] then return true end
        local num = entry.rankNum or rankNumber(entry.rank)
        if num then
            if rec.maxRank >= num then return true end
            if rec.maxRank == 0 and num <= 1 then return true end
        elseif not entry.rank or entry.rank == "" then
            if rec.maxRank == 0 then return true end
        end
    end
    if entry.used and data and data.scannedBy == TrainerSpells.CharacterKey() then return true end
    return false
end

function TrainerSpells.GetPlayerLevel()
    local level = tonumber(plain(ns.Ask(UnitLevel, "player"))) or 1
    if TrainerSpells.levelOverride and TrainerSpells.levelOverride > level then level = TrainerSpells.levelOverride end
    return level
end

function TrainerSpells.GetMaxLevel()
    local maxLevel = tonumber(ns.Ask(_G.GetMaxLevelForPlayerExpansion))
    if not maxLevel then maxLevel = tonumber(ns.Ask(_G.GetMaxPlayerLevel)) end
    if not maxLevel or maxLevel < 1 then maxLevel = 60 end
    return maxLevel
end

-- A row the trainer's own window listed is a trainer spell, whatever the table says.
function TrainerSpells.BookFor(entry)
    if type(entry) ~= "table" or not entry.builtIn then return nil end
    return BOOK_SPELLS[entry.spellID]
end

function TrainerSpells.BookPlace(book)
    local names = {}
    for id in ((type(book) == "table" and book[2]) or ""):gmatch("%d+") do
        local name = ns.Ask(ns.Api("C_Map", "GetAreaInfo"), tonumber(id))
        if type(name) == "string" and name ~= "" then names[#names + 1] = name end
    end
    if #names == 0 then return nil end
    return table.concat(names, ", ")
end

-- A rank that cannot be learned in this game yet.
function TrainerSpells.NotYet(entry)
    local book = TrainerSpells.BookFor(entry)
    return book ~= nil and book[2] == nil
end

local function levelLearned(entry)
    local level = tonumber(entry.level) or 1
    if level > 1 or not entry.spellID then return level end
    local v = tonumber(ns.Ask(ns.Api("C_Spell", "GetSpellLevelLearned", "GetSpellLevelLearned"), entry.spellID))
    if v and v > 1 then return v end
    return level
end

local function sortRows(a, b)
    if a.level ~= b.level then return a.level < b.level end
    if a.name ~= b.name then return a.name < b.name end
    return (a.rankNum or rankNumber(a.rank) or 0) < (b.rankNum or rankNumber(b.rank) or 0)
end

function TrainerSpells.BuildView()
    local view = {
        rows = {},
        availableCount = 0,
        availableCost = 0,
        availableKnownCostCount = 0,
        availableUnknownCostCount = 0,
        bookCount = 0,
    }
    local data = TrainerSpells.GetClassData()
    view.playerLevel = TrainerSpells.GetPlayerLevel()
    view.maxLevel = math.max(TrainerSpells.GetMaxLevel(), view.playerLevel)
    if not data then return view end
    view.hasData = true
    view.scannedAt = data.scannedAt
    view.hasTrainerScan = data.hasTrainerScan == true
    view.fromCatalog = data.fromCatalog == true
    for _, entry in ipairs(data.spells) do
        if type(entry) == "table" and type(entry.name) == "string" then
            local level = levelLearned(entry)
            local learned = TrainerSpells.IsEntryLearned(entry, data)
            local talentMissing = entry.reqTalent and not isSpellKnownByID(entry.reqTalent)
            local book = (not learned) and TrainerSpells.BookFor(entry) or nil
            local availableNow = (not learned) and (not book) and (not talentMissing) and level <= view.playerLevel
            if book and book[2] and level <= view.playerLevel then view.bookCount = view.bookCount + 1 end
            local cost = (entry.cost ~= nil) and tonumber(entry.cost) or nil
            local notYet = book ~= nil and book[2] == nil
            if level <= view.maxLevel and not notYet then
                view.rows[#view.rows + 1] = {
                    name = entry.name,
                    rank = entry.rank,
                    rankNum = entry.rankNum,
                    level = level,
                    cost = cost,
                    icon = entry.icon,
                    spellID = entry.spellID,
                    learned = learned,
                    availableNow = availableNow,
                    builtIn = entry.builtIn and true or false,
                    book = book,
                }
            end
            if availableNow then
                view.availableCount = view.availableCount + 1
                if cost ~= nil then
                    view.availableCost = view.availableCost + cost
                    view.availableKnownCostCount = view.availableKnownCostCount + 1
                else
                    view.availableUnknownCostCount = view.availableUnknownCostCount + 1
                end
            end
        end
    end
    table.sort(view.rows, sortRows)
    return view
end

function TrainerSpells.CountLearnable(atLevel)
    local data = TrainerSpells.GetClassData()
    if not data then return 0 end
    local count = 0
    for _, entry in ipairs(data.spells) do
        if type(entry) == "table" and levelLearned(entry) <= atLevel
            and not (entry.reqTalent and not isSpellKnownByID(entry.reqTalent))
            and not TrainerSpells.BookFor(entry)
            and not TrainerSpells.IsEntryLearned(entry, data) then
            count = count + 1
        end
    end
    return count
end

local function announceLevelUp(newLevel)
    if ns.Setting("levelUpSpellNotice") == false then return end
    newLevel = tonumber(newLevel) or TrainerSpells.GetPlayerLevel()
    local count = TrainerSpells.CountLearnable(newLevel)
    if count > 0 then
        Kit.AfterCombat(nil, function() ns.Print(string.format(ns:L("SBL_LEVELUP_MSG"), count)) end)
    end
end

local TRACKED_TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "EmbeddedItemTooltip" }

local function isDecoratableTooltip(tip)
    if type(tip) ~= "table" then return false end
    if tip.IsForbidden and tip:IsForbidden() then return false end
    for _, globalName in ipairs(TRACKED_TOOLTIPS) do
        if _G[globalName] == tip then return true end
    end
    local frameName = tip.GetName and plain(tip:GetName())
    if type(frameName) == "string" and frameName:lower():find("scan", 1, true) then return false end
    if type(tip.IsVisible) ~= "function" or not tip:IsVisible() then return false end
    if type(tip.GetNumPoints) == "function" and tip:GetNumPoints() == 0 then return false end
    if type(tip.GetLeft) == "function" and not tip:GetLeft() then return false end
    return true
end

local taggedTooltips = setmetatable({}, { __mode = "k" })
local tagClearHooked = setmetatable({}, { __mode = "k" })

local function hasTagLine(tip)
    local tipName = type(tip.GetName) == "function" and plain(tip:GetName())
    if type(tipName) ~= "string" or type(tip.NumLines) ~= "function" then return nil end
    local ok, count = pcall(tip.NumLines, tip)
    count = ok and plain(count)
    if type(count) ~= "number" then return nil end
    local title = ns:L("ADDON_TITLE")
    for lineIdx = count, 1, -1 do
        local right = _G[tipName .. "TextRight" .. lineIdx]
        if right and right:IsShown() and plain(right:GetText()) == title then return true end
    end
    return false
end
local function tagTooltip(tip)
    if TrainerSpells.holdTag then return end
    if type(tip.AddDoubleLine) ~= "function" then return end
    if not tagClearHooked[tip] and type(tip.HookScript) == "function" then
        tagClearHooked[tip] = true
        pcall(tip.HookScript, tip, "OnTooltipCleared", function(self) taggedTooltips[self] = nil end)
    end

    if taggedTooltips[tip] and hasTagLine(tip) ~= false then return end
    taggedTooltips[tip] = true
    tip:AddDoubleLine(" ", ns:L("ADDON_TITLE"), 0, 0, 0, 0.5, 0.5, 0.5)
end
TrainerSpells.TagTooltip = tagTooltip

local function decorateSpellTooltip(tip, spellID, show)
    if not bzTipsOn() then return end
    spellID = plain(spellID)
    if type(spellID) ~= "number" or not isDecoratableTooltip(tip) then return end
    local data = tooltipClassData()
    if not data then return end
    local name = spellNameByID(spellID)
    if type(name) ~= "string" then return end
    local hoveredRank = rankNumber(spellSubtextByID(spellID))
    local sameName = {}
    for _, entry in ipairs(data.spells) do
        if type(entry) == "table" and entry.name == name then sameName[#sameName + 1] = entry end
    end
    if #sameName == 0 then return end
    local added = false
    if not isSpellKnownByID(spellID) then
        for _, entry in ipairs(sameName) do
            local entryRank = entry.rankNum or rankNumber(entry.rank)
            local matches = (entry.spellID == spellID) or (hoveredRank and entryRank == hoveredRank)
                or (not hoveredRank and not entry.rank)
            if matches then
                if not TrainerSpells.IsEntryLearned(entry, data) and not TrainerSpells.NotYet(entry) then
                    local text = string.format(ns:L("SBL_TIP_LEARN_AT"), tonumber(entry.level) or 1)
                    local book = TrainerSpells.BookFor(entry)
                    if book then text = text .. " · " .. ns:L(book.quest and "SBL_QUEST" or "SBL_BOOK") end
                    tip:AddLine(text, 0.361, 0.878, 0.722)
                    tagTooltip(tip)
                    added = true
                end
                if added and show and tip.Show then tip:Show() end
                return
            end
        end
    end

    local best
    for _, entry in ipairs(sameName) do
        local num = entry.rankNum or rankNumber(entry.rank)
        if num and (not hoveredRank or num > hoveredRank) and not TrainerSpells.NotYet(entry)
            and not TrainerSpells.IsEntryLearned(entry, data) then
            if not best or num < best.num then best = { num = num, level = tonumber(entry.level) or 1, book = TrainerSpells.BookFor(entry) } end
        end
    end
    if best then
        local text = string.format(ns:L("SBL_TIP_NEXT"), best.num, best.level)
        if best.book then text = text .. " · " .. ns:L(best.book.quest and "SBL_QUEST" or "SBL_BOOK") end
        tip:AddLine(text, 0.361, 0.878, 0.722)
        tagTooltip(tip)
        if show and tip.Show then tip:Show() end
    end
end
TrainerSpells.Decorate = decorateSpellTooltip

local tooltipHooked = false
local function hookSpellTooltips()
    if tooltipHooked then return end
    local tdp = _G.TooltipDataProcessor
    if type(tdp) == "table" and type(tdp.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Spell then
        local ok = pcall(tdp.AddTooltipPostCall, Enum.TooltipDataType.Spell, function(tip, tipData)
            if type(tipData) ~= "table" or Kit.IsSecret(tipData) then return end
            pcall(decorateSpellTooltip, tip, tipData.id, false)
        end)
        tooltipHooked = ok
    end
    if not tooltipHooked and GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetSpell") then
        GameTooltip:HookScript("OnTooltipSetSpell", function(tip)
            if type(tip.GetSpell) ~= "function" then return end
            local okSpell, _, spellID = pcall(tip.GetSpell, tip)
            if okSpell then pcall(decorateSpellTooltip, tip, spellID, true) end
        end)
        tooltipHooked = true
    end
end

local OWNER = {}
local function on(event, fn) Kit.On(OWNER, event, function(_, _, ...) fn(...) end) end

on("PLAYER_LOGIN", function()
    hookSpellTooltips()
    TrainerSpells.InvalidateKnown()
end)
on("TRAINER_SHOW", function()
    trainerOpen = true
    queueScan(0.1)
end)
on("TRAINER_UPDATE", function()
    if trainerOpen then queueScan(0.3) end
end)
on("TRAINER_CLOSED", function() trainerOpen = false end)
for _, event in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED" }) do
    on(event, function()
        Kit.Defer("BayzUI-BuffDispel.known", TrainerSpells.InvalidateKnown)
    end)
end
on("SPELL_DATA_LOAD_RESULT", function(spellID)
    spellID = tonumber(plain(spellID))
    if spellID and requestedLoad[spellID] then
        Kit.Defer("BayzUI-BuffDispel.spellData", function()
            if ns.RequestSpellsByLevelRefresh then ns:RequestSpellsByLevelRefresh() end
        end)
    end
end)
on("PLAYER_LEVEL_UP", function(level)
    local newLevel = tonumber(plain(level))
    TrainerSpells.levelOverride = newLevel
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, function() announceLevelUp(newLevel) end)
    else
        announceLevelUp(newLevel)
    end
    if ns.RequestSpellsByLevelRefresh then ns:RequestSpellsByLevelRefresh() end
end)

if Kit.Bool(ns.Ask(IsLoggedIn)) then hookSpellTooltips() end
