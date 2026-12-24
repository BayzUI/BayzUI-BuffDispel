local _, ns = ...
local ipairs, pcall, rawget, tonumber, tostring, type =
    ipairs, pcall, rawget, tonumber, tostring, type
local floor, format = math.floor, string.format

local SettingsDialog = ns.SettingsDialog or {}
ns.SettingsDialog = SettingsDialog
local ACCENT_R, ACCENT_G, ACCENT_B = ns.ACCENT_R, ns.ACCENT_G, ns.ACCENT_B
local ACCENT = { ACCENT_R, ACCENT_G, ACCENT_B }
local DONATE_URL = ns.DONATE_URL
local ICON_PATH = ns.ICON_PATH
local Kit = ns.Kit

local settingsWin, canvasHandle, neverCleanseWin

local function tr(ko, en)
    return (ns.GetActiveLocaleCode and ns:GetActiveLocaleCode() == "koKR") and ko or en
end

function ns.OnSettingChanged()
    if Kit.InCombat() then ns.Print(ns:L("MSG_AFTER_COMBAT")) end
    ns.Cells.ConfigureHeaders()
    ns.Board.Layout()
    if ns.Engine then ns.Engine.MarkAll() end
    ns.Cells.Dirty()
    ns.Board.UpdateLabels()
end

function ns:ShowDonatePopup()
    local lib = rawget(_G, "BayzUISettings")
    if type(lib) == "table" and type(lib.OpenDonate) == "function" then
        lib.OpenDonate({
            url = DONATE_URL,
            icon = ICON_PATH,
            text = tr,
        })
    end
end

function ns:CycleSelectedBuffSlot(slotNum)
    ns.Planner.CycleSlot(slotNum)
    ns.OnSettingChanged()
    self:RefreshSettingsTexts()
end

local settingsProxy = {
    IsShown = function() return settingsWin ~= nil and settingsWin:IsOpen() end,
}

local function slotSummary(slotNum)
    local def = ns.Planner.SlotDef(slotNum)
    local raw = ns.Planner.SlotKey(slotNum)
    if slotNum == 1 then
        local name = (raw == "AUTO") and ns:L("OPT_AUTO")
            or ((def and def.displayName) or ns:L("SPELL_NOT_LEARNED"))
        return ns:L("OPT_PRIMARY_BUFF") .. " " .. name
    end
    local name
    if raw == "NONE" then
        name = ns:L("OPT_NONE")
    elseif raw == "AUTO" then
        name = ns:L("OPT_AUTO")
    else
        name = (def and def.displayName) or ns:L("OPT_NONE")
    end
    return ns:L("OPT_SECOND_BUFF") .. " " .. name
end

local function learnedSummary()
    local s1Def = ns.Planner.SlotDef(1)
    local s2Def = ns.Planner.SlotDef(2)
    local lTag = "[" .. ns:L("SHORT_CLICK_L") .. "] "
    local rTag = "[" .. ns:L("SHORT_CLICK_R") .. "] "

    local buffParts = {}
    for _, d in ipairs(ns.Book.LearnedBuffs()) do
        if d.highestSingle then
            local prefix = ""
            if s1Def and d.key == s1Def.key then
                prefix = lTag
            elseif s2Def and d.key == s2Def.key then
                prefix = rTag
            end
            buffParts[#buffParts + 1] = prefix .. tostring(d.highestSingle.name or d.displayName)
        end
    end
    local buffStr = (#buffParts > 0) and table.concat(buffParts, ", ") or ns:L("SPELL_NOT_LEARNED")

    local dispelParts = {}
    for _, d in ipairs(ns.Book.model.dispels or {}) do
        local prefix = (d.buttonSlot == 2) and rTag or lTag
        dispelParts[#dispelParts + 1] = prefix .. tostring(d.name)
    end
    local dispelStr = (#dispelParts > 0) and table.concat(dispelParts, ", ") or ns:L("SPELL_NOT_LEARNED")

    return "|cffF1BD57" .. ns:L("OPT_LEARNED_BUFFS") .. "|r " .. buffStr .. "\n"
        .. "|cff5CE0B8" .. ns:L("OPT_LEARNED_DISPELS") .. "|r " .. dispelStr
end

local function lookupSpellPreview(id)
    local name, icon
    if ns.Book and ns.Book.Info then
        local n, _, ic = ns.Book.Info(id)
        name, icon = n, ic
    end
    if not name then
        name = ns.Ask(ns.Api("C_Spell", "GetSpellName", "GetSpellInfo"), id)
    end
    if not icon then
        icon = ns.Ask(ns.Api("C_Spell", "GetSpellTexture", "GetSpellTexture"), id)
    end
    return name, icon or 134400
end

local function skinScrollBar(scroll)
    if not (scroll and ns.Skin and type(ns.Skin.Scroll) == "function") then return end
    local sb = scroll.ScrollBar
    if not sb then return end
    for _, key in ipairs({ "ScrollUpButton", "ScrollDownButton", "Top", "Bottom", "Middle", "trackBG", "Background" }) do
        local region = sb[key]
        if region and region.Hide then region:Hide() end
    end
    if sb.SetWidth then sb:SetWidth(8) end
    local trackTex = sb.__bzTrackTex
    if not trackTex and sb.CreateTexture then
        trackTex = sb:CreateTexture(nil, "BACKGROUND")
        trackTex:SetPoint("TOP", sb, "TOP", 0, 0)
        trackTex:SetPoint("BOTTOM", sb, "BOTTOM", 0, 0)
        trackTex:SetWidth(8)
        sb.__bzTrackTex = trackTex
    end
    local thumbTex = sb.__bzThumbTex
    if not thumbTex and sb.CreateTexture then
        local oldThumb = sb.ThumbTexture or (sb.GetThumbTexture and sb:GetThumbTexture())
        if oldThumb and oldThumb.SetAlpha then oldThumb:SetAlpha(0) end
        thumbTex = sb:CreateTexture(nil, "OVERLAY")
        thumbTex:SetSize(6, 32)
        if sb.SetThumbTexture then pcall(sb.SetThumbTexture, sb, thumbTex) end
        sb.__bzThumbTex = thumbTex
    end
    if trackTex and thumbTex then
        pcall(ns.Skin.Scroll, trackTex, thumbTex)
    end
end

local function buildNeverCleanseEditor()
    if neverCleanseWin then return neverCleanseWin end
    local f = CreateFrame("Frame", "BayzUIBuffDispelNeverCleanse", UIParent, "BackdropTemplate")
    f:SetSize(400, 430)
    f:SetPoint("CENTER", UIParent, "CENTER", 40, 20)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    ns.UIKit:ApplyBackdrop(f, 1, 1)
    f:SetBackdropColor(0.071, 0.094, 0.122, 0.97)
    f:SetBackdropBorderColor(0.204, 0.298, 0.357, 1)
    local lookWin = rawget(_G, "BayzUILook")
    if type(lookWin) == "table" and type(lookWin.Panel) == "function" then
        pcall(lookWin.Panel, f, "window")
    elseif ns.Skin then
        ns.Skin.Window(f)
    end
    if type(lookWin) == "table" and type(lookWin.WindowRim) == "function" then
        pcall(lookWin.WindowRim, f, ACCENT)
    end
    f:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "BayzUIBuffDispelNeverCleanse") end
    local pad = ns.GamePad or rawget(_G, "BayzUI_GamePad")
    if type(pad) == "table" then
        if type(pad.KeepOnScreen) == "function" then pcall(pad.KeepOnScreen, f) end
        if type(pad.RegisterWindow) == "function" then pcall(pad.RegisterWindow, f, { close = function() f:Hide() end }) end
    end

    local top = CreateFrame("Frame", nil, f, "BackdropTemplate")
    top:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    top:SetHeight(42)
    top:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    top:SetBackdropColor(0.114, 0.157, 0.192, 0.98)
    top:EnableMouse(true)
    top:RegisterForDrag("LeftButton")
    top:SetScript("OnDragStart", function() f:StartMoving() end)
    top:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    local accent = top:CreateTexture(nil, "ARTWORK")
    accent:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
    accent:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", 0, 0)
    accent:SetPoint("BOTTOMRIGHT", top, "BOTTOMRIGHT", 0, 0)
    accent:SetHeight(2)
    if ns.Skin then ns.Skin.Header(top, accent) end

    local icon = top:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", 12, 0)
    icon:SetTexture(ICON_PATH)

    local title = top:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
    f.title = title

    local close = CreateFrame("Button", nil, top, "BackdropTemplate")
    close:SetSize(22, 22)
    close:SetPoint("RIGHT", top, "RIGHT", -10, 0)
    ns.UIKit:ApplyBackdrop(close)
    close.label = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    close.label:SetPoint("CENTER")
    close.label:SetText("X")
    if ns.Skin then ns.Skin.Button(close, "red") end
    local look = rawget(_G, "BayzUILook")
    if type(look) == "table" and type(look.ControlIcon) == "function" then
        pcall(look.ControlIcon, close, "close", 14, close.label, true)
    end
    close:SetScript("OnClick", function() f:Hide() end)

    local addBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    addBtn:SetSize(74, 26)
    addBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -52)
    ns.UIKit:ApplyBackdrop(addBtn)
    addBtn.label = addBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    addBtn.label:SetPoint("CENTER")
    if ns.Skin then ns.Skin.Button(addBtn, "green") end
    f.addBtn = addBtn

    local inputWrap = CreateFrame("Frame", nil, f, "BackdropTemplate")
    inputWrap:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -52)
    inputWrap:SetPoint("RIGHT", addBtn, "LEFT", -8, 0)
    inputWrap:SetHeight(26)
    ns.UIKit:ApplyBackdrop(inputWrap)
    if ns.Skin then ns.Skin.Input(inputWrap) end
    local input = CreateFrame("EditBox", nil, inputWrap)
    input:SetAutoFocus(false)
    input:SetNumeric(true)
    input:SetFontObject(GameFontHighlightSmall)
    input:SetTextColor(0.929, 0.957, 0.969)
    input:SetPoint("TOPLEFT", 8, -2)
    input:SetPoint("BOTTOMRIGHT", -8, 2)
    local ph = input:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ph:SetPoint("LEFT", 2, 0)
    f.input, f.ph = input, ph

    local previewIcon = f:CreateTexture(nil, "ARTWORK")
    previewIcon:SetSize(16, 16)
    previewIcon:SetPoint("TOPLEFT", inputWrap, "BOTTOMLEFT", 2, -6)
    previewIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    previewIcon:Hide()
    local previewText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewText:SetPoint("LEFT", previewIcon, "RIGHT", 6, 0)
    previewText:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    previewText:SetJustifyH("LEFT")
    previewText:SetWordWrap(false)
    f.previewIcon, f.previewText = previewIcon, previewText

    local listBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -104)
    listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 48)
    ns.UIKit:ApplyBackdrop(listBox)
    if ns.Skin then ns.Skin.Input(listBox) end
    local scroll = CreateFrame("ScrollFrame", nil, listBox, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    skinScrollBar(scroll)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(330, 10)
    scroll:SetScrollChild(content)
    local empty = listBox:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("CENTER")
    f.scroll, f.content, f.empty, f.rows = scroll, content, empty, {}

    local done = CreateFrame("Button", nil, f, "BackdropTemplate")
    done:SetSize(96, 26)
    done:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
    ns.UIKit:ApplyBackdrop(done)
    done.label = done:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    done.label:SetPoint("CENTER")
    if ns.Skin then ns.Skin.Button(done, "steel") end
    done:SetScript("OnClick", function() f:Hide() end)
    f.done = done

    local function updatePreview()
        local raw = (input:GetText() or ""):match("^%s*(.-)%s*$") or ""
        ph:SetShown(raw == "" and not input:HasFocus())
        local id = tonumber(raw)
        if not id or id <= 0 then
            previewIcon:Hide()
            previewText:SetText("")
            return
        end
        local name, ic = lookupSpellPreview(id)
        previewIcon:SetTexture(ic)
        previewIcon:Show()
        if name then
            previewText:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B)
            previewText:SetText(name .. "  |cff8A9BA8(#" .. tostring(id) .. ")|r")
        else
            previewText:SetTextColor(0.906, 0.486, 0.439)
            previewText:SetText(ns:L("NC_UNKNOWN_SPELL") .. " (#" .. tostring(id) .. ")")
        end
    end

    local function doAdd()
        local id = tonumber((input:GetText() or ""):match("^%s*(%d+)%s*$") or "")
        if not id or id <= 0 then
            previewIcon:Hide()
            previewText:SetTextColor(0.906, 0.486, 0.439)
            previewText:SetText(ns:L("NC_INVALID_ID"))
            return
        end
        if ns.Auras and ns.Auras.AddNeverCleanse then
            ns.Auras.AddNeverCleanse(id)
        end
        input:SetText("")
        updatePreview()
        f.Refresh()
        ns:RefreshSettingsTexts()
    end

    addBtn:SetScript("OnClick", doAdd)
    input:SetScript("OnEnterPressed", doAdd)
    input:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    input:SetScript("OnTextChanged", updatePreview)
    input:SetScript("OnEditFocusGained", function() ph:Hide() end)
    input:SetScript("OnEditFocusLost", updatePreview)

    function f.Refresh()
        f.title:SetText(ns:L("NC_TITLE"))
        f.ph:SetText(ns:L("NC_PLACEHOLDER"))
        f.addBtn.label:SetText(ns:L("NC_ADD"))
        f.done.label:SetText(ns:L("NC_CLOSE"))
        updatePreview()

        local items = (ns.Auras and ns.Auras.ListNeverCleanse) and ns.Auras.ListNeverCleanse() or {}
        local rowH = 30
        local width = math.max(260, f.scroll:GetWidth() or 330)
        f.content:SetWidth(width)
        local used = 0
        for i, item in ipairs(items) do
            used = i
            local row = f.rows[i]
            if not row then
                row = CreateFrame("Frame", nil, f.content)
                row:SetHeight(rowH - 2)
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(20, 20)
                row.icon:SetPoint("LEFT", 4, 0)
                row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                row.del = CreateFrame("Button", nil, row, "BackdropTemplate")
                row.del:SetSize(64, 22)
                row.del:SetPoint("RIGHT", -2, 0)
                ns.UIKit:ApplyBackdrop(row.del)
                row.del.label = row.del:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.del.label:SetPoint("CENTER")
                if ns.Skin then ns.Skin.Button(row.del, "red") end
                row.del:SetScript("OnClick", function(s)
                    if s.spellID and ns.Auras and ns.Auras.RemoveNeverCleanse then
                        ns.Auras.RemoveNeverCleanse(s.spellID)
                        f.Refresh()
                        ns:RefreshSettingsTexts()
                    end
                end)
                row.tag = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                row.tag:SetPoint("RIGHT", -6, 0)
                row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
                row.name:SetPoint("RIGHT", row.del, "LEFT", -6, 0)
                row.name:SetJustifyH("LEFT")
                row.name:SetWordWrap(false)
                if ns.Skin then ns.Skin.Row(row, false) end
                f.rows[i] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -(i - 1) * rowH)
            row:SetPoint("TOPRIGHT", f.content, "TOPRIGHT", 0, -(i - 1) * rowH)
            row.icon:SetTexture(item.icon or 134400)
            local label = (item.name or ns:L("NC_UNKNOWN_SPELL")) .. " |cff8A9BA8(#" .. tostring(item.id) .. ")|r"
            row.name:SetText(label)
            if item.builtin then
                row.del:Hide()
                row.tag:SetText("[" .. ns:L("NC_BUILTIN") .. "]")
                row.tag:Show()
            else
                row.tag:Hide()
                row.del.spellID = item.id
                row.del.label:SetText(ns:L("NC_DELETE"))
                row.del:Show()
            end
            row:Show()
        end
        for i = used + 1, #f.rows do f.rows[i]:Hide() end
        f.content:SetHeight(math.max(used * rowH, 1))
        f.empty:SetText(ns:L("NC_EMPTY"))
        f.empty:SetShown(used == 0)
    end

    f:SetScript("OnShow", function() f.Refresh() end)
    neverCleanseWin = f
    return f
end

function SettingsDialog.OpenNeverCleanseEditor()
    local f = buildNeverCleanseEditor()
    f:Show()
    f:Raise()
    f.Refresh()
    return f
end

local function ensureWindow()
    if settingsWin then return settingsWin end
    local lib = rawget(_G, "BayzUISettings")
    if type(lib) ~= "table" or type(lib.New) ~= "function" then return nil end

    local langOptions = function()
        local out = {}
        for i, item in ipairs(ns.SUPPORTED_LANGS or {}) do
            out[i] = { value = item.code, text = item.label }
        end
        return out
    end

    local soundOptions = function()
        local out = {}
        for i, item in ipairs(ns.ALERT_SOUNDS or {}) do
            out[i] = { value = item.key, text = ns:L(item.labelKey) }
        end
        return out
    end

    local raidGroupOptions = function()
        local out = {}
        for g = 1, 8 do
            out[g] = { value = g, text = format(ns:L("RAID_GROUP_FMT"), g) }
        end
        return out
    end

    local function boardCheck(dbKey, labelKey, after)
        return {
            kind = "toggle",
            key = dbKey,
            text = function() return ns:L(labelKey) end,
            get = function() return BayzUI_BuffDispelDB and BayzUI_BuffDispelDB[dbKey] and true or false end,
            set = function(on)
                if not BayzUI_BuffDispelDB then return end
                BayzUI_BuffDispelDB[dbKey] = on and true or false
                if dbKey == "growUp" then BayzUI_BuffDispelDB.manualHeight = nil end
                if dbKey == "combatSoundAlert" or dbKey == "soundAlert" then
                    Kit.Defer("BayzUI-BuffDispel.sounds", ns.Engine.UpdateAuraSounds)
                end
                if after then after(on) end
                ns.OnSettingChanged()
                ns:RefreshSettingsTexts()
            end,
        }
    end

    local function reminderCheck(dbKey, labelKey, tipKey, hidden)
        return {
            kind = "toggle",
            key = dbKey,
            hidden = hidden,
            text = function() return ns:L(labelKey) end,
            tip = function() return ns:L(tipKey) end,
            get = function() return ns.Setting(dbKey) ~= false end,
            set = function(on)
                if not BayzUI_BuffDispelDB then return end
                BayzUI_BuffDispelDB[dbKey] = on and true or false
                if ns.Reminders then ns.Reminders.Update() end
            end,
        }
    end

    local function learnableCount()
        if not (ns.TrainerSpells and type(ns.TrainerSpells.BuildView) == "function") then return 0 end
        local ok, view = pcall(ns.TrainerSpells.BuildView)
        return (ok and type(view) == "table" and tonumber(view.availableCount)) or 0
    end

    local function liveStatusText()
        local missingBuffs, dispDebuffs = 0, 0
        if ns.Planner and type(ns.Planner.states) == "table" then
            for _, st in pairs(ns.Planner.states) do
                if type(st) == "table" and st.exists and not st.dead then
                    if st.plan and type(st.plan.missing) == "table" then
                        missingBuffs = missingBuffs + #st.plan.missing
                    end
                    if st.topDebuff ~= nil then
                        dispDebuffs = dispDebuffs + 1
                    end
                end
            end
        end
        local minReagent = nil
        if ns.Book and type(ns.Book.LearnedBuffs) == "function" and type(ns.Book.GroupReagent) == "function" and type(ns.Book.ReagentInfo) == "function" then
            local seen = {}
            for _, def in ipairs(ns.Book.LearnedBuffs()) do
                local grp = def and def.highestGroup
                local rID = grp and ns.Book.GroupReagent(grp.id)
                if rID and not seen[rID] and not (ns.Book.ReagentWaived and ns.Book.ReagentWaived(rID)) then
                    seen[rID] = true
                    local _, cnt = ns.Book.ReagentInfo(rID)
                    cnt = tonumber(cnt) or 0
                    if minReagent == nil or cnt < minReagent then minReagent = cnt end
                end
            end
        end
        local reagentBadge
        if minReagent ~= nil and minReagent < 10 then
            reagentBadge = "|cffE0635C" .. format(ns:L("KPI_REAGENT_LOW"), minReagent) .. "|r"
        else
            reagentBadge = "|cff56C896" .. ns:L("KPI_REAGENT_OK") .. "|r"
        end
        local learnN = learnableCount()
        local learnBadge = learnN > 0
            and ("|cffFFD83A" .. format(ns:L("KPI_TRAINER"), learnN) .. "|r")
            or ("|cff8A9BA8" .. ns:L("KPI_TRAINER_ZERO") .. "|r")
        local db = BayzUI_BuffDispelDB
        local shownBadge = (not db or db.showBoard ~= false)
            and ("|cff56C896" .. ns:L("KPI_SHOWN") .. "|r")
            or ("|cff8A9BA8" .. ns:L("KPI_HIDDEN") .. "|r")
        local lockBadge = (db and db.lockBoard)
            and ("|cff56C896" .. ns:L("KPI_LOCKED") .. "|r")
            or ("|cffF8A51C" .. ns:L("KPI_UNLOCKED") .. "|r")
        local combatBadge = Kit.InCombat()
            and ("|cffE0635C" .. ns:L("KPI_COMBAT") .. "|r")
            or ("|cff56C896" .. ns:L("KPI_SAFE") .. "|r")
        local missColor = missingBuffs > 0 and "|cffF8A51C" or "|cff56C896"
        local debColor = dispDebuffs > 0 and "|cffE0635C" or "|cff56C896"
        return missColor .. format(ns:L("KPI_MISSING"), missingBuffs) .. "|r  ·  "
            .. debColor .. format(ns:L("KPI_DEB"), dispDebuffs) .. "|r  ·  "
            .. reagentBadge .. "  ·  " .. learnBadge .. "\n"
            .. shownBadge .. "  ·  " .. lockBadge .. "  ·  " .. combatBadge
    end

    local function playTestAlert(w)
        local key = ns.Setting("alertSound") or "RAID_WARNING"
        local kit = ns.Engine and ns.Engine.ResolveSoundKitID and ns.Engine.ResolveSoundKitID(key) or 8959
        if type(PlaySound) == "function" then pcall(PlaySound, kit, "Master") end
        local board = ns.Board and ns.Board.frame
        if board and board.SetAlpha and board:IsShown() then
            local prev = board:GetAlpha() or 1
            board:SetAlpha(0.35)
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.18, function() if board.SetAlpha then board:SetAlpha(prev) end end)
            else
                board:SetAlpha(prev)
            end
        end
        local label = key
        for _, item in ipairs(ns.ALERT_SOUNDS or {}) do
            if item.key == key then label = ns:L(item.labelKey) break end
        end
        if w and w.Notice then w:Notice(format(ns:L("MSG_ALERT_TESTED"), label)) end
    end

    local function applyPreset(kind, w)
        if not BayzUI_BuffDispelDB then return end
        local db = BayzUI_BuffDispelDB
        local nameKey = "PRESET_SOLO"
        if kind == "solo" then
            db.showSolo, db.showTarget, db.keepTargetCell, db.showPets = true, true, false, true
            db.groupBuffAuto = false
            db.columns, db.cellSize = 5, 32
        elseif kind == "dungeon" then
            nameKey = "PRESET_DUNGEON"
            db.showSolo, db.showTarget, db.keepTargetCell, db.showPets = true, false, false, true
            db.groupBuffAuto, db.soundAlert, db.combatSoundAlert = true, true, true
            db.columns, db.cellSize = 5, 30
        elseif kind == "raid" then
            nameKey = "PRESET_RAID"
            db.showSolo, db.showTarget, db.keepTargetCell, db.showPets = false, false, true, false
            db.groupBuffAuto, db.soundAlert, db.combatSoundAlert = true, true, true
            db.columns, db.raidCellSize = 5, 24
        end
        db.manualWidth, db.manualHeight = nil, nil
        if ns.Engine then
            ns.Engine.soundsDirty = true
            Kit.Defer("BayzUI-BuffDispel.sounds", ns.Engine.UpdateAuraSounds)
        end
        ns.OnSettingChanged()
        if w and w.Notice then
            local msg = format(ns:L("MSG_PRESET_APPLIED"), ns:L(nameKey))
            if Kit.InCombat() then msg = msg .. " · " .. ns:L("MSG_AFTER_COMBAT") end
            w:Notice(msg)
        end
    end

    settingsWin = lib.New({
        name = "BayzUIBuffDispelSettings",
        title = function() return ns:L("SETTINGS_TITLE") end,
        subtitle = function() return ns:L("SETTINGS_SUBTITLE") end,
        icon = ICON_PATH,
        accent = ACCENT,
        text = tr,
        place = function() return BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.settingsPoint end,
        onMove = function(p, rp, x, y)
            if BayzUI_BuffDispelDB then BayzUI_BuffDispelDB.settingsPoint = { p, rp, x, y } end
        end,
        onShow = function()
            ns.settingsFrame = settingsProxy
            if ns.Board and ns.Board.Wake then ns.Board.Wake() end
        end,
        onHide = function()
            if ns.Board and ns.Board.Wake then ns.Board.Wake() end
        end,
        tabs = {
            {
                key = "spells",
                text = function() return ns:L("TAB_SPELLS") end,
                sections = {
                    {
                        column = 1,
                        text = function() return ns:L("SEC_STATUS") end,
                        rows = {
                            { kind = "note", key = "liveStatus", lines = 2, text = liveStatusText },
                        },
                    },
                    {
                        column = 1,
                        text = function() return ns:L("SECTION_GENERAL") end,
                        rows = {
                            boardCheck("smartBuff", "OPT_SMART_BUFF"),
                            boardCheck("autoDownrank", "OPT_AUTO_DOWNRANK"),
                            { kind = "toggle", key = "upgradeLowerRankBuff",
                                text = function() return ns:L("OPT_UPGRADE_LOWER_RANK") end,
                                tip = function() return ns:L("TIP_UPGRADE_LOWER_RANK") end,
                                get = function() return ns.Setting("upgradeLowerRankBuff") ~= false end,
                                set = function(on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.upgradeLowerRankBuff = on and true or false
                                    ns.OnSettingChanged()
                                end },
                            { kind = "toggle", key = "sleepingBagReminder",
                                text = function() return ns:L("OPT_SLEEPING_BAG") end,
                                tip = function() return ns:L("TIP_SLEEPING_BAG") end,
                                get = function() return ns.Setting("sleepingBagReminder") ~= false end,
                                set = function(on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.sleepingBagReminder = on and true or false
                                    if ns.Auras and ns.Auras.UpdateSleepingBagBanner then ns.Auras.UpdateSleepingBagBanner() end
                                end },
                            reminderCheck("manaGemReminder", "OPT_MANA_GEM", "TIP_MANA_GEM",
                                function() return ns.PlayerClass() ~= "MAGE" end),
                            reminderCheck("scrollReminder", "OPT_SCROLL", "TIP_SCROLL"),
                            boardCheck("spellUprank", "OPT_SPELL_UPRANK"),
                            boardCheck("trackSecondBuff", "OPT_TRACK_SECOND_BUFF"),
                            boardCheck("groupBuffAuto", "OPT_GROUP_BUFF_AUTO"),
                            { kind = "toggle", key = "pvpContagionGuard",
                                text = function() return ns:L("OPT_PVP_GUARD") end,
                                tip = function() return ns:L("TIP_PVP_GUARD") end,
                                get = function() return ns.Setting("pvpContagionGuard") ~= false end,
                                set = function(on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.pvpContagionGuard = on and true or false
                                    ns.OnSettingChanged()
                                end },
                            { kind = "toggle", key = "combatBuffEstimate",
                                text = function() return ns:L("OPT_COMBAT_BUFF_EST") end,
                                tip = function() return ns:L("TIP_COMBAT_BUFF_EST") end,
                                get = function() return ns.Setting("combatBuffEstimate") ~= false end,
                                set = function(on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.combatBuffEstimate = on and true or false
                                end },
                            { kind = "number", key = "expiringMinutes",
                                text = function() return ns:L("OPT_EXPIRING") end,
                                tip = function() return ns:L("TIP_EXPIRING") end,
                                min = 0, max = 10, step = 1, bigStep = 2,
                                get = function() return (BayzUI_BuffDispelDB and tonumber(BayzUI_BuffDispelDB.expiringMinutes)) or 0 end,
                                format = function(v)
                                    return v > 0 and format(ns:L("OPT_EXPIRING_VALUE"), v) or ns:L("OPT_EXPIRING_OFF")
                                end,
                                set = function(v)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.expiringMinutes = v
                                    ns.Engine.MarkAll()
                                    ns.Cells.Dirty()
                                end },
                        },
                    },
                    {
                        column = 1,
                        text = function() return ns:L("SEC_ALERTS") end,
                        rows = {
                            boardCheck("stopcastDispel", "OPT_STOPCAST_DISPEL"),
                            boardCheck("soundAlert", "OPT_SOUND_ALERT"),
                            boardCheck("combatSoundAlert", "OPT_COMBAT_SOUND"),
                            { kind = "choice", key = "alertSound", list = true,
                                text = function() return ns:L("OPT_ALERT_SOUND") end,
                                tip = function() return ns:L("TIP_ALERT_SOUND") end,
                                options = soundOptions,
                                get = function() return ns.Setting("alertSound") or "RAID_WARNING" end,
                                set = function(val)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.alertSound = val
                                    if ns.Engine and ns.Engine.ResolveSoundKitID then
                                        local kit = ns.Engine.ResolveSoundKitID(val)
                                        if type(PlaySound) == "function" then pcall(PlaySound, kit, "Master") end
                                        ns.Engine.soundsDirty = true
                                        Kit.Defer("BayzUI-BuffDispel.sounds", function() ns.Engine.UpdateAuraSounds(true) end)
                                    end
                                end },
                        },
                    },
                    {
                        column = 2,
                        text = function() return ns:L("SEC_QUICK") end,
                        rows = {
                            { kind = "action", key = "testAlert",
                                text = function() return ns:L("BTN_TEST_ALERT") end,
                                tip = function() return ns:L("TIP_TEST_ALERT") end,
                                run = function(w) playTestAlert(w) end },
                            { kind = "action", key = "presetSolo",
                                text = function() return ns:L("PRESET_SOLO") end,
                                tip = function() return ns:L("TIP_PRESET_SOLO") end,
                                run = function(w) applyPreset("solo", w) end },
                            { kind = "action", key = "presetDungeon",
                                text = function() return ns:L("PRESET_DUNGEON") end,
                                tip = function() return ns:L("TIP_PRESET_DUNGEON") end,
                                run = function(w) applyPreset("dungeon", w) end },
                            { kind = "action", key = "presetRaid",
                                text = function() return ns:L("PRESET_RAID") end,
                                tip = function() return ns:L("TIP_PRESET_RAID") end,
                                run = function(w) applyPreset("raid", w) end },
                        },
                    },
                    {
                        column = 2,
                        text = function() return ns:L("SECTION_SPELLS") end,
                        rows = {
                            { kind = "action", key = "slot1",
                                text = function() return slotSummary(1) end,
                                tip = function() return ns:L("TIP_BUFF_SLOT1") end,
                                run = function() ns:CycleSelectedBuffSlot(1) end },
                            { kind = "action", key = "slot2",
                                text = function() return slotSummary(2) end,
                                tip = function() return ns:L("TIP_BUFF_SLOT2") end,
                                run = function() ns:CycleSelectedBuffSlot(2) end },
                            { kind = "note", key = "learnedBox", lines = 2, text = learnedSummary },
                            { kind = "note", key = "raidGroupTitle", lines = 1,
                                text = function() return ns:L("OPT_RAID_GROUPS") end },
                            { kind = "multi", key = "raidGroups", columns = 4,
                                tip = function() return ns:L("TIP_RAID_GROUPS") end,
                                options = raidGroupOptions,
                                get = function(g)
                                    local groups = BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.raidGroups
                                    return not (type(groups) == "table" and groups[g] == false)
                                end,
                                set = function(g, on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.raidGroups = BayzUI_BuffDispelDB.raidGroups or {}
                                    BayzUI_BuffDispelDB.raidGroups[g] = on and true or false
                                    if ns.Engine then
                                        ns.Engine.soundsDirty = true
                                        Kit.Defer("BayzUI-BuffDispel.sounds", ns.Engine.UpdateAuraSounds)
                                    end
                                    ns.OnSettingChanged()
                                end },
                            { kind = "action", key = "neverCleanseEditor",
                                text = function()
                                    local n = (ns.Auras and ns.Auras.ListNeverCleanse) and #ns.Auras.ListNeverCleanse() or 0
                                    return format(ns:L("BTN_NEVER_CLEANSE"), n)
                                end,
                                tip = function() return ns:L("TIP_NEVER_CLEANSE") end,
                                run = function() SettingsDialog.OpenNeverCleanseEditor() end },
                        },
                    },
                },
            },
            {
                key = "layout",
                text = function() return ns:L("TAB_LAYOUT") end,
                sections = {
                    {
                        column = 1,
                        text = function() return ns:L("SECTION_CONTROLS") end,
                        rows = {
                            { kind = "choice", key = "lang", list = true,
                                text = function() return ns:L("OPT_LANGUAGE") end,
                                options = langOptions,
                                get = function() return (BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.lang) or "Auto" end,
                                set = function(code)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.lang = code
                                    ns:RefreshAllUI()
                                end },
                            { kind = "toggle", key = "showBoard",
                                text = function() return ns:L("OPT_SHOW_BOARD") end,
                                get = function() return BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.showBoard ~= false end,
                                set = function(on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.showBoard = on and true or false
                                    if Kit.InCombat() then ns.Print(ns:L("MSG_AFTER_COMBAT")) end
                                    ns.Board.Layout()
                                end },
                            { kind = "toggle", key = "lockBoard",
                                text = function() return ns:L("OPT_LOCK_BOARD") end,
                                get = function() return BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.lockBoard and true or false end,
                                set = function(on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.lockBoard = on and true or false
                                    ns.Board.Layout()
                                    ns.Board.ShowHoverUI(false)
                                end },
                            boardCheck("showSolo", "OPT_SHOW_SOLO"),
                            boardCheck("showTarget", "OPT_SHOW_TARGET"),
                            boardCheck("keepTargetCell", "OPT_KEEP_TARGET_CELL"),
                            boardCheck("showPets", "OPT_SHOW_PETS"),
                            boardCheck("growUp", "OPT_GROW_UP"),
                            boardCheck("raidSideBySide", "OPT_RAID_SIDE"),
                            { kind = "toggle", key = "fade",
                                text = function() return ns:L("OPT_FADE") end,
                                get = function() return BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.fade and true or false end,
                                set = function(on)
                                    if BayzUI_BuffDispelDB then BayzUI_BuffDispelDB.fade = on and true or false end
                                    ns.Board.Wake()
                                end },
                            { kind = "number", key = "cellSize",
                                text = function() return ns:L("OPT_SIZE") end,
                                min = 20, max = 64, step = 2, bigStep = 4,
                                get = function() return (BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.cellSize) or 30 end,
                                set = function(v)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.cellSize = v
                                    BayzUI_BuffDispelDB.manualWidth, BayzUI_BuffDispelDB.manualHeight = nil, nil
                                    ns.OnSettingChanged()
                                    ns.Board.RefreshAll()
                                end },
                            { kind = "number", key = "raidCellSize",
                                text = function() return ns:L("OPT_RAID_SIZE") end,
                                min = 20, max = 64, step = 2, bigStep = 4,
                                get = function() return (BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.raidCellSize) or 24 end,
                                set = function(v)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.raidCellSize = v
                                    BayzUI_BuffDispelDB.manualWidth, BayzUI_BuffDispelDB.manualHeight = nil, nil
                                    ns.OnSettingChanged()
                                    ns.Board.RefreshAll()
                                end },
                            { kind = "number", key = "columns",
                                text = function() return ns:L("OPT_COLUMNS") end,
                                min = 1, max = 10, step = 1, bigStep = 2,
                                get = function() return (BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.columns) or 5 end,
                                set = function(v)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.columns = v
                                    BayzUI_BuffDispelDB.manualWidth, BayzUI_BuffDispelDB.manualHeight = nil, nil
                                    ns.OnSettingChanged()
                                    ns.Board.RefreshAll()
                                end },
                            { kind = "number", key = "opacity",
                                text = function() return ns:L("OPT_OPACITY") end,
                                min = 30, max = 100, step = 10, bigStep = 20,
                                get = function() return floor(((BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.opacity) or 1) * 100 + 0.5) end,
                                format = function(v) return tostring(v) .. "%" end,
                                set = function(v)
                                    if BayzUI_BuffDispelDB then BayzUI_BuffDispelDB.opacity = v / 100 end
                                    if ns.Board.ApplyOpacity then ns.Board.ApplyOpacity() else ns.Board.Wake() end
                                end },
                        },
                    },
                    {
                        column = 2,
                        text = function() return ns:L("SECTION_TOOLS") end,
                        rows = {
                            { kind = "toggle", key = "levelUpSpellNotice",
                                text = function() return ns:L("OPT_LEVELUP_NOTICE") end,
                                get = function() return BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.levelUpSpellNotice ~= false end,
                                set = function(on)
                                    if BayzUI_BuffDispelDB then BayzUI_BuffDispelDB.levelUpSpellNotice = on and true or false end
                                end },
                            { kind = "toggle", key = "spellbookDock",
                                text = function() return ns:L("OPT_SPELLBOOK_DOCK") end,
                                get = function() return BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.spellbookDock ~= false end,
                                set = function(on)
                                    if BayzUI_BuffDispelDB then BayzUI_BuffDispelDB.spellbookDock = on and true or false end
                                    if ns.UpdateSpellbookPanel then ns:UpdateSpellbookPanel() end
                                end },
                            { kind = "action", key = "spellsByLevel", tone = "green",
                                text = function()
                                    local n = learnableCount()
                                    local base = ns:L("BTN_SPELLS_BY_LEVEL")
                                    return n > 0 and (base .. " |cffFFD83A(+" .. tostring(n) .. ")|r") or base
                                end,
                                run = function() if ns.ToggleSpellsByLevel then ns:ToggleSpellsByLevel() end end },
                            { kind = "action", key = "groupCheck",
                                text = function() return ns:L("BTN_RUN_GROUP_CHECK") end,
                                tip = function() return ns:L("CHECK_TIP") end,
                                run = function()
                                    if ns.Planner and ns.Planner.RunGroupCheck then
                                        ns.Planner.RunGroupCheck(Kit.Bool(ns.Ask(IsShiftKeyDown)) == true)
                                    end
                                end },
                            { kind = "action", key = "createMacros",
                                text = function() return ns:L("BTN_CREATE_MACROS") end,
                                tip = function() return ns:L("TIP_CREATE_MACROS") end,
                                run = function()
                                    if ns.Sequence and ns.Sequence.CreateGeneralMacros then ns.Sequence.CreateGeneralMacros() end
                                end },
                            { kind = "action", key = "expandAll",
                                text = function() return ns:L("BTN_EXPAND") end,
                                run = function()
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.barCollapsed = false
                                    BayzUI_BuffDispelDB.collapsedGroups = { buff = false, cleanse = false }
                                    if Kit.InCombat() then ns.Print(ns:L("MSG_AFTER_COMBAT")) end
                                    ns.Board.Layout()
                                end },
                            { kind = "action", key = "collapseAll",
                                text = function() return ns:L("BTN_COLLAPSE") end,
                                run = function()
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.collapsedGroups = { buff = true, cleanse = true }
                                    if Kit.InCombat() then ns.Print(ns:L("MSG_AFTER_COMBAT")) end
                                    ns.Board.Layout()
                                end },
                            { kind = "action", key = "refreshSpells",
                                text = function() return ns:L("BTN_REFRESH") end,
                                run = function()
                                    ns.Engine.SpellsChanged()
                                    ns.OnSettingChanged()
                                end },
                            { kind = "action", key = "resetPos", tone = "steel",
                                text = function() return ns:L("BTN_RESET_POS") end,
                                run = function(w)
                                    if Kit.InCombat() then
                                        if w and w.Notice then w:Notice(ns:L("MSG_COMBAT_BLOCKED")) end
                                        ns.Print(ns:L("MSG_COMBAT_BLOCKED"))
                                        return
                                    end
                                    if BayzUI_BuffDispelDB then BayzUI_BuffDispelDB.settingsPoint = nil end
                                    ns.Board.ResetPosition()
                                    if w then w:ResetPlace() end
                                    ns.Print(ns:L("MSG_POS_RESET"))
                                end },
                            { kind = "donate", key = "donate", run = function() ns:ShowDonatePopup() end },
                        },
                    },
                },
            },
        },
    })
    ns.settingsFrame = settingsProxy
    return settingsWin
end

function ns:CreateSettingsWindow()
    ensureWindow()
    return settingsProxy
end

function ns:RefreshSettingsTexts()
    if settingsWin then settingsWin:Refresh() end
    if neverCleanseWin and neverCleanseWin:IsShown() and neverCleanseWin.Refresh then neverCleanseWin.Refresh() end
end

function ns:ToggleSettingsWindow()
    local w = ensureWindow()
    if w then w:Toggle() end
end

function ns:RegisterBlizzardCanvasLauncher()
    if canvasHandle then return end
    local lib = rawget(_G, "BayzUISettings")
    if type(lib) == "table" and type(lib.RegisterCanvas) == "function" then
        canvasHandle = lib.RegisterCanvas({
            name = "BayzUI - Buff & Dispel",
            frameName = "BayzUIBuffDispelCanvasPanel",
            icon = ICON_PATH,
            accent = ACCENT,
            command = "/bzbd",
            text = tr,
            desc = function() return ns:L("CANVAS_DESC") end,
            openText = function() return ns:L("CANVAS_OPEN_BTN") end,
            mainText = function() return ns:L("CANVAS_SPELLS_BTN") end,
            onOpen = function() ns:ToggleSettingsWindow() end,
            onMain = function() if ns.ToggleSpellsByLevel then ns:ToggleSpellsByLevel() end end,
            hint = function() return ns:L("CANVAS_SLASH_INFO") end,
        })
    end
end

function ns:RefreshAllUI()
    local board = ns.Board.frame
    if board then
        board.title:SetText(self:L("BOARD_TITLE"))
        ns.Board.Layout()
    end
    if canvasHandle and canvasHandle.Refresh then canvasHandle.Refresh() end
    self:RefreshSettingsTexts()
    ns.Board.RefreshAll()
    if self.RefreshSpellsByLevel then self:RefreshSpellsByLevel() end
end

function ns:InitUI()
    ensureWindow()
    self:RegisterBlizzardCanvasLauncher()
    self:RefreshAllUI()
end

SLASH_BAYZUIBUFFDISPEL1 = "/bzbd"
SLASH_BAYZUIBUFFDISPEL2 = "/buffdispel"
SLASH_BAYZUIBUFFDISPEL3 = "/버프해제"
SLASH_BAYZUIBUFFDISPEL4 = "/해제"
SlashCmdList["BAYZUIBUFFDISPEL"] = function(msg)
    local cmd = string.lower((tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")))
    if cmd == "board" or cmd == "toggle" then
        if BayzUI_BuffDispelDB then
            BayzUI_BuffDispelDB.showBoard = not BayzUI_BuffDispelDB.showBoard
            if Kit.InCombat() then ns.Print(ns:L("MSG_AFTER_COMBAT")) end
            ns:RefreshAllUI()
        end
    elseif cmd == "lock" then
        if BayzUI_BuffDispelDB then
            BayzUI_BuffDispelDB.lockBoard = not BayzUI_BuffDispelDB.lockBoard
            ns:RefreshAllUI()
            ns.Print(ns:L(BayzUI_BuffDispelDB.lockBoard and "MSG_LOCKED" or "MSG_UNLOCKED"))
            if Kit.InCombat() then ns.Print(ns:L("MSG_AFTER_COMBAT")) end
        end
    elseif cmd == "spells" or cmd == "spell" or cmd == "주문" or cmd == "스킬" then
        if ns.ToggleSpellsByLevel then ns:ToggleSpellsByLevel() end
    elseif cmd == "check" or cmd == "점검" or cmd == "report" or cmd == "보고" then
        if ns.Planner and ns.Planner.RunGroupCheck then
            ns.Planner.RunGroupCheck(cmd == "report" or cmd == "보고")
        end
    elseif cmd == "donate" or cmd == "후원" then
        ns:ShowDonatePopup()
    elseif cmd == "help" or cmd == "?" then
        ns.Print(ns:L("MSG_HELP"))
    elseif cmd == "reset" then
        if Kit.InCombat() then
            ns.Print(ns:L("MSG_COMBAT_BLOCKED"))
            return
        end
        ns.Board.ResetPosition()
        ns:RefreshAllUI()
        ns.Print(ns:L("MSG_POS_RESET"))
    else
        ns:ToggleSettingsWindow()
    end
end
