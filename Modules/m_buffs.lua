local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_buffs",
    description = "Show reminders for missing buffs or buff groups, with optional conditions.",
    defaultEnabled = false,
})
local conditions = addon.BuffConditions
local conditionEvents = {
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE",
    "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "GET_ITEM_INFO_RECEIVED",
    "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "SPELLS_CHANGED",
}

-- Party reminders are configured in their own subtab and stored separately from
-- the self-tracked buffs, groups, and conditions.
local function IsPartyUnit(unit)
    return type(unit) == "string" and unit:match("^party[1-4]$") ~= nil
end

local function PartyDB(self)
    self.db.party = self.db.party or {}
    return self.db.party
end

local function ScopeDB(self, party)
    return party and PartyDB(self) or self.db
end

local function SpellInfo(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        if info then return info.name, info.iconID end
    elseif GetSpellInfo then
        local name, _, icon = GetSpellInfo(id)
        return name, icon
    end
end

-- Rank names are identical; keep one representative ID per localized spell name.
-- Unresolved IDs remain separate so unavailable spell data does not lose members.
local function UniqueMembers(ids)
    local unique, seen = {}, {}
    for _, id in ipairs(ids) do
        local key = SpellInfo(id) or id
        if not seen[key] then
            unique[#unique + 1] = id
            seen[key] = true
        end
    end
    return unique
end

-- Spell IDs keep grouping independent of the client's locale.
local defaultGroups = {
    { name = "Paladin blessings", ids = {
        19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916, -- Might
        19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918, -- Wisdom
        20217, 25898, 1038, 25895, -- Kings, Salvation
        19977, 19978, 19979, 25890, -- Light
        20911, 20912, 20913, 20914, 25899, -- Sanctuary
        1044, 1022, 5599, 10278, 6940, 20729, -- Freedom, Protection, Sacrifice
    } },
    { name = "Paladin auras", ids = {
        465, 10290, 643, 10291, 1032, 10292, 10293, -- Devotion
        7294, 10298, 10299, 10300, 10301, -- Retribution
        19746, 20218, -- Concentration, Sanctity
        19876, 19895, 19896, -- Shadow Resistance
        19888, 19897, 19898, -- Frost Resistance
        19891, 19899, 19900, -- Fire Resistance
    } },
    { name = "Warlock armor", ids = {
        687, 696, -- Demon Skin
        706, 1086, 11733, 11734, 11735, -- Demon Armor
    } },
}
function mod:GetGroups(party)
    local db = ScopeDB(self, party)
    if not db.groups then
        db.groups = {}
        local grouped = {}
        for _, preset in ipairs(defaultGroups) do
            local group = { name = preset.name, ids = UniqueMembers(preset.ids), tracked = false }
            for _, id in ipairs(preset.ids) do
                grouped[id] = group
            end
            db.groups[#db.groups + 1] = group
        end
        -- Party groups start untracked; this legacy migration only applies to self.
        if not party then
            local individual = {}
            for _, id in ipairs(db.buffs or {}) do
                if grouped[id] then
                    grouped[id].tracked = true
                else
                    individual[#individual + 1] = id
                end
            end
            db.buffs = individual
        end
    end
    return db.groups
end

function mod:UpdateScope(party)
    if party then self:UpdatePartyBuffs() else self:UpdateBuffs() end
end

function mod:CurrentParty()
    return self.configParty == true
end

function mod:SaveGroup(index, name, text, tracked, party)
    name = name:match("^%s*(.-)%s*$")
    if name == "" then return nil, "Enter a group name." end
    local ids, seen = {}, {}
    for token in text:gmatch("[^,%s]+") do
        local id = tonumber(token)
        if not token:match("^%d+$") or not id or id < 1 or id > 2147483647 then
            return nil, "Use positive spell IDs separated by commas or spaces."
        end
        if not seen[id] then
            ids[#ids + 1] = id
            seen[id] = true
        end
    end
    if #ids == 0 then return nil, "Add at least one spell ID." end
    local groups = self:GetGroups(party)
    index = index or (#groups + 1)
    local group = groups[index] or {}
    group.name, group.ids, group.tracked = name, UniqueMembers(ids), tracked == true
    groups[index] = group
    if self.enabled then self:UpdateScope(party) end
    if self.RefreshConfigBuffs then self:RefreshConfigBuffs() end
    return index
end

function mod:DeleteGroup(index, party)
    local groups = self:GetGroups(party)
    if self.conditionEditor and self.conditionEditor.targetGroup == groups[index] then
        self.conditionEditor:Hide()
    end
    table.remove(groups, index)
    if self.enabled then self:UpdateScope(party) end
    if self.RefreshConfigBuffs then self:RefreshConfigBuffs() end
end

function mod:SetGroupTracked(index, tracked, party)
    self:GetGroups(party)[index].tracked = tracked == true
    if self.enabled then self:UpdateScope(party) end
    if self.RefreshConfigBuffs then self:RefreshConfigBuffs() end
end

local function ActiveBuffs(unit)
    unit = unit or "player"
    local active = {}
    -- Restricted aura queries fail in addon code; unknown is not "no buffs".
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then
        return active, false
    end
    for i = 1, 40 do
        local name, icon, spellID
        if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
            local aura = C_UnitAuras.GetBuffDataByIndex(unit, i)
            if not aura then break end
            name, icon, spellID = aura.name, aura.icon, aura.spellId
        else
            local count, debuffType, duration, expiration, source, stealable, personal
            name, icon, count, debuffType, duration, expiration, source, stealable, personal, spellID = UnitBuff(unit, i)
        end
        if not name then break end
        if spellID then active[spellID] = { name = name, icon = icon } end
    end
    return active, true
end

local function SpellbookIDs()
    local ids = {}
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local bank = Enum.SpellBookSpellBank.Player
        for tab = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
            for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                if info and info.spellID and (not Enum.SpellBookItemType or info.itemType == Enum.SpellBookItemType.Spell) then
                    ids[#ids + 1] = info.spellID
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for slot = offset + 1, offset + count do
                local kind, id = GetSpellBookItemInfo(slot, BOOKTYPE_SPELL or "spell")
                if kind == "SPELL" then ids[#ids + 1] = id end
            end
        end
    end
    return ids
end

function mod:GetConditionSettings(id, group, party)
    local db = ScopeDB(self, party)
    local settings = group and group.conditions or (not group and db.buffConditions and db.buffConditions[id])
    return settings or { enabled = false, expression = "" }
end

function mod:SaveConditionSettings(id, group, settings, party)
    local valid, err = conditions.Validate(settings.expression)
    if not valid and settings.enabled then return false, err end
    local saved = { enabled = settings.enabled == true, expression = settings.expression }
    local db = ScopeDB(self, party)
    if group then
        group.conditions = saved
    else
        db.buffConditions = db.buffConditions or {}
        db.buffConditions[id] = saved
    end
    if self.enabled then self:UpdateScope(party) end
    if self.RefreshConfigBuffs then self:RefreshConfigBuffs() end
    return true
end

function mod:NewConditionContext(active, unit)
    if active then return { active = active, readable = true } end
    local readable
    active, readable = ActiveBuffs(unit)
    return { active = active, readable = readable }
end

function mod:EvaluateConditions(id, group, context, settings, party)
    settings = settings or self:GetConditionSettings(id, group, party)
    if not settings.enabled then return true end
    context = context or self:NewConditionContext()
    if context.readable == false then return false, "Buff data is restricted by WoW." end
    local function HasBuff(query)
        if type(query) == "number" then return context.active[query] ~= nil end
        for _, aura in pairs(context.active) do
            if aura.name:lower() == query:lower() then return true end
        end
        return false
    end
    local helpers = {
        HasBuff = HasBuff,
        KnowsTrackedSpell = function()
            local ids = group and group.ids or { id }
            for _, spellID in ipairs(ids) do
                if (IsPlayerSpell and IsPlayerSpell(spellID)) or (IsSpellKnown and IsSpellKnown(spellID)) then
                    return true
                end
            end
            if not context.knownNames then
                context.knownNames = {}
                for _, spellID in ipairs(SpellbookIDs()) do
                    local name = SpellInfo(spellID)
                    if name then context.knownNames[name] = true end
                end
            end
            for _, spellID in ipairs(ids) do
                local name = SpellInfo(spellID)
                if name and context.knownNames[name] then return true end
            end
            return false
        end,
        InCombat = function() return UnitAffectingCombat and not not UnitAffectingCombat("player") or false end,
        InParty = function()
            if IsInGroup then return not not IsInGroup() end
            return (GetNumPartyMembers and GetNumPartyMembers() > 0)
                or (GetNumRaidMembers and GetNumRaidMembers() > 0) or false
        end,
        ActiveSpec = function(slot)
            local active
            if GetActiveTalentGroup then active = GetActiveTalentGroup()
            elseif GetActiveSpecGroup then active = GetActiveSpecGroup() end
            return active == slot
        end,
        WeaponEquipped = function(query)
            if not GetInventoryItemLink then return false end
            for _, slot in ipairs({ 16, 17, 18 }) do
                local link = GetInventoryItemLink("player", slot)
                if link then
                    local name = link:match("%[(.-)%]")
                    local classID
                    if GetItemInfoInstant then classID = select(6, GetItemInfoInstant(link))
                    elseif GetItemInfo then classID = select(12, GetItemInfo(link)) end
                    if name and name:lower() == query:lower() and classID == 2 then return true end
                end
            end
            return false
        end,
    }
    return conditions.Evaluate(settings.expression, helpers)
end

function mod:SearchSpells(query, party)
    query = query:match("^%s*(.-)%s*$")
    if query == "" then return {} end
    local candidates = {}
    local db = ScopeDB(self, party)
    local function Add(id, name, icon)
        if type(id) ~= "number" or id < 1 then return end
        if not name then name, icon = SpellInfo(id) end
        if name then candidates[id] = { id = id, name = name, icon = icon } end
    end
    if party then
        for i = 1, 4 do
            local unit = "party" .. i
            if not UnitExists or UnitExists(unit) then
                for id, aura in pairs(ActiveBuffs(unit)) do Add(id, aura.name, aura.icon) end
            end
        end
    else
        for id, aura in pairs(ActiveBuffs("player")) do Add(id, aura.name, aura.icon) end
    end
    for _, id in ipairs(db.buffs or {}) do Add(id) end
    for _, groups in ipairs({ defaultGroups, self:GetGroups(party) }) do
        for _, group in ipairs(groups) do
            for _, id in ipairs(group.ids) do Add(id) end
        end
    end
    -- Read the spellbook, rather than scanning arbitrary spell IDs every keystroke.
    for _, id in ipairs(SpellbookIDs()) do Add(id) end
    -- Some clients also resolve an exact name or ID outside the spellbook.
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(tonumber(query) or query)
        if info then Add(info.spellID, info.name, info.iconID) end
    elseif GetSpellInfo then
        local name, _, icon, _, _, _, id = GetSpellInfo(tonumber(query) or query)
        Add(id, name, icon)
    end
    local results = {}
    for id, entry in pairs(candidates) do
        if entry.name:lower():find(query:lower(), 1, true) or tostring(id) == query then
            results[#results + 1] = entry
        end
    end
    table.sort(results, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    local unique, seen = {}, {}
    for _, entry in ipairs(results) do
        if not seen[entry.name] then
            unique[#unique + 1] = entry
            seen[entry.name] = true
        end
    end
    return unique
end

function mod:SetBuffTracked(id, tracked, party)
    local db = ScopeDB(self, party)
    db.buffs = db.buffs or {}
    for i, savedID in ipairs(db.buffs) do
        if savedID == id then
            if not tracked then table.remove(db.buffs, i) end
            if self.enabled then self:UpdateScope(party) end
            return
        end
    end
    if tracked then db.buffs[#db.buffs + 1] = id end
    if self.enabled then self:UpdateScope(party) end
end

local function GroupPresent(group, active)
    for _, id in ipairs(group.ids) do
        if active[id] then return true end
        local name = SpellInfo(id)
        if name then
            for _, aura in pairs(active) do
                if aura.name == name then return true end
            end
        end
    end
    return false
end

local function MissingBuffs(self, ids, groups, active, context, party)
    local missing = {}
    context = context or self:NewConditionContext(active)
    for _, id in ipairs(ids) do
        local name, texture = SpellInfo(id)
        if name and not active[id] and self:EvaluateConditions(id, nil, context, nil, party) then
            missing[#missing + 1] = { id = id, icon = texture }
        end
    end
    for _, group in ipairs(groups) do
        if group.tracked then
            local reminder
            for _, id in ipairs(group.ids) do
                local name, texture = SpellInfo(id)
                if name and not reminder then
                    reminder = { id = id, icon = texture, groupName = group.name }
                end
            end
            if reminder and not GroupPresent(group, active)
                and self:EvaluateConditions(nil, group, context, nil, party) then
                missing[#missing + 1] = reminder
            end
        end
    end
    return missing
end

local function AttachReminderDrag(self, icon, display, isParty)
    icon:EnableMouse(true)
    icon:RegisterForDrag("LeftButton")
    icon:SetScript("OnDragStart", function()
        local locked
        if isParty then locked = self.db.partyPositionLocked else locked = self.db.positionLocked end
        if locked then return end
        display:StartMoving()
        if isParty then self.partyDragging = true else self.dragging = true end
        GameTooltip:Hide()
    end)
    icon:SetScript("OnDragStop", function()
        if isParty then self:StopPartyMoving() else self:StopMoving() end
    end)
end

local function CreateReminderIcon(self, isParty)
    local display = isParty and self.partyDisplay or self.display
    local icon = CreateFrame("Frame", nil, display)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints()
    if isParty then
        icon.label = icon:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        icon.label:SetJustifyH("CENTER")
    end
    AttachReminderDrag(self, icon, display, isParty)
    icon:SetScript("OnEnter", function(frame)
        GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(frame.spellID)
        if frame.groupName then GameTooltip:AddLine("Group: " .. frame.groupName) end
        if isParty then GameTooltip:AddLine("Missing on: " .. frame.member) end
        GameTooltip:Show()
    end)
    icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return icon
end

function mod:UpdateBuffs()
    local active, readable = ActiveBuffs("player")
    if not readable then
        self.display:Hide()
        return
    end
    local groups = self:GetGroups()
    local missing = MissingBuffs(self, self.db.buffs or {}, groups, active)
    local size = self.db.iconSize or 36
    local spacing = size + 4

    for i, buff in ipairs(missing) do
        local icon = self.icons[i]
        if not icon then
            icon = CreateReminderIcon(self)
            self.icons[i] = icon
        end
        icon.spellID = buff.id
        icon.groupName = buff.groupName
        icon:SetSize(size, size)
        icon.texture:SetTexture(buff.icon)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", (i - 1) % 10 * spacing, -math.floor((i - 1) / 10) * spacing)
        icon:Show()
    end
    for i = #missing + 1, #self.icons do self.icons[i]:Hide() end
    self.display:SetSize(math.max(1, math.min(#missing, 10) * spacing - 4),
        math.max(1, math.ceil(#missing / 10) * spacing - 4))
    if #missing > 0 then self.display:Show() else self.display:Hide() end
end

function mod:StopMoving()
    if not self.dragging then return end
    self.display:StopMovingOrSizing()
    self.dragging = false
    local x, y = self.display:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    self.db.position = { x = x - parentX, y = y - parentY }
    self.display:ClearAllPoints()
    self.display:SetPoint("CENTER", UIParent, "CENTER", self.db.position.x, self.db.position.y)
end

function mod:StopPartyMoving()
    if not self.partyDragging then return end
    self.partyDisplay:StopMovingOrSizing()
    self.partyDragging = false
    local x, y = self.partyDisplay:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    self.db.partyPosition = { x = x - parentX, y = y - parentY }
    self.partyDisplay:ClearAllPoints()
    self.partyDisplay:SetPoint("CENTER", UIParent, "CENTER", self.db.partyPosition.x, self.db.partyPosition.y)
end

local function PartyUnits()
    local units = {}
    for i = 1, 4 do
        local unit = "party" .. i
        if not UnitExists or UnitExists(unit) then
            units[#units + 1] = {
                unit = unit, index = i, name = UnitName and UnitName(unit) or unit,
            }
        end
    end
    return units
end

function mod:UpdatePartyBuffs()
    if not self.partyDisplay then return end
    local db = PartyDB(self)
    local groups = self:GetGroups(true)
    local hasRules = #(db.buffs or {}) > 0
    if not hasRules then
        for _, group in ipairs(groups) do
            if group.tracked then hasRules = true break end
        end
    end
    if not hasRules then
        for i = 1, #self.partyIcons do self.partyIcons[i]:Hide() end
        self.partyDisplay:Hide()
        return
    end
    local missing = {}
    for _, member in ipairs(PartyUnits()) do
        local active, readable = ActiveBuffs(member.unit)
        if readable then
            local context = self:NewConditionContext(active, member.unit)
            for _, buff in ipairs(MissingBuffs(self, db.buffs or {}, groups, active, context, true)) do
                buff.unit, buff.unitIndex, buff.member = member.unit, member.index, member.name
                missing[#missing + 1] = buff
            end
        end
    end
    table.sort(missing, function(a, b)
        if a.unitIndex ~= b.unitIndex then return a.unitIndex < b.unitIndex end
        local nameA, nameB = SpellInfo(a.id) or "", SpellInfo(b.id) or ""
        if nameA ~= nameB then return nameA < nameB end
        if a.groupName ~= b.groupName then return (a.groupName or "") < (b.groupName or "") end
        return a.id < b.id
    end)
    local size = self.db.iconSize or 36
    local spacingX, spacingY = size + 4, size + 22
    for i, buff in ipairs(missing) do
        local icon = self.partyIcons[i]
        if not icon then
            icon = CreateReminderIcon(self, true)
            self.partyIcons[i] = icon
        end
        icon.spellID, icon.groupName = buff.id, buff.groupName
        icon.unit, icon.member = buff.unit, buff.member
        icon:SetSize(size, size)
        icon.texture:SetTexture(buff.icon)
        icon.label:SetText(buff.member)
        icon.label:SetPoint("TOP", icon, "BOTTOM", 0, -2)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", (i - 1) % 10 * spacingX, -math.floor((i - 1) / 10) * spacingY)
        icon:Show()
    end
    for i = #missing + 1, #self.partyIcons do self.partyIcons[i]:Hide() end
    self.partyDisplay:SetSize(math.max(1, math.min(#missing, 10) * spacingX - 4),
        math.max(1, math.ceil(#missing / 10) * spacingY - 8))
    if #missing > 0 then self.partyDisplay:Show() else self.partyDisplay:Hide() end
end

function mod:OnEnable()
    if not self.display then
        self.display = self:TrackFrame(CreateFrame("Frame", nil, UIParent))
        self.display:SetClampedToScreen(true)
        self.display:SetScript("OnHide", function() self:StopMoving() end)
        self.icons = {}
    end
    if not self.partyDisplay then
        self.partyDisplay = self:TrackFrame(CreateFrame("Frame", nil, UIParent))
        self.partyDisplay:SetClampedToScreen(true)
        self.partyDisplay:SetScript("OnHide", function() self:StopPartyMoving() end)
        self.partyIcons = {}
    end
    self.display:SetMovable(not self.db.positionLocked)
    local position = self.db.position or { x = 0, y = -120 }
    self.display:ClearAllPoints()
    self.display:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
    self.partyDisplay:SetMovable(not self.db.partyPositionLocked)
    local partyPosition = self.db.partyPosition or { x = 0, y = -180 }
    self.partyDisplay:ClearAllPoints()
    self.partyDisplay:SetPoint("CENTER", UIParent, "CENTER", partyPosition.x, partyPosition.y)
    self:RegisterEvent("UNIT_AURA", function(self, _, unit)
        if unit == "player" then self:UpdateBuffs() end
        if IsPartyUnit(unit) then self:UpdatePartyBuffs() end
    end)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", function(self)
        self:UpdateBuffs()
        self:UpdatePartyBuffs()
    end)
    for _, event in ipairs(conditionEvents) do
        self:RegisterEvent(event, function(self, event, unit)
            if event ~= "UNIT_INVENTORY_CHANGED" or unit == "player" then
                self:UpdateBuffs()
                self:UpdatePartyBuffs()
            end
        end)
    end
    self:UpdateBuffs()
    self:UpdatePartyBuffs()
end

function mod:OnDisable()
    self.display:Hide()
    if self.partyDisplay then self.partyDisplay:Hide() end
    GameTooltip:Hide()
end

function mod:BuildConditionEditor(parent)
    local editor = CreateFrame("Frame", "m_utilsBuffConditionEditor", parent, "BackdropTemplate")
    editor:SetFrameStrata("FULLSCREEN_DIALOG")
    editor:SetSize(560, 460)
    editor:SetPoint("CENTER", UIParent, "CENTER")
    editor:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    editor:SetBackdropColor(0.06, 0.06, 0.10, 1)
    editor:EnableMouse(true)
    editor:Hide()
    local function Label(text, y)
        local label = editor:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", 20, y)
        label:SetWidth(520)
        label:SetJustifyH("LEFT")
        label:SetText(text)
        return label
    end
    local title = Label("Conditions", -20)
    local enabled = CreateFrame("CheckButton", "m_utilsBuffConditionsEnabled", editor, "UICheckButtonTemplate")
    enabled:SetPoint("TOPLEFT", 20, -46)
    _G.m_utilsBuffConditionsEnabledText:SetText("Enable conditions")
    Label("Lua-style expression: and / or / not / parentheses. No arbitrary Lua code.", -82)
    local scroll = CreateFrame("ScrollFrame", nil, editor, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 26, -104)
    scroll:SetSize(490, 90)
    local expression = CreateFrame("EditBox", "m_utilsBuffConditionExpression", scroll)
    expression:SetMultiLine(true)
    expression:SetAutoFocus(false)
    expression:SetFontObject("GameFontHighlightSmall")
    expression:SetSize(490, 90)
    scroll:SetScrollChild(expression)
    Label("Preset argument: buff name/ID or exact weapon name", -206)
    local argument = CreateFrame("EditBox", "m_utilsBuffConditionArgument", editor, "InputBoxTemplate")
    argument:SetPoint("TOPLEFT", 26, -228)
    argument:SetSize(490, 24)
    argument:SetAutoFocus(false)
    local status = Label("Preset buttons append an AND clause. Save applies changes.", -366)
    editor.status = status
    local function Button(name, text, x, y, callback)
        local button = CreateFrame("Button", name, editor, "UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT", x, y)
        button:SetSize(160, 24)
        button:SetText(text)
        button:SetScript("OnClick", callback)
        return button
    end
    local function Append(clause)
        local text = expression:GetText():match("^%s*(.-)%s*$")
        text = text:gsub("^return%s+", "")
        expression:SetText(text == "" and clause or ("(" .. text .. ")\nand " .. clause))
        status:SetText("Unsaved changes. All preset clauses must match.")
    end
    local function WithArgument(helper, allowID)
        local text = argument:GetText():match("^%s*(.-)%s*$")
        if text == "" then status:SetText("Enter a buff name/ID or weapon name first."); return end
        local value = allowID and text:match("^%d+$") and text or string.format("%q", text)
        Append(helper .. "(" .. value .. ")")
    end
    Button("m_utilsBuffConditionKnown", "Has skill", 20, -266, function() Append("KnowsTrackedSpell()") end)
    Button("m_utilsBuffConditionCombat", "In combat", 190, -266, function() Append("InCombat()") end)
    Button("m_utilsBuffConditionPeace", "Not in combat", 360, -266, function() Append("not InCombat()") end)
    Button("m_utilsBuffConditionParty", "In party / raid", 20, -296, function() Append("InParty()") end)
    Button("m_utilsBuffConditionBuff", "Has buff", 190, -296, function() WithArgument("HasBuff", true) end)
    Button("m_utilsBuffConditionWeapon", "Weapon name", 360, -296, function() WithArgument("WeaponEquipped") end)
    Button("m_utilsBuffConditionSpec1", "Active spec 1", 20, -326, function() Append("ActiveSpec(1)") end)
    Button("m_utilsBuffConditionSpec2", "Active spec 2", 190, -326, function() Append("ActiveSpec(2)") end)
    local function Draft()
        return { enabled = enabled:GetChecked(), expression = expression:GetText() }
    end
    Button("m_utilsBuffConditionTest", "Test", 20, -416, function()
        if not mod:CurrentParty() then
            local matches, err = self:EvaluateConditions(editor.targetID, editor.targetGroup, nil, Draft(), false)
            status:SetText(err and ("Error: " .. err) or (matches and "Matches now." or "Does not match now."))
            return
        end
        local units = PartyUnits()
        if #units == 0 then
            status:SetText("Not in a party.")
            return
        end
        local matched, err = 0
        for _, member in ipairs(units) do
            local active, readable = ActiveBuffs(member.unit)
            if not readable then
                err = "Buff data is restricted by WoW."
                break
            end
            local context = self:NewConditionContext(active, member.unit)
            local matches, failure = self:EvaluateConditions(editor.targetID, editor.targetGroup,
                context, Draft(), true)
            if failure then err = failure break end
            if matches then matched = matched + 1 end
        end
        status:SetText(err and ("Error: " .. err) or (matched > 0
            and ("Matches on " .. matched .. " of " .. #units .. " party members.")
            or "Does not match on any party member."))
    end)
    Button("m_utilsBuffConditionSave", "Save", 190, -416, function()
        local draft = Draft()
        local ok, err = self:SaveConditionSettings(editor.targetID, editor.targetGroup, draft, mod:CurrentParty())
        status:SetText(ok and "Conditions saved." or ("Error: " .. err))
    end)
    Button("m_utilsBuffConditionClose", "Close", 360, -416, function() editor:Hide() end)
    function editor:Open(id, group)
        self.targetID, self.targetGroup = id, group
        local settings = mod:GetConditionSettings(id, group, mod:CurrentParty())
        title:SetText("Conditions: " .. (group and group.name or SpellInfo(id) or ("Spell " .. id)))
        enabled:SetChecked(settings.enabled)
        expression:SetText(settings.expression)
        argument:SetText("")
        scroll:SetVerticalScroll(0)
        status:SetText("Preset buttons append an AND clause. Save applies changes.")
        self:Show()
    end
    expression:SetScript("OnEscapePressed", function() editor:Hide() end)
    argument:SetScript("OnEscapePressed", function() editor:Hide() end)
    editor:SetScript("OnHide", function()
        expression:ClearFocus()
        argument:ClearFocus()
    end)
    return editor
end

function mod:BuildSpellSearch(parent, addMember)
    local finder = CreateFrame("Frame", "m_utilsBuffSpellSearch", parent, "BackdropTemplate")
    finder:SetFrameStrata("FULLSCREEN_DIALOG")
    finder:SetSize(510, 360)
    finder:SetPoint("CENTER", parent, "CENTER")
    finder:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    finder:SetBackdropColor(0.06, 0.06, 0.10, 1)
    finder:EnableMouse(true)
    finder:Hide()
    local title = finder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 20, -18)
    title:SetText("Find spells by name — click a result to add it")
    local search = CreateFrame("EditBox", "m_utilsBuffSpellQuery", finder, "InputBoxTemplate")
    search:SetPoint("TOPLEFT", 26, -48)
    search:SetSize(450, 24)
    search:SetAutoFocus(false)
    local scroll = CreateFrame("ScrollFrame", nil, finder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, -82)
    scroll:SetSize(450, 200)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(450, 1)
    scroll:SetScrollChild(content)
    local status = finder:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    status:SetPoint("TOPLEFT", 20, -294)
    status:SetWidth(470)
    status:SetJustifyH("LEFT")
    local rows = {}
    local function Refresh()
        local results = self:SearchSpells(search:GetText(), self:CurrentParty())
        for i, spell in ipairs(results) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
                row:SetSize(440, 26)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * 28)
                row:SetScript("OnClick", function(button)
                    if not addMember(button.spellID) then
                        status:SetText("Already in this group.")
                        return
                    end
                    status:SetText("Added " .. button.spellName .. ". Save the group when finished.")
                end)
                row:SetScript("OnEnter", function(button)
                    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                    GameTooltip:SetSpellByID(button.spellID)
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                rows[i] = row
            end
            row.spellID, row.spellName = spell.id, spell.name
            row:SetText(spell.name .. " (all ranks)")
            row:Show()
        end
        for i = #results + 1, #rows do rows[i]:Hide() end
        content:SetSize(450, math.max(1, #results * 28))
        status:SetText(#results > 0 and (#results .. " results. Each entry includes all ranks.")
            or "Search spellbook, active buffs, and default/saved groups. No complete spell database.")
    end
    local close = CreateFrame("Button", "m_utilsBuffSpellSearchClose", finder, "UIPanelButtonTemplate")
    close:SetPoint("BOTTOMRIGHT", -20, 14)
    close:SetSize(100, 24)
    close:SetText("Done")
    close:SetScript("OnClick", function() finder:Hide() end)
    search:SetScript("OnTextChanged", Refresh)
    search:SetScript("OnEscapePressed", function() finder:Hide() end)
    finder:SetScript("OnShow", function()
        search:SetText("")
        Refresh()
    end)
    finder:SetScript("OnHide", function()
        search:ClearFocus()
        GameTooltip:Hide()
    end)
    return finder
end

function mod:BuildGroupEditor(parent)
    local editor = CreateFrame("Frame", "m_utilsBuffGroupEditor", parent, "BackdropTemplate")
    editor:SetFrameStrata("DIALOG")
    editor:SetSize(740, 400)
    editor:SetPoint("CENTER", UIParent, "CENTER")
    editor:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    editor:SetBackdropColor(0.06, 0.06, 0.10, 1)
    editor:EnableMouse(true)
    editor:Hide()

    local function Label(text, x, y)
        local label = editor:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", x, y)
        label:SetText(text)
        return label
    end
    local function Button(name, text, x, y, width, callback)
        local button = CreateFrame("Button", name, editor, "UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT", x, y)
        button:SetSize(width, 24)
        button:SetText(text)
        button:SetScript("OnClick", callback)
        return button
    end
    Label("Buff groups — any active member satisfies a tracked group", 20, -18)
    local groupScroll = CreateFrame("ScrollFrame", "m_utilsBuffGroupTabsScroll", editor, "UIPanelScrollFrameTemplate")
    groupScroll:SetPoint("TOPLEFT", 20, -48)
    groupScroll:SetSize(160, 292)
    local groupContent = CreateFrame("Frame", "m_utilsBuffGroupTabs", groupScroll)
    groupContent:SetSize(160, 1)
    groupScroll:SetScrollChild(groupContent)
    local tabs = {}
    local counter = Label("", 220, -48)
    Label("Name", 220, -108)
    local name = CreateFrame("EditBox", "m_utilsBuffGroupName", editor, "InputBoxTemplate")
    name:SetPoint("TOPLEFT", 226, -130)
    name:SetSize(480, 24)
    name:SetAutoFocus(false)

    local tracked = CreateFrame("CheckButton", "m_utilsBuffGroupTracked", editor, "UICheckButtonTemplate")
    tracked:SetPoint("TOPLEFT", 220, -160)
    _G.m_utilsBuffGroupTrackedText:SetText("Track this group")
    Label("Members — hover for details; click to remove", 220, -202)
    local scroll = CreateFrame("ScrollFrame", nil, editor, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 226, -228)
    scroll:SetSize(460, 80)
    local content = CreateFrame("Frame", "m_utilsBuffGroupMembers", scroll)
    content:SetSize(460, 1)
    scroll:SetScrollChild(content)
    local empty = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 0, -4)
    empty:SetText("No members. Use Find spells to add buffs.")
    local members, icons = {}, {}
    local function RefreshMembers()
        for i, id in ipairs(members) do
            local icon = icons[i]
            if not icon then
                icon = CreateFrame("Button", nil, content)
                icon:SetSize(36, 36)
                icon:SetPoint("TOPLEFT", (i - 1) % 11 * 40, -math.floor((i - 1) / 11) * 40)
                icon.texture = icon:CreateTexture(nil, "ARTWORK")
                icon.texture:SetAllPoints()
                icon:SetScript("OnEnter", function(button)
                    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                    GameTooltip:SetSpellByID(button.spellID)
                    GameTooltip:AddLine("Spell ID: " .. button.spellID)
                    GameTooltip:AddLine("Accepts all ranks of this spell.")
                    GameTooltip:AddLine("Click to remove from this group.")
                    GameTooltip:Show()
                end)
                icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
                icon:SetScript("OnClick", function(button)
                    table.remove(members, button.memberIndex)
                    GameTooltip:Hide()
                    RefreshMembers()
                end)
                icons[i] = icon
            end
            local _, texture = SpellInfo(id)
            icon.spellID, icon.memberIndex = id, i
            icon.texture:SetTexture(texture or 134400)
            icon:Show()
        end
        for i = #members + 1, #icons do icons[i]:Hide() end
        if #members == 0 then empty:Show() else empty:Hide() end
        content:SetSize(460, math.max(1, math.ceil(#members / 11) * 40))
    end
    local finder = self:BuildSpellSearch(editor, function(id)
        local name = SpellInfo(id)
        for _, member in ipairs(members) do
            if member == id or (name and SpellInfo(member) == name) then return false end
        end
        members[#members + 1] = id
        RefreshMembers()
        return true
    end)
    Button("m_utilsBuffGroupFindSpells", "Find spells", 590, -194, 120, function() finder:Show() end)
    local status = Label("Save before switching groups. New groups are not tracked by default.", 220, -322)
    status:SetWidth(500)
    status:SetJustifyH("LEFT")
    local index
    local function Refresh(selected)
        local groups = self:GetGroups(self:CurrentParty())
        index = selected
        local group = index and groups[index]
        counter:SetText(group and ("Group " .. index .. " of " .. #groups) or "New group")
        name:SetText(group and group.name or "")
        members = UniqueMembers(group and group.ids or {})
        RefreshMembers()
        scroll:SetVerticalScroll(0)
        tracked:SetChecked(group and group.tracked == true or false)
        name:ClearFocus()
        status:SetText("Save before switching groups. New groups are not tracked by default.")
        for i, savedGroup in ipairs(groups) do
            local tab = tabs[i]
            if not tab then
                tab = CreateFrame("Button", "m_utilsBuffGroupTab" .. i, groupContent, "UIPanelButtonTemplate")
                tab:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
                tab:SetSize(160, 28)
                tab.groupIndex = i
                tab:SetScript("OnClick", function(button) Refresh(button.groupIndex) end)
                tabs[i] = tab
            end
            tab:SetText(savedGroup.name)
            if i == index then tab:LockHighlight() else tab:UnlockHighlight() end
            tab:Show()
        end
        for i = #groups + 1, #tabs do tabs[i]:Hide() end
        groupContent:SetSize(160, math.max(1, #groups * 32))
        if index then
            local top, current = (index - 1) * 32, groupScroll:GetVerticalScroll()
            if top < current then
                groupScroll:SetVerticalScroll(top)
            elseif top + 28 > current + 292 then
                groupScroll:SetVerticalScroll(top + 28 - 292)
            end
        end
    end
    Button("m_utilsBuffGroupNew", "New", 220, -72, 100, function() Refresh(nil) end)
    Button("m_utilsBuffGroupDelete", "Delete", 330, -72, 100, function()
        if index then
            self:DeleteGroup(index, self:CurrentParty())
            local count = #self:GetGroups(self:CurrentParty())
            Refresh(count > 0 and math.min(index, count) or nil)
        end
    end)
    Button("m_utilsBuffGroupSave", "Save", 500, -360, 100, function()
        local saved, err = self:SaveGroup(index, name:GetText(), table.concat(members, ", "),
            tracked:GetChecked(), self:CurrentParty())
        if saved then
            Refresh(saved)
            status:SetText("Group saved.")
        else
            status:SetText(err)
        end
    end)
    Button("m_utilsBuffGroupClose", "Close", 610, -360, 100, function() editor:Hide() end)
    name:SetScript("OnEscapePressed", function() editor:Hide() end)
    editor:SetScript("OnHide", function()
        finder:Hide()
        name:ClearFocus()
        GameTooltip:Hide()
    end)
    editor:SetScript("OnShow", function() Refresh(#self:GetGroups(self:CurrentParty()) > 0 and 1 or nil) end)
    return editor
end

function mod:BuildConfigUI(parent, offset)
    self:GetGroups()
    self.conditionEditor = self:BuildConditionEditor(parent)

    -- The two scopes share the controls below but never share saved rules.
    local selfTab = CreateFrame("Button", "m_utilsBuffScopeSelf", parent, "UIPanelButtonTemplate")
    selfTab:SetPoint("TOPLEFT", 24, offset)
    selfTab:SetSize(110, 24)
    selfTab:SetText("On me")
    local partyTab = CreateFrame("Button", "m_utilsBuffScopeParty", parent, "UIPanelButtonTemplate")
    partyTab:SetPoint("TOPLEFT", 140, offset)
    partyTab:SetSize(110, 24)
    partyTab:SetText("On party")

    local sizeLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    sizeLabel:SetPoint("TOPLEFT", 24, offset - 36)
    sizeLabel:SetText("Reminder icon size")
    local sizeValue = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    sizeValue:SetPoint("TOPLEFT", 340, offset - 58)
    local slider = CreateFrame("Slider", "m_utilsBuffSizeSlider", parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", 24, offset - 58)
    slider:SetSize(280, 16)
    slider:SetMinMaxValues(16, 96)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    _G.m_utilsBuffSizeSliderLow:SetText("16")
    _G.m_utilsBuffSizeSliderHigh:SetText("96")
    _G.m_utilsBuffSizeSliderText:SetText("")
    slider:SetScript("OnValueChanged", function(_, value)
        local size = math.max(16, math.min(96, math.floor(value + 0.5)))
        self.db.iconSize = size
        sizeValue:SetText(size .. " px")
        if self.enabled then
            self:UpdateBuffs()
            self:UpdatePartyBuffs()
        end
    end)
    slider:SetValue(self.db.iconSize or 36)

    local lock = CreateFrame("Button", "m_utilsBuffLockButton", parent, "UIPanelButtonTemplate")
    lock:SetPoint("TOPLEFT", 390, offset - 54)
    lock:SetSize(130, 24)
    local function UpdateLockText()
        local locked
        if self:CurrentParty() then locked = self.db.partyPositionLocked else locked = self.db.positionLocked end
        lock:SetText(locked and "Unlock position" or "Lock position")
    end
    lock:SetScript("OnClick", function()
        if self:CurrentParty() then
            self.db.partyPositionLocked = not self.db.partyPositionLocked
            if self.db.partyPositionLocked then self:StopPartyMoving() end
            if self.partyDisplay then self.partyDisplay:SetMovable(not self.db.partyPositionLocked) end
        else
            self.db.positionLocked = not self.db.positionLocked
            if self.db.positionLocked then self:StopMoving() end
            if self.display then self.display:SetMovable(not self.db.positionLocked) end
        end
        UpdateLockText()
    end)
    UpdateLockText()

    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", 24, offset - 102)
    label:SetWidth(340)
    local editor = self:BuildGroupEditor(parent)
    local groups = CreateFrame("Button", "m_utilsBuffGroupsButton", parent, "UIPanelButtonTemplate")
    groups:SetPoint("TOPLEFT", 390, offset - 90)
    groups:SetSize(130, 24)
    groups:SetText("Edit groups")
    groups:SetScript("OnClick", function() editor:Show() end)

    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 24, offset - 122)
    scroll:SetSize(480, 186)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(480, 1)
    scroll:SetScrollChild(content)
    local empty = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 0, -4)

    local function ScanUnits(party)
        if not party then
            local active, readable = ActiveBuffs("player")
            return { { unit = "player", active = active, readable = readable } }, readable
        end
        local units, readable = {}, true
        for i = 1, 4 do
            local unit = "party" .. i
            if not UnitExists or UnitExists(unit) then
                local active, ok = ActiveBuffs(unit)
                if not ok then readable = false end
                units[#units + 1] = {
                    unit = unit, active = active, readable = ok,
                    name = UnitName and UnitName(unit) or unit,
                }
            end
        end
        return units, readable
    end

    local rows = {}
    local function Refresh()
        local party = self:CurrentParty()
        local units, readable = ScanUnits(party)
        if not readable then return end
        local db = ScopeDB(self, party)
        local groups = self:GetGroups(party)
        local active = {}
        for _, member in ipairs(units) do
            for id, aura in pairs(member.active or {}) do active[id] = aura end
        end
        local contexts = {}
        for _, member in ipairs(units) do
            contexts[member.unit] = self:NewConditionContext(member.active, member.unit)
        end
        local selected, entries = {}, {}
        for _, id in ipairs(db.buffs or {}) do selected[id] = true end
        for id, aura in pairs(active) do
            entries[#entries + 1] = { id = id, name = aura.name, icon = aura.icon }
        end
        for id in pairs(selected) do
            if not active[id] then
                local name, icon = SpellInfo(id)
                entries[#entries + 1] = { id = id, name = name or ("Spell " .. id), icon = icon }
            end
        end
        for index, group in ipairs(groups) do
            if group.tracked then
                local texture
                for _, id in ipairs(group.ids) do
                    local name, icon = SpellInfo(id)
                    if name then
                        texture = icon
                        break
                    end
                end
                entries[#entries + 1] = { groupIndex = index, name = group.name, icon = texture }
            end
        end
        table.sort(entries, function(a, b)
            if a.name == b.name then
                if (a.groupIndex ~= nil) ~= (b.groupIndex ~= nil) then return a.id ~= nil end
                return (a.id or a.groupIndex) < (b.id or b.groupIndex)
            end
            return a.name < b.name
        end)
        local function MissingCount(entry)
            local count = 0
            local group = entry.groupIndex and groups[entry.groupIndex]
            for _, member in ipairs(units) do
                local present = group and GroupPresent(group, member.active or {})
                    or (member.active or {})[entry.id] ~= nil
                if not present and self:EvaluateConditions(entry.id, group, contexts[member.unit], nil, party) then
                    count = count + 1
                end
            end
            return count
        end
        for i, entry in ipairs(entries) do
            local row = rows[i]
            if not row then
                row = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
                row:SetSize(26, 26)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(24, 24)
                row.icon:SetPoint("LEFT", row, "RIGHT", 6, 0)
                row.label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
                row.label:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                row.label:SetWidth(320)
                row.label:SetJustifyH("LEFT")
                row:SetScript("OnClick", function(check)
                    local scope = self:CurrentParty()
                    if check.groupIndex then
                        self:SetGroupTracked(check.groupIndex, check:GetChecked(), scope)
                    else
                        self:SetBuffTracked(check.spellID, check:GetChecked(), scope)
                    end
                    Refresh()
                end)
                row:SetScript("OnEnter", function(check)
                    local scope = self:CurrentParty()
                    GameTooltip:SetOwner(check, "ANCHOR_RIGHT")
                    if check.groupIndex then
                        local group = self:GetGroups(scope)[check.groupIndex]
                        GameTooltip:SetText(group.name .. " (group)")
                        GameTooltip:AddLine("Any member, at any rank, satisfies this group.")
                        for _, id in ipairs(UniqueMembers(group.ids)) do
                            GameTooltip:AddLine(SpellInfo(id) or ("Spell " .. id))
                        end
                    else
                        GameTooltip:SetSpellByID(check.spellID)
                        GameTooltip:AddLine("Spell ID: " .. check.spellID)
                    end
                    if scope then GameTooltip:AddLine("Checked on party members.") end
                    local group = check.groupIndex and self:GetGroups(scope)[check.groupIndex]
                    local settings = self:GetConditionSettings(check.spellID, group, scope)
                    if settings.enabled then GameTooltip:AddLine("Conditions: " .. settings.expression) end
                    if check.conditionError then GameTooltip:AddLine("Condition error: " .. check.conditionError) end
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                row.conditions = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
                row.conditions:SetSize(26, 26)
                row.conditions:SetPoint("LEFT", row, "LEFT", 402, 0)
                row.conditions:SetScript("OnClick", function(check)
                    local scope = self:CurrentParty()
                    local group = row.groupIndex and self:GetGroups(scope)[row.groupIndex]
                    local settings = self:GetConditionSettings(row.spellID, group, scope)
                    self:SaveConditionSettings(row.spellID, group, {
                        enabled = check:GetChecked(), expression = settings.expression,
                    }, scope)
                    Refresh()
                end)
                row.conditions:SetScript("OnEnter", function(check)
                    local scope = self:CurrentParty()
                    local group = row.groupIndex and self:GetGroups(scope)[row.groupIndex]
                    local settings = self:GetConditionSettings(row.spellID, group, scope)
                    GameTooltip:SetOwner(check, "ANCHOR_RIGHT")
                    GameTooltip:SetText("Enable conditions")
                    GameTooltip:AddLine(settings.expression)
                    if row.conditionError then GameTooltip:AddLine("Error: " .. row.conditionError) end
                    GameTooltip:Show()
                end)
                row.conditions:SetScript("OnLeave", function() GameTooltip:Hide() end)
                row.configureConditions = CreateFrame("Button", nil, row)
                row.configureConditions:SetSize(24, 24)
                row.configureConditions:SetPoint("LEFT", row, "LEFT", 440, 0)
                local cog = row.configureConditions:CreateTexture(nil, "ARTWORK")
                cog:SetAllPoints()
                cog:SetTexture("Interface\\Buttons\\UI-OptionsButton")
                row.configureConditions:SetScript("OnClick", function()
                    local scope = self:CurrentParty()
                    local group = row.groupIndex and self:GetGroups(scope)[row.groupIndex]
                    self.conditionEditor:Open(row.spellID, group)
                end)
                row.configureConditions:SetScript("OnEnter", function(button)
                    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                    GameTooltip:SetText("Configure conditions")
                    GameTooltip:Show()
                end)
                row.configureConditions:SetScript("OnLeave", function() GameTooltip:Hide() end)
                rows[i] = row
            end
            row.spellID = entry.id
            row.groupIndex = entry.groupIndex
            row:SetChecked(entry.groupIndex ~= nil or selected[entry.id] == true)
            row.icon:SetTexture(entry.icon or 134400)
            local count = MissingCount(entry)
            local group = entry.groupIndex and groups[entry.groupIndex]
            local settings = self:GetConditionSettings(entry.id, group, party)
            local _, err = self:EvaluateConditions(entry.id, group,
                contexts[units[1] and units[1].unit], nil, party)
            row.conditionError = err
            row.conditions:SetChecked(settings.enabled == true)
            local suffix = count > 0 and (party and (" (missing on " .. count .. ")") or " (missing)") or ""
            row.label:SetText(entry.name .. (entry.groupIndex and " [Group]" or "")
                .. suffix .. (err and " (condition error)" or ""))
            row:Show()
        end
        for i = #entries + 1, #rows do rows[i]:Hide() end
        if #entries == 0 then empty:Show() else empty:Hide() end
        content:SetSize(480, math.max(32, #entries * 32))
    end
    self.RefreshConfigBuffs = Refresh

    local function SelectScope(party)
        self.configParty = party
        if party then
            selfTab:UnlockHighlight()
            partyTab:LockHighlight()
            label:SetText("Buffs / groups on party members")
            empty:SetText("No party buffs or tracked groups. Gain a party buff or use Edit groups.")
        else
            selfTab:LockHighlight()
            partyTab:UnlockHighlight()
            label:SetText("Buffs / groups on you")
            empty:SetText("No buffs or tracked groups. Gain a buff or use Edit groups.")
        end
        editor:Hide()
        self.conditionEditor:Hide()
        UpdateLockText()
        Refresh()
    end
    selfTab:SetScript("OnClick", function() SelectScope(false) end)
    partyTab:SetScript("OnClick", function() SelectScope(true) end)
    SelectScope(false)

    -- Configuration stays usable even when the reminder module is disabled.
    scroll:RegisterEvent("UNIT_AURA")
    scroll:RegisterEvent("PLAYER_ENTERING_WORLD")
    for _, event in ipairs(conditionEvents) do scroll:RegisterEvent(event) end
    scroll:SetScript("OnEvent", function(_, event, unit)
        local unitEvent = event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED"
        if scroll:IsVisible() and (not unitEvent or unit == "player" or IsPartyUnit(unit)) then Refresh() end
    end)
    scroll:SetScript("OnShow", Refresh)

    local hint = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", 24, offset - 310)
    hint:SetWidth(500)
    hint:SetText("On me and On party have separate lists, groups, and conditions. "
        .. "Checkbox beside the cog enables conditions; use the cog to configure them.")
end
