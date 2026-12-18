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

local settingsWin, canvasHandle

local function tr(ko, en)
    local lang = BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.lang or "Auto"
    if lang == "Auto" then
        return (GetLocale and GetLocale() == "koKR") and ko or en
    end
    return (lang == "koKR" or lang == "ko") and ko or en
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

    local raidGroupOptions = function()
        local out = {}
        for g = 1, 8 do
            out[g] = { value = g, text = tr(g .. "파티", "G" .. g) }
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
                text = { "버프·해제", "Buffs & Dispels" },
                sections = {
                    {
                        column = 1,
                        text = function() return ns:L("SECTION_GENERAL") end,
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
                            boardCheck("smartBuff", "OPT_SMART_BUFF"),
                            boardCheck("autoDownrank", "OPT_AUTO_DOWNRANK"),
                            boardCheck("spellUprank", "OPT_SPELL_UPRANK"),
                            boardCheck("trackSecondBuff", "OPT_TRACK_SECOND_BUFF"),
                            boardCheck("groupBuffAuto", "OPT_GROUP_BUFF_AUTO"),
                            boardCheck("stopcastDispel", "OPT_STOPCAST_DISPEL"),
                            boardCheck("soundAlert", "OPT_SOUND_ALERT"),
                            boardCheck("combatSoundAlert", "OPT_COMBAT_SOUND"),
                            { kind = "toggle", key = "pvpContagionGuard",
                                text = { "PvP 전염 방지 가드", "PvP Contagion Guard" },
                                tip = { "내가 PvP 비활성 상태일 때 PvP 활성 아군을 자동 버프 대상에서 제외합니다.", "Skip PvP-flagged allies for auto-buffing while you are unflagged." },
                                get = function() return ns.Setting("pvpContagionGuard") ~= false end,
                                set = function(on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.pvpContagionGuard = on and true or false
                                    ns.OnSettingChanged()
                                end },
                            { kind = "toggle", key = "combatBuffEstimate",
                                text = { "전투 중 내 버프 만료 예측", "Combat Self-Buff Expiry Alert" },
                                tip = { "전투 전 스냅샷과 시전 기록으로 전투 중 내 버프 만료 10초 전 알림을 띄웁니다.", "Estimates own buff expiry in combat from pre-combat snapshot and casts (10s alert)." },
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
                                text = function() return ns:L("OPT_RAID_GROUPS") .. " · " .. ns:L("TIP_RAID_GROUPS") end },
                            { kind = "multi", key = "raidGroups", columns = 4,
                                options = raidGroupOptions,
                                get = function(g)
                                    local groups = BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.raidGroups
                                    return not (type(groups) == "table" and groups[g] == false)
                                end,
                                set = function(g, on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.raidGroups = BayzUI_BuffDispelDB.raidGroups or {}
                                    BayzUI_BuffDispelDB.raidGroups[g] = on and true or false
                                    ns.OnSettingChanged()
                                end },
                        },
                    },
                },
            },
            {
                key = "layout",
                text = { "배치·도구·지원", "Layout, Tools & Support" },
                sections = {
                    {
                        column = 1,
                        text = function() return ns:L("SECTION_CONTROLS") end,
                        rows = {
                            { kind = "toggle", key = "showBoard",
                                text = { "보드 표시", "Show Board" },
                                get = function() return BayzUI_BuffDispelDB and BayzUI_BuffDispelDB.showBoard ~= false end,
                                set = function(on)
                                    if not BayzUI_BuffDispelDB then return end
                                    BayzUI_BuffDispelDB.showBoard = on and true or false
                                    if Kit.InCombat() then ns.Print(ns:L("MSG_AFTER_COMBAT")) end
                                    ns.Board.Layout()
                                end },
                            { kind = "toggle", key = "lockBoard",
                                text = { "보드 위치 잠금", "Lock Board Position" },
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
                        text = { "도구·초기화·후원", "Tools, Reset & Support" },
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
                                text = function() return ns:L("BTN_SPELLS_BY_LEVEL") end,
                                run = function() if ns.ToggleSpellsByLevel then ns:ToggleSpellsByLevel() end end },
                            { kind = "action", key = "groupCheck",
                                text = { "파티·공격대 버프 점검 (/bzbd 점검)", "Run Group Buff Check (/bzbd check)" },
                                run = function()
                                    if ns.Planner and ns.Planner.RunGroupCheck then ns.Planner.RunGroupCheck(false) end
                                end },
                            { kind = "action", key = "expandAll",
                                text = function() return ns:L("BTN_EXPAND") end,
                                run = function()
                                    if not BayzUI_BuffDispelDB then return end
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
            mainText = function() return ns:L("BTN_SPELLS_BY_LEVEL") .. " (/bzbd 주문)" end,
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
