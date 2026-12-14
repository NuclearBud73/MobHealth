local ROW_COUNT = 10
local ROW_STEP = 23
local PLATE_COUNT = 40
local REFRESH_INTERVAL = 0.15
local mouseButtons = {
    {key = "LeftButton", label = "Left"},
    {key = "RightButton", label = "Right"},
    {key = "MiddleButton", label = "Middle"},
    {key = "Button4", label = "Mouse 4"},
    {key = "Button5", label = "Mouse 5"},
}
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"

local panel = CreateFrame("Frame", "OctoMobHealsFrame", UIParent)
local rows = {}
local plateTokens = {}
local visibleUnits = {}
local unitsByKey = {}
local hoveredRow
local scrollOffset = 0
local elapsed = 0
local settings

for index = 1, PLATE_COUNT do
    plateTokens[index] = "nameplate" .. index
end

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff67d9b0OctoMobHeals|r " .. message)
end

local function HasClassicAPI()
    return (tonumber(CLASSIC_API_VERSION) or 0) >= 11302
        and type(UnitGUID) == "function"
        and C_NamePlate and type(C_NamePlate.GetNamePlateForUnit) == "function"
        and C_Spell and type(C_Spell.CastAtUnit) == "function"
end

local function HasSuperWoW()
    return (SUPERWOW_VERSION or SUPERWOW_STRING or (SpellInfo and SetAutoloot))
        and type(CastSpellByName) == "function"
end

local function HasNampower()
    if type(GetNampowerVersion) ~= "function" or type(CastSpellByNameNoQueue) ~= "function" then
        return false
    end
    local major, minor = GetNampowerVersion()
    return type(major) == "number" and (major > 3 or (major == 3 and (minor or 0) >= 1))
end

local function CanHealUnit(unit)
    return UnitExists(unit) and not UnitIsPlayer(unit) and not UnitIsDeadOrGhost(unit)
        and UnitIsFriend("player", unit) and UnitCanAssist("player", unit)
end

local function CastOnRow(row, button)
    local spell = settings.bindings[button]
    if not spell then
        return
    end

    local unit, guid = row.unit, row.guid
    if not guid and row.key then
        Print("This nameplate has no unit ID for click casting.")
        return
    end
    if not unit or not guid or not CanHealUnit(unit) then
        return
    end

    if row.plate then
        local plate = row.plate
        if plate:IsShown() and plate:GetName(1) == guid then
            if HasNampower() then
                CastSpellByNameNoQueue(spell, guid)
            elseif HasSuperWoW() then
                CastSpellByName(spell, guid)
            end
        end
    elseif HasClassicAPI() and UnitGUID(unit) == guid and C_NamePlate.GetNamePlateForUnit(unit) then
        -- ClassicAPI can recycle a nameplate token before the next refresh.
        C_Spell.CastAtUnit(spell, unit)
    end
end

local function Label(parent, template, anchor, x, y, color)
    local label = parent:CreateFontString(nil, "OVERLAY", template)
    label:SetPoint(anchor, parent, anchor, x, y)
    label:SetTextColor(color[1], color[2], color[3])
    return label
end

local white = {0.96, 0.98, 1}
local muted = {0.65, 0.72, 0.77}
local accent = {0.43, 0.88, 0.73}

panel:SetWidth(292)
panel:SetHeight(101)
panel:SetPoint("CENTER", UIParent, "CENTER", -240, 0)
panel:SetFrameStrata("MEDIUM")
panel:SetMovable(true)
panel:SetClampedToScreen(true)
panel:EnableMouse(true)
panel:EnableMouseWheel(true)
local function SetPanelBackdrop(frame)
    frame:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1})
    frame:SetBackdropColor(0.065, 0.085, 0.105, 0.96)
    frame:SetBackdropBorderColor(0.24, 0.34, 0.38, 1)
end
SetPanelBackdrop(panel)

local header = CreateFrame("Frame", nil, panel)
header:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
header:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
header:SetHeight(30)
header:EnableMouse(true)
header:RegisterForDrag("LeftButton")
header:SetScript("OnDragStart", function()
    panel:StartMoving()
end)
header:SetScript("OnDragStop", function()
    panel:StopMovingOrSizing()
    settings.left = panel:GetLeft() - UIParent:GetLeft()
    settings.bottom = panel:GetBottom() - UIParent:GetBottom()
end)

local title = Label(header, "GameFontNormal", "TOPLEFT", 11, -8, accent)
title:SetText("Friendly Mobs")

local close = CreateFrame("Button", nil, header, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", header, "TOPRIGHT", 2, 2)
close:SetScript("OnClick", function()
    settings.hidden = true
    panel:Hide()
end)

local spellLabel = Label(panel, "GameFontHighlightSmall", "TOPLEFT", 11, -34, white)
spellLabel:SetWidth(270)
spellLabel:SetJustifyH("LEFT")
local columnName = Label(panel, "GameFontHighlightSmall", "TOPLEFT", 11, -56, muted)
columnName:SetText("Unit")
local columnHealth = Label(panel, "GameFontHighlightSmall", "TOPRIGHT", -11, -56, muted)
columnHealth:SetText("Health")
local footer = Label(panel, "GameFontHighlightSmall", "BOTTOMLEFT", 11, 8, muted)

for index = 1, ROW_COUNT do
    local row = CreateFrame("Button", nil, panel)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 9, -71 - (index - 1) * ROW_STEP)
    row:SetWidth(274)
    row:SetHeight(20)
    row:EnableMouseWheel(true)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp", "Button4Up", "Button5Up")

    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetAllPoints(row)
    bar:SetStatusBarTexture(BAR_TEXTURE)
    bar:SetMinMaxValues(0, 100)

    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(bar)
    background:SetTexture(0.12, 0.17, 0.20, 1)

    row.bar = bar
    row.unitName = Label(bar, "GameFontHighlightSmall", "LEFT", 7, 0, white)
    row.unitName:SetWidth(208)
    row.unitName:SetHeight(16)
    row.unitName:SetJustifyH("LEFT")
    row.hp = Label(bar, "GameFontHighlightSmall", "RIGHT", -7, 0, white)
    row:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
    row:SetScript("OnEnter", function(self)
        hoveredRow = self or this
    end)
    row:SetScript("OnLeave", function(self)
        if hoveredRow == (self or this) then
            hoveredRow = nil
        end
    end)
    row:SetScript("OnClick", function(self, button)
        CastOnRow(self or this, button or arg1)
    end)
    row:Hide()
    rows[index] = row
end

local function AddEntry(key, name, health, unit, guid, plate)
    local entry = {
        key = key, name = name, sortName = string.lower(name), health = health,
        unit = unit, guid = guid, plate = plate, order = table.getn(visibleUnits) + 1,
    }
    table.insert(visibleUnits, entry)
    unitsByKey[key] = entry
end

local function AddUnit(unit, guid, plate)
    if not guid or unitsByKey[guid] or not CanHealUnit(unit) then
        return
    end
    local name = UnitName(unit)
    local maximum = UnitHealthMax(unit)
    if name and maximum and maximum > 0 then
        local health = math.max(0, math.min(100, 100 * UnitHealth(unit) / maximum))
        AddEntry(guid, name, health, unit, guid, plate)
    end
end

local function AddVisiblePlate(plate)
    local nameRegion, healthBar
    local original = type(plate.nameplate) == "table" and plate.nameplate.original
    if original then
        nameRegion, healthBar = original.name, original.healthbar
    elseif plate:GetObjectType() == "Button" then
        local border, _, name = plate:GetRegions()
        if border and border.GetTexture
            and border:GetTexture() == "Interface\\Tooltips\\Nameplate-Border" then
            nameRegion, healthBar = name, plate:GetChildren()
        end
    end
    if not nameRegion or not nameRegion.GetText or not healthBar or not healthBar.GetStatusBarColor then
        return
    end

    -- The original bar color identifies a friendly NPC in the 1.12 client.
    local red, green, blue = healthBar:GetStatusBarColor()
    if red < 0.2 and green > 0.9 and blue < 0.2 then
        local name = nameRegion:GetText()
        local minimum, maximum = healthBar:GetMinMaxValues()
        local value = healthBar:GetValue()
        if name and name ~= "" and maximum > minimum and value > minimum then
            local health = math.min(100, 100 * (value - minimum) / (maximum - minimum))
            AddEntry(plate, name, health)
        end
    end
end

local function ReadUnits()
    -- Lua 5.0 can retain the old length when table entries are deleted directly.
    visibleUnits = {}
    unitsByKey = {}

    if HasClassicAPI() then
        for _, unit in ipairs(plateTokens) do
            if C_NamePlate.GetNamePlateForUnit(unit) then
                AddUnit(unit, UnitGUID(unit))
            end
        end
        if table.getn(visibleUnits) > 0 then
            return
        end
    end

    if not WorldFrame or not WorldFrame.GetChildren then
        return
    end
    local canUseGUIDs = HasNampower() or HasSuperWoW()
    local frames = {WorldFrame:GetChildren()}
    for _, plate in ipairs(frames) do
        if plate:IsShown() then
            local guid = canUseGUIDs and plate:GetName(1)
            if type(guid) == "string" and string.find(guid, "^0[xX]%x+$") and UnitExists(guid) then
                AddUnit(guid, guid, plate)
            else
                AddVisiblePlate(plate)
            end
        end
    end
end

local function ByName(a, b)
    if a.sortName ~= b.sortName then
        return a.sortName < b.sortName
    end
    if a.guid and b.guid then
        return a.guid < b.guid
    elseif a.guid or b.guid then
        return a.guid ~= nil
    end
    return a.order < b.order
end

local function PaintRow(row, entry)
    row.key = entry.key
    row.guid = entry.guid
    row.unit = entry.unit
    row.plate = entry.plate
    row.unitName:SetText(entry.name)
    row.hp:SetText(math.floor(entry.health + 0.5) .. "%")
    row.bar:SetValue(entry.health)
    if entry.health < 35 then
        row.bar:SetStatusBarColor(0.62, 0.22, 0.24)
    elseif entry.health < 70 then
        row.bar:SetStatusBarColor(0.57, 0.39, 0.15)
    else
        row.bar:SetStatusBarColor(0.18, 0.41, 0.34)
    end
    row:Show()
end

local function UpdateSpellLabel()
    if not HasClassicAPI() and not HasSuperWoW() and not HasNampower() then
        spellLabel:SetText("Viewing only. Click casting needs a unit API.")
        return
    end

    local count = 0
    for _, binding in ipairs(mouseButtons) do
        if settings.bindings[binding.key] then
            count = count + 1
        end
    end
    if count == 0 then
        spellLabel:SetText("Open Setup to assign spells.")
    elseif count == 1 and settings.bindings.LeftButton then
        spellLabel:SetText("Left-click to cast " .. settings.bindings.LeftButton)
    else
        spellLabel:SetText(string.format("Click a row to cast (%d buttons assigned)", count))
    end
end

local function Refresh(allowReorder)
    ReadUnits()

    -- Keep rows still under the pointer as nameplates appear or disappear.
    if hoveredRow and not allowReorder then
        for _, row in ipairs(rows) do
            if row.key then
                local entry = unitsByKey[row.key]
                if entry then
                    PaintRow(row, entry)
                else
                    row.unit = nil
                    row.bar:SetValue(0)
                    row.hp:SetText("Gone")
                end
            end
        end
        return
    end

    table.sort(visibleUnits, ByName)
    local total = table.getn(visibleUnits)
    scrollOffset = math.min(scrollOffset, math.max(0, total - ROW_COUNT))
    local count = math.min(ROW_COUNT, total)
    for index, row in ipairs(rows) do
        local entry = visibleUnits[index + scrollOffset]
        if entry then
            PaintRow(row, entry)
        else
            row.key = nil
            row.guid = nil
            row.unit = nil
            row.plate = nil
            row:Hide()
        end
    end

    panel:SetHeight(101 + count * ROW_STEP)
    if total == 0 then
        footer:SetText("No friendly NPCs. Check friendly nameplates.")
    elseif total > ROW_COUNT then
        footer:SetText(string.format("%d-%d of %d   |   Scroll for more", scrollOffset + 1, scrollOffset + count, total))
    else
        footer:SetText("")
    end
end

local function Scroll(_, delta)
    delta = delta or arg1
    if delta and delta ~= 0 then
        scrollOffset = math.max(0, scrollOffset - delta)
        Refresh(true)
    end
end

panel:SetScript("OnMouseWheel", Scroll)
for _, row in ipairs(rows) do
    row:SetScript("OnMouseWheel", Scroll)
end

panel:SetScript("OnUpdate", function(_, seconds)
    elapsed = elapsed + (seconds or arg1 or 0)
    if elapsed >= REFRESH_INTERVAL then
        elapsed = 0
        Refresh(false)
    end
end)
panel:SetScript("OnHide", function()
    hoveredRow = nil
end)
panel:Hide()

local function TogglePanel()
    if panel:IsShown() then
        settings.hidden = true
        panel:Hide()
    else
        settings.hidden = nil
        panel:Show()
        Refresh(true)
    end
end

local function KnownSpell(requested)
    local lowered = string.lower(requested)
    local index = 1
    while true do
        local name, rank = GetSpellName(index, BOOKTYPE_SPELL)
        if not name then
            return
        end
        if string.lower(name) == lowered then
            return name
        end
        if rank and rank ~= "" then
            local ranked = name .. "(" .. rank .. ")"
            if string.lower(ranked) == lowered then
                return ranked
            end
        end
        index = index + 1
    end
end

local setup = CreateFrame("Frame", "OctoMobHealsSetup", UIParent)
setup:SetWidth(386)
setup:SetHeight(250)
setup:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
setup:SetFrameStrata("DIALOG")
setup:EnableMouse(true)
SetPanelBackdrop(setup)

local setupTitle = Label(setup, "GameFontNormal", "TOPLEFT", 14, -12, accent)
setupTitle:SetText("Click Casting Setup")
local instructions = Label(setup, "GameFontHighlightSmall", "TOPLEFT", 14, -36, muted)
instructions:SetText("Choose a learned heal or cure for each mouse button.")

-- One representative spell ID per family resolves the localized spellbook name.
-- Name matches keep OctoWoW variants and custom ranks in the same family.
local healAndCureFamilies = {
    ["Abolish Disease"] = 552,
    ["Abolish Poison"] = 2893,
    ["Chain Heal"] = 1064,
    ["Cleanse"] = 4987,
    ["Cure Disease"] = 528,
    ["Cure Poison"] = 8946,
    ["Dispel Magic"] = 527,
    ["Earth Shield"] = 51525,
    ["Flash Heal"] = 2061,
    ["Flash of Light"] = 19750,
    ["Greater Heal"] = 2060,
    ["Heal"] = 2054,
    ["Healing Touch"] = 5185,
    ["Healing Wave"] = 331,
    ["Holy Light"] = 635,
    ["Holy Shock"] = 20473,
    ["Lay on Hands"] = 633,
    ["Lesser Heal"] = 2050,
    ["Lesser Healing Wave"] = 8004,
    ["Purify"] = 1152,
    ["Regrowth"] = 8936,
    ["Rejuvenation"] = 774,
    ["Remove Curse"] = 2782,
    ["Remove Lesser Curse"] = 475,
    ["Renew"] = 139,
    ["Shadow Mend"] = true,
    ["Swiftmend"] = 18562,
}

local function ListSpells()
    local allowed = {}
    for name, id in pairs(healAndCureFamilies) do
        allowed[name] = true
        if type(id) == "number" then
            local localized
            if SpellInfo then
                localized = SpellInfo(id)
            elseif C_Spell and C_Spell.GetSpellName then
                localized = C_Spell.GetSpellName(id)
            end
            if localized and localized ~= "" then
                allowed[localized] = true
            end
        end
    end

    local families, names = {}, {}
    local index = 1
    while true do
        local name, rank = GetSpellName(index, BOOKTYPE_SPELL)
        if not name then
            break
        end
        if allowed[name] and not (IsPassiveSpell and IsPassiveSpell(index, BOOKTYPE_SPELL)) then
            local family = families[name]
            if not family then
                family = {ranks = {}, seen = {}}
                families[name] = family
                table.insert(names, name)
            end
            if rank and rank ~= "" and not family.seen[rank] then
                local _, _, number = string.find(rank, "(%d+)")
                table.insert(family.ranks, {text = rank, number = tonumber(number) or 0, slot = index})
                family.seen[rank] = true
            end
        end
        index = index + 1
    end

    table.sort(names, function(a, b)
        return string.lower(a) < string.lower(b)
    end)
    local spells = {}
    for _, name in ipairs(names) do
        local ranks = families[name].ranks
        table.sort(ranks, function(a, b)
            if a.number == b.number then
                return a.slot < b.slot
            end
            return a.number < b.number
        end)

        -- A bare name uses the highest learned rank when clicked.
        table.insert(spells, {value = name, label = name})
        for rankIndex = 1, table.getn(ranks) - 1 do
            local rank = ranks[rankIndex].text
            table.insert(spells, {value = name .. "(" .. rank .. ")", label = name .. " (" .. rank .. ")"})
        end
    end
    return spells
end

local draft = {}
local selectors = {}
local function SetSelection(binding, spell)
    draft[binding] = spell
    local label = spell and string.gsub(spell, "%(", " (", 1) or "Unbound"
    selectors[binding]:SetText(label .. "  v")
end

local SPELL_ROWS = 8
local picker = CreateFrame("Frame", "OctoMobHealsSpellPicker", setup)
picker:SetWidth(245)
picker:SetFrameStrata("FULLSCREEN_DIALOG")
picker:SetClampedToScreen(true)
picker:EnableMouse(true)
picker:EnableMouseWheel(true)
SetPanelBackdrop(picker)
picker:Hide()

local activeBinding
local spellOptions
local spellOffset = 0
local optionRows = {}

local function ChooseSpell(spell)
    SetSelection(activeBinding, spell)
    picker:Hide()
end

local function MakeOption(name, y)
    local button = CreateFrame("Button", name, picker)
    button:SetPoint("TOPLEFT", picker, "TOPLEFT", 4, y)
    button:SetWidth(237)
    button:SetHeight(20)
    button:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
    button.label = Label(button, "GameFontHighlightSmall", "LEFT", 7, 0, white)
    button.label:SetWidth(223)
    button.label:SetHeight(16)
    button.label:SetJustifyH("LEFT")
    return button
end

for index = 1, SPELL_ROWS do
    local option = MakeOption("OctoMobHealsSpellOption" .. index, -4 - (index - 1) * 20)
    option:SetScript("OnClick", function(self)
        ChooseSpell((self or this).spell)
    end)
    optionRows[index] = option
end

local hint = Label(picker, "GameFontHighlightSmall", "BOTTOMLEFT", 10, 8, muted)
local previous = CreateFrame("Button", "OctoMobHealsPreviousSpells", picker, "UIPanelButtonTemplate")
previous:SetWidth(36)
previous:SetHeight(20)
previous:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -96, 5)
previous:SetText("Prev")
local nextPage = CreateFrame("Button", "OctoMobHealsNextSpells", picker, "UIPanelButtonTemplate")
nextPage:SetWidth(36)
nextPage:SetHeight(20)
nextPage:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -58, 5)
nextPage:SetText("Next")

local unbind = CreateFrame("Button", "OctoMobHealsUnbindSpell", picker, "UIPanelButtonTemplate")
unbind:SetWidth(48)
unbind:SetHeight(20)
unbind:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -5, 5)
unbind:SetText("Unbind")
unbind:SetScript("OnClick", function() ChooseSpell(nil) end)

local function RenderOptions()
    local count = table.getn(spellOptions)
    local visible = math.min(SPELL_ROWS, count)
    for index, option in ipairs(optionRows) do
        local spell = spellOptions[index + spellOffset]
        if spell then
            option.spell = spell.value
            option.label:SetText(spell.label)
            option:Show()
        else
            option:Hide()
        end
    end

    picker:SetHeight(33 + 20 * visible)
    if count == 0 then
        hint:SetText("No learned heals or cures")
    else
        hint:SetText(string.format("%d-%d of %d", spellOffset + 1, spellOffset + visible, count))
    end
    if count > SPELL_ROWS then
        previous:Show()
        nextPage:Show()
    else
        previous:Hide()
        nextPage:Hide()
    end
end

local function ScrollOptions(step)
    local lastOffset = math.max(0, table.getn(spellOptions) - SPELL_ROWS)
    spellOffset = math.max(0, math.min(lastOffset, spellOffset + step))
    RenderOptions()
end

local function SpellWheel(_, delta)
    ScrollOptions(-(delta or arg1 or 0))
end
picker:SetScript("OnMouseWheel", SpellWheel)
for _, option in ipairs(optionRows) do
    option:EnableMouseWheel(true)
    option:SetScript("OnMouseWheel", SpellWheel)
end
previous:SetScript("OnClick", function() ScrollOptions(-SPELL_ROWS) end)
nextPage:SetScript("OnClick", function() ScrollOptions(SPELL_ROWS) end)

local function OpenPicker(binding)
    if activeBinding == binding and picker:IsShown() then
        picker:Hide()
        return
    end
    activeBinding = binding
    spellOptions = ListSpells()
    spellOffset = 0
    picker:ClearAllPoints()
    picker:SetPoint("TOPLEFT", selectors[binding], "BOTTOMLEFT", 0, -2)
    RenderOptions()
    picker:Show()
end

for index, binding in ipairs(mouseButtons) do
    local y = -57 - (index - 1) * 30
    local label = Label(setup, "GameFontHighlight", "TOPLEFT", 14, y - 5, white)
    label:SetText(binding.label)

    local selector = CreateFrame("Button", "OctoMobHealsSpellSelect" .. index, setup, "UIPanelButtonTemplate")
    selector:SetPoint("TOPLEFT", setup, "TOPLEFT", 122, y)
    selector:SetWidth(245)
    selector:SetHeight(24)
    selector.binding = binding.key
    selector:SetScript("OnClick", function(self)
        OpenPicker((self or this).binding)
    end)
    selectors[binding.key] = selector
end

local save = CreateFrame("Button", "OctoMobHealsSaveBindings", setup, "UIPanelButtonTemplate")
save:SetWidth(88)
save:SetHeight(23)
save:SetPoint("BOTTOMRIGHT", setup, "BOTTOMRIGHT", -13, 12)
save:SetText("Save")
save:SetScript("OnClick", function()
    settings.bindings = draft
    setup:Hide()
    UpdateSpellLabel()
end)

local dismissSetup = CreateFrame("Button", nil, setup, "UIPanelCloseButton")
dismissSetup:SetPoint("TOPRIGHT", setup, "TOPRIGHT", 2, 2)
dismissSetup:SetScript("OnClick", function()
    setup:Hide()
end)

setup:SetScript("OnHide", function()
    picker:Hide()
end)
if UISpecialFrames then
    table.insert(UISpecialFrames, "OctoMobHealsSetup")
end
setup:Hide()

local function OpenSetup()
    if setup:IsShown() then
        return
    end
    draft = {}
    for _, binding in ipairs(mouseButtons) do
        SetSelection(binding.key, settings.bindings[binding.key])
    end
    setup:Show()
end

local openSetup = CreateFrame("Button", "OctoMobHealsOpenSetup", header, "UIPanelButtonTemplate")
openSetup:SetWidth(65)
openSetup:SetHeight(20)
openSetup:SetPoint("TOPRIGHT", header, "TOPRIGHT", -29, -4)
openSetup:SetText("Setup")
openSetup:SetScript("OnClick", OpenSetup)

SLASH_OCTOMOBHEALS1 = "/omh"
SlashCmdList["OCTOMOBHEALS"] = function(message)
    local _, _, command, value = string.find(message or "", "^%s*(%S*)%s*(.-)%s*$")
    command = string.lower(command or "")
    if command == "" then
        TogglePanel()
    elseif command == "setup" then
        OpenSetup()
    elseif command == "spell" and value ~= "" then
        local spell = KnownSpell(value)
        if not spell then
            Print("Spell not found. Use the exact name from your spellbook.")
            return
        end
        settings.bindings.LeftButton = spell
        Print("Left-click spell set to " .. spell .. ".")
        UpdateSpellLabel()
        if setup:IsShown() then
            SetSelection("LeftButton", spell)
        end
    else
        Print("/omh toggles the panel. /omh setup opens click casting setup.")
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, addon)
    if (addon or arg1) ~= "OctoMobHeals" then
        return
    end
    loader:UnregisterEvent("ADDON_LOADED")
    if type(OctoMobHealsDB) ~= "table" then
        OctoMobHealsDB = {}
    end
    settings = OctoMobHealsDB
    if type(settings.bindings) ~= "table" then
        settings.bindings = {}
        if type(settings.spell) == "string" and settings.spell ~= "" then
            settings.bindings.LeftButton = settings.spell
        end
    end
    settings.spell = nil
    UpdateSpellLabel()
    if type(settings.left) == "number" and type(settings.bottom) == "number" then
        panel:ClearAllPoints()
        panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", settings.left, settings.bottom)
    end
    if not settings.hidden then
        panel:Show()
        Refresh(true)
    end
end)
