local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_buffs",
    description = "Show missing-buff reminders and reactive proc alerts.",
    defaultEnabled = true,
})
local conditions = addon.BuffConditions
local spellSearch = addon.SpellSearch
local SpellInfo = spellSearch.SpellInfo
local SpellbookIDs = spellSearch.SpellbookIDs
local conditionEvents = {
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE",
    "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "GET_ITEM_INFO_RECEIVED",
    "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "SPELLS_CHANGED",
    "UNIT_PET", "UNIT_HEALTH", "UNIT_FLAGS", "PET_BAR_UPDATE", "ACTIONBAR_PAGE_CHANGED",
}

local function ConditionEventRelevant(event, unit)
    if event == "UNIT_HEALTH" or event == "UNIT_FLAGS" then return unit == "pet" end
    if event == "UNIT_PET" or event == "UNIT_INVENTORY_CHANGED" then return unit == "player" end
    return true
end

local function PetActive()
    return UnitExists and not not UnitExists("pet")
        and UnitIsDeadOrGhost and not UnitIsDeadOrGhost("pet") or false
end

local function WarlockPetActive(creatureID)
    if not PetActive() or not UnitClass or not UnitGUID then return false end
    local _, class = UnitClass("player")
    if class ~= "WARLOCK" then return false end
    -- Pet names are customizable and creature-family names are localized.
    local guid = UnitGUID("pet")
    local id = guid and guid:match("^Pet%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    return tonumber(id) == creatureID
end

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

function mod:GetGroupPresets()
    local result = {}
    for _, source in ipairs({ defaultGroups, addon.BuffPresets.GetPresets() }) do
        for _, preset in ipairs(source) do
            result[#result + 1] = {
                name = preset.name, ids = UniqueMembers(preset.ids),
                description = preset.description or "Any listed buff satisfies this group. Review before saving.",
            }
        end
    end
    return result
end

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

local function Plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function ActiveBuffs(unit)
    unit = unit or "player"
    local active = {}
    -- Restricted aura queries fail in addon code; unknown is not "no buffs".
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then
        return active, false
    end
    for i = 1, 40 do
        local name, icon, spellID, duration, expires
        if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
            local aura = C_UnitAuras.GetBuffDataByIndex(unit, i)
            if not aura then break end
            name, icon, spellID = aura.name, aura.icon, aura.spellId
            duration, expires = Plain(aura.duration), Plain(aura.expirationTime)
        else
            local count, debuffType, source, stealable, personal
            name, icon, count, debuffType, duration, expires, source, stealable, personal, spellID = UnitBuff(unit, i)
        end
        if not name then break end
        if spellID then
            -- Buffs that last until cancelled have no duration.
            if not duration or duration <= 0 or not expires then duration, expires = nil, nil end
            local known = active[spellID]
            -- The same buff from two casters counts as the one that lasts longer.
            if not known or known.expires and (not expires or expires > known.expires) then
                active[spellID] = { id = spellID, name = name, icon = icon, duration = duration, expires = expires }
            end
        end
    end
    return active, true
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
        IfPetActive = PetActive,
        IfWarlockImpActive = function() return WarlockPetActive(416) end,
        IfWarlockVoidWalkerActive = function() return WarlockPetActive(1860) end,
        IfWarlockSuccubusActive = function() return WarlockPetActive(1863) end,
        IfWarlockFelhunterActive = function() return WarlockPetActive(417) end,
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
        ActionBarPage = function(page)
            return GetActionBarPage and GetActionBarPage() == page or false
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
    return spellSearch.Search(query, function(Add)
        local db = ScopeDB(self, party)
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
        for _, groups in ipairs({ self:GetGroupPresets(), self:GetGroups(party) }) do
            for _, group in ipairs(groups) do
                for _, id in ipairs(group.ids) do Add(id) end
            end
        end
    end)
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

-- The active buff of a group that lasts longest, or nil.
local function GroupBuff(group, active)
    local best
    local function Consider(aura)
        if not best or best.expires and (not aura.expires or aura.expires > best.expires) then best = aura end
    end
    for _, id in ipairs(group.ids) do
        if active[id] then Consider(active[id]) end
        local name = SpellInfo(id)
        if name then
            for _, aura in pairs(active) do
                if aura.name == name then Consider(aura) end
            end
        end
    end
    return best
end

local function GroupPresent(group, active)
    return GroupBuff(group, active) ~= nil
end

-- A reminder for a buff that is about to end, or nil. The last tenth of its duration counts, up to the chosen time.
-- No event tells when that starts, so wake.at keeps the first moment to look again.
local function EndingBuff(self, aura, wake, groupName)
    local limit = self.db.expiryWarning or 60
    if limit <= 0 or not aura.expires then return end
    local lead = math.min(limit, aura.duration * 0.1)
    local start = aura.expires - lead
    if GetTime() < start then
        wake.at = math.min(wake.at or start, start)
        return
    end
    return { id = aura.id, icon = aura.icon, groupName = groupName, start = start, lead = lead }
end

-- Buffs that are missing or about to end.
local function MissingBuffs(self, ids, groups, active, context, party, wake)
    local missing = {}
    context = context or self:NewConditionContext(active)
    for _, id in ipairs(ids) do
        local name, texture = SpellInfo(id)
        local reminder
        if active[id] then reminder = EndingBuff(self, active[id], wake)
        elseif name then reminder = { id = id, icon = texture } end
        if reminder and self:EvaluateConditions(id, nil, context, nil, party) then
            missing[#missing + 1] = reminder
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
            local aura = GroupBuff(group, active)
            if aura then reminder = EndingBuff(self, aura, wake, group.name) end
            if reminder and self:EvaluateConditions(nil, group, context, nil, party) then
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

local function CreateReminderIcon(self, isParty, display)
    display = display or (isParty and self.partyDisplay or self.display)
    local icon = CreateFrame("Frame", nil, display)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints()
    icon.sweep = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.sweep:SetAllPoints()
    icon.sweep:SetDrawBling(false)
    if isParty then
        icon.label = icon:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        icon.label:SetJustifyH("CENTER")
    end
    AttachReminderDrag(self, icon, display, isParty)
    icon:SetScript("OnEnter", function(frame)
        GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(frame.spellID)
        if frame.groupName then GameTooltip:AddLine("Group: " .. frame.groupName) end
        if isParty then
            GameTooltip:AddLine((frame.ending and "About to end on: " or "Missing on: ") .. frame.member)
        elseif frame.ending then
            GameTooltip:AddLine("About to end")
        end
        GameTooltip:Show()
    end)
    icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return icon
end

-- The pop-in shared by procs and reminders: small, up to three times the size, then settling at normal size.
local POP_TIME = 0.5
local function PopScale(elapsed)
    if elapsed >= POP_TIME then return 1 end
    if elapsed < 0.25 then
        local remaining = 1 - elapsed / 0.25
        return 3 - 2.5 * remaining * remaining
    end
    local remaining = (POP_TIME - elapsed) / 0.25
    return 1 + 2 * remaining * remaining
end

-- Anchor offsets are scaled with the icon, so they are divided by the scale to keep its center in place.
local function UpdateReminderPop(icon)
    local elapsed = GetTime() - icon.popStart
    local scale = PopScale(elapsed)
    icon:SetScale(scale)
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", icon:GetParent(), "TOPLEFT", icon.centerX / scale, icon.centerY / scale)
    if elapsed >= POP_TIME then icon:SetScript("OnUpdate", nil) end
end

-- Icons are reused by position, so the pop-in follows the reminder: "before" and "shown" map each one to the
-- time it appeared. A buff that runs out after its warning is still the same reminder.
local function PlaceReminder(icon, buff, before, shown, centerX, centerY)
    local key = (buff.unit or "player") .. ":" .. (buff.groupName and "group:" .. buff.groupName or buff.id)
    shown[key] = before[key] or GetTime()
    icon.popStart, icon.centerX, icon.centerY = shown[key], centerX, centerY
    icon:SetScript("OnUpdate", UpdateReminderPop)
    UpdateReminderPop(icon)
end

-- The sweep runs from the start of the warning until the buff ends. A missing buff has none.
local function ShowReminder(icon, buff, size)
    icon.spellID, icon.groupName, icon.ending = buff.id, buff.groupName, buff.start ~= nil
    icon:SetSize(size, size)
    icon.texture:SetTexture(buff.icon)
    if buff.start then
        icon.sweep:SetHideCountdownNumbers(C_CVar.GetCVar("countdownForCooldowns") ~= "1")
        icon.sweep:SetCooldown(buff.start, buff.lead)
    else
        icon.sweep:Clear()
    end
end

function mod:UpdateBuffs()
    self.buffWake = nil
    local active, readable = ActiveBuffs("player")
    if not readable then
        self.shownReminders = nil
        self.display:Hide()
        return
    end
    local groups = self:GetGroups()
    local wake = {}
    local missing = MissingBuffs(self, self.db.buffs or {}, groups, active, nil, nil, wake)
    self.buffWake = wake.at
    local size = self.db.iconSize or 36
    local spacing = size + 4
    local before, shown = self.shownReminders or {}, {}
    self.shownReminders = shown

    for i, buff in ipairs(missing) do
        local icon = self.icons[i]
        if not icon then
            icon = CreateReminderIcon(self)
            self.icons[i] = icon
        end
        ShowReminder(icon, buff, size)
        PlaceReminder(icon, buff, before, shown, (i - 1) % 10 * spacing + size / 2,
            -math.floor((i - 1) / 10) * spacing - size / 2)
        icon:Show()
    end
    for i = #missing + 1, #self.icons do self.icons[i]:Hide() end
    self.display:SetSize(math.max(1, math.min(#missing, 10) * spacing - 4),
        math.max(1, math.ceil(#missing / 10) * spacing - 4))
    if #missing > 0 then self.display:Show() else self.display:Hide() end
end

function mod:StopMoving()
    self:StopDragging(self.display, "dragging", "position")
end

function mod:StopPartyMoving()
    self:StopDragging(self.partyDisplay, "partyDragging", "partyPosition")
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
    self.partyWake = nil
    local db = PartyDB(self)
    local groups = self:GetGroups(true)
    local hasRules = #(db.buffs or {}) > 0
    if not hasRules then
        for _, group in ipairs(groups) do
            if group.tracked then hasRules = true break end
        end
    end
    if not hasRules then
        self.shownPartyReminders = nil
        for i = 1, #self.partyIcons do self.partyIcons[i]:Hide() end
        self.partyDisplay:Hide()
        return
    end
    local missing, wake = {}, {}
    for _, member in ipairs(PartyUnits()) do
        local active, readable = ActiveBuffs(member.unit)
        if readable then
            local context = self:NewConditionContext(active, member.unit)
            for _, buff in ipairs(MissingBuffs(self, db.buffs or {}, groups, active, context, true, wake)) do
                buff.unit, buff.unitIndex, buff.member = member.unit, member.index, member.name
                missing[#missing + 1] = buff
            end
        end
    end
    self.partyWake = wake.at
    table.sort(missing, function(a, b)
        if a.unitIndex ~= b.unitIndex then return a.unitIndex < b.unitIndex end
        local nameA, nameB = SpellInfo(a.id) or "", SpellInfo(b.id) or ""
        if nameA ~= nameB then return nameA < nameB end
        if a.groupName ~= b.groupName then return (a.groupName or "") < (b.groupName or "") end
        return a.id < b.id
    end)
    local size = self.db.iconSize or 36
    local spacingX, spacingY = size + 4, size + 22
    local before, shown = self.shownPartyReminders or {}, {}
    self.shownPartyReminders = shown
    for i, buff in ipairs(missing) do
        local icon = self.partyIcons[i]
        if not icon then
            icon = CreateReminderIcon(self, true)
            self.partyIcons[i] = icon
        end
        ShowReminder(icon, buff, size)
        icon.unit, icon.member = buff.unit, buff.member
        icon.label:SetText(buff.member)
        icon.label:SetPoint("TOP", icon, "BOTTOM", 0, -2)
        PlaceReminder(icon, buff, before, shown, (i - 1) % 10 * spacingX + size / 2,
            -math.floor((i - 1) / 10) * spacingY - size / 2)
        icon:Show()
    end
    for i = #missing + 1, #self.partyIcons do self.partyIcons[i]:Hide() end
    self.partyDisplay:SetSize(math.max(1, math.min(#missing, 10) * spacingX - 4),
        math.max(1, math.ceil(#missing / 10) * spacingY - 8))
    if #missing > 0 then self.partyDisplay:Show() else self.partyDisplay:Hide() end
end

-- Mongoose Bite is a reactive ability, not an aura. Let the client decide when
-- its dodge window is open (including Forever talent changes), rather than
-- predicting it from combat messages. Check every rank, highest first.
local mongooseRanks = { 14271, 14270, 14269, 1495 }

local function Public(value)
    return not issecretvalue or not issecretvalue(value)
end

function mod:FindMongooseSpell()
    self.mongooseSpellID = nil
    local _, class = UnitClass("player")
    if class ~= "HUNTER" then return end
    local isKnown = C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown
    for _, id in ipairs(mongooseRanks) do
        if (isKnown and isKnown(id)) or (IsPlayerSpell and IsPlayerSpell(id)) then
            self.mongooseSpellID = id
            return
        end
    end
end

local function MongooseReady(id)
    local usable
    if C_Spell and C_Spell.IsSpellUsable then
        usable = C_Spell.IsSpellUsable(id)
    elseif IsUsableSpell then
        usable = IsUsableSpell(id)
    end
    if not Public(usable) or usable ~= true then return false end
    local start, duration, enabled
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(id)
        if not Public(info) or not info then return false end
        -- Forever exposes these flags even when combat hides the times.
        if Public(info.isActive) and type(info.isActive) == "boolean" then
            return not info.isActive or (Public(info.isOnGCD) and info.isOnGCD == true)
        end
        start, duration, enabled = info.startTime, info.duration, info.isEnabled
    elseif GetSpellCooldown then
        start, duration, enabled = GetSpellCooldown(id)
    end
    if not Public(start) or not Public(duration) or not Public(enabled) then return false end
    if type(start) ~= "number" or type(duration) ~= "number"
        or enabled == false or enabled == 0 then return false end
    -- The shared global cooldown is not Mongoose Bite's own cooldown.
    return duration <= 1.5 or start + duration <= GetTime()
end

function mod:UpdateProcs()
    if not self.procDisplay then return end
    local id = self.mongooseSpellID
    local ok, ready = false, false
    if self.db.mongooseTracked ~= false and id then
        ok, ready = pcall(MongooseReady, id)
    end
    if not ok or not ready then
        self.procDisplay:Hide()
        return
    end
    local _, texture = SpellInfo(id)
    self.procIcon.spellID = id
    self.procIcon.texture:SetTexture(texture or 134400)
    local size = self.db.iconSize or 36
    self.procDisplay:SetSize(size, size)
    self.procIcon:SetSize(size, size)
    self.procIcon.glow:SetSize(size * 1.8, size * 1.8)
    self.procDisplay:Show()
end

function mod:StopProcMoving()
    self:StopDragging(self.procDisplay, "procDragging", "procPosition")
end

function mod:OnEnable()
    if not self.procDisplay then
        self.procDisplay = self:TrackFrame(CreateFrame("Frame", nil, UIParent))
        self.procDisplay:SetClampedToScreen(true)
        self.procDisplay:SetScript("OnHide", function()
            self:StopProcMoving()
            self.procIcon:SetScript("OnUpdate", nil)
            self.procIcon:SetScale(1)
        end)
        self.procIcon = CreateReminderIcon(self, false, self.procDisplay)
        self.procIcon:SetPoint("CENTER")
        self.procDisplay:SetScript("OnShow", function()
            local elapsed = 0
            self.procIcon:SetScale(PopScale(0))
            self.procIcon:SetScript("OnUpdate", function(icon, delta)
                elapsed = elapsed + delta
                icon:SetScale(PopScale(elapsed))
                if elapsed >= POP_TIME then icon:SetScript("OnUpdate", nil) end
            end)
        end)
        self.procIcon.glow = self.procIcon:CreateTexture(nil, "OVERLAY")
        self.procIcon.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        self.procIcon.glow:SetBlendMode("ADD")
        self.procIcon.glow:SetVertexColor(1, 0.8, 0.2)
        self.procIcon.glow:SetPoint("CENTER")
        self.procIcon:SetScript("OnDragStart", function()
            if self.db.procPositionLocked then return end
            self.procDisplay:StartMoving()
            self.procDragging = true
            GameTooltip:Hide()
        end)
        self.procIcon:SetScript("OnDragStop", function() self:StopProcMoving() end)
    end
    self.procDisplay:SetMovable(not self.db.procPositionLocked)
    self:RestorePosition(self.procDisplay, "procPosition", 0, -70)
    self:FindMongooseSpell()
    for _, event in ipairs({ "SPELL_UPDATE_USABLE", "SPELL_UPDATE_COOLDOWN",
        "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED" }) do
        self:RegisterEvent(event, function(self, event)
            if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then self:FindMongooseSpell() end
            self:UpdateProcs()
        end)
    end
    -- Usability events alone need not fire when a reactive window expires.
    local elapsed = 0
    self._eventFrame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.1 then return end
        elapsed = 0
        self:UpdateProcs()
        local now = GetTime()
        if self.buffWake and now >= self.buffWake then self:UpdateBuffs() end
        if self.partyWake and now >= self.partyWake then self:UpdatePartyBuffs() end
    end)
    self:UpdateProcs()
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
    self:RestorePosition(self.display, "position", 0, -120)
    self.partyDisplay:SetMovable(not self.db.partyPositionLocked)
    self:RestorePosition(self.partyDisplay, "partyPosition", 0, -180)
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
            if ConditionEventRelevant(event, unit) then
                self:UpdateBuffs()
                self:UpdatePartyBuffs()
            end
        end)
    end
    self:UpdateBuffs()
    self:UpdatePartyBuffs()
end

function mod:OnDisable()
    self._eventFrame:SetScript("OnUpdate", nil)
    self.shownReminders, self.shownPartyReminders = nil, nil
    if self.procDisplay then self.procDisplay:Hide() end
    self.display:Hide()
    if self.partyDisplay then self.partyDisplay:Hide() end
    GameTooltip:Hide()
end

function mod:BuildConditionEditor(parent)
    local width, height = parent:GetWidth(), parent:GetHeight()
    local extraHeight = height - 520
    local buttonWidth = (width - 60) / 3
    local editor = CreateFrame("Frame", "m_utilsBuffConditionEditor", parent, "BackdropTemplate")
    editor:SetFrameStrata("FULLSCREEN_DIALOG")
    editor:SetSize(width, height)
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
    addon:RegisterConfigDialog(editor)
    local function Label(text, y)
        local label = editor:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", 20, y)
        label:SetWidth(width - 40)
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
    scroll:SetSize(width - 70, 90 + extraHeight)
    local expression = CreateFrame("EditBox", "m_utilsBuffConditionExpression", scroll)
    expression:SetMultiLine(true)
    expression:SetAutoFocus(false)
    expression:SetFontObject("GameFontHighlightSmall")
    expression:SetSize(width - 70, 90 + extraHeight)
    scroll:SetScrollChild(expression)
    Label("Preset argument: buff name/ID or exact weapon name", -206 - extraHeight)
    local argument = CreateFrame("EditBox", "m_utilsBuffConditionArgument", editor, "InputBoxTemplate")
    argument:SetPoint("TOPLEFT", 26, -228 - extraHeight)
    argument:SetSize(width - 70, 28)
    argument:SetAutoFocus(false)
    local status = Label("Preset buttons append an AND clause. Save applies changes.", -426 - extraHeight)
    editor.status = status
    local function Button(name, text, column, y, callback, look)
        local button = addon:CreateButton(look or "action", name, editor)
        button:SetPoint("TOPLEFT", 20 + column * (buttonWidth + 10), y - extraHeight)
        button:SetSize(buttonWidth, 28)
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
    Button("m_utilsBuffConditionKnown", "Has skill", 0, -266, function() Append("KnowsTrackedSpell()") end)
    Button("m_utilsBuffConditionCombat", "In combat", 1, -266, function() Append("InCombat()") end)
    Button("m_utilsBuffConditionPeace", "Not in combat", 2, -266, function() Append("not InCombat()") end)
    Button("m_utilsBuffConditionParty", "In party / raid", 0, -296, function() Append("InParty()") end)
    Button("m_utilsBuffConditionBuff", "Has buff", 1, -296, function() WithArgument("HasBuff", true) end)
    Button("m_utilsBuffConditionWeapon", "Weapon name", 2, -296, function() WithArgument("WeaponEquipped") end)
    Button("m_utilsBuffConditionSpec1", "Active spec 1", 0, -326, function() Append("ActiveSpec(1)") end)
    Button("m_utilsBuffConditionSpec2", "Active spec 2", 1, -326, function() Append("ActiveSpec(2)") end)
    Button("m_utilsBuffConditionPet", "Pet active", 2, -326, function() Append("IfPetActive()") end)
    Button("m_utilsBuffConditionImp", "Imp active", 0, -356, function() Append("IfWarlockImpActive()") end)
    Button("m_utilsBuffConditionVoidWalker", "Voidwalker active", 1, -356, function() Append("IfWarlockVoidWalkerActive()") end)
    Button("m_utilsBuffConditionSuccubus", "Succubus active", 2, -356, function() Append("IfWarlockSuccubusActive()") end)
    Button("m_utilsBuffConditionFelhunter", "Felhunter active", 0, -386, function() Append("IfWarlockFelhunterActive()") end)
    local function Draft()
        return { enabled = enabled:GetChecked(), expression = expression:GetText() }
    end
    Button("m_utilsBuffConditionTest", "Test", 0, -476, function()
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
    Button("m_utilsBuffConditionSave", "Save", 1, -476, function()
        local draft = Draft()
        local ok, err = self:SaveConditionSettings(editor.targetID, editor.targetGroup, draft, mod:CurrentParty())
        status:SetText(ok and "Conditions saved." or ("Error: " .. err))
    end, "primary")
    Button("m_utilsBuffConditionClose", "Close", 2, -476, function() editor:Hide() end)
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

function mod:BuildGroupPicker(parent, selectEntry)
    local width, height = parent:GetWidth() - 40, parent:GetHeight() - 40
    local listWidth = width - 70
    local picker = CreateFrame("Frame", "m_utilsBuffGroupPicker", parent, "BackdropTemplate")
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    picker:SetSize(width, height)
    picker:SetPoint("CENTER", parent, "CENTER")
    picker:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    picker:SetBackdropColor(0.06, 0.06, 0.10, 1)
    picker:EnableMouse(true)
    picker:Hide()
    addon:RegisterConfigDialog(picker)
    local title = picker:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 20, -18)
    local search = CreateFrame("EditBox", "m_utilsBuffGroupPickerQuery", picker, "InputBoxTemplate")
    search:SetPoint("TOPLEFT", 26, -48)
    search:SetSize(listWidth, 28)
    search:SetAutoFocus(false)
    local scroll = CreateFrame("ScrollFrame", nil, picker, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, -82)
    scroll:SetSize(listWidth, height - 160)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(listWidth, 1)
    scroll:SetScrollChild(content)
    local status = picker:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    status:SetPoint("TOPLEFT", 20, -height + 66)
    status:SetWidth(width - 50)
    status:SetJustifyH("LEFT")
    picker.status = status
    local entries, rows, message = {}, {}, ""
    local function Refresh()
        local query = (search:GetText() or ""):match("^%s*(.-)%s*$"):lower()
        local count = 0
        for _, entry in ipairs(entries) do
            local matches = entry.name:lower():find(query, 1, true) ~= nil
            for _, id in ipairs(entry.ids) do
                if tostring(id) == query then matches = true end
            end
            if matches then
                count = count + 1
                local row = rows[count]
                if not row then
                    row = addon:CreateButton("row", nil, content)
                    row:SetSize(listWidth - 10, 28)
                    row:SetPoint("TOPLEFT", 0, -(count - 1) * 32)
                    row:SetScript("OnClick", function(button)
                        selectEntry(button.entry)
                        picker:Hide()
                    end)
                    row:SetScript("OnEnter", function(button)
                        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                        GameTooltip:SetText(button.entry.name)
                        GameTooltip:AddLine(button.entry.description, 1, 1, 1, true)
                        for _, id in ipairs(button.entry.ids) do
                            GameTooltip:AddLine((SpellInfo(id) or ("Spell " .. id)) .. " (all ranks)")
                        end
                        GameTooltip:Show()
                    end)
                    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    rows[count] = row
                end
                row.entry = entry
                row:SetText(entry.name)
                row:Show()
            end
        end
        for i = count + 1, #rows do rows[i]:Hide() end
        content:SetSize(listWidth, math.max(1, count * 32))
        scroll:SetVerticalScroll(0)
        status:SetText(count == 0 and #entries > 0 and "No matching entries." or message)
    end
    function picker:Open()
        entries, message = addon.BuffPresets.GetBlizzardBuffs()
        title:SetText("Blizzard buffs — select a spell to preview")
        search:SetText("")
        Refresh()
        self:Show()
    end
    local close = addon:CreateButton("action", "m_utilsBuffGroupPickerClose", picker)
    close:SetPoint("BOTTOMRIGHT", -20, 14)
    close:SetSize(140, 28)
    close:SetText("Cancel")
    close:SetScript("OnClick", function() picker:Hide() end)
    search:SetScript("OnTextChanged", Refresh)
    search:SetScript("OnEscapePressed", function() picker:Hide() end)
    picker:SetScript("OnHide", function()
        search:ClearFocus()
        GameTooltip:Hide()
    end)
    return picker
end

function mod:BuildGroupEditor(parent)
    local width, height = parent:GetWidth(), parent:GetHeight()
    local sidebarWidth = math.floor(width * 0.24)
    local contentX = sidebarWidth + 60
    local contentWidth = width - contentX - 30
    local memberWidth = contentWidth - 20
    local columns = math.floor(memberWidth / 40)
    local editor = CreateFrame("Frame", "m_utilsBuffGroupEditor", parent, "BackdropTemplate")
    editor:SetFrameStrata("DIALOG")
    editor:SetSize(width, height)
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
    addon:RegisterConfigDialog(editor)

    local function Label(text, x, y)
        local label = editor:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", x, y)
        label:SetText(text)
        return label
    end
    local function Button(name, text, x, y, width, callback, look)
        local button = addon:CreateButton(look or "action", name, editor)
        button:SetPoint("TOPLEFT", x, y)
        button:SetSize(width, 28)
        button:SetText(text)
        button:SetScript("OnClick", callback)
        return button
    end
    Label("Buff groups — any active member satisfies a tracked group", 20, -18)
    local groupScroll = CreateFrame("ScrollFrame", "m_utilsBuffGroupTabsScroll", editor, "UIPanelScrollFrameTemplate")
    groupScroll:SetPoint("TOPLEFT", 20, -48)
    groupScroll:SetSize(sidebarWidth, height - 108)
    local groupContent = CreateFrame("Frame", "m_utilsBuffGroupTabs", groupScroll)
    groupContent:SetSize(sidebarWidth, 1)
    groupScroll:SetScrollChild(groupContent)
    local tabs = {}
    local counter = Label("", contentX, -48)
    Label("Name", contentX, -108)
    local name = CreateFrame("EditBox", "m_utilsBuffGroupName", editor, "InputBoxTemplate")
    name:SetPoint("TOPLEFT", contentX + 6, -130)
    name:SetSize(contentWidth, 28)
    name:SetAutoFocus(false)

    local tracked = CreateFrame("CheckButton", "m_utilsBuffGroupTracked", editor, "UICheckButtonTemplate")
    tracked:SetPoint("TOPLEFT", contentX, -166)
    _G.m_utilsBuffGroupTrackedText:SetText("Track this group")
    local memberLabel = Label("Members — hover for details; click to remove", contentX, -202)
    memberLabel:SetWidth(contentWidth - 160)
    memberLabel:SetJustifyH("LEFT")
    local scroll = CreateFrame("ScrollFrame", nil, editor, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", contentX + 6, -228)
    scroll:SetSize(memberWidth, height - 330)
    local content = CreateFrame("Frame", "m_utilsBuffGroupMembers", scroll)
    content:SetSize(memberWidth, 1)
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
                icon:SetPoint("TOPLEFT", (i - 1) % columns * 40, -math.floor((i - 1) / columns) * 40)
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
        content:SetSize(memberWidth, math.max(1, math.ceil(#members / columns) * 40))
    end
    local finder = spellSearch.CreatePicker(editor, "m_utilsBuffSpell", function(query)
        return self:SearchSpells(query, self:CurrentParty())
    end, function(id, spellName)
        local name = SpellInfo(id)
        for _, member in ipairs(members) do
            if member == id or (name and SpellInfo(member) == name) then return "Already in this group." end
        end
        members[#members + 1] = id
        RefreshMembers()
        return "Added " .. spellName .. ". Save the group when finished."
    end)
    Button("m_utilsBuffGroupFindSpells", "Find spells", width - 160, -194, 130, function() finder:Show() end)
    local status = Label("Save before switching groups. New groups are not tracked by default.", contentX, -height + 88)
    status:SetWidth(contentWidth)
    status:SetJustifyH("LEFT")
    local index, resetPreset, reset
    local function Refresh(selected, selectedPreset)
        local groups = self:GetGroups(self:CurrentParty())
        index = selected
        local group = index and groups[index] or selectedPreset
        counter:SetText(index and ("Group " .. index .. " of " .. #groups) or (selectedPreset and "Preset" or "New group"))
        name:SetText(group and group.name or "")
        members = UniqueMembers(group and group.ids or {})
        RefreshMembers()
        scroll:SetVerticalScroll(0)
        tracked:SetChecked(group and group.tracked == true or false)
        name:ClearFocus()
        status:SetText(selectedPreset
            and (selectedPreset.description .. " Choose Track this group, then Save.")
            or "Save before switching groups. New groups are not tracked by default.")
        -- Unsaved presets are sidebar choices, not saved/tracked rules. A saved
        -- group with the same name takes its place without overwriting edits.
        local entries, names = {}, {}
        for i, savedGroup in ipairs(groups) do
            entries[#entries + 1] = { name = savedGroup.name, index = i }
            names[savedGroup.name] = true
            if savedGroup.preset then names[savedGroup.preset] = true end
        end
        resetPreset = nil
        for _, preset in ipairs(self:GetGroupPresets()) do
            if group and preset.name == (group.preset or group.name) then resetPreset = preset end
            if not names[preset.name] then entries[#entries + 1] = { name = preset.name, preset = preset } end
        end
        reset:SetEnabled(resetPreset ~= nil)
        local selectedRow
        for i, entry in ipairs(entries) do
            local tab = tabs[i]
            if not tab then
                tab = addon:CreateButton("row", "m_utilsBuffGroupTab" .. i, groupContent)
                tab:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
                tab:SetSize(sidebarWidth, 28)
                tab:SetScript("OnClick", function(button) Refresh(button.groupIndex, button.preset) end)
                tabs[i] = tab
            end
            tab.groupIndex, tab.preset = entry.index, entry.preset
            tab:SetText(entry.name)
            if (index and entry.index == index) or (selectedPreset and entry.preset and entry.name == selectedPreset.name) then
                tab:LockHighlight()
                selectedRow = i
            else
                tab:UnlockHighlight()
            end
            tab:Show()
        end
        for i = #entries + 1, #tabs do tabs[i]:Hide() end
        groupContent:SetSize(sidebarWidth, math.max(1, #entries * 32))
        if selectedRow then
            local top, current = (selectedRow - 1) * 32, groupScroll:GetVerticalScroll()
            if top < current then
                groupScroll:SetVerticalScroll(top)
            elseif top + 28 > current + groupScroll:GetHeight() then
                groupScroll:SetVerticalScroll(top + 28 - groupScroll:GetHeight())
            end
        end
    end
    local picker = self:BuildGroupPicker(editor, function(entry)
        Refresh(nil)
        name:SetText(entry.name)
        members = UniqueMembers(entry.ids)
        tracked:SetChecked(false)
        RefreshMembers()
        status:SetText(entry.description .. " Review members, then Save to add this new group.")
    end)
    Button("m_utilsBuffGroupNew", "New", contentX, -72, 90, function() Refresh(nil) end)
    Button("m_utilsBuffGroupDelete", "Delete", contentX + 98, -72, 90, function()
        if index then
            self:DeleteGroup(index, self:CurrentParty())
            local count = #self:GetGroups(self:CurrentParty())
            Refresh(count > 0 and math.min(index, count) or nil)
        end
    end, "danger")
    reset = Button("m_utilsBuffGroupReset", "Reset", contentX + 196, -72, 90, function()
        if not resetPreset then return end
        name:SetText(resetPreset.name)
        members = UniqueMembers(resetPreset.ids)
        RefreshMembers()
        scroll:SetVerticalScroll(0)
        status:SetText("Preset name and members reset in the draft. Save to apply; tracking and conditions are unchanged.")
    end, "danger")
    reset:SetEnabled(false)
    Button("m_utilsBuffGroupBlizzard", "Blizzard buffs", contentX + 294, -72, 170, function() picker:Open() end)
    Button("m_utilsBuffGroupSave", "Save", width - 330, -height + 40, 140, function()
        local saved, err = self:SaveGroup(index, name:GetText(), table.concat(members, ", "),
            tracked:GetChecked(), self:CurrentParty())
        if saved then
            self:GetGroups(self:CurrentParty())[saved].preset = resetPreset and resetPreset.name or nil
            Refresh(saved)
            status:SetText("Group saved.")
        else
            status:SetText(err)
        end
    end, "primary")
    Button("m_utilsBuffGroupClose", "Close", width - 180, -height + 40, 150, function() editor:Hide() end)
    name:SetScript("OnEscapePressed", function() editor:Hide() end)
    editor:SetScript("OnHide", function()
        finder:Hide()
        picker:Hide()
        name:ClearFocus()
        GameTooltip:Hide()
    end)
    editor:SetScript("OnShow", function()
        if #self:GetGroups(self:CurrentParty()) > 0 then Refresh(1)
        else Refresh(nil, self:GetGroupPresets()[1]) end
    end)
    return editor
end

function mod:BuildConfigUI(parent, offset)
    local width = parent:GetWidth() - 48
    local listWidth = width - 22
    local listHeight = parent:GetHeight() + offset - 172
    local buttonX = parent:GetWidth() - 206
    self:GetGroups()
    self.conditionEditor = self:BuildConditionEditor(addon.configDialogs)

    -- The two scopes share the controls below but never share saved rules.
    local selfTab = addon:CreateTab("m_utilsBuffScopeSelf", parent)
    selfTab:SetPoint("TOPLEFT", 24, offset)
    selfTab:SetSize(154, 28)
    selfTab:SetText("On me")
    local partyTab = addon:CreateTab("m_utilsBuffScopeParty", parent)
    partyTab:SetPoint("TOPLEFT", 186, offset)
    partyTab:SetSize(154, 28)
    partyTab:SetText("On party")
    local procTab = addon:CreateTab("m_utilsBuffScopeProcs", parent)
    procTab:SetPoint("TOPLEFT", 348, offset)
    procTab:SetSize(154, 28)
    procTab:SetText("Procs")

    addon:PlaceTabLine(parent, offset - 28)

    local sizeLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    sizeLabel:SetPoint("TOPLEFT", 24, offset - 36)
    sizeLabel:SetText("Reminder icon size")
    local sizeValue = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    local sliderWidth = (width - 280) / 2
    sizeValue:SetPoint("TOPRIGHT", parent, "TOPLEFT", 24 + sliderWidth, offset - 36)
    local slider = CreateFrame("Slider", "m_utilsBuffSizeSlider", parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", 24, offset - 58)
    slider:SetSize(sliderWidth, 16)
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
            self:UpdateProcs()
        end
    end)
    slider:SetValue(self.db.iconSize or 36)

    local warningX = 54 + sliderWidth
    local warningLabel = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    warningLabel:SetPoint("TOPLEFT", warningX, offset - 36)
    warningLabel:SetText("Warn before a buff ends")
    local warningValue = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    warningValue:SetPoint("TOPRIGHT", parent, "TOPLEFT", warningX + sliderWidth, offset - 36)
    local warning = CreateFrame("Slider", "m_utilsBuffWarningSlider", parent, "OptionsSliderTemplate")
    warning:SetPoint("TOPLEFT", warningX, offset - 58)
    warning:SetSize(sliderWidth, 16)
    warning:SetMinMaxValues(0, 300)
    warning:SetValueStep(15)
    warning:SetObeyStepOnDrag(true)
    _G.m_utilsBuffWarningSliderLow:SetText("Off")
    _G.m_utilsBuffWarningSliderHigh:SetText("5 min")
    _G.m_utilsBuffWarningSliderText:SetText("")
    warning:SetScript("OnValueChanged", function(_, value)
        local seconds = math.floor(value / 15 + 0.5) * 15
        self.db.expiryWarning = seconds
        warningValue:SetText(seconds == 0 and "Off" or "up to " .. seconds .. " s")
        if self.enabled then
            self:UpdateBuffs()
            self:UpdatePartyBuffs()
        end
    end)
    warning:SetValue(self.db.expiryWarning or 60)
    addon:SetConfigHelp(warning, "Warn before a buff ends",
        "Shows a tracked buff during its last tenth, but never longer than this. The sweep ends when the buff does. "
        .. "In a group, the buff that lasts longest counts.")

    local lock = addon:CreateButton("action", "m_utilsBuffLockButton", parent)
    lock:SetPoint("TOPLEFT", buttonX, offset - 54)
    lock:SetSize(182, 28)
    local function UpdateLockText()
        local locked
        if self.configProcs then locked = self.db.procPositionLocked
        elseif self:CurrentParty() then locked = self.db.partyPositionLocked else locked = self.db.positionLocked end
        lock:SetText(locked and "Unlock position" or "Lock position")
    end
    lock:SetScript("OnClick", function()
        if self.configProcs then
            self.db.procPositionLocked = not self.db.procPositionLocked
            if self.db.procPositionLocked then self:StopProcMoving() end
            if self.procDisplay then self.procDisplay:SetMovable(not self.db.procPositionLocked) end
        elseif self:CurrentParty() then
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
    label:SetWidth(width - 210)
    local editor = self:BuildGroupEditor(addon.configDialogs)
    local groups = addon:CreateButton("action", "m_utilsBuffGroupsButton", parent)
    groups:SetPoint("TOPLEFT", buttonX, offset - 90)
    groups:SetSize(182, 28)
    groups:SetText("Edit groups")
    groups:SetScript("OnClick", function() editor:Show() end)

    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 24, offset - 122)
    scroll:SetSize(listWidth, listHeight)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(listWidth, 1)
    scroll:SetScrollChild(content)
    local empty = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 0, -4)
    empty:SetWidth(listWidth)
    empty:SetJustifyH("LEFT")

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
        if self.configProcs then return end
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
                row.label:SetWidth(listWidth - 160)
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
                row.conditions:SetPoint("LEFT", row, "LEFT", listWidth - 78, 0)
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
                row.configureConditions:SetPoint("LEFT", row, "LEFT", listWidth - 40, 0)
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
        content:SetSize(listWidth, math.max(32, #entries * 32))
    end
    self.RefreshConfigBuffs = Refresh

    local procPanel = CreateFrame("Frame", nil, parent)
    procPanel:SetPoint("TOPLEFT", 24, offset - 122)
    procPanel:SetSize(listWidth, listHeight)
    local mongoose = CreateFrame("CheckButton", "m_utilsBuffMongoose", procPanel, "UICheckButtonTemplate")
    mongoose:SetPoint("TOPLEFT")
    mongoose:SetSize(26, 26)
    local mongooseLabel = mongoose:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    mongooseLabel:SetPoint("LEFT", mongoose, "RIGHT", 8, 0)
    mongooseLabel:SetText(SpellInfo(1495) or "Mongoose Bite")
    mongoose:SetChecked(self.db.mongooseTracked ~= false)
    mongoose:SetScript("OnClick", function(check)
        self.db.mongooseTracked = check:GetChecked() == true
        if self.enabled then self:UpdateProcs() end
    end)
    mongoose:SetScript("OnEnter", function(check)
        GameTooltip:SetOwner(check, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(1495)
        GameTooltip:Show()
    end)
    mongoose:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local procHelp = procPanel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    procHelp:SetPoint("TOPLEFT", 0, -38)
    procHelp:SetWidth(listWidth)
    procHelp:SetJustifyH("LEFT")
    procHelp:SetText("Hunter only. Shows Mongoose Bite while the game marks it usable after a dodge, "
        .. "with enough mana and its own cooldown ready. All ranks are supported. "
        .. "Unavailable or restricted ability data hides the alert.")
    procPanel:Hide()

    local function SelectScope(party, procs)
        self.configProcs = procs == true
        self.configParty = party
        procTab:UnlockHighlight()
        if procs then procTab:LockHighlight() end
        if procs then
            selfTab:UnlockHighlight()
            partyTab:UnlockHighlight()
            label:SetText("Reactive abilities")
        elseif party then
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
        if procs then
            scroll:Hide()
            groups:Hide()
            procPanel:Show()
        else
            procPanel:Hide()
            groups:Show()
            scroll:Show()
        end
        UpdateLockText()
        Refresh()
    end
    selfTab:SetScript("OnClick", function() SelectScope(false) end)
    partyTab:SetScript("OnClick", function() SelectScope(true) end)
    procTab:SetScript("OnClick", function() SelectScope(false, true) end)
    SelectScope(false)

    -- Configuration stays usable even when the reminder module is disabled.
    scroll:RegisterEvent("UNIT_AURA")
    scroll:RegisterEvent("PLAYER_ENTERING_WORLD")
    for _, event in ipairs(conditionEvents) do scroll:RegisterEvent(event) end
    scroll:SetScript("OnEvent", function(_, event, unit)
        local unitEvent = event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED"
        if scroll:IsVisible() and ConditionEventRelevant(event, unit)
            and (not unitEvent or unit == "player" or IsPartyUnit(unit)) then Refresh() end
    end)
    scroll:SetScript("OnShow", Refresh)

    local hint = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", 24, offset - 130 - listHeight)
    hint:SetWidth(width)
    hint:SetJustifyH("LEFT")
    hint:SetText("On me and On party have separate lists, groups, and conditions. "
        .. "Checkbox beside the cog enables conditions; use the cog to configure them.")
end
