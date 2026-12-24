local _, ns = ...
local type, pairs, ipairs, tostring, pcall = type, pairs, ipairs, tostring, pcall
local Kit = ns.Kit

local Reminders = {}
ns.Reminders = Reminders

local OWNER = {}
local SNOOZE = 1800
local ROW = 26

Reminders.GEMS = {
    { spell = 10054, item = 8008 },
    { spell = 10053, item = 8007 },
    { spell = 3552, item = 5513 },
    { spell = 759, item = 5514 },
}

Reminders.SCROLLS = {
    { key = "FAMILIAR", classes = { MAGE = true },
      { item = 275069, aura = 1296202, level = 5 },
      { item = 277483, aura = 1302285, level = 16 },
      { item = 277493, aura = 1302303, level = 25 } },
    { key = "INTELLECT", mana = true, class = "MAGE", buff = "ARCANE_INTELLECT",
      { item = 955, aura = 8096, level = 5 }, { item = 2290, aura = 8097, level = 20 },
      { item = 4419, aura = 8098, level = 35 }, { item = 10308, aura = 12176, level = 50 } },
    { key = "SPIRIT", mana = true, class = "PRIEST", buff = "SPIRIT",
      { item = 1181, aura = 8112, level = 1 }, { item = 1712, aura = 8113, level = 15 },
      { item = 4424, aura = 8114, level = 30 }, { item = 10306, aura = 12177, level = 45 } },
    { key = "STAMINA", class = "PRIEST", buff = "FORTITUDE",
      { item = 1180, aura = 8099, level = 5 }, { item = 1711, aura = 8100, level = 20 },
      { item = 4422, aura = 8101, level = 35 }, { item = 10307, aura = 12178, level = 50 } },
    { key = "STRENGTH", classes = { WARRIOR = true, PALADIN = true, SHAMAN = true, DRUID = true },
      { item = 954, aura = 8118, level = 10 }, { item = 2289, aura = 8119, level = 25 },
      { item = 4426, aura = 8120, level = 40 }, { item = 10310, aura = 12179, level = 55 } },
    { key = "AGILITY", classes = { WARRIOR = true, ROGUE = true, HUNTER = true, SHAMAN = true, DRUID = true },
      { item = 3012, aura = 8115, level = 10 }, { item = 1477, aura = 8116, level = 25 },
      { item = 4425, aura = 8117, level = 40 }, { item = 10309, aura = 12174, level = 55 } },
    { key = "PROTECTION",
      { item = 3013, aura = 8091, level = 1 }, { item = 1478, aura = 8094, level = 15 },
      { item = 4421, aura = 8095, level = 30 }, { item = 10305, aura = 12175, level = 45 } },
}

local snoozed = {}

local function carried(itemID)
    return ns.Auras.BagItemCount(itemID) > 0
end

local function quietPlace()
    if Kit.Bool(ns.Ask(_G.UnitIsDeadOrGhost, "player")) then return true end
    if Kit.Bool(ns.Ask(_G.UnitOnTaxi, "player")) then return true end
    return Kit.Bool(ns.Ask(_G.IsResting)) == true
end

local function isSnoozed(key)
    local untilAt = snoozed[key]
    return untilAt ~= nil and ns.Now() < untilAt
end

function Reminders.Snooze(key)
    if key then snoozed[key] = ns.Now() + SNOOZE end
end

local coveredBy = {}
local function classBuffIDs(set)
    local ids = coveredBy[set.key]
    if ids then return ids end
    ids = {}
    for _, def in ipairs((ns.CLASS_BUFFS or {})[set.class] or {}) do
        if def.key == set.buff then
            for _, field in ipairs({ "ranks", "groupRanks" }) do
                for _, rank in ipairs(def[field] or {}) do ids[rank.id] = true end
            end
        end
    end
    coveredBy[set.key] = ids
    return ids
end

local function wants(set, class)
    if set.classes and not set.classes[class] then return false end
    if set.mana and ns.NON_MANA_CLASSES[class] then return false end
    return true
end

function Reminders.MissingGem()
    if ns.Setting("manaGemReminder") == false or ns.PlayerClass() ~= "MAGE" then return nil end
    for _, gem in ipairs(Reminders.GEMS) do
        if ns.Book.Known(gem.spell) then
            if carried(gem.item) or isSnoozed("GEM") then return nil end
            return gem
        end
    end
    return nil
end

function Reminders.MissingScroll()
    if ns.Setting("scrollReminder") == false then return nil end
    local auras = ns.Auras.PlayerBuffIDs()
    if not auras then return nil end
    local class = ns.PlayerClass()
    local level = Kit.Num(ns.Ask(_G.UnitLevel, "player")) or 0
    for _, set in ipairs(Reminders.SCROLLS) do
        if wants(set, class) and not isSnoozed(set.key) then
            local best
            for i = #set, 1, -1 do
                if level >= set[i].level and carried(set[i].item) then best = i break end
            end
            local covered = false
            if best and set.buff then
                for id in pairs(classBuffIDs(set)) do
                    if auras[id] then covered = true break end
                end
            end
            if best and not covered then
                for i = best, #set do
                    if auras[set[i].aura] then covered = true break end
                end
            end
            if best and not covered then return set[best], set.key end
        end
    end
    return nil
end

local buttons = {}

local function onEnter(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.label or "", 1, 0.85, 0.25, 1, true)
    GameTooltip:AddLine(ns:L(self.tipKey), 0.85, 0.90, 0.95, true)
    GameTooltip:AddLine(ns:L("REMIND_SNOOZE"), 0.65, 0.72, 0.77, true)
    GameTooltip:Show()
end

local function onLeave()
    if GameTooltip then GameTooltip:Hide() end
end

local function create(name, tipKey)
    local parent = (ns.Board and ns.Board.frame) or UIParent
    local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate,BackdropTemplate")
    b:Hide()
    b:SetSize(148, 22)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b.tipKey = tipKey
    local look = rawget(_G, "BayzUILook")
    if look and look.Panel then
        look.Panel(b, "card")
    elseif b.SetBackdrop then
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        b:SetBackdropColor(0.08, 0.12, 0.16, 0.92)
        b:SetBackdropBorderColor(0.40, 0.80, 0.94, 0.95)
    end
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", 4, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon = icon
    local text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    text:SetPoint("RIGHT", -4, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    b.txt = text
    b:SetScript("OnEnter", onEnter)
    b:SetScript("OnLeave", onLeave)
    b:HookScript("PostClick", function(self, mouse)
        if mouse == "RightButton" then
            Reminders.Snooze(self.snoozeKey)
            Reminders.Queue()
        end
    end)
    return b
end

local function show(kind, name, tipKey, snoozeKey, label, icon, action, value, row)
    local b = buttons[kind]
    if not b then
        b = create(name, tipKey)
        buttons[kind] = b
    end
    if b.action ~= value then
        b:SetAttribute("type1", action)
        b:SetAttribute("spell1", action == "spell" and value or nil)
        b:SetAttribute("macrotext1", action == "macro" and ("/use item:" .. tostring(value)) or nil)
        b.action = value
    end
    b.snoozeKey, b.label = snoozeKey, label
    b.txt:SetText(label)
    b.icon:SetTexture(icon or 134400)
    if b.row ~= row then
        b.row = row
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", b:GetParent(), "BOTTOMLEFT", 0, -4 - ROW * row)
    end
    b:Show()
end

local function hide(kind)
    local b = buttons[kind]
    if b and b:IsShown() then b:Hide() end
end

function Reminders.HideAll()
    if not ns.Protectable() then return end
    hide("gem")
    hide("scroll")
end

function Reminders.Update()
    if not (ns.Board and ns.Board.frame) then return end
    if not ns.Protectable() then
        Kit.AfterCombat("BayzUI-BuffDispel.reminders", Reminders.Update)
        return
    end
    if quietPlace() then
        Reminders.HideAll()
        return
    end
    local bag = rawget(_G, "BayzUIBuffDispelSleepingBagBtn")
    local row = bag and bag:IsShown() and 1 or 0
    local gem = Reminders.MissingGem()
    if gem then
        local name, _, icon = ns.Book.Info(gem.spell)
        show("gem", "BayzUIBuffDispelManaGemBtn", "REMIND_GEM_TIP", "GEM", name or ns:L("REMIND_GEM"), icon, "spell", gem.spell, row)
        row = row + 1
    else
        hide("gem")
    end
    local scroll, key = Reminders.MissingScroll()
    if scroll then
        local name = ns.Ask(ns.Api("C_Item", "GetItemNameByID"), scroll.item)
        local icon = ns.Ask(ns.Api("C_Item", "GetItemIconByID", "GetItemIcon"), scroll.item)
        show("scroll", "BayzUIBuffDispelScrollBtn", "REMIND_SCROLL_TIP", key, name or ns:L("REMIND_SCROLL"), icon, "macro", scroll.item, row)
    else
        hide("scroll")
    end
end

function Reminders.Queue()
    Kit.Defer("BayzUI-BuffDispel.reminders", function() Kit.SafeCall(Reminders.Update) end)
end

for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_UPDATE_RESTING", "SPELLS_CHANGED",
                         "PLAYER_LEVEL_UP", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_CONTROL_GAINED",
                         "PLAYER_REGEN_ENABLED" }) do
    Kit.On(OWNER, event, Reminders.Queue)
end
Kit.On(OWNER, "PLAYER_REGEN_DISABLED", Reminders.HideAll)
Kit.OnUnit(OWNER, "UNIT_AURA", { "player" }, function()
    if not Kit.InCombat() then Reminders.Queue() end
end)
