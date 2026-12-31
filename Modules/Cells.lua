local ADDON_NAME, ns = ...
local type, pairs, ipairs, tostring, tonumber, pcall, next = type, pairs, ipairs, tostring, tonumber, pcall, next
local Kit = ns.Kit

local Cells = {}
ns.Cells = Cells

Cells.sections = {}
Cells.list = {}
Cells.gen = 0
Cells.built = false

local SECTION_NAMES = {
    buff = { prefix = "BayzUIBuffDispelCell", role = "BUFF" },
    cleanse = { prefix = "BayzUICleanseSlotCell", role = "CLEANSE" },
}
Cells.SECTION_NAMES = SECTION_NAMES
local GROUPS = 8
local PRECREATE = 5

Cells.ATTR_SNIPPET = [[
if name ~= "unit" and name ~= "bzbd-rebuild" then return end
if name == "unit" then
    local pet = self:GetFrameRef("bzpet")
    if pet then
        local p = nil
        if value == "player" then
            p = "pet"
        elseif type(value) == "string" then
            local n = value:match("^party(%d)$")
            if n then
                p = "partypet" .. n
            else
                n = value:match("^raid(%d+)$")
                if n then p = "raidpet" .. n end
            end
        end
        pet:SetAttribute("unit", p)
    end
end
local u = self:GetAttribute("unit")
if name == "unit" then u = value end
if not u then return end
for i = 1, 4 do
    local body = self:GetAttribute("bzbd-body" .. i)
    if body then
        local text = (self:GetAttribute("bzbd-pre" .. i) or "") .. (self:GetAttribute("bzbd-cmd" .. i) or "/cast")
            .. " [@" .. u .. (self:GetAttribute("bzbd-cond" .. i) or "") .. "]"
        if self:GetAttribute("bzbd-harm" .. i) then
            text = text .. "[@" .. u .. ",harm,nodead]"
        end
        local key = "macrotext" .. (2 - (i % 2))
        if i > 2 then key = "ctrl-" .. key end
        self:SetAttribute(key, text .. body)
    end
end
]]

Cells.WHEEL_SNIPPET = [[
if button ~= "BzWheelUp" and button ~= "BzWheelDown" then return end
local n = tonumber(self:GetAttribute("bzw-n")) or 0
if n < 2 then return false end
local i = tonumber(self:GetAttribute("bzw-i")) or 1
if button == "BzWheelDown" then
    i = (i % n) + 1
else
    i = ((i - 2) % n) + 1
end
local cast = self:GetAttribute("bzw-" .. i)
if not cast then return false end
self:SetAttribute("bzw-i", i)
self:SetAttribute("bzbd-pre1", nil)
self:SetAttribute("bzbd-cmd1", "/cast")
self:SetAttribute("bzbd-cond1", self:GetAttribute("bzbd-wcond"))
self:SetAttribute("bzbd-harm1", nil)
self:SetAttribute("bzbd-body1", " " .. cast)
self:SetAttribute("bzbd-pre3", nil)
self:SetAttribute("bzbd-cmd3", "/cast")
self:SetAttribute("bzbd-cond3", self:GetAttribute("bzbd-wcond"))
self:SetAttribute("bzbd-harm3", nil)
self:SetAttribute("bzbd-body3", " " .. cast)
self:SetAttribute("bzbd-rebuild", (tonumber(self:GetAttribute("bzbd-rebuild")) or 0) + 1)
self:CallMethod("BzwWheelPick", i)
return false
]]

Cells.ENTER_SNIPPET = [[
if self:GetAttribute("bzbd-wheel") then
    local name = self:GetName()
    if name then
        self:SetBindingClick(true, "CTRL-MOUSEWHEELUP", name, "BzWheelUp")
        self:SetBindingClick(true, "CTRL-MOUSEWHEELDOWN", name, "BzWheelDown")
    end
end
]]

Cells.LEAVE_SNIPPET = [[
self:ClearBindings()
]]

Cells.INIT_SNIPPET = [[
local header = self:GetParent()
self:SetWidth(header:GetAttribute("bzbd-w") or 30)
self:SetHeight(header:GetAttribute("bzbd-h") or 34)
]]

function Cells.PetUnitOf(unit)
    if unit == "player" then return "pet" end
    if type(unit) ~= "string" then return nil end
    local n = unit:match("^party(%d)$")
    if n then return "partypet" .. n end
    n = unit:match("^raid(%d+)$")
    if n then return "raidpet" .. n end
    return nil
end

function Cells.IsPetUnit(unit)
    return type(unit) == "string" and (unit == "pet" or unit:find("^partypet%d") ~= nil or unit:find("^raidpet%d") ~= nil)
end

function Cells.PetSize(size)
    return math.max(12, math.floor((size or 30) * 0.55 + 0.5))
end

function Cells.MacroText(parts, unit)
    if not (parts and parts.body and unit) then return nil end
    local text = (parts.pre or "") .. (parts.cmd or "/cast") .. " [@" .. unit .. (parts.cond or "") .. "]"
    if parts.harm then text = text .. "[@" .. unit .. ",harm,nodead]" end
    return text .. parts.body
end

function Cells.EachBuffCell()
    local list, i = Cells.list, 0
    return function()
        while true do
            i = i + 1
            local c = list[i]
            if not c then return nil end
            if c.bzRole == "BUFF" then return c end
        end
    end
end

function Cells.Unit(cell)
    if not cell then return nil end
    local ok, u = pcall(cell.GetAttribute, cell, "unit")
    u = ok and Kit.Str(u) or nil
    if u == "" then return nil end
    return u
end

local function wrap(cell, script, body)
    if type(SecureHandlerWrapScript) ~= "function" or not Cells.handler then return false end
    return (pcall(SecureHandlerWrapScript, cell, script, Cells.handler, body))
end

function Cells.Setup(cell, section)
    if cell.bzSetup then return end
    cell.bzSetup = true
    cell.bzSection = section.key
    cell.bzRole = section.role
    cell.sectionRole = section.role
    cell._attrs = {}
    Cells.list[#Cells.list + 1] = cell
    pcall(cell.RegisterForClicks, cell, "AnyUp")
    if ns.Board and ns.Board.DecorateCell then ns.Board.DecorateCell(cell) end
    cell:SetScript("PreClick", function(self, button) Cells.OnPreClick(self, button) end)
    cell:SetScript("PostClick", function(self, button) Cells.OnPostClick(self, button) end)
    cell:SetScript("OnEnter", function(self) if ns.Board then ns.Board.CellEnter(self) end end)
    cell:SetScript("OnLeave", function(self) if ns.Board then ns.Board.CellLeave(self) end end)
    cell.BzwWheelPick = function(self, index) Cells.OnWheelPick(self, index) end

    if not (cell.bzTarget or cell.bzPet) then Cells.MakePet(cell, section) end
    wrap(cell, "OnAttributeChanged", Cells.ATTR_SNIPPET)
    wrap(cell, "OnEnter", Cells.ENTER_SNIPPET)
    wrap(cell, "OnLeave", Cells.LEAVE_SNIPPET)
    wrap(cell, "OnHide", Cells.LEAVE_SNIPPET)
    if cell.HookScript then
        cell:HookScript("OnHide", function(self)
            if ns.Board and ns.Board.CellLeave then ns.Board.CellLeave(self) end
        end)
    end
    if section.role == "BUFF" then wrap(cell, "OnClick", Cells.WHEEL_SNIPPET) end
    pcall(cell.SetAttribute, cell, "alt-type1", "target")
    cell._attrs["alt-type1"] = "target"
    if cell.bzPetCell then
        pcall(cell.bzPetCell.SetAttribute, cell.bzPetCell, "unit", Cells.PetUnitOf(Cells.Unit(cell)))
    end
end

function Cells.MakePet(owner, section)
    if owner.bzPetCell then return owner.bzPetCell end
    local name = owner:GetName()
    local ok, pet = pcall(CreateFrame, "Button", name and (name .. "Pet") or nil, owner, "SecureUnitButtonTemplate")
    if not ok or not pet then return nil end
    pet.bzPet, pet.bzOwner = true, owner
    owner.bzPetCell = pet
    pcall(pet.Hide, pet)
    local setRef = _G.SecureHandlerSetFrameRef
    if type(setRef) == "function" then
        pcall(setRef, owner, "bzpet", pet)
    elseif type(GetFrameHandle) == "function" then
        local okH, handle = pcall(GetFrameHandle, pet)
        if okH and handle then pcall(owner.SetAttribute, owner, "frameref-bzpet", handle) end
    end

    owner:HookScript("OnAttributeChanged", function(_, name, value)
        if name ~= "unit" or not ns.Protectable() then return end
        local want = Cells.PetUnitOf(Kit.Str(value))
        if Cells.Unit(pet) ~= want then pcall(pet.SetAttribute, pet, "unit", want) end
    end)
    Cells.Setup(pet, section)
    return pet
end

local PET_CLASSES = { HUNTER = true, WARLOCK = true }
function Cells.PetRoom()
    local db = ns.DB() or {}
    if db.showPets == false then return false end
    local raid = Kit.Bool(ns.Ask(IsInRaid)) == true
    local owners, pets = { "player" }, { "pet" }
    for i = 1, raid and 40 or 4 do
        owners[#owners + 1] = (raid and "raid" or "party") .. i
        pets[#pets + 1] = (raid and "raidpet" or "partypet") .. i
    end
    for _, u in ipairs(pets) do
        if Kit.Bool(ns.Ask(UnitExists, u)) == true then return true end
    end
    for _, u in ipairs(owners) do
        local ok, _, token = pcall(UnitClass, u)
        token = ok and Kit.Str(token) or nil
        if token and PET_CLASSES[token] then return true end
    end
    return false
end

function Cells.AdoptChildren(section)
    local any = false
    for _, h in ipairs(section.headers) do
        local i = 1
        while true do
            local ok, child = pcall(h.GetAttribute, h, "child" .. i)
            if not ok or type(child) ~= "table" then break end
            if not child.bzSetup then
                if not ns.Protectable() then

                    Kit.AfterCombat("BayzUI-BuffDispel.adopt", function()
                        for _, s in pairs(Cells.sections) do Cells.AdoptChildren(s) end
                        Cells.Dirty()
                    end)
                else
                    Cells.Setup(child, section)
                    any = true
                end
            end
            i = i + 1
        end
    end
    return any
end

local function headerAttrs(h, attrs)
    for k, v in pairs(attrs) do pcall(h.SetAttribute, h, k, v) end
end

function Cells.Build(board)
    if Cells.built then return end
    if not ns.Protectable() then
        Cells.pendingAll = true
        Kit.AfterCombat("BayzUI-BuffDispel.build", function()
            Cells.Build(board)
            if ns.Board then
                if ns.Board.PlaceBoard then ns.Board.PlaceBoard() end
                if ns.Board.LayoutNow then ns.Board.LayoutNow() end
            end
            Cells.ApplyAll()
        end)
        return
    end
    Cells.built = true
    local okH, handler = pcall(CreateFrame, "Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    Cells.handler = okH and handler or nil
    for _, key in ipairs({ "buff", "cleanse" }) do
        local names = SECTION_NAMES[key]
        local section = { key = key, role = names.role, headers = {} }
        Cells.sections[key] = section
        for g = 1, GROUPS do
            local ok, h = pcall(CreateFrame, "Frame", names.prefix .. "G" .. g, board, "SecureGroupHeaderTemplate")
            if ok and h then
                h.bzSection, h.bzGroup = key, g
                -- A shown header answers every attribute at once, and before it knows its group it makes a button for
                -- each raid member. So it stays hidden and empty until all attributes are set.
                pcall(h.Hide, h)
                headerAttrs(h, {
                    template = "SecureUnitButtonTemplate", templateType = "Button",
                    point = "LEFT", xOffset = 4, yOffset = 0, columnAnchorPoint = "TOP", columnSpacing = 0,
                    unitsPerColumn = 5, maxColumns = 5, sortMethod = "INDEX", minWidth = 0.1, minHeight = 0.1,
                    initialConfigFunction = Cells.INIT_SNIPPET,
                    showRaid = true, showParty = g == 1, showPlayer = true,
                    showSolo = g == 1, groupFilter = "0",
                })

                pcall(h.SetAttribute, h, "startingIndex", -(PRECREATE - 1))
                pcall(h.Show, h)
                pcall(h.SetAttribute, h, "startingIndex", 1)
                pcall(h.SetAttribute, h, "groupFilter", tostring(g))
                section.headers[#section.headers + 1] = h
            end
        end
        local ok, target = pcall(CreateFrame, "Button", names.prefix .. "Target", board, "SecureUnitButtonTemplate")
        if ok and target then
            pcall(target.SetAttribute, target, "unit", "target")
            target.bzTarget = true
            section.target = target
        end
        Cells.AdoptChildren(section)
        if section.target then Cells.Setup(section.target, section) end
    end
    Cells.ConfigureHeaders()
end

function Cells.ConfigureHeaders()
    if not Cells.built then return end
    if not ns.Protectable() then
        Kit.AfterCombat("BayzUI-BuffDispel.headers", Cells.ConfigureHeaders)
        return
    end
    local db = ns.DB() or {}
    local size = ns:GetCellSize()
    local cols = math.max(1, math.min(10, tonumber(db.columns) or 5))
    if tonumber(db.manualWidth) then
        cols = math.max(1, math.min(10, math.floor((db.manualWidth - 16) / (size + 4))))
    end
    local groups = type(db.raidGroups) == "table" and db.raidGroups or {}

    local room = Cells.PetRoom()
    local petSize = Cells.PetSize(size)
    local extra = room and (petSize + 2) or 0
    Cells.petRoom = room
    local sizeSig = size .. ":" .. cols .. ":" .. #Cells.list .. ":" .. extra
    local resize = Cells.sizeSig ~= sizeSig
    Cells.sizeSig = sizeSig
    for _, section in pairs(Cells.sections) do
        for _, h in ipairs(section.headers) do
            local g = h.bzGroup
            local attrs = {
                unitsPerColumn = cols, maxColumns = math.ceil(5 / cols) + 1,
                ["bzbd-w"] = size, ["bzbd-h"] = size + 4 + extra,
                showSolo = (g == 1) and db.showSolo ~= false,
                groupFilter = (groups[g] == false) and "0" or tostring(g),
            }
            for k, v in pairs(attrs) do
                if h["bzA_" .. k] ~= v then
                    if pcall(h.SetAttribute, h, k, v) then
                        h["bzA_" .. k] = v
                    end
                end
            end
        end
        if resize then
            for _, cell in ipairs(Cells.list) do
                if cell.bzSection == section.key then
                    if cell.bzPet then
                        pcall(cell.SetSize, cell, petSize, petSize)
                        pcall(cell.SetHitRectInsets, cell, 0, 0, 0, 0)
                        pcall(cell.ClearAllPoints, cell)
                        pcall(cell.SetPoint, cell, "TOP", cell.bzOwner, "TOP", 0, -(size + 2))
                    else
                        local h = cell.bzTarget and (size + 4) or (size + 4 + extra)
                        pcall(cell.SetSize, cell, size, h)

                        pcall(cell.SetHitRectInsets, cell, 0, 0, 0, h - size)
                    end
                    if cell.face and not cell.bzPet then cell.face:SetHeight(size) end
                end
            end

            for _, h in ipairs(section.headers) do
                h.bzLayoutStamp = (h.bzLayoutStamp or 0) + 1
                pcall(h.SetAttribute, h, "bzbd-layout", h.bzLayoutStamp)
            end
        end
    end

    for _, cell in ipairs(Cells.list) do
        if cell.bzPet and cell.bzWatched ~= room then
            if room then
                if type(RegisterUnitWatch) ~= "function" or pcall(RegisterUnitWatch, cell) then
                    cell.bzWatched = true
                end
            else
                if type(UnregisterUnitWatch) == "function" then pcall(UnregisterUnitWatch, cell) end
                if pcall(cell.Hide, cell) then cell.bzWatched = false end
            end
        end
    end
end

Cells.TARGET_DRIVER = "[@target,help,noparty,noraid] show; hide"

function Cells.TargetMode()
    local db = ns.DB() or {}
    if db.showTarget == false then return "off" end
    if db.keepTargetCell == false then return "loose" end
    return "keep"
end

function Cells.ConfigureTarget(section, hidden)
    local t = section.target
    if not t or not ns.Protectable() then return end
    local want = Cells.TargetMode() ~= "off" and not hidden
    if t.bzDriver == want then return end
    if want then
        if type(RegisterAttributeDriver) ~= "function" or pcall(RegisterAttributeDriver, t, "state-visibility", Cells.TARGET_DRIVER) then
            t.bzDriver = true
        end
    else
        if type(UnregisterAttributeDriver) == "function" then pcall(UnregisterAttributeDriver, t, "state-visibility") end
        if pcall(t.Hide, t) then t.bzDriver = false end
    end
end

local HELP = ",help,nodead"
local DEAD_HELP = ",help,dead"

local function spellParts(choice, cond)
    if not (choice and choice.castText) then return nil end
    return { cmd = "/cast", cond = cond or HELP, body = " " .. choice.castText }
end

local function unitless(slot)
    local def = ns.Planner.SlotDef(slot)
    if not def then return nil end
    return (ns.Book.SelectRank(def, nil, false, false))
end

function Cells.Binding(cell, unit)
    local b = { role = cell.bzRole, unit = unit, gen = Cells.gen, parts = {} }
    local state = unit and ns.Planner.states[unit]
    local plan = state and state.exists and state.plan or nil

    if cell.bzTarget and state and not state.eligible then plan = nil end
    local left, right
    if plan then
        left, right = plan.slot1, plan.slot2
    else
        left, right = unitless(1), unitless(2)
    end
    if cell.bzRole == "CLEANSE" then
        local model = ns.Book.model
        local pre = (ns.Setting("stopcastDispel") ~= false) and "/stopcasting\n" or ""
        for i, d in ipairs({ model.primary or false, model.secondary or false }) do
            if d and d.name then
                b.parts[i] = {

                    pre = d.isPetSpell and "" or pre, cmd = "/cast", cond = HELP,
                    harm = d.harmToo and true or nil, body = " " .. d.name,
                }
                b["dispel" .. i] = d
            end
        end
        b.parts[3], b.parts[4] = spellParts(left), spellParts(right)
        b.left, b.right = left, right
        return b
    end
    if not (ns.Engine and ns.Engine.combatStarting) and plan and plan.resurrect then
        b.resurrect = plan.resurrect
        b.parts[1] = { cmd = "/cast", cond = DEAD_HELP, body = " " .. plan.resurrect.name }
        b.parts[3] = b.parts[1]
        ns.Sequence.Drop(cell)
        return b
    end
    if not (ns.Engine and ns.Engine.combatStarting) and plan and plan.restoreShift and unit == "player" then
        b.restoreShift = plan.restoreShift
        b.left, b.right = left, right
        b.parts[1] = { cmd = "/cast", cond = "", body = " !" .. plan.restoreShift.name }
        b.parts[2] = spellParts(right)
        b.parts[3] = b.parts[1]
        b.parts[4] = b.parts[2]
        ns.Sequence.Drop(cell)
        return b
    end
    b.left, b.right = left, right
    b.parts[1] = spellParts(left)
    b.parts[2] = spellParts(right)

    if plan and left and plan.order[1] and plan.order[2] and plan.order[1].def == left.def then
        local body, seq = ns.Sequence.Prepare(cell, unit, state.name, plan.order, cell.bzTarget)
        if body then
            b.parts[1] = { cmd = "/castsequence", cond = HELP, body = body }
            b.seq = seq
        end
    else
        ns.Sequence.Drop(cell)
    end
    b.parts[3] = b.parts[1]
    b.parts[4] = b.parts[2]

    local wheel = plan and ns.Planner.WheelChoices(plan) or {}
    if #wheel >= 2 then
        b.wheel = wheel
        b.wheelIndex = 1
        for i, c in ipairs(wheel) do
            if left and c.def == left.def then b.wheelIndex = i break end
        end
    end
    return b
end

function Cells.WheelFree()
    local fn = _G.GetBindingAction
    if type(fn) ~= "function" then return true end
    for _, key in ipairs({ "CTRL-MOUSEWHEELUP", "CTRL-MOUSEWHEELDOWN" }) do
        local ok, action = pcall(fn, key, true)

        if ok and type(action) == "string" and action ~= "" and not action:find(":BzWheel", 1, true) then
            return false
        end
    end
    return true
end

local ALWAYS = { macrotext1 = true, macrotext2 = true, ["ctrl-macrotext1"] = true, ["ctrl-macrotext2"] = true }

function Cells.Apply(cell)
    if not ns.Protectable() then return false end
    local unit = Cells.Unit(cell)
    local b = Cells.Binding(cell, unit)
    local written = {}
    local function set(key, value)
        written[key] = true
        if not ALWAYS[key] and cell._attrs[key] == value then return end
        if pcall(cell.SetAttribute, cell, key, value) then
            cell._attrs[key] = value
        end
    end
    set("alt-type1", "target")
    for i = 1, 4 do
        local p = b.parts[i]
        local suffix = tostring(i)
        if p then
            set("bzbd-pre" .. suffix, p.pre)
            set("bzbd-cmd" .. suffix, p.cmd)
            set("bzbd-cond" .. suffix, p.cond)
            set("bzbd-harm" .. suffix, p.harm)
            set("bzbd-body" .. suffix, p.body)
        end
    end
    set("type1", b.parts[1] and "macro" or (cell.bzRole == "BUFF" and "target" or nil))
    set("type2", b.parts[2] and "macro" or nil)
    set("ctrl-type1", b.parts[3] and "macro" or nil)
    set("ctrl-type2", b.parts[4] and "macro" or nil)
    if unit then
        set("macrotext1", Cells.MacroText(b.parts[1], unit))
        set("macrotext2", Cells.MacroText(b.parts[2], unit))
        set("ctrl-macrotext1", Cells.MacroText(b.parts[3], unit))
        set("ctrl-macrotext2", Cells.MacroText(b.parts[4], unit))
    end
    if b.wheel then
        set("bzw-n", #b.wheel)
        for i, c in ipairs(b.wheel) do set("bzw-" .. i, c.castText) end
        set("bzw-i", b.wheelIndex)
        set("bzbd-wcond", HELP)
        set("bzbd-wheel", Cells.WheelFree() and true or nil)
    else
        set("bzw-n", 0)
    end

    for key in pairs(cell._attrs) do
        if not written[key] then
            if pcall(cell.SetAttribute, cell, key, nil) then
                cell._attrs[key] = nil
            end
        end
    end
    cell.bound = b
    cell.wheelPick = nil
    cell.appliedGen = Cells.gen
    cell._ezEmptyApplied = (unit == nil and not cell:IsShown()) or nil
    return true
end

Cells.pendingAll, Cells.pendingUnits = false, {}

function Cells.ApplyAll()
    if not ns.Protectable() then
        Cells.pendingAll = true
        Kit.AfterCombat("BayzUI-BuffDispel.apply", Cells.ApplyPending)
        return false
    end
    Cells.pendingAll, Cells.pendingUnits = false, {}
    for _, section in pairs(Cells.sections) do Cells.AdoptChildren(section) end
    for _, cell in ipairs(Cells.list) do
        if cell:IsShown() or Cells.Unit(cell) ~= nil or not cell._ezEmptyApplied then
            Cells.Apply(cell)
        end
    end
    if Cells.SyncMacroProxies then Cells.SyncMacroProxies() end
    if ns.Board and ns.Board.RefreshAll then ns.Board.RefreshAll() end
    return true
end

local mainProxyBtn, targetProxyBtn
local function ensureMacroProxy(name)
    local btn = _G[name]
    if not btn then
        btn = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
        btn:SetSize(1, 1)
        btn:Hide()
        btn:RegisterForClicks("AnyUp", "AnyDown")
        btn:SetAttribute("type", "macro")
    end
    return btn
end

function Cells.SyncMacroProxies()
    if not ns.Protectable() then return false end
    mainProxyBtn = mainProxyBtn or ensureMacroProxy("BayzUIBuffDispelMainTap")
    targetProxyBtn = targetProxyBtn or ensureMacroProxy("BayzUIBuffDispelTargetTap")
    local mainText, targetText = "", ""
    local cleansePick, buffPick
    for _, cell in ipairs(Cells.list) do
        local unit = Cells.Unit(cell)
        local mtext = cell._attrs and cell._attrs.macrotext1
        if unit and type(mtext) == "string" and mtext ~= "" then
            if unit == "target" then
                if targetText == "" then targetText = mtext end
            elseif cell.bzRole == "CLEANSE" then
                local st = ns.Planner and ns.Planner.states and ns.Planner.states[unit]
                if not cleansePick and st and st.debuffs and #st.debuffs > 0 then cleansePick = mtext end
            elseif cell.bzRole == "BUFF" then
                local st = ns.Planner and ns.Planner.states and ns.Planner.states[unit]
                if not buffPick and st and st.plan and st.plan.primaryMissing then buffPick = mtext end
            end
        end
    end
    mainText = cleansePick or buffPick or ""
    pcall(mainProxyBtn.SetAttribute, mainProxyBtn, "macrotext", mainText)
    pcall(targetProxyBtn.SetAttribute, targetProxyBtn, "macrotext", targetText)
    return true
end

function Cells.ApplyPending()
    if not ns.Protectable() then
        Kit.AfterCombat("BayzUI-BuffDispel.apply", Cells.ApplyPending)
        return false
    end
    if Cells.pendingAll then return Cells.ApplyAll() end
    local units = Cells.pendingUnits
    Cells.pendingUnits = {}
    if next(units) == nil then return true end
    for _, cell in ipairs(Cells.list) do
        local u = Cells.Unit(cell)
        if u and units[u] then
            Cells.Apply(cell)
            if ns.Board then
                ns.Board.EnsureAuraDisplay(cell)
                ns.Board.RefreshCell(cell)
                ns.Board.RefreshTooltip(cell)
            end
        end
    end
    return true
end

function Cells.Dirty(units)
    Cells.gen = Cells.gen + 1
    if units then
        for u in pairs(units) do Cells.pendingUnits[u] = true end
    else
        Cells.pendingAll = true
    end
    Kit.Defer("BayzUI-BuffDispel.dirty", function()
        Kit.AfterCombat("BayzUI-BuffDispel.apply", Cells.ApplyPending)
    end)
end

function Cells.Stale(cell)
    if Cells.pendingAll then return true end
    local u = Cells.Unit(cell)
    return u ~= nil and Cells.pendingUnits[u] == true
end

function Cells.LeftChoice(cell)
    local b = cell and cell.bound
    if not b then return nil end
    if cell.wheelPick and b.wheel and b.wheel[cell.wheelPick] then return b.wheel[cell.wheelPick] end
    if b.seq and cell.seq == b.seq then
        local step = ns.Sequence.CurrentChoice(cell)
        if step then return step end
    end
    return b.left
end

function Cells.RightChoice(cell)
    local b = cell and cell.bound
    return b and b.right or nil
end

function Cells.ClickSpellID(cell, button)
    local b = cell and cell.bound
    if not b then return nil end
    local ctrl = Kit.Bool(ns.Ask(IsControlKeyDown))
    if b.role == "CLEANSE" then
        if ctrl then
            local c = (button == "RightButton") and b.right or b.left
            return c and c.rank and c.rank.id
        end
        local d = (button == "RightButton") and b.dispel2 or b.dispel1
        return d and d.id
    end
    if b.resurrect and button ~= "RightButton" then return b.resurrect.id end
    if b.restoreShift and button ~= "RightButton" then return b.restoreShift.id end
    local c = (button == "RightButton") and b.right or Cells.LeftChoice(cell)
    return c and c.rank and c.rank.id
end

Cells.lastClick = nil

function Cells.OnPreClick(cell, button)
    local alt = Kit.Bool(ns.Ask(IsAltKeyDown))
    local shift = Kit.Bool(ns.Ask(IsShiftKeyDown))
    if not alt and not shift and ns.Planner and ns.Planner.CaptureFormBeforeClick then
        ns.Planner.CaptureFormBeforeClick()
    end
    local unit = Cells.Unit(cell)

    local runsSeq = cell.bzRole == "BUFF" and button == "LeftButton" and not alt and not shift
        and not cell.wheelPick and cell.bound and cell.bound.seq and cell.seq == cell.bound.seq
    ns.Sequence.NoteClick(runsSeq and cell or nil)
    if alt or shift then
        Cells.lastClick = nil
        return
    end
    local state = unit and ns.Planner.states[unit]

    local b, choice = cell.bound, nil
    if b and (b.role == "BUFF" or Kit.Bool(ns.Ask(IsControlKeyDown)) == true) then
        choice = (button == "RightButton") and b.right or Cells.LeftChoice(cell)
    end
    Cells.lastClick = {
        cell = cell, unit = unit, at = ns.Now(),
        spellID = Cells.ClickSpellID(cell, button),
        level = state and state.level or Kit.Num(ns.Ask(UnitLevel, unit or "none")),
        defKey = choice and choice.def and choice.def.key or nil,

        notPlayer = state and state.exists and state.isPlayer == false and Cells.IsPetUnit(unit) or false,
    }
end

function Cells.OnPostClick(cell)
    if ns.Board and ns.Board.AfterClick then ns.Board.AfterClick(cell) end
end

function Cells.OnLowLevelError()
    local c = Cells.lastClick
    Cells.lastClick = nil
    if not (c and c.spellID and c.level) or ns.Now() - c.at > 0.5 then return false end
    if not ns.Book.NoteLowLevel(c.spellID, c.level) then return false end
    if c.unit and ns.Engine and ns.Engine.Replan then ns.Engine.Replan(c.unit) end
    Cells.Dirty()
    return true
end

function Cells.OnTargetError()
    local c = Cells.lastClick
    Cells.lastClick = nil
    if not (c and c.defKey and c.notPlayer) or ns.Now() - c.at > 0.5 then return false end
    local db = ns.DB()
    if not db then return false end
    if type(db.notForPets) ~= "table" then db.notForPets = {} end
    if db.notForPets[c.defKey] then return false end
    db.notForPets[c.defKey] = true
    for unit, s in pairs(ns.Planner.states) do
        if s.exists and s.isPlayer == false and ns.Engine and ns.Engine.Replan then ns.Engine.Replan(unit) end
    end
    Cells.Dirty()
    return true
end

function Cells.OnWheelPick(cell, index)
    index = tonumber(index)
    local b = cell.bound
    if not (b and b.wheel and index and b.wheel[index]) then return end
    cell.wheelPick = index

    for _, k in ipairs({ "bzw-i", "bzbd-pre1", "bzbd-cmd1", "bzbd-cond1", "bzbd-harm1", "bzbd-body1",
                         "bzbd-pre3", "bzbd-cmd3", "bzbd-cond3", "bzbd-harm3", "bzbd-body3", "bzbd-rebuild" }) do
        cell._attrs[k] = "\001stale"
    end
    if not Kit.InCombat() then
        local unit = Cells.Unit(cell)
        if unit then
            ns.Planner.NoteWheelPick(unit, b.wheel[index], ns.Planner.states[unit])
            if ns.Engine and ns.Engine.Replan then ns.Engine.Replan(unit) end
            Cells.Dirty({ [unit] = true })
        end
    end
    if ns.Board and ns.Board.RefreshCell then
        ns.Board.RefreshCell(cell)
        ns.Board.RefreshTooltip(cell)
    end
end
