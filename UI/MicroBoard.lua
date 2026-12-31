local ADDON_NAME, ns = ...
local type, pairs, ipairs, tostring, tonumber, pcall, select, unpack = type, pairs, ipairs, tostring, tonumber, pcall, select, unpack
local Kit = ns.Kit

local TacticalUnitBoard = {}
ns.Board = TacticalUnitBoard
ns.TacticalUnitBoard = TacticalUnitBoard

local ACCENT_R, ACCENT_G, ACCENT_B = 0.361, 0.878, 0.722
local STYLE = {
    bgMain     = { 0.071, 0.094, 0.122, 0.97 },
    bgSub      = { 0.114, 0.157, 0.192, 0.96 },
    border     = { 0.204, 0.298, 0.357, 1.00 },
    accent     = { ACCENT_R, ACCENT_G, ACCENT_B, 1.00 },
    textMain   = { 0.929, 0.957, 0.969, 1.00 },
    textSub    = { 0.655, 0.725, 0.773, 1.00 },
    textMuted  = { 0.388, 0.447, 0.482, 1.00 },
    warn       = { 0.906, 0.486, 0.439, 1.00 },
    gold       = { 0.950, 0.760, 0.330, 1.00 },
}
ns.STYLE = STYLE
ns.ACCENT_R, ns.ACCENT_G, ns.ACCENT_B = ACCENT_R, ACCENT_G, ACCENT_B
ns.DONATE_URL = "https://buymeacoffee.com/qqhrqqhr2"
ns.MEDIA_PATH = "Interface\\AddOns\\BayzUI-BuffDispel\\Media\\"
ns.ICON_PATH = ns.MEDIA_PATH .. "Icon"
local MEDIA_PATH = ns.MEDIA_PATH
local DEFAULT_SLOT_ICON = "Interface\\Icons\\Spell_Holy_MagicalSentry"
local BACKDROP = BackdropTemplateMixin and "BackdropTemplate" or nil
local TITLE_H, FOOT_H = 28, 6
local SIDE_GAP = 12

local hoverUI = false
local draggingTitle = false
local draggingSection = nil
local hoverExit = 0
TacticalUnitBoard.pendingStopMove = false

local TITLE_HOVER_DELAY = 0
local titleHoverSince = nil
function TacticalUnitBoard.titleHoverDue(since, now, overTitle)
    if not overTitle or type(since) ~= "number" or type(now) ~= "number" then return false end
    return now - since >= TITLE_HOVER_DELAY
end

function TacticalUnitBoard.fitFontStringToWidth(fs, text, maxWidth, baseSize, minSize)
    if not fs then return end
    text = text or ""
    if fs._lastFitText == text and fs._lastFitWidth == maxWidth and fs._lastFitBase == baseSize then return end
    fs._lastFitText, fs._lastFitWidth, fs._lastFitBase = text, maxWidth, baseSize
    if fs.SetWordWrap then fs:SetWordWrap(false) end

    if fs.SetTextScale then fs:SetTextScale(1) end
    local font, rawSize, flags = fs:GetFont()
    if not font then
        fs:SetText(text)
        return
    end
    local function applySize(size)
        if fs.SetTextScale and rawSize and rawSize > 0 then
            fs:SetTextScale(size / rawSize)
        else
            fs:SetFont(font, size, flags)
        end
    end
    applySize(baseSize)
    fs:SetText(text)
    local size = baseSize
    local width = fs.GetUnboundedStringWidth or fs.GetStringWidth
    while size > minSize do

        local w = width(fs)
        if Kit.IsSecret(w) or type(w) ~= "number" or w <= maxWidth then break end
        size = size - 0.5
        applySize(size)
    end
end
local fitText = TacticalUnitBoard.fitFontStringToWidth
ns.fitText = fitText

function TacticalUnitBoard.shortenUnitName(name, maxChars)
    if type(name) ~= "string" or name == "" then return "?" end
    maxChars = maxChars or 4
    local pos, count, bytes = 1, 0, #name
    while pos <= bytes and count < maxChars do
        local c = name:byte(pos)
        if c >= 240 then pos = pos + 4 elseif c >= 224 then pos = pos + 3 elseif c >= 192 then pos = pos + 2 else pos = pos + 1 end
        count = count + 1
    end
    return name:sub(1, pos - 1)
end

function TacticalUnitBoard.boolAlpha(frame, raw, secret, yes, no)
    if not frame then return end
    if secret then
        if frame.SetAlphaFromBoolean then
            if not pcall(frame.SetAlphaFromBoolean, frame, raw, yes, no) then frame:SetAlpha(yes) end
        else
            frame:SetAlpha(yes)
        end
    else
        frame:SetAlpha(raw and yes or no)
    end
end

local function classColor(classFile)
    local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
    if c then return c end
    return { r = ACCENT_R, g = ACCENT_G, b = ACCENT_B }
end

local DEFAULT_SECTION_ORDER = { "buff", "cleanse" }
local sectionOrder = { "buff", "cleanse" }

local function cellSize(cell)
    local size = ns:GetCellSize()
    if cell and cell.bzPet then return ns.Cells.PetSize(size) end
    return size
end

function TacticalUnitBoard.resolveSectionGroupLabel(key)
    return ns:L(key == "cleanse" and "GROUP_CLEANSE" or "GROUP_BUFF")
end

function TacticalUnitBoard.prepareSectionOrder()
    local db = _G.BayzUI_BuffDispelDB
    if type(db) ~= "table" then return sectionOrder end
    local order, seen = {}, {}
    if type(db.sectionOrder) == "table" then
        for _, key in ipairs(db.sectionOrder) do
            if (key == "buff" or key == "cleanse") and not seen[key] then
                order[#order + 1] = key
                seen[key] = true
            end
        end
    end
    for _, key in ipairs(DEFAULT_SECTION_ORDER) do
        if not seen[key] then
            order[#order + 1] = key
            seen[key] = true
        end
    end
    sectionOrder = order
    db.sectionOrder = order
    return order
end
ns.EnsureSectionOrder = TacticalUnitBoard.prepareSectionOrder
ns.GetSectionGroupLabel = TacticalUnitBoard.resolveSectionGroupLabel

function TacticalUnitBoard.SectionWanted(key)
    local model = ns.Book.model
    if key == "cleanse" then return model.primary ~= nil end
    return #ns.Book.LearnedBuffs() > 0 or model.primary == nil
end

local function edges(parent, anchor)
    local list = {}
    for i = 1, 4 do
        local t = parent:CreateTexture(nil, "OVERLAY")
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        t:SetVertexColor(STYLE.gold[1], STYLE.gold[2], STYLE.gold[3], 1)
        if i == 1 then
            t:SetPoint("TOPLEFT", anchor, "TOPLEFT"); t:SetPoint("TOPRIGHT", anchor, "TOPRIGHT"); t:SetHeight(2)
        elseif i == 2 then
            t:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT"); t:SetHeight(2)
        elseif i == 3 then
            t:SetPoint("TOPLEFT", anchor, "TOPLEFT"); t:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT"); t:SetWidth(2)
        else
            t:SetPoint("TOPRIGHT", anchor, "TOPRIGHT"); t:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT"); t:SetWidth(2)
        end
        t:Hide()
        list[i] = t
    end
    return list
end

local function host(parent, anchor, level)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    f:SetAllPoints(anchor)
    if level then f:SetFrameLevel(level) end
    return f
end

function TacticalUnitBoard.DecorateCell(cell)
    if cell.bzDecorated then return end
    cell.bzDecorated = true
    local face = CreateFrame("Frame", nil, cell)
    face:EnableMouse(false)
    face:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, 0)
    if cell.bzPet then
        face:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", 0, 0)
    else

        face:SetPoint("TOPRIGHT", cell, "TOPRIGHT", 0, 0)
        face:SetHeight(ns:GetCellSize())
    end
    cell.face = face

    cell.border = face:CreateTexture(nil, "BACKGROUND")
    cell.border:SetAllPoints()
    cell.border:SetTexture("Interface\\Buttons\\WHITE8X8")
    cell.border:SetVertexColor(0.17, 0.22, 0.26, 0.90)

    cell.icon = face:CreateTexture(nil, "ARTWORK")
    cell.icon:SetPoint("TOPLEFT", 2, -2)
    cell.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    cell.icon:SetTexture(DEFAULT_SLOT_ICON)

    cell.innerBg = face:CreateTexture(nil, "ARTWORK", nil, 1)
    cell.innerBg:SetPoint("TOPLEFT", 2, -2)
    cell.innerBg:SetPoint("BOTTOMRIGHT", -2, 2)
    cell.innerBg:SetColorTexture(0.06, 0.09, 0.12, 0.55)

    cell.classBar = face:CreateTexture(nil, "OVERLAY")
    cell.classBar:SetPoint("TOPLEFT", 2, -2)
    cell.classBar:SetPoint("TOPRIGHT", -2, -2)
    cell.classBar:SetHeight(3)
    cell.classBar:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)

    local okCd, cd = pcall(CreateFrame, "Cooldown", nil, face, "CooldownFrameTemplate")
    if okCd and cd then
        cd:SetAllPoints(cell.icon)
        cd:EnableMouse(false)
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end

        if cd.SetDrawBling then cd:SetDrawBling(false) end
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(false) end
        cd:Hide()
        cell.cooldown = cd
    end

    local base = face:GetFrameLevel()
    if cell.cooldown then cell.cooldown:SetFrameLevel(base + 1) end
    cell.shadeHost = host(face, face, base + 2)
    cell.shadeHost:SetAlpha(0)
    cell.shade = cell.shadeHost:CreateTexture(nil, "OVERLAY")
    cell.shade:SetPoint("TOPLEFT", 2, -2)
    cell.shade:SetPoint("BOTTOMRIGHT", -2, 2)
    cell.shade:SetColorTexture(0, 0, 0, 0.55)
    cell.activeEdgeHost = host(face, face, base + 2)
    cell.activeEdges = edges(cell.activeEdgeHost, face)
    cell.textHost = host(face, face, base + 3)
    cell.nameText = cell.textHost:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cell.nameText:SetPoint("TOPLEFT", face, "TOPLEFT", 2, -5)
    cell.nameText:SetPoint("TOPRIGHT", face, "TOPRIGHT", -2, -5)
    cell.nameText:SetJustifyH("CENTER")
    cell.inRangeBadgeHost = host(face, face, base + 3)
    cell.badgeText = cell.inRangeBadgeHost:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cell.badgeText:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", 1, 2)
    cell.badgeText:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -1, 2)
    cell.badgeText:SetJustifyH("CENTER")
    cell.oorBadgeHost = host(face, face, base + 3)
    cell.oorBadgeHost:SetAlpha(0)
    cell.oorBadgeText = cell.oorBadgeHost:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cell.oorBadgeText:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT", 1, 2)
    cell.oorBadgeText:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -1, 2)
    cell.oorBadgeText:SetJustifyH("CENTER")

    if cell.bzPet then
        cell.badgeText:Hide()
        cell.oorBadgeText:Hide()
    end

    local glow = cell.textHost:CreateTexture(nil, "BACKGROUND")
    glow:SetAllPoints(cell.icon)
    glow:SetColorTexture(1, 0.86, 0.52, 0.16)
    glow:Hide()
    cell.glow = glow
    local pushed = face:CreateTexture(nil, "OVERLAY")
    pushed:SetAllPoints(cell.icon)
    pushed:SetColorTexture(0, 0, 0, 0.30)
    pushed:Hide()
    cell.pushed = pushed

    if cell.HookScript then
        cell:HookScript("OnAttributeChanged", function(self, name)
            if name == "unit" then TacticalUnitBoard.UnitChanged(self) end
        end)
    end
    if ns.Protectable() then TacticalUnitBoard.EnsureAuraDisplay(cell) end
end

function TacticalUnitBoard.assignCellActiveEdges(cell, show, r, g, b)
    if not (cell and cell.activeEdges) then return end
    for _, e in ipairs(cell.activeEdges) do
        if show then
            e:SetVertexColor(r or STYLE.gold[1], g or STYLE.gold[2], b or STYLE.gold[3], 1)
            e:Show()
        else
            e:Hide()
        end
    end
end

local function emptyLook(cell)
    cell._isEmptySlot = true
    cell.face:SetAlpha(1)
    cell.border:Show(); cell.border:SetVertexColor(0.17, 0.22, 0.26, 0.90)
    cell.innerBg:Show(); cell.innerBg:SetColorTexture(0.06, 0.09, 0.12, 0.78)
    cell.icon:Hide(); cell.classBar:Hide()
    cell.shadeHost:SetAlpha(0); cell.activeEdgeHost:SetAlpha(0)
    cell.inRangeBadgeHost:SetAlpha(1); cell.oorBadgeHost:SetAlpha(0)
    TacticalUnitBoard.assignCellActiveEdges(cell, false)
    cell.nameText:SetText(""); cell.nameText._lastFitText = ""
    cell.badgeText:SetText(""); cell.badgeText._lastFitText = ""
end

local function shownLook(cell)
    cell._isEmptySlot = false
    cell.face:SetAlpha(1)
    cell.border:Show(); cell.border:SetVertexColor(0.17, 0.22, 0.26, 0.90)
    cell.innerBg:Show(); cell.icon:Show(); cell.classBar:Show()
    cell.shadeHost:SetAlpha(0); cell.activeEdgeHost:SetAlpha(1)
    cell.inRangeBadgeHost:SetAlpha(1); cell.oorBadgeHost:SetAlpha(0)
end

local function rangeLook(cell, raw, secret, edgesInRange, size)
    TacticalUnitBoard.fitFontStringToWidth(cell.oorBadgeText, ns:L("BADGE_OUT_OF_RANGE"), size - 4, 9, 7)
    cell.oorBadgeText:SetTextColor(unpack(STYLE.warn))
    TacticalUnitBoard.boolAlpha(cell.face, raw, secret, 1.0, 0.42)
    TacticalUnitBoard.boolAlpha(cell.shadeHost, raw, secret, 0.0, 1.0)
    TacticalUnitBoard.boolAlpha(cell.inRangeBadgeHost, raw, secret, 1.0, 0.0)
    TacticalUnitBoard.boolAlpha(cell.oorBadgeHost, raw, secret, 0.0, 1.0)
    if edgesInRange then
        TacticalUnitBoard.boolAlpha(cell.activeEdgeHost, raw, secret, 1.0, 0.0)
    else
        cell.activeEdgeHost:SetAlpha(0)
    end
    cell.icon:SetDesaturated((not secret) and raw == false)
end

local function idleLook(cell, state, size, badgeKey)
    emptyLook(cell)
    local c = cell._ezClassColor or classColor(state and state.classFile)
    cell.classBar:Show()
    cell.classBar:SetColorTexture(c.r, c.g, c.b, 0.6)
    TacticalUnitBoard.fitFontStringToWidth(cell.nameText, cell._ezShortName or "", size - 4, 10, 7)
    cell.nameText:SetTextColor(unpack(STYLE.textMuted))
    if badgeKey then
        TacticalUnitBoard.fitFontStringToWidth(cell.badgeText, ns:L(badgeKey), size - 4, 9, 7)
        cell.badgeText:SetTextColor(unpack(STYLE.textMuted))
    end
end

local subscribedPrivacy
local nameFor, syncAuraTexts

local function repaintPrivacyTextInCombat(cell)
    if not (cell and cell.face and ns.Cells and ns.Planner and ns.Planner.states) then return end
    local unit = ns.Cells.Unit(cell)
    local state = unit and ns.Planner.states[unit]
    if not (unit and state and state.exists) then return end
    if cell.bzTarget and not state.eligible then return end
    cell.unit = unit
    local shortName = nameFor(cell, state)
    cell._ezShortName = shortName
    local size = cellSize(cell)
    if cell.nameText then
        fitText(cell.nameText, shortName, size - 4, 10, 7)
    end
    syncAuraTexts(cell)
    cell._lastTipSig = nil
    TacticalUnitBoard.RefreshTooltip(cell)
end

local function onPrivacyChange()
    local inCombat = Kit.InCombat()
    if ns.Cells and type(ns.Cells.list) == "table" then
        for _, cell in ipairs(ns.Cells.list) do
            if cell then
                if inCombat then
                    repaintPrivacyTextInCombat(cell)
                else
                    cell._lastTipSig = nil
                    TacticalUnitBoard.RefreshCell(cell)
                    TacticalUnitBoard.RefreshTooltip(cell)
                end
            end
        end
    end
    if not inCombat and ns.Engine and type(ns.Engine.MarkAll) == "function" then
        pcall(ns.Engine.MarkAll)
    end
end

local function privacyApi()
    local priv = rawget(_G, "BayzUI_Privacy")
    if type(priv) ~= "table" then return nil end
    if subscribedPrivacy ~= priv and type(priv.OnChange) == "function" then
        subscribedPrivacy = priv
        pcall(priv.OnChange, "BuffDispel", onPrivacyChange)
    end
    if type(priv.Active) ~= "function" then return nil end
    local ok, active = pcall(priv.Active, "buffdispel")
    if not ok or Kit.IsSecret(active) or active ~= true then return nil end
    return priv
end

local function privacyUnitRole(unit, cell, state)
    if type(unit) ~= "string" or unit == "" then return false, false end
    if (cell and cell.bzPet)
        or (ns.Cells and type(ns.Cells.IsPetUnit) == "function" and ns.Cells.IsPetUnit(unit))
        or unit == "pet" or unit:find("^partypet%d") ~= nil or unit:find("^raidpet%d") ~= nil then
        return false, true
    end
    if (state and state.isPlayer == true) or Kit.Bool(ns.Ask(rawget(_G, "UnitIsPlayer"), unit)) == true then
        return true, false
    end
    local guid = (state and type(state.guid) == "string" and state.guid) or Kit.Str(ns.Ask(rawget(_G, "UnitGUID"), unit))
    if guid and guid:find("^Player%-") then return true, false end
    if guid and guid:find("^Pet%-") then return false, true end
    if Kit.Bool(ns.Ask(rawget(_G, "UnitPlayerControlled"), unit)) == true
        or Kit.Bool(ns.Ask(rawget(_G, "UnitIsUnit"), "pet", unit)) == true
        or Kit.Bool(ns.Ask(rawget(_G, "UnitIsBattlePetCompanion"), unit)) == true then
        return false, true
    end
    return false, false
end

local function privacyUnitName(unit, rawName, cell, state)
    local priv = privacyApi()
    if not priv then return rawName, false, false end
    local isPlayer, isPet = privacyUnitRole(unit, cell, state)
    if not isPlayer and not isPet then return rawName, false, false end
    local raw = (type(rawName) == "string" and not Kit.IsSecret(rawName)) and rawName or ""
    local fn = priv.TransformPrimary
    if type(fn) == "function" then
        local ok, out, changed = pcall(fn, unit, raw, "buffdispel", isPet == true)
        if ok and not Kit.IsSecret(out) and not Kit.IsSecret(changed) and changed == true and type(out) == "string" then
            return out, true, (out == "")
        end
    end
    if type(priv.PrimaryMode) == "function" then
        local okM, mode = pcall(priv.PrimaryMode)
        if okM and not Kit.IsSecret(mode) and mode == "hide" then
            return "", true, true
        end
    end
    return rawName, false, false
end

nameFor = function(cell, state)
    local unit = (cell and cell.unit) or (state and state.unit)
    local name, _, hidden = privacyUnitName(unit, state and state.name, cell, state)
    if hidden then return "" end
    if cell.bzTarget then return "▶" .. TacticalUnitBoard.shortenUnitName(name, 3) end
    return TacticalUnitBoard.shortenUnitName(name, 4)
end

local auraAddonLoaded = false
local function loadAuraAddon()
    if auraAddonLoaded then return end
    auraAddonLoaded = true
    local load = ns.Api("C_AddOns", "LoadAddOn", "LoadAddOn")
    if load then pcall(load, "Blizzard_AuraContainer") end
end

local CLEANSE_SLOT_TYPES = { "Poison", "Disease", "Curse", "Magic" }

function TacticalUnitBoard.DispelCurve()
    if ns.dsCurve ~= nil then return ns.dsCurve or nil end
    ns.dsCurve = false
    local cu = _G.C_CurveUtil
    if type(cu) ~= "table" or type(cu.CreateColorCurve) ~= "function" then return nil end
    local ok, curve = pcall(cu.CreateColorCurve)
    if not ok or not curve then return nil end
    if curve.SetType and Enum and Enum.LuaCurveType then pcall(curve.SetType, curve, Enum.LuaCurveType.Step) end
    local enum = Enum and Enum.DispelType or {}
    local ids = { Magic = enum.Magic or 1, Curse = enum.Curse or 2, Disease = enum.Disease or 3, Poison = enum.Poison or 4 }
    if CreateColor then
        pcall(curve.AddPoint, curve, 0, CreateColor(0, 0, 0, 0))
        for t, id in pairs(ids) do
            local c = ns.DEBUFF_TYPES[t]
            pcall(curve.AddPoint, curve, id, CreateColor(c.r, c.g, c.b, 1))
        end
    end
    ns.dsCurve = curve
    return curve
end

local function cleanseFilters()
    local types = ns.Book.model.dispelTypes or {}
    local never = ns.Auras and ns.Auras.NeverCleanseSet and ns.Auras.NeverCleanseSet() or nil
    local out = {}
    for _, t in ipairs(CLEANSE_SLOT_TYPES) do
        out[t] = types[t] and { includeDispelTypes = { [t] = true }, excludeSpellIDs = never } or { includeDispelTypes = {} }
    end
    return out
end

local function cleanseBadge(t)
    local entry = (ns.Book.model.dispelTypes or {})[t]
    if not entry then return "" end
    local fmt = (entry.buttonSlot == 2) and ns:L("BADGE_DISPEL_R") or ns:L("BADGE_DISPEL_L")
    return string.format(fmt, ns:L("SHORT_" .. t))
end

local function newContainer(cell)
    loadAuraAddon()
    local ok, ac = pcall(CreateFrame, "AuraContainer", nil, cell.face, "CustomAuraContainerTemplate")
    if not ok or not ac or type(ac.AddAuraSlot) ~= "function" then return nil end
    ac:EnableMouse(false)
    ac:SetAllPoints(cell.face)
    return ac
end

local function styleAuraFont(fs, template, targetSize)
    if not fs then return end
    if type(fs.IsForbidden) == "function" then
        local okF, forb = pcall(fs.IsForbidden, fs)
        if not okF or forb then return end
    end
    local look = rawget(_G, "BayzUILook")
    if type(look) == "table" and type(look.Text) == "function" then
        if pcall(look.Text, fs, "outline", { height = targetSize }) then return end
    end
    local fontObj = _G[template]
    if fontObj and fs.SetFontObject then
        if not pcall(fs.SetFontObject, fs, fontObj) then return end
    end
    if type(fs.GetFont) ~= "function" then return end
    local okG, path, rawSize, flags = pcall(fs.GetFont, fs)
    if not okG then return end
    path = path or _G.STANDARD_TEXT_FONT
    if path then
        local outFlags
        if type(flags) == "string" and flags ~= "" then
            outFlags = flags:find("OUTLINE", 1, true) and flags or (flags .. ",OUTLINE")
        else
            outFlags = "OUTLINE"
        end
        if fs.SetTextScale and rawSize and rawSize > 0 then
            if pcall(fs.SetFont, fs, path, rawSize, outFlags) then
                pcall(fs.SetTextScale, fs, targetSize / rawSize)
            end
        else
            pcall(fs.SetFont, fs, path, targetSize, outFlags)
        end
    end
end

-- What the look of the aura texts is made from: the same text means they need no new font.
local function auraFontText()
    local look = rawget(_G, "BayzUILook")
    local parts = { tostring(look), tostring(type(look) == "table" and look.fontRev or nil) }
    for _, template in ipairs({ "GameFontHighlightSmall", "GameFontNormalSmall" }) do
        local font = rawget(_G, template)
        if type(font) == "table" and type(font.GetFont) == "function" then
            local ok, path, size, flags = pcall(font.GetFont, font)
            parts[#parts + 1] = ok and (tostring(path) .. ":" .. tostring(size) .. ":" .. tostring(flags)) or "?"
        end
    end
    return table.concat(parts, "|")
end

local function auraTexts(cell, ab, badge, level)
    local classBar = ab:CreateTexture(nil, "OVERLAY")
    classBar:SetPoint("TOPLEFT", ab, "TOPLEFT", 2, -2)
    classBar:SetPoint("TOPRIGHT", ab, "TOPRIGHT", -2, -2)
    classBar:SetHeight(3)
    local nameText = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    styleAuraFont(nameText, "GameFontHighlightSmall", 9)
    nameText:SetPoint("TOPLEFT", ab, "TOPLEFT", 1, -5)
    nameText:SetPoint("TOPRIGHT", ab, "TOPRIGHT", -1, -5)
    nameText:SetJustifyH("CENTER")
    nameText:SetWordWrap(false)
    nameText:SetTextColor(unpack(STYLE.textMain))
    local badgeText = ab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    styleAuraFont(badgeText, "GameFontNormalSmall", 8)
    badgeText:SetPoint("BOTTOMLEFT", ab, "BOTTOMLEFT", 1, 2)
    badgeText:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -1, 2)
    badgeText:SetJustifyH("CENTER")
    badgeText:SetWordWrap(false)
    local part = { name = nameText, bar = classBar, badge = badgeText, badgeKey = badge }
    cell._ezAuraParts = cell._ezAuraParts or {}
    cell._ezAuraParts[#cell._ezAuraParts + 1] = part

    local c = cell._ezClassColor or classColor(nil)
    classBar:SetColorTexture(c.r, c.g, c.b, 1)
    nameText:SetText(cell._ezShortName or "")
    nameText:SetShown(cellSize(cell) > ns.SMALL_CELL_SIZE)
    badgeText:SetShown(not cell.bzPet)
    return part
end

local function buildCleanseContainer(cell)
    local ac = newContainer(cell)
    if not ac then return nil end
    local curve = TacticalUnitBoard.DispelCurve()
    local filters = cleanseFilters()
    local style = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle and Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset or 0
    for index, t in ipairs(CLEANSE_SLOT_TYPES) do
        local slotKey = "BZBD_DISPEL_" .. t
        local color = ns.DEBUFF_TYPES[t]
        pcall(ac.AddAuraSlot, ac, slotKey, "HARMFUL", {
            sortMethod = 0, sortDirection = 0,
            candidateFilters = filters[t],
            initializeFrame = function(ab)
                ab:EnableMouse(false)
                ab:ClearAllPoints()
                ab:SetAllPoints(cell.face)
                local entry = (ns.Book.model.dispelTypes or {})[t]
                ab:SetFrameLevel(cell.face:GetFrameLevel() + ((entry and entry.buttonSlot == 1) and 10 or 2) + (5 - index))
                local border = ab:CreateTexture(nil, "BACKGROUND")
                border:SetAllPoints(ab)
                border:SetColorTexture(1, 1, 1, 1)
                if ab.ClearDispelTypeTextures and ab.AddDispelTypeTexture and curve then
                    ab:ClearDispelTypeTextures()
                    ab:AddDispelTypeTexture(border, {
                        showIcon = false, showWhenHarmful = true, showWhenHelpful = false,
                        showWithoutDispelType = false, style = style, customDispelColorCurve = curve,
                    })
                else
                    border:SetColorTexture(color.r, color.g, color.b, 1)
                end
                local bg = ab:CreateTexture(nil, "BORDER")
                bg:SetPoint("TOPLEFT", ab, "TOPLEFT", 2, -2)
                bg:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -2, 2)
                bg:SetColorTexture(0.06, 0.09, 0.12, 0.90)
                local icon = ab:CreateTexture(nil, "ARTWORK")
                icon:SetPoint("TOPLEFT", ab, "TOPLEFT", 2, -2)
                icon:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -2, 2)
                icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                if ab.SetIcon then ab:SetIcon(icon) end
                local part = auraTexts(cell, ab, t)
                part.badge:SetTextColor(1, 0.95, 0.85)
                part.badge:SetText(cleanseBadge(t))
            end,
        })
    end
    pcall(ac.SetShown, ac, true)
    pcall(ac.SetEnabled, ac, true)
    cell._ezFilterSig = nil
    return ac
end

local function overlayFilter(def)
    local ids, any = {}, false
    for id in pairs(def and def.ids or {}) do
        ids[id] = true
        any = true
    end
    if not any then return nil end
    return { includeSpellIDs = ids }
end

local function buildOverlay(cell, def)
    local filter = overlayFilter(def)
    if not filter then return nil end
    local ac = newContainer(cell)
    if not ac then return nil end
    ac:SetAlpha(0)
    local ok = pcall(ac.AddAuraSlot, ac, "BZBD_BUFF_PRESENT", "HELPFUL", {
        sortMethod = 0, sortDirection = 0, candidateFilters = filter,
        initializeFrame = function(ab)
            ab:EnableMouse(false)
            ab:ClearAllPoints()
            ab:SetAllPoints(cell.face)
            ab:SetFrameLevel(cell.face:GetFrameLevel() + 12)
            local border = ab:CreateTexture(nil, "BACKGROUND")
            border:SetAllPoints(ab)
            border:SetColorTexture(0.17, 0.22, 0.26, 0.90)
            local icon = ab:CreateTexture(nil, "ARTWORK", nil, 0)
            icon:SetPoint("TOPLEFT", ab, "TOPLEFT", 2, -2)
            icon:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -2, 2)
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            if ab.SetIcon then ab:SetIcon(icon) end
            local tint = ab:CreateTexture(nil, "ARTWORK", nil, 1)
            tint:SetPoint("TOPLEFT", ab, "TOPLEFT", 2, -2)
            tint:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -2, 2)
            tint:SetColorTexture(0.06, 0.09, 0.12, 0.78)
            if ab.SetDurationCooldown then
                local okCd, cd = pcall(CreateFrame, "Cooldown", nil, ab, "CooldownFrameTemplate")
                if okCd and cd then
                    cd:SetPoint("TOPLEFT", ab, "TOPLEFT", 2, -2)
                    cd:SetPoint("BOTTOMRIGHT", ab, "BOTTOMRIGHT", -2, 2)
                    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
                    if cd.SetReverse then cd:SetReverse(true) end
                    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
                    cd:EnableMouse(false)
                    pcall(ab.SetDurationCooldown, ab, cd)
                end
            end
            local part = auraTexts(cell, ab, "OK")
            part.badge:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
            part.badge:SetText(ns:L("BADGE_BUFF_OK"))
        end,
    })
    if not ok then
        pcall(ac.SetEnabled, ac, false)
        pcall(ac.SetShown, ac, false)
        return nil
    end
    pcall(ac.SetShown, ac, true)
    pcall(ac.SetEnabled, ac, true)
    return ac
end

local function containerUnit(cell, ac, unit)
    if not ac then return end
    if ac._ezUnit == unit then return end
    if Kit.InCombat() then
        local okP, protected = pcall(ac.IsProtected, ac)
        if not okP or protected or not pcall(ac.SetUnit, ac, unit) then
            ac._ezUnit = "\001"
            return
        end
    else
        pcall(ac.SetUnit, ac, unit)
    end
    ac._ezUnit = unit
end

function TacticalUnitBoard.EnsureAuraDisplay(cell)
    if not ns.Protectable() or not cell.face then return end
    local unit = ns.Cells.Unit(cell)
    if cell.bzRole == "CLEANSE" then
        if not cell.auraContainer and not cell._ezNoContainer then
            cell.auraContainer = buildCleanseContainer(cell)
            if not cell.auraContainer then cell._ezNoContainer = true end
        end
        local ac = cell.auraContainer
        if ac then
            local filters = cleanseFilters()
            local ncGen = (ns.Auras and ns.Auras.NeverCleanseGen and ns.Auras.NeverCleanseGen()) or 0
            local sig = tostring(ncGen) .. ":"
            for _, t in ipairs(CLEANSE_SLOT_TYPES) do sig = sig .. t .. ((ns.Book.model.dispelTypes or {})[t] and "1" or "0") end
            if cell._ezFilterSig ~= sig and ac.SetAuraSlotCandidateFilters then
                for _, t in ipairs(CLEANSE_SLOT_TYPES) do
                    pcall(ac.SetAuraSlotCandidateFilters, ac, "BZBD_DISPEL_" .. t, filters[t])
                end
                cell._ezFilterSig = sig
            end
            containerUnit(cell, ac, unit)
        end
        return
    end

    local b = cell.bound
    if not b then return end
    cell.overlays = cell.overlays or {}
    local wanted = {}
    local function want(choice)
        if choice and choice.def then wanted[choice.def.key] = choice.def end
    end
    want(b.left)
    for _, c in ipairs(b.wheel or {}) do want(c) end
    for _, s in ipairs(b.seq and b.seq.steps or {}) do want(s.choice) end
    for key, def in pairs(wanted) do
        if cell.overlays[key] == nil then
            cell.overlays[key] = buildOverlay(cell, def) or false
        end
    end
    for _, ac in pairs(cell.overlays) do
        if ac then containerUnit(cell, ac, unit) end
    end
end

function TacticalUnitBoard.RefreshAuraDisplays()
    if not ns.Protectable() then
        Kit.AfterCombat("BayzUI-BuffDispel.auraFilters", TacticalUnitBoard.RefreshAuraDisplays)
        return
    end
    if not (ns.Cells and ns.Cells.list) then return end
    for _, cell in ipairs(ns.Cells.list) do
        if cell.bzRole == "CLEANSE" then
            TacticalUnitBoard.EnsureAuraDisplay(cell)
        end
    end
end

syncAuraTexts = function(cell)
    local parts = cell._ezAuraParts
    if not parts then return end
    local c = cell._ezClassColor or classColor(nil)
    local showName = cellSize(cell) > ns.SMALL_CELL_SIZE
    for _, part in ipairs(parts) do
        if part.shownName ~= cell._ezShortName and pcall(part.name.SetText, part.name, cell._ezShortName or "") then
            part.shownName = cell._ezShortName
        end
        if part.shownColor ~= c and pcall(part.bar.SetColorTexture, part.bar, c.r, c.g, c.b, 1) then
            part.shownColor = c
        end
        if part.nameShown ~= showName and pcall(part.name.SetShown, part.name, showName) then
            part.nameShown = showName
        end
        if part.badgeKey and part.badgeKey ~= "OK" then
            local text = cleanseBadge(part.badgeKey)
            if part.shownBadge ~= text and pcall(part.badge.SetText, part.badge, text) then part.shownBadge = text end
        end
    end
end

function TacticalUnitBoard.UnitChanged(cell)
    local unit = ns.Cells.Unit(cell)
    -- the group header writes every unit again at each roster event; the roster event itself reads the members
    local same = cell.bzUnitKnown and cell.bzUnitSeen == unit
    cell.bzUnitKnown, cell.bzUnitSeen = true, unit
    if not same and ns.Engine and ns.Engine.ForgetCells then ns.Engine.ForgetCells() end
    if unit and not same then
        local state = ns.Planner.State(unit)
        ns.Auras.ReadUnit(unit, state)
        if cell.bzTarget then state.eligible = ns.Auras.TargetEligible() end
    end
    if cell.auraContainer then containerUnit(cell, cell.auraContainer, unit) end
    for _, ac in pairs(cell.overlays or {}) do
        if ac then containerUnit(cell, ac, unit) end
    end
    if same then return end
    Kit.Defer(cell, function() TacticalUnitBoard.RefreshCell(cell) end)
end

local function aboutChoice(cell)
    return ns.Cells.LeftChoice(cell)
end

function TacticalUnitBoard.RefreshCell(cell)
    if not (cell and cell.face) then return end
    local unit = ns.Cells.Unit(cell)
    local state = unit and ns.Planner.states[unit]
    local size = cellSize(cell)
    cell.unit = unit
    cell.nameText:SetShown(size > ns.SMALL_CELL_SIZE)
    local overlays = cell.overlays or {}
    local function overlaysOff()
        for _, ac in pairs(overlays) do if ac then ac:SetAlpha(0) end end
    end
    local exists = state and state.exists
    if cell.bzTarget and exists and not state.eligible then exists = false end
    if not unit or not exists then
        if cell.auraContainer then cell.auraContainer:SetAlpha(0) end
        overlaysOff()
        emptyLook(cell)
        TacticalUnitBoard.RefreshCooldown(cell)
        return
    end
    local c = classColor(state.classFile)
    cell._ezShortName, cell._ezClassColor = nameFor(cell, state), c
    syncAuraTexts(cell)
    local b = cell.bound or {}

    if cell.bzRole == "CLEANSE" then
        local d = b.dispel1 or b.dispel2
        local raw, secret = ns.Auras.Range(d and d.id, unit)
        if not state.connected or state.dead then
            if cell.auraContainer then cell.auraContainer:SetAlpha(0) end
            idleLook(cell, state, size, state.dead and "BADGE_DEAD" or "BADGE_OFFLINE")
            TacticalUnitBoard.RefreshCooldown(cell)
            return
        end

        local ac = cell.auraContainer
        if ac then

            if ac._ezUnit == unit then TacticalUnitBoard.boolAlpha(ac, raw, secret, 1.0, 0.42) else ac:SetAlpha(0) end
        end
        idleLook(cell, state, size)
        TacticalUnitBoard.boolAlpha(cell.face, raw, secret, 1.0, 0.42)

        if state.topDebuff or ns.Auras.Restricted() then cell._isEmptySlot = false end
        if state.abolishing and not state.topDebuff then

            if ac then ac:SetAlpha(0) end
            shownLook(cell)
            cell.classBar:SetColorTexture(c.r, c.g, c.b, 1)
            fitText(cell.nameText, cell._ezShortName, size - 4, 10, 7)
            cell.nameText:SetTextColor(unpack(STYLE.textMain))
            local dt = ns.DEBUFF_TYPES[state.abolishing.dispelType] or { r = 0.3, g = 0.8, b = 0.5 }
            if state.abolishing.icon then pcall(cell.icon.SetTexture, cell.icon, state.abolishing.icon) end
            cell.innerBg:SetColorTexture(dt.r * 0.15, dt.g * 0.15, dt.b * 0.15, 0.72)
            fitText(cell.badgeText, ns:L("BADGE_ABOLISHING"), size - 4, 9, 7)
            cell.badgeText:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
            rangeLook(cell, raw, secret, false, size)
        end
        TacticalUnitBoard.RefreshCooldown(cell)
        return
    end

    shownLook(cell)
    cell.classBar:SetColorTexture(c.r, c.g, c.b, 1)
    fitText(cell.nameText, cell._ezShortName, size - 4, 10, 7)
    local about = aboutChoice(cell)
    local aboutDef = about and about.def
    local present = aboutDef and state.present[aboutDef.key]
    if present == true and aboutDef and state.expiring[aboutDef.key] then present = false end
    local unknown = aboutDef ~= nil and present == nil

    for key, ac in pairs(overlays) do
        if ac then
            local on = unknown and aboutDef.key == key and state.connected and not state.dead and ac._ezUnit == unit
            ac:SetAlpha(on and 1 or 0)
        end
    end
    if not state.connected or state.dead then
        if state.connected and state.dead and b.resurrect then
            local rawR, secretR = ns.Auras.Range(b.resurrect.id, unit)
            cell.icon:SetTexture(b.resurrect.icon or DEFAULT_SLOT_ICON)
            cell.icon:SetDesaturated(false)
            cell.innerBg:SetColorTexture(0.20, 0.14, 0.04, 0.68)
            TacticalUnitBoard.assignCellActiveEdges(cell, true, STYLE.gold[1], STYLE.gold[2], STYLE.gold[3])
            cell.nameText:SetTextColor(unpack(STYLE.textMain))
            fitText(cell.badgeText, ns:L("BADGE_RESURRECT"), size - 4, 9, 7)
            cell.badgeText:SetTextColor(unpack(STYLE.gold))
            rangeLook(cell, rawR, secretR, true, size)
            TacticalUnitBoard.RefreshCooldown(cell)
            return
        end
        cell.icon:SetTexture(DEFAULT_SLOT_ICON)
        cell.icon:SetDesaturated(true)
        cell.innerBg:SetColorTexture(state.dead and 0.18 or 0.05, 0.05, state.dead and 0.05 or 0.08, 0.80)
        cell.shadeHost:SetAlpha(1)
        TacticalUnitBoard.assignCellActiveEdges(cell, false)
        local col = state.dead and STYLE.warn or STYLE.textMuted
        cell.nameText:SetTextColor(unpack(col))
        fitText(cell.badgeText, ns:L(state.dead and "BADGE_DEAD" or "BADGE_OFFLINE"), size - 4, 9, 7)
        cell.badgeText:SetTextColor(unpack(col))
        TacticalUnitBoard.RefreshCooldown(cell)
        return
    end
    if b.restoreShift then
        cell.nameText:SetTextColor(unpack(STYLE.textMain))
        cell.icon:SetTexture(b.restoreShift.icon or DEFAULT_SLOT_ICON)
        cell.icon:SetDesaturated(false)
        cell.innerBg:SetColorTexture(0.08, 0.18, 0.16, 0.68)
        TacticalUnitBoard.assignCellActiveEdges(cell, true, ACCENT_R, ACCENT_G, ACCENT_B)
        fitText(cell.badgeText, ns:L("BADGE_SHIFT"), size - 4, 9, 7)
        cell.badgeText:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
        rangeLook(cell, true, false, true, size)
        TacticalUnitBoard.RefreshCooldown(cell)
        return
    end
    cell.nameText:SetTextColor(unpack(STYLE.textMain))
    local raw, secret = ns.Auras.Range(about and about.rank and about.rank.id, unit)

    local missing, onRight
    if about and (present == false or unknown) then
        missing = about
    else
        local right = ns.Cells.RightChoice(cell)
        local rp = right and right.def and state.present[right.def.key]
        if rp == true and state.expiring[right.def.key] then rp = false end
        if right and rp == false and ns.Setting("trackSecondBuff") ~= false and not right.def.isOptionalBuff then
            missing, onRight = right, true
        end
    end
    if missing then
        cell.icon:SetTexture((missing.def and missing.def.icon) or DEFAULT_SLOT_ICON)
        cell.innerBg:SetColorTexture(0.18, 0.14, 0.04, 0.58)
        TacticalUnitBoard.assignCellActiveEdges(cell, true, STYLE.gold[1], STYLE.gold[2], STYLE.gold[3])
        fitText(cell.badgeText, ns:L(onRight and "BADGE_TARGET_BUFF_R" or "BADGE_TARGET_BUFF_L"), size - 4, 9, 7)
        if missing.isDownranked then
            cell.badgeText:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
        else
            cell.badgeText:SetTextColor(unpack(STYLE.gold))
        end
        rangeLook(cell, raw, secret, true, size)
    else
        local icon = (about and about.def and about.def.icon)
        if not icon then
            local learned = ns.Book.LearnedBuffs()
            icon = (learned[1] and learned[1].icon) or (ns.Book.model.primary and ns.Book.model.primary.icon) or DEFAULT_SLOT_ICON
        end
        cell.icon:SetTexture(icon)
        cell.innerBg:SetColorTexture(0.06, 0.09, 0.12, 0.78)
        TacticalUnitBoard.assignCellActiveEdges(cell, false)
        fitText(cell.badgeText, ns:L("BADGE_BUFF_OK"), size - 4, 9, 7)
        cell.badgeText:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
        rangeLook(cell, raw, secret, false, size)
    end
    TacticalUnitBoard.RefreshCooldown(cell)
end

function TacticalUnitBoard.RefreshRange(cell)
    if not (cell and cell.face) or cell._isEmptySlot then return end
    local unit = ns.Cells.Unit(cell)
    if not unit then return end
    local size = cellSize(cell)
    local b = cell.bound or {}
    if cell.bzRole == "CLEANSE" then
        local d = b.dispel1 or b.dispel2
        local raw, secret = ns.Auras.Range(d and d.id, unit)
        local ac = cell.auraContainer
        if ac and ac._ezUnit == unit then TacticalUnitBoard.boolAlpha(ac, raw, secret, 1.0, 0.42) end
        return
    end
    local about = aboutChoice(cell)
    local raw, secret = ns.Auras.Range(about and about.rank and about.rank.id, unit)
    rangeLook(cell, raw, secret, cell.activeEdges and cell.activeEdges[1]:IsShown(), size)
end

function TacticalUnitBoard.cellCooldownSpellID(cell)
    if not cell or cell._isEmptySlot or not cell:IsShown() then return nil end
    local b = cell.bound
    if cell.bzRole == "CLEANSE" then
        local d = b and b.dispel1
        return d and d.id or nil
    end
    local choice = ns.Cells.LeftChoice(cell)
    local rank = choice and choice.rank
    if rank and rank.id then return rank.id end
    local def = ns.Planner.SlotDef(1)
    return def and def.highestSingle and def.highestSingle.id or nil
end

local cdPassCache = {}

function TacticalUnitBoard.refreshCellCooldown(cell, changed, cache)
    local cd = cell and cell.cooldown
    if not cd then return end
    local spellID = TacticalUnitBoard.cellCooldownSpellID(cell)
    if not spellID or not (C_Spell and type(C_Spell.GetSpellCooldown) == "function") then
        if cd:IsShown() then cd:Hide() end
        cell._ezCdSpell, cell._ezCdStart, cell._ezCdDur, cell._ezCdSecret = nil, nil, nil, nil
        return
    end
    if cell._ezCdSpell ~= spellID then
        cell._ezCdSpell = spellID
        changed = true
    end
    local entry = cache and cache[spellID]
    local start, duration, modRate, isSecret
    if entry then
        start, duration, modRate, isSecret = entry[1], entry[2], entry[3], entry[4]
    else
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
        if ok and type(info) == "table" and not Kit.IsSecret(info) then
            start, duration, modRate = info.startTime, info.duration, info.modRate
        end
        isSecret = Kit.IsSecret(start) or Kit.IsSecret(duration) or Kit.IsSecret(modRate)
        if cache then
            entry = { start, duration, modRate, isSecret }
            cache[spellID] = entry
        end
    end
    if isSecret then
        if changed or not cell._ezCdSecret then
            local drawn = false
            if type(C_Spell.GetSpellCooldownDuration) == "function" and type(cd.SetCooldownFromDurationObject) == "function" then
                local obj
                if entry then
                    if not entry[6] then
                        local okD, o = pcall(C_Spell.GetSpellCooldownDuration, spellID)
                        entry[5] = okD and o or nil
                        entry[6] = true
                    end
                    obj = entry[5]
                else
                    local okD, o = pcall(C_Spell.GetSpellCooldownDuration, spellID)
                    if okD then obj = o end
                end
                if obj and pcall(cd.SetCooldownFromDurationObject, cd, obj) then drawn = true end
            end
            if not drawn and cd.SetCooldown then pcall(cd.SetCooldown, cd, start, duration) end
            cell._ezCdSecret = true
            cell._ezCdStart, cell._ezCdDur = nil, nil
        end
        if not cd:IsShown() then cd:Show() end
        return
    end
    cell._ezCdSecret = nil
    start, duration = tonumber(start) or 0, tonumber(duration) or 0
    local now = (cache and cache._now) or ns.Now()
    if start > 0 and duration > 0 and (start + duration) > now then
        if changed or cell._ezCdStart ~= start or cell._ezCdDur ~= duration then
            cd:SetCooldown(start, duration, tonumber(modRate) or 1)
            cell._ezCdStart, cell._ezCdDur = start, duration
        end
        if not cd:IsShown() then cd:Show() end
    else
        if cd:IsShown() then cd:Hide() end
        cell._ezCdStart, cell._ezCdDur = nil, nil
    end
end
TacticalUnitBoard.RefreshCooldown = TacticalUnitBoard.refreshCellCooldown

function TacticalUnitBoard.refreshAllCellCooldowns(changed)
    local board = TacticalUnitBoard.frame
    if not board or not board:IsShown() then return end
    for k in pairs(cdPassCache) do cdPassCache[k] = nil end
    cdPassCache._now = ns.Now()
    for _, cell in ipairs(ns.Cells.list) do
        if cell:IsShown() then TacticalUnitBoard.refreshCellCooldown(cell, changed, cdPassCache) end
    end
    for k in pairs(cdPassCache) do cdPassCache[k] = nil end
end

local function tooltipSig(cell, unit, state, shownName)
    local b = cell.bound or {}
    local about = aboutChoice(cell)
    local parts = {
        cell.bzRole, tostring(unit), tostring(shownName ~= nil and shownName or state.name), tostring(state.level), tostring(state.classFile),
        tostring(state.connected), tostring(state.dead), tostring(about and about.castText),
        tostring(b.right and b.right.castText), tostring(b.gen), tostring(cell.wheelPick),
        tostring(Kit.InCombat()), tostring(ns.Sequence.NextText(cell)),
    }
    for _, d in ipairs(state.debuffs or {}) do parts[#parts + 1] = tostring(d.name) .. tostring(d.count) end
    for k, v in pairs(state.present or {}) do parts[#parts + 1] = k .. tostring(v) end
    return table.concat(parts, "|")
end

function TacticalUnitBoard.presentCellTooltip(cell, force)
    if not (cell and GameTooltip) then return end
    local unit = ns.Cells.Unit(cell)
    local state = unit and ns.Planner.states[unit]
    if not (state and state.exists) then
        if GameTooltip:IsOwned(cell) then GameTooltip:Hide() end
        return
    end
    local role = cell.bzRole
    local restricted = ns.Auras.Restricted()
    if role == "CLEANSE" and (not state.connected or state.dead or (not restricted and not state.topDebuff and not state.abolishing)) then
        if GameTooltip:IsOwned(cell) then GameTooltip:Hide() end
        return
    end
    local displayName, privacyChanged, privacyHidden = privacyUnitName(unit, state.name, cell, state)
    local sigName = privacyHidden and "\001hidden" or (privacyChanged and displayName or state.name)
    local sig = tooltipSig(cell, unit, state, sigName)
    if not force and cell._lastTipSig == sig and GameTooltip:IsOwned(cell) and GameTooltip:IsShown() then return end
    cell._lastTipSig = sig
    local b = cell.bound or {}

    GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    local c = classColor(state.classFile)
    local suffix = cell.bzTarget and (" |cff5CE0B8" .. ns:L("TIP_TARGET_TAG") .. "|r") or ""
    local levelText = string.format(ns:L("TIP_UNIT_LEVEL"), tonumber(state.level) or 0, state.classLocale or "")
    if privacyHidden then
        local trimmed = levelText:gsub("%s+$", "")
        local fallback = (type(state.classLocale) == "string" and state.classLocale ~= "" and trimmed ~= "")
            and trimmed
            or (tostring(unit) .. (trimmed ~= "" and (" (" .. trimmed .. ")") or ""))
        GameTooltip:AddLine(fallback .. suffix, c.r, c.g, c.b)
    else
        GameTooltip:AddLine(string.format("%s (%s)%s", privacyChanged and displayName or (state.name or unit),
            levelText, suffix), c.r, c.g, c.b)
    end
    if not state.connected then
        GameTooltip:AddLine(ns:L("STATUS_OFFLINE"), unpack(STYLE.textMuted))
    elseif state.dead then
        GameTooltip:AddLine(ns:L("STATUS_DEAD"), unpack(STYLE.warn))
    elseif role == "CLEANSE" then
        if #(state.debuffs or {}) > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns:L("TIP_DEBUFF_HEADER"), unpack(STYLE.warn))
            for _, d in ipairs(state.debuffs) do
                local dt = ns.DEBUFF_TYPES[d.dispelType]
                local stack = (d.count and d.count > 1) and (" x" .. d.count) or ""
                local slot = (d.cure and d.cure.buttonSlot == 2) and "BADGE_DISPEL_R" or "BADGE_DISPEL_L"
                local badge = string.format(ns:L(slot), ns:L("SHORT_" .. d.dispelType))
                GameTooltip:AddLine(string.format(" • [%s] %s%s (%s)", badge, d.name, stack, ns:L("DEBUFF_" .. d.dispelType)),
                    dt and dt.r or 1, dt and dt.g or 0.4, dt and dt.b or 0.4)
            end
            if state.topDebuff and state.cureSpell then
                GameTooltip:AddLine(string.format(ns:L("TIP_CAST_DISPEL"), state.cureSpell.name or "?"), ACCENT_R, ACCENT_G, ACCENT_B)
            elseif state.abolishing then
                GameTooltip:AddLine(ns:L("TIP_ABOLISH_ACTIVE"), ACCENT_R, ACCENT_G, ACCENT_B)
            end
        end
    else
        local plan = state.plan or {}
        local about = aboutChoice(cell)
        local right = b.right
        local choices = plan.choices or {}
        if #choices > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns:L("TIP_BUFF_LIST_HEADER"), unpack(STYLE.gold))
            for _, ch in ipairs(choices) do
                local tag = " • "
                if about and ch.def == about.def then
                    tag = "|cffF1BD57[" .. ns:L("BADGE_TARGET_BUFF_L") .. "]|r"
                elseif right and ch.def == right.def then
                    tag = "|cffA7B9C5[" .. ns:L("BADGE_TARGET_BUFF_R") .. "]|r"
                end
                local p = state.present[ch.def.key]
                if p == true and state.expiring[ch.def.key] then p = false end
                local stateText = ""
                if p == false then
                    stateText = "|cffF1BD57(" .. ns:L("TIP_BUFF_STATE_MISSING") .. ")|r"
                elseif p == true then
                    stateText = "|cff5CE0B8(" .. ns:L("TIP_BUFF_STATE_ACTIVE") .. ")|r"
                end
                GameTooltip:AddLine(string.format(" %s %s %s", tag, ch.display or ch.castText or "?", stateText), unpack(STYLE.textMain))
                if ch.isDownranked and ch.rank then
                    GameTooltip:AddLine(string.format("   " .. ns:L("TIP_DOWNRANK_NOTE"), ch.targetLevel or state.level or 1,
                        ch.rank.minTargetLvl or 1), ACCENT_R, ACCENT_G, ACCENT_B, true)
                end
                local reagent = ch.isGroup and ch.rank and ns.Book.GroupReagent(ch.rank.id)
                if reagent then
                    if ns.Book.ReagentWaived(reagent) then
                        GameTooltip:AddLine("   " .. ns:L("TIP_REAGENT_WAIVED"), unpack(STYLE.textSub))
                    else
                        local name, count = ns.Book.ReagentInfo(reagent)
                        GameTooltip:AddLine(string.format("   " .. ns:L("TIP_REAGENT_COUNT"), name, count),
                            unpack(count < ns.REAGENT_LOW_STOCK and STYLE.warn or STYLE.textSub))
                    end
                end
            end
        end
        if #(plan.missing or {}) == 0 and not restricted then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns:L("STATUS_CLEAN"), ACCENT_R, ACCENT_G, ACCENT_B)
        end
        for _, tl in ipairs(plan.tooLow or {}) do
            GameTooltip:AddLine(string.format(ns:L("TIP_TOO_LOW_FOR_BUFF"), tonumber(tl.targetLevel) or 1,
                tl.def.displayName or "?", tl.minRank.minTargetLvl or 1), unpack(STYLE.textMuted))
        end
    end

    GameTooltip:AddLine(" ")
    if role == "BUFF" then
        local about = aboutChoice(cell)
        if b.resurrect then
            GameTooltip:AddLine(string.format(ns:L("TIP_ACTION_LCLICK_RES"), b.resurrect.display or b.resurrect.name), unpack(STYLE.gold))
        elseif b.restoreShift then
            GameTooltip:AddLine(string.format(ns:L("TIP_ACTION_LCLICK_SHIFT"), b.restoreShift.display or b.restoreShift.name), ACCENT_R, ACCENT_G, ACCENT_B)
        elseif about then
            GameTooltip:AddLine(string.format(ns:L("TIP_ACTION_LCLICK_BUFF"), about.display or about.castText), ACCENT_R, ACCENT_G, ACCENT_B)
            local later = not cell.wheelPick and ns.Sequence.NextText(cell)
            if later then GameTooltip:AddLine(string.format(ns:L("TIP_ACTION_LCLICK_NEXT"), later), unpack(STYLE.textSub)) end
        end
        if b.right then
            GameTooltip:AddLine(string.format(ns:L("TIP_ACTION_RCLICK_BUFF"), b.right.display or b.right.castText), unpack(STYLE.textSub))
        end
        if b.wheel and #b.wheel > 1 then
            GameTooltip:AddLine(ns:L("TIP_ACTION_CTRL_WHEEL_BUFF"), 0.95, 0.76, 0.33)
        end
    else
        if b.dispel1 then
            GameTooltip:AddLine(string.format(ns:L("TIP_ACTION_LCLICK_DISPEL"), b.dispel1.name), ACCENT_R, ACCENT_G, ACCENT_B)
        end
        if b.dispel2 then
            GameTooltip:AddLine(string.format(ns:L("TIP_ACTION_RCLICK_DISPEL"), b.dispel2.name), unpack(STYLE.textSub))
        end
    end
    GameTooltip:AddLine(ns:L("TIP_ACTION_ALT_LCLICK_TARGET"), unpack(STYLE.textMuted))
    if Kit.InCombat() and ns.Cells.Stale(cell) then
        GameTooltip:AddLine(ns:L("TIP_COMBAT_FIXED"), STYLE.textMuted[1], STYLE.textMuted[2], STYLE.textMuted[3], true)
    end
    GameTooltip:Show()
end

function TacticalUnitBoard.RefreshTooltip(cell)
    if cell and cell._isHovered and GameTooltip and GameTooltip:IsOwned(cell) then
        if cell.IsVisible and not cell:IsVisible() then
            TacticalUnitBoard.CellLeave(cell)
            return
        end
        TacticalUnitBoard.presentCellTooltip(cell, false)
    end
end

function TacticalUnitBoard.CellEnter(cell)
    cell._isHovered = true
    if cell.glow then cell.glow:Show() end
    TacticalUnitBoard.Wake()
    local unit = ns.Cells.Unit(cell)
    if unit and ns.Engine and not Kit.InCombat() then ns.Engine.Rescan(unit, true) end
    TacticalUnitBoard.presentCellTooltip(cell, true)
end

function TacticalUnitBoard.CellLeave(cell)
    if not cell then return end
    cell._isHovered = false
    if cell.glow then cell.glow:Hide() end
    cell._lastTipSig = nil
    if GameTooltip and GameTooltip:IsOwned(cell) then GameTooltip:Hide() end
end

local afterClickQueue1, afterClickQueue2 = {}, {}
local afterClickScheduled1, afterClickScheduled2 = false, false

local function runAfterClickCell(cell)
    local unit = ns.Cells.Unit(cell)
    if unit and ns.Engine and not (Kit.InCombat() and ns.Auras and ns.Auras.Restricted()) then
        ns.Engine.Rescan(unit, true)
    end
    TacticalUnitBoard.RefreshCell(cell)
    if cell._isHovered then
        if cell.IsVisible and not cell:IsVisible() then
            TacticalUnitBoard.CellLeave(cell)
        else
            TacticalUnitBoard.presentCellTooltip(cell, true)
        end
    end
end

local function flushAfterClick1()
    afterClickScheduled1 = false
    local batch = afterClickQueue1
    afterClickQueue1 = {}
    for cell in pairs(batch) do runAfterClickCell(cell) end
end

local function flushAfterClick2()
    afterClickScheduled2 = false
    local batch = afterClickQueue2
    afterClickQueue2 = {}
    for cell in pairs(batch) do runAfterClickCell(cell) end
end

function TacticalUnitBoard.AfterClick(cell)
    if not cell then return end
    if not (C_Timer and C_Timer.After) then
        runAfterClickCell(cell)
        return
    end
    afterClickQueue1[cell] = true
    if not afterClickScheduled1 then
        afterClickScheduled1 = true
        C_Timer.After(Kit.InCombat() and 0.1 or 0.05, flushAfterClick1)
    end
    if not Kit.InCombat() then
        afterClickQueue2[cell] = true
        if not afterClickScheduled2 then
            afterClickScheduled2 = true
            C_Timer.After(0.25, flushAfterClick2)
        end
    end
end

function TacticalUnitBoard.persistBoardPosition(frame)
    local db = ns.DB()
    if not db or not frame then return end
    local point, _, relPoint, x, y = frame:GetPoint(1)
    local nx, ny = Kit.Num(x), Kit.Num(y)
    if nx and ny then
        db.boardPoint = { Kit.Str(point) or "TOPLEFT", Kit.Str(relPoint) or "BOTTOMLEFT", math.floor(nx + 0.5), math.floor(ny + 0.5) }
    end
end

local function applyOutline(fs)
    if not fs then return end
    local look = rawget(_G, "BayzUILook")
    if type(look) == "table" and type(look.Text) == "function" then
        pcall(look.Text, fs, "outline")
        fs.__bzOutlined = true
        return
    end
    if fs.GetFont and fs.SetFont then
        local path, height = fs:GetFont()
        if path and height then pcall(fs.SetFont, fs, path, height, "OUTLINE") end
    end
    if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
end

local dragBadge
local function prepareDragBadge()
    if dragBadge then return dragBadge end
    dragBadge = CreateFrame("Frame", nil, UIParent, BACKDROP)
    dragBadge:SetSize(140, 22)
    dragBadge:SetFrameStrata("TOOLTIP")
    dragBadge:Hide()
    local look = rawget(_G, "BayzUILook")
    if type(look) == "table" and type(look.Panel) == "function" then
        dragBadge.panel = look.Panel(dragBadge, "card")
    else
        ns.UIKit:ApplyBackdrop(dragBadge)
        dragBadge:SetBackdropColor(0.11, 0.20, 0.22, 0.96)
        dragBadge:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 1)
    end
    if type(look) == "table" and type(look.WindowRim) == "function" then
        dragBadge.rim = look.WindowRim(dragBadge, { ACCENT_R, ACCENT_G, ACCENT_B })
    end
    dragBadge.text = dragBadge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dragBadge.text:SetPoint("CENTER")
    applyOutline(dragBadge.text)
    return dragBadge
end

local function cancelSectionDrag(board)
    local key = draggingSection
    if not key then return end
    draggingSection = nil
    if dragBadge then dragBadge:Hide() end
    local bar = board and board.sectionBars and board.sectionBars[key]
    if bar and bar.bg then
        bar.bg:SetColorTexture(0.114, 0.157, 0.192, 0.92)
    end
end

local function buildSectionBar(board, key)

    local spacer = CreateFrame("Frame", nil, board)
    spacer:EnableMouse(false)
    spacer:SetHeight(20)
    local bar = CreateFrame("Button", nil, board)
    bar.spacer = spacer
    bar:SetPoint("TOPLEFT", spacer, "TOPLEFT")
    bar:SetPoint("BOTTOMRIGHT", spacer, "BOTTOMRIGHT")
    bar:RegisterForClicks("AnyUp")
    bar:RegisterForDrag("LeftButton")
    bar.key = key
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0.114, 0.157, 0.192, 0.92)
    bar.label = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bar.label:SetPoint("LEFT", 12, 0)
    bar.label:SetJustifyH("LEFT")
    bar.label:SetTextColor(0.929, 0.957, 0.969)
    applyOutline(bar.label)
    bar.grip = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bar.grip:SetPoint("RIGHT", -8, 0)
    bar.grip:SetText("↕")
    bar.grip:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.85)
    applyOutline(bar.grip)
    bar.accent = bar:CreateTexture(nil, "ARTWORK")
    bar.accent:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.95)
    bar.accent:SetPoint("TOPLEFT")
    bar.accent:SetPoint("BOTTOMLEFT")
    bar.accent:SetWidth(2)
    bar:SetScript("OnClick", function(self)
        if self.justDragged then
            self.justDragged = nil
            return
        end
        local db = ns.DB()
        if not db or Kit.InCombat() then return end
        if not hoverUI and db.lockBoard then return end
        db.collapsedGroups = type(db.collapsedGroups) == "table" and db.collapsedGroups or {}
        db.collapsedGroups[key] = not db.collapsedGroups[key]
        TacticalUnitBoard.Layout()
        if ns.RefreshSettingsTexts then ns:RefreshSettingsTexts() end
    end)
    bar:SetScript("OnDragStart", function(self)
        local db = ns.DB()
        if not db or db.lockBoard or Kit.InCombat() then return end
        self.justDragged = true
        draggingSection = key
        self.bg:SetColorTexture(0.16, 0.25, 0.28, 0.98)
        local badge = prepareDragBadge()
        badge.text:SetText("↕  " .. TacticalUnitBoard.resolveSectionGroupLabel(key))
        badge:SetWidth(math.max(110, (badge.text:GetStringWidth() or 80) + 24))
        badge:Show()
        TacticalUnitBoard.Wake()
    end)
    bar:SetScript("OnDragStop", function(self)
        if draggingSection ~= key then return end
        draggingSection = nil
        if dragBadge then dragBadge:Hide() end
        self.bg:SetColorTexture(0.114, 0.157, 0.192, 0.92)
        TacticalUnitBoard.Layout()
        if ns.RefreshSettingsTexts then ns:RefreshSettingsTexts() end
    end)
    bar:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(0.16, draggingSection == key and 0.25 or 0.22, draggingSection == key and 0.28 or 0.27, 0.98)
        TacticalUnitBoard.Wake()
    end)
    bar:SetScript("OnLeave", function(self)
        local dragging = draggingSection == key
        self.bg:SetColorTexture(dragging and 0.16 or 0.114, dragging and 0.25 or 0.157, dragging and 0.28 or 0.192, dragging and 0.98 or 0.92)
    end)
    return bar
end

local function toolbarButton(parent, name, iconName, offset, tipKey, onClick)
    local b = CreateFrame("Button", name, parent, BACKDROP)
    b:SetSize(22, 22)
    b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", offset, -3)
    b:SetFrameLevel(parent:GetFrameLevel() + 8)
    ns.UIKit:ApplyBackdrop(b)
    b:SetBackdropColor(0.114, 0.157, 0.192, 0.94)
    b:SetBackdropBorderColor(0.204, 0.298, 0.357, 0.95)
    if iconName == "check" then
        local look = rawget(_G, "BayzUILook")
        local checkTex = (type(look) == "table" and type(look.ControlTexture) == "function")
            and look.ControlTexture("check") or nil
        if checkTex then
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetPoint("TOPLEFT", 3, -3)
            b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
            b.icon:SetTexture(checkTex)
        else
            b.glyph = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            b.glyph:SetPoint("CENTER", 0, 0)
            b.glyph:SetText("OK")
            b.glyph:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
        end
    elseif iconName then
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 3, -3)
        b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
        b.icon:SetTexture(MEDIA_PATH .. iconName .. ".tga")
    else
        b.glyph = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.glyph:SetPoint("CENTER", 0, 0)
        b.glyph:SetText("OK")
        b.glyph:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function setPressed(self, down)
        if self.icon then
            self.icon:ClearAllPoints()
            if down then
                self.icon:SetPoint("TOPLEFT", 4, -4)
                self.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            else
                self.icon:SetPoint("TOPLEFT", 3, -3)
                self.icon:SetPoint("BOTTOMRIGHT", -3, 3)
            end
        elseif self.glyph then
            self.glyph:ClearAllPoints()
            self.glyph:SetPoint("CENTER", down and 1 or 0, down and -1 or 0)
        end
    end
    b:SetScript("OnEnter", function(self)
        self.hovered = true
        self:SetBackdropColor(0.16, 0.24, 0.26, 0.98)
        self:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 1)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(ns:L("ADDON_TITLE"), ACCENT_R, ACCENT_G, ACCENT_B)
        GameTooltip:AddLine(ns:L(tipKey), 0.929, 0.957, 0.969, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        self.hovered = false
        setPressed(self, false)
        self:SetBackdropColor(0.114, 0.157, 0.192, 0.94)
        self:SetBackdropBorderColor(0.204, 0.298, 0.357, 0.95)
        GameTooltip:Hide()
    end)
    b:SetScript("OnMouseDown", function(self)
        setPressed(self, true)
        self:SetBackdropColor(0.075, 0.105, 0.135, 0.98)
    end)
    b:SetScript("OnMouseUp", function(self)
        setPressed(self, false)
        if self.hovered then
            self:SetBackdropColor(0.16, 0.24, 0.26, 0.98)
        else
            self:SetBackdropColor(0.114, 0.157, 0.192, 0.94)
        end
    end)
    b:SetScript("OnClick", onClick)
    b:Hide()
    return b
end

function TacticalUnitBoard.Build()
    if TacticalUnitBoard.frame then return TacticalUnitBoard.frame end
    local board = CreateFrame("Frame", "BayzUIBuffDispelBoard", UIParent)
    board:SetSize(216, TITLE_H)
    board:SetClampedToScreen(true)
    board:SetMovable(true)
    board:EnableMouse(false)
    TacticalUnitBoard.frame = board
    ns.boardFrame = board
    TacticalUnitBoard.PlaceBoard()

    local bg = CreateFrame("Frame", nil, board, BACKDROP)
    bg:EnableMouse(false)
    bg:SetFrameLevel(math.max(0, board:GetFrameLevel()))
    ns.UIKit:ApplyBackdrop(bg, 1, 1)
    bg:SetBackdropBorderColor(0.204, 0.298, 0.357, 0.90)
    bg:SetBackdropColor(0.071, 0.094, 0.122, 0.93)
    board.bg = bg

    local titleBar = CreateFrame("Frame", nil, board)
    titleBar:SetHeight(TITLE_H)
    titleBar:EnableMouse(false)
    board.titleBar = titleBar
    local titleStrip = CreateFrame("Frame", nil, titleBar, BACKDROP)
    titleStrip:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, 0)
    titleStrip:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT", 0, 0)
    titleStrip:EnableMouse(false)
    ns.UIKit:ApplyBackdrop(titleStrip, 1, 0)
    titleStrip:SetBackdropColor(0.114, 0.157, 0.192, 0.88)
    titleStrip:SetBackdropBorderColor(0.204, 0.298, 0.357, 0.85)
    local titleAccent = titleStrip:CreateTexture(nil, "OVERLAY")
    titleAccent:SetHeight(1)
    titleAccent:SetPoint("BOTTOMLEFT", titleStrip, "BOTTOMLEFT", 1, 0)
    titleAccent:SetPoint("BOTTOMRIGHT", titleStrip, "BOTTOMRIGHT", -1, 0)
    titleAccent:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 0.95)
    titleStrip.accent = titleAccent
    board.titleStrip = titleStrip
    local title = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("LEFT", titleStrip, "LEFT", 10, 0)
    title:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
    title:SetText(ns:L("BOARD_TITLE"))
    applyOutline(title)
    board.title = title

    local function toggleFoldAll()
        local db = ns.DB()
        if not db or Kit.InCombat() then return end
        db.barCollapsed = not db.barCollapsed
        TacticalUnitBoard.Layout()
        if ns.RefreshSettingsTexts then ns:RefreshSettingsTexts() end
    end

    local titleHover = CreateFrame("Button", nil, titleBar, BACKDROP)
    titleHover:SetAllPoints(titleStrip)
    titleHover:SetFrameLevel(titleBar:GetFrameLevel() + 2)
    if titleHover.SetBackdrop then
        titleHover:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        titleHover:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0)
    end
    titleHover:EnableMouse(true)
    titleHover:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    titleHover:RegisterForDrag("LeftButton")
    titleHover:SetScript("OnDragStart", function(self)
        if Kit.InCombat() then return end
        local db = ns.DB()
        if not Kit.Bool(ns.Ask(IsControlKeyDown)) and db and db.lockBoard then return end
        TacticalUnitBoard.pendingStopMove = false
        self.justDragged = true
        draggingTitle = true
        board:StartMoving()
        if not hoverUI then TacticalUnitBoard.ShowHoverUI(true) end
    end)
    titleHover:SetScript("OnDragStop", function()
        if not draggingTitle then return end
        draggingTitle = false
        if not Kit.InCombat() then
            TacticalUnitBoard.pendingStopMove = false
            board:StopMovingOrSizing()
        else
            TacticalUnitBoard.pendingStopMove = true
            Kit.AfterCombat("BayzUI-BuffDispel.stopMove", TacticalUnitBoard.AfterCombat)
        end
        TacticalUnitBoard.persistBoardPosition(board)
    end)
    titleHover:SetScript("OnClick", function(self, button)
        if self.justDragged then
            self.justDragged = nil
            return
        end
        if button == "LeftButton" then
            toggleFoldAll()
        elseif button == "RightButton" then
            if ns.ToggleSettingsWindow then ns:ToggleSettingsWindow() end
        end
    end)
    titleHover:SetScript("OnEnter", function(self)
        titleHoverSince = nil
        if not hoverUI then TacticalUnitBoard.ShowHoverUI(true) end
        TacticalUnitBoard.Wake()
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText(ns:L("ADDON_TITLE"), ACCENT_R, ACCENT_G, ACCENT_B)
        GameTooltip:AddLine(ns:L("TITLE_CLICK_HELP"), 0.929, 0.957, 0.969, true)
        GameTooltip:AddLine(ns:L("TITLE_HELP_1"), 0.655, 0.725, 0.773, true)
        GameTooltip:AddLine(ns:L("TITLE_HELP_2"), 0.655, 0.725, 0.773, true)
        GameTooltip:AddLine(ns:L("TITLE_HELP_3"), 0.655, 0.725, 0.773, true)
        GameTooltip:Show()
    end)
    titleHover:SetScript("OnLeave", function()
        titleHoverSince = nil
        GameTooltip:Hide()
    end)
    board.titleHover = titleHover

    board.checkBtn = toolbarButton(titleBar, "BzBDCheckButton", "check", -81, "CHECK_TIP", function()
        if ns.Planner and ns.Planner.RunGroupCheck then
            ns.Planner.RunGroupCheck(Kit.Bool(ns.Ask(IsShiftKeyDown)) == true)
        end
    end)
    board.foldBtn = toolbarButton(titleBar, "BzBDFoldButton", "fold", -56, "FOLD_TIP", toggleFoldAll)
    board.lockBtn = toolbarButton(titleBar, "BzBDLockButton", "unlock", -31, "LOCK_TIP", function()
        local db = ns.DB()
        if not db then return end
        db.lockBoard = not db.lockBoard
        TacticalUnitBoard.ShowHoverUI(hoverUI)
        TacticalUnitBoard.Layout()
        if ns.RefreshSettingsTexts then ns:RefreshSettingsTexts() end
    end)
    board.gearBtn = toolbarButton(titleBar, "BzBDSettingsButton", "gear", -6, "GEAR_TIP", function()
        if ns.ToggleSettingsWindow then ns:ToggleSettingsWindow() end
    end)

    board.__bzHasResizeGrip = true
    local grip = CreateFrame("Button", "BayzUIBuffDispelResizeHandle", board)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(board:GetFrameLevel() + 30)
    if ns.GamePad and ns.GamePad.StyleResizeGrip then ns.GamePad.StyleResizeGrip(grip, bg, -2, 2) end
    grip:RegisterForClicks("RightButtonUp")
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnClick", function(_, button)
        if button == "RightButton" and not Kit.InCombat() then
            local db = ns.DB()
            if db and not db.lockBoard then
                db.manualWidth, db.manualHeight, db.columns = nil, nil, 5
                ns.Cells.ConfigureHeaders()
                TacticalUnitBoard.Layout()
                if ns.RefreshSettingsTexts then ns:RefreshSettingsTexts() end
            end
        end
    end)
    local function applyBoardResize(self, final)
        local db = ns.DB()
        if not db or Kit.InCombat() then return end
        local x = select(1, GetCursorPosition()) / (board:GetEffectiveScale() or 1)
        local width = math.max(165, math.min(board.bzSide and 1800 or 900, math.floor((self.startW or 200) + x - (self.startX or x) + 0.5)))
        if board.bzSide then
            width = math.max(165, math.floor((width - 16 - SIDE_GAP) / 2) + 16)
        end
        local size = ns:GetCellSize()
        local cols = math.max(1, math.min(10, math.floor((width - 16) / (size + 4))))
        if final or db.manualWidth ~= width or db.columns ~= cols then
            db.manualWidth = width
            db.manualHeight = nil
            db.columns = cols
            ns.Cells.ConfigureHeaders()
            TacticalUnitBoard.Layout()
            if final and ns.RefreshSettingsTexts then ns:RefreshSettingsTexts() end
        end
    end
    grip:SetScript("OnDragStart", function(self)
        local db = ns.DB()
        if not db or db.lockBoard or Kit.InCombat() then return end
        TacticalUnitBoard.pendingStopMove = false
        if ns.GamePad and ns.GamePad.AnchorTopLeft then
            local gx, gy = ns.GamePad.AnchorTopLeft(board)
            if gx and gy then db.boardPoint = { "TOPLEFT", "BOTTOMLEFT", gx, gy } end
        end
        self.startX = select(1, GetCursorPosition()) / (board:GetEffectiveScale() or 1)
        self.startW = board:GetWidth()
        self.sizing = true
        self:SetScript("OnUpdate", function(g)
            if not g.sizing then g:SetScript("OnUpdate", nil); return end
            if Kit.InCombat() then
                g.sizing = false
                g:SetScript("OnUpdate", nil)
                TacticalUnitBoard.pendingStopMove = true
                Kit.AfterCombat("BayzUI-BuffDispel.stopMove", TacticalUnitBoard.AfterCombat)
                return
            end
            applyBoardResize(g, false)
        end)
        TacticalUnitBoard.Wake()
    end)
    grip:SetScript("OnDragStop", function(self)
        if not self.sizing then return end
        self.sizing = false
        self:SetScript("OnUpdate", nil)
        if Kit.InCombat() then
            TacticalUnitBoard.pendingStopMove = true
            Kit.AfterCombat("BayzUI-BuffDispel.stopMove", TacticalUnitBoard.AfterCombat)
            return
        end
        applyBoardResize(self, true)
    end)
    grip:HookScript("OnEnter", function() TacticalUnitBoard.Wake() end)
    grip:Hide()
    board.resizeGrip = grip

    board.sectionBars = { buff = buildSectionBar(board, "buff"), cleanse = buildSectionBar(board, "cleanse") }
    board.buffHeader, board.cleanseHeader = board.sectionBars.buff, board.sectionBars.cleanse
    board.sectionHeaders = board.sectionBars

    ns.Cells.Build(board)
    TacticalUnitBoard.LayoutNow()
    privacyApi()
    return board
end

function TacticalUnitBoard.PlaceBoard()
    local board = TacticalUnitBoard.frame
    local db = ns.DB()
    if not board then return end
    if not ns.Protectable() then
        Kit.AfterCombat("BayzUI-BuffDispel.place", TacticalUnitBoard.PlaceBoard)
        return
    end
    board:ClearAllPoints()
    local p = db and db.boardPoint
    if type(p) == "table" and p[1] then
        board:SetPoint(p[1], UIParent, p[2] or p[1], tonumber(p[3]) or 0, tonumber(p[4]) or 0)
    else
        board:SetPoint("CENTER", UIParent, "CENTER", -260, 60)
    end
end

function TacticalUnitBoard.ResetPosition()
    local db = ns.DB()
    if db then
        db.boardPoint, db.manualWidth, db.manualHeight = nil, nil, nil
        db.sectionOrder = { "buff", "cleanse" }
        if db.firstLayout then ns.FirstLayout(db) end
    end
    if not Kit.InCombat() and TacticalUnitBoard.frame then
        local p = db and db.boardPoint or { "CENTER", "CENTER", -260, 60 }
        TacticalUnitBoard.frame:ClearAllPoints()
        TacticalUnitBoard.frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
    ns.Cells.ConfigureHeaders()
    TacticalUnitBoard.Layout()
end

function TacticalUnitBoard.Layout()
    return Kit.AfterCombat("BayzUI-BuffDispel.layout", TacticalUnitBoard.LayoutNow)
end

local function boardWidth()
    local db = ns.DB() or {}
    local size = ns:GetCellSize()
    local cols = math.max(1, tonumber(db.columns) or 5)
    local w = tonumber(db.manualWidth) or (16 + cols * (size + 4))
    return math.max(165, w)
end

-- Raid boards put the two sections next to each other; with one folded or missing the board stays one column.
function TacticalUnitBoard.SideBySide()
    local db = ns.DB()
    if not db or db.raidSideBySide == false or db.barCollapsed == true then return false end
    if ns.Ask(IsInRaid) ~= true then return false end
    local collapsed = type(db.collapsedGroups) == "table" and db.collapsedGroups or {}
    for _, key in ipairs(DEFAULT_SECTION_ORDER) do
        if collapsed[key] or not ns.Cells.sections[key] or not TacticalUnitBoard.SectionWanted(key) then return false end
    end
    return true
end

local function setShown(f, shown)
    if not f then return end
    if shown then f:Show() else f:Hide() end
end

function TacticalUnitBoard.LayoutNow()
    local board = TacticalUnitBoard.frame
    local db = ns.DB()
    if not board or not db or not ns.Protectable() then return end
    local sectionW = boardWidth()
    local side = TacticalUnitBoard.SideBySide()
    local width = side and (2 * (sectionW - 16) + 16 + SIDE_GAP) or sectionW
    board.bzSide, board.bzSectionW = side, sectionW
    local growUp = db.growUp and true or false
    local barCollapsed = db.barCollapsed == true
    local collapsed = type(db.collapsedGroups) == "table" and db.collapsedGroups or {}
    local columns = { {} }
    local loose = {}
    TacticalUnitBoard.prepareSectionOrder()
    for _, key in ipairs(sectionOrder) do
        local section = ns.Cells.sections[key]
        local bar = board.sectionBars[key]
        local wanted = (not barCollapsed) and section and TacticalUnitBoard.SectionWanted(key)
        local open = wanted and not collapsed[key]
        if side and #columns[#columns] > 0 then columns[#columns + 1] = {} end
        local elements = columns[#columns]
        setShown(bar, wanted)
        setShown(bar.spacer, wanted)
        if wanted then
            bar.spacer:SetWidth(sectionW - 16)
            elements[#elements + 1] = { bar.spacer, #elements == 0 and 4 or 5 }
        end
        for _, h in ipairs(section and section.headers or {}) do
            local inBoard = open

            setShown(h, inBoard)
            if inBoard then elements[#elements + 1] = { h, (h.bzGroup == 1) and 5 or 0 } end
        end
        local t = section and section.target
        if t then
            local mode = ns.Cells.TargetMode()
            ns.Cells.ConfigureTarget(section, not open)
            if open and mode == "keep" then
                elements[#elements + 1] = { t, 0 }
            elseif open and mode == "loose" then
                loose[#loose + 1] = t
            end
        end
    end
    local titleBar, bg = board.titleBar, board.bg

    if board.bzGrowUp ~= nil and board.bzGrowUp ~= growUp then
        local left, top, bottom = bg:GetLeft(), bg:GetTop(), bg:GetBottom()
        if left and top and bottom then
            board:ClearAllPoints()
            if growUp then
                board:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
            else
                board:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            end
            TacticalUnitBoard.persistBoardPosition(board)
        end
    end
    board.bzGrowUp = growUp
    board:SetWidth(width)
    board:SetHeight((growUp and not barCollapsed) and FOOT_H or TITLE_H)
    if board.title then
        board.title:SetText((barCollapsed and ">  " or "") .. ns:L("BOARD_TITLE"))
    end
    titleBar:ClearAllPoints()
    bg:ClearAllPoints()
    for _, elements in ipairs(columns) do
        for _, e in ipairs(elements) do e[1]:ClearAllPoints() end
    end
    local function columnX(c) return 8 + (c - 1) * (sectionW - 16 + SIDE_GAP) end
    if barCollapsed then
        titleBar:SetPoint("TOPLEFT", board, "TOPLEFT")
        titleBar:SetPoint("TOPRIGHT", board, "TOPRIGHT")
        bg:SetPoint("TOPLEFT", titleBar, "TOPLEFT")
        bg:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT")
    elseif growUp then

        for c, elements in ipairs(columns) do
            local below = nil
            for i = #elements, 1, -1 do
                local f = elements[i][1]
                if below then
                    f:SetPoint("BOTTOMLEFT", below, "TOPLEFT", 0, elements[i + 1][2])
                else
                    f:SetPoint("BOTTOMLEFT", board, "TOPLEFT", columnX(c), 2)
                end
                below = f
            end
        end
        local first = columns[1][1]
        if first then
            titleBar:SetPoint("BOTTOMLEFT", first[1], "TOPLEFT", -8, first[2])
        else
            titleBar:SetPoint("BOTTOMLEFT", board, "TOPLEFT", 0, 0)
        end
        titleBar:SetWidth(width)
        bg:SetPoint("BOTTOMLEFT", board, "BOTTOMLEFT")
        bg:SetPoint("RIGHT", board, "RIGHT")
        bg:SetPoint("TOP", titleBar, "TOP")
        for i, t in ipairs(loose) do
            t:ClearAllPoints()
            t:SetPoint("BOTTOMLEFT", titleBar, "TOPLEFT", 8 + (i - 1) * (ns:GetCellSize() + 4), 2)
        end
    else
        titleBar:SetPoint("TOPLEFT", board, "TOPLEFT")
        titleBar:SetPoint("TOPRIGHT", board, "TOPRIGHT")
        for c, elements in ipairs(columns) do
            local above = nil
            for _, e in ipairs(elements) do
                if above then
                    e[1]:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -e[2])
                else
                    e[1]:SetPoint("TOPLEFT", board, "BOTTOMLEFT", columnX(c), -e[2])
                end
                above = e[1]
            end
        end
        -- both columns hold the same groups and target cell, so the first one gives the height
        local last = columns[1][#columns[1]]
        bg:SetPoint("TOPLEFT", board, "TOPLEFT")
        bg:SetPoint("RIGHT", board, "RIGHT")
        bg:SetPoint("BOTTOM", last and last[1] or board, "BOTTOM", 0, -FOOT_H)
        for i, t in ipairs(loose) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", bg, "BOTTOMLEFT", 8 + (i - 1) * (ns:GetCellSize() + 4), -2)
        end
    end
    if board.lockBtn and board.lockBtn.icon then
        board.lockBtn.icon:SetTexture(MEDIA_PATH .. (db.lockBoard and "lock" or "unlock") .. ".tga")
    end
    TacticalUnitBoard.UpdateLabels()
    TacticalUnitBoard.ShowHoverUI(hoverUI)
    setShown(board, db.showBoard ~= false)
    TacticalUnitBoard.Wake()
end

function TacticalUnitBoard.UpdateLabels()
    local board = TacticalUnitBoard.frame
    local db = ns.DB()
    if not board or not db then return end
    local collapsed = type(db.collapsedGroups) == "table" and db.collapsedGroups or {}
    local width = board.bzSectionW or board:GetWidth() or 200
    local counts = {}
    for _, cell in ipairs(ns.Cells.list) do
        if cell:IsShown() and not (cell.bzTarget and cell._isEmptySlot) and ns.Cells.Unit(cell) then
            counts[cell.bzSection] = (counts[cell.bzSection] or 0) + 1
        end
    end
    for key, bar in pairs(board.sectionBars) do
        local count = counts[key] or 0
        local base = (collapsed[key] and ">  " or "v  ") .. TacticalUnitBoard.resolveSectionGroupLabel(key) .. "  |  " .. count
        local suffix = ""
        if key == "buff" then
            local item = ns.Planner.SlotGroupReagent()
            if item then
                local name, have, icon = ns.Book.ReagentInfo(item)
                if have < ns.REAGENT_LOW_STOCK then
                    local tag = icon and ("|T" .. tostring(icon) .. ":0|t") or name
                    suffix = "  |cffE77C70" .. tag .. " " .. string.format(ns:L("HDR_REAGENT_LOW"), have) .. "|r"
                end
            end
        end
        local text = base .. suffix
        if bar._ezText ~= text then
            bar._ezText = text
            bar.label:SetText(text)
            ns.UIKit:FitFontString(bar.label, width - 50, 1)
        end
        if bar.grip then bar.grip:SetAlpha(db.lockBoard and 0 or 1) end
    end
end

function TacticalUnitBoard.ShowHoverUI(show)
    hoverUI = show and true or false
    hoverExit = 0
    local board = TacticalUnitBoard.frame
    local db = ns.DB()
    if not board or not db then return end
    local locked = db.lockBoard
    local op = math.max(0.2, math.min(1, tonumber(db.opacity) or 1))
    if board.titleStrip and board.titleStrip.SetBackdropBorderColor then
        board.titleStrip:SetBackdropColor(0.114, 0.157, 0.192, 0.88 * op)
        board.titleStrip:SetBackdropBorderColor(
            show and ACCENT_R or 0.204,
            show and ACCENT_G or 0.298,
            show and ACCENT_B or 0.357,
            show and 0.95 or (0.85 * op)
        )
        if board.titleStrip.accent then board.titleStrip.accent:SetAlpha(0.95 * op) end
    end
    for _, bar in pairs(board.sectionBars) do
        if bar.bg then bar.bg:SetAlpha(0.88 * op) end
        if bar.accent then bar.accent:SetAlpha(0.95 * op) end
    end
    TacticalUnitBoard.UpdateMouse()
    setShown(board.checkBtn, show)
    setShown(board.foldBtn, show)
    setShown(board.gearBtn, show)
    setShown(board.lockBtn, show)
    setShown(board.resizeGrip, (not locked) and (not db.barCollapsed))
    if board.titleHover and board.titleHover.SetBackdropBorderColor then
        board.titleHover:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0)
    end
    local bg = board.bg
    if show then
        bg:SetBackdropColor(0.071, 0.094, 0.122, 0.84 * op)
        bg:SetBackdropBorderColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.90)
    else
        bg:SetBackdropColor(0.071, 0.094, 0.122, locked and 0 or (0.78 * op))
        bg:SetBackdropBorderColor(0.204, 0.298, 0.357, locked and 0 or (0.85 * op))
    end
end

function TacticalUnitBoard.ApplyOpacity()
    TacticalUnitBoard.ShowHoverUI(hoverUI)
    TacticalUnitBoard.Wake()
end

local driver
local function mouseOnBoard(board)
    if board.bg:IsMouseOver() or (board.resizeGrip and board.resizeGrip:IsShown() and board.resizeGrip:IsMouseOver()) then return true end
    return board.titleBar:IsMouseOver()
end

local function tick(_, elapsed)
    elapsed = elapsed or 0
    local board = TacticalUnitBoard.frame
    local db = ns.DB()
    if not board or not db then driver:Hide() return end
    local busy = false
    local over = mouseOnBoard(board)
    if not hoverUI and titleHoverSince then
        busy = true
        local overTitle = board.titleHover:IsMouseOver()
        if not overTitle then
            titleHoverSince = nil
        elseif TacticalUnitBoard.titleHoverDue(titleHoverSince, ns.Now(), overTitle) then
            titleHoverSince = nil
            TacticalUnitBoard.ShowHoverUI(true)
        end
    end
    if hoverUI then
        busy = true
        if draggingTitle or draggingSection or over or (board.resizeGrip and board.resizeGrip.sizing) then
            hoverExit = 0
        else
            hoverExit = hoverExit + elapsed
            if hoverExit >= 0.15 then TacticalUnitBoard.ShowHoverUI(false) end
        end
    end
    if draggingSection then
        if Kit.InCombat() then
            cancelSectionDrag(board)
        else
            busy = true
            local x, y = GetCursorPosition()
            local scale = board:GetEffectiveScale() or 1
            local cx, cy = x / scale, y / scale
            if dragBadge and dragBadge:IsShown() then
                local s = dragBadge:GetEffectiveScale() or 1
                dragBadge:ClearAllPoints()
                dragBadge:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s + 16)
            end
            TacticalUnitBoard.prepareSectionOrder()
            for index, key in ipairs(sectionOrder) do
                local bar = board.sectionBars[key]
                if bar and bar:IsShown() and key ~= draggingSection then
                    local top, bottom = bar:GetTop(), bar:GetBottom()
                    local left, right = bar:GetLeft(), bar:GetRight()
                    local across = not board.bzSide or (left and right and cx >= left and cx <= right)
                    if top and bottom and across and cy <= top + 6 and cy >= bottom - 6 then
                        local from
                        for i, k in ipairs(sectionOrder) do if k == draggingSection then from = i break end end
                        if from and from ~= index then
                            table.remove(sectionOrder, from)
                            table.insert(sectionOrder, index, draggingSection)
                            db.sectionOrder = sectionOrder
                            TacticalUnitBoard.LayoutNow()
                        end
                        break
                    end
                end
            end
        end
    end
    local target = 1

    local fadeOut = db.fade and not Kit.InCombat() and not (hoverUI or draggingTitle or draggingSection or over
        or (ns.settingsFrame and ns.settingsFrame:IsShown()))
    if fadeOut then target = 0 end
    if db.fade and over then busy = true end
    if board.bzFaded and not fadeOut then TacticalUnitBoard.SetFaded(false, Kit.InCombat()) end
    local alpha = board:GetAlpha() or 1
    if math.abs(alpha - target) > 0.005 then
        busy = true
        local step = elapsed * 5
        if alpha < target then alpha = math.min(target, alpha + step) else alpha = math.max(target, alpha - step) end
        board:SetAlpha(alpha)
    end

    if fadeOut and alpha <= 0.005 and not board.bzFaded then TacticalUnitBoard.SetFaded(true) end
    if not busy then driver:Hide() end
end

function TacticalUnitBoard.UpdateMouse()
    local board = TacticalUnitBoard.frame
    local db = ns.DB()
    if not board or not db then return end
    if board.titleHover then board.titleHover:EnableMouse(true) end
    local clear = db.lockBoard and not hoverUI
    for _, bar in pairs(board.sectionBars) do bar:EnableMouse(not clear) end
end

function TacticalUnitBoard.SetFaded(faded, immediate)
    local board = TacticalUnitBoard.frame
    if not board then return end
    faded = faded and true or false
    local changed = (board.bzFaded and true or false) ~= faded
    board.bzFaded = faded
    if faded then
        board:SetAlpha(0)
    elseif immediate or Kit.InCombat() then
        board:SetAlpha(1)
    end
    if changed then
        TacticalUnitBoard.UpdateMouse()
        if not faded and ns.Engine and not Kit.InCombat() then ns.Engine.MarkAll() end
    end
end

function TacticalUnitBoard.BeforeCombat()
    local board = TacticalUnitBoard.frame
    local db = ns.DB()
    if not board or not db then return end
    cancelSectionDrag(board)
    local grip = board.resizeGrip
    local wasSizing = grip and grip.sizing and true or false
    if wasSizing then
        grip.sizing = false
        grip:SetScript("OnUpdate", nil)
    end
    local wasDraggingTitle = draggingTitle
    if wasDraggingTitle then
        draggingTitle = false
    end
    if wasDraggingTitle or wasSizing then
        if not Kit.InCombat() then
            TacticalUnitBoard.pendingStopMove = false
            board:StopMovingOrSizing()
            TacticalUnitBoard.persistBoardPosition(board)
        else
            TacticalUnitBoard.pendingStopMove = true
            Kit.AfterCombat("BayzUI-BuffDispel.stopMove", TacticalUnitBoard.AfterCombat)
        end
    end
    if board.bzFaded then TacticalUnitBoard.SetFaded(false, true) end
    if db.fade then board:SetAlpha(1) end
    TacticalUnitBoard.ApplyOpacity()
end

function TacticalUnitBoard.AfterCombat()
    local board = TacticalUnitBoard.frame
    if not board or Kit.InCombat() then return end
    if TacticalUnitBoard.pendingStopMove then
        TacticalUnitBoard.pendingStopMove = false
        board:StopMovingOrSizing()
        TacticalUnitBoard.persistBoardPosition(board)
    end
end

function TacticalUnitBoard.Wake()
    if not driver then
        driver = CreateFrame("Frame")
        driver:Hide()
        driver:SetScript("OnUpdate", tick)
    end
    driver:Show()
end

function TacticalUnitBoard.RefreshAll()
    local fontText = auraFontText()
    for _, cell in ipairs(ns.Cells.list) do
        if cell:IsShown() or ns.Cells.Unit(cell) ~= nil or not cell._isEmptySlot then
            if ns.Protectable() then TacticalUnitBoard.EnsureAuraDisplay(cell) end
            for _, part in ipairs(cell._ezAuraParts or {}) do
                if part.fontText ~= fontText then
                    part.fontText = fontText
                    styleAuraFont(part.name, "GameFontHighlightSmall", 9)
                    styleAuraFont(part.badge, "GameFontNormalSmall", 8)
                end
            end
            TacticalUnitBoard.RefreshCell(cell)
            TacticalUnitBoard.RefreshTooltip(cell)
        end
    end
    TacticalUnitBoard.UpdateLabels()
end

function TacticalUnitBoard.DevRows()
    local rows = {}
    local board = TacticalUnitBoard.frame
    if not board or not board:IsVisible() then return rows end
    for _, cell in ipairs(ns.Cells.list) do
        if #rows >= 60 then break end
        if cell:IsVisible() and cell.icon then
            local okT, tex = pcall(cell.icon.GetTexture, cell.icon)
            local okD, desat = pcall(cell.icon.IsDesaturated, cell.icon)
            local b = cell.bound or {}
            local about = ns.Cells.LeftChoice(cell)
            rows[#rows + 1] = {
                name = Kit.Str(cell.nameText:GetText()), badge = Kit.Str(cell.badgeText:GetText()),
                icon = okT and ns.Plain(tex) or nil, desaturated = okD and Kit.Bool(desat) or nil,
                alpha = Kit.Num(cell.face:GetAlpha()), outOfRangeAlpha = Kit.Num(cell.oorBadgeHost:GetAlpha()),
                unit = ns.Cells.Unit(cell), cell = cell:GetName(),
                left = about and about.castText or (b.dispel1 and b.dispel1.name) or nil,
                right = (b.right and b.right.castText) or (b.dispel2 and b.dispel2.name) or nil,
                stale = ns.Cells.Stale(cell) or nil,
            }
        end
    end
    return rows
end
