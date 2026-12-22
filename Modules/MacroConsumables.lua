local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_macro")

local kinds = { "BestFood", "BestDrink", "BestHpPotion", "BestManaPotion", "BestHealthstone" }

-- Classic Healthstone ranks, including both Improved Healthstone variants.
local healthstones = {
    [5512] = true, [5511] = true, [5509] = true, [5510] = true, [9421] = true,
    [19004] = true, [19005] = true, [19006] = true, [19007] = true, [19008] = true,
    [19009] = true, [19010] = true, [19011] = true, [19012] = true, [19013] = true,
}

local function Prefix(kind)
    return "#showtooltip\n# m_utils:" .. kind .. "\n"
end

local function MacroBody(kind, best)
    return Prefix(kind) .. (best and ("/use item:" .. best.id) or "/stopmacro")
end

function mod:GetManagedConsumableMacroKind(body)
    if type(body) ~= "string" then return end
    body = body:gsub("\n$", "")
    for _, kind in ipairs(kinds) do
        local prefix = Prefix(kind)
        local action = body:sub(#prefix + 1)
        if body:sub(1, #prefix) == prefix
            and (action == "/stopmacro" or action:match("^/use item:%d+$")) then
            return kind
        end
    end
end

local function Amount(text)
    return text and tonumber((text:gsub(",", "")))
end

local function InstantRestoration(text)
    text = text:lower()
    local low, high, resource = text:match("restores ([%d,.]+) to ([%d,.]+) ([%a ]+)")
    if not low then low, high, resource = text:match("restores ([%d,.]+)%-([%d,.]+) ([%a ]+)") end
    if not low then low, resource = text:match("restores ([%d,.]+) ([%a ]+)") end
    if not low then return end
    local amount = (Amount(low) + (Amount(high) or Amount(low))) / 2
    resource = resource:match("^%s*(.-)%s*$")
    local combined = resource == "health and mana" or resource == "mana and health"
    local health = combined or resource == "health" or resource == "life"
    local mana = combined or resource == "mana"
    return health and amount or nil, mana and amount or nil
end

-- Read English restoration tooltips. Food/drink must restore over time;
-- potions and Healthstones must describe an immediate, numeric restoration.
local function Restoration(bag, slot, instant)
    local tooltip = C_TooltipInfo.GetBagItem(bag, slot)
    local health, mana
    local wellFed = false
    for _, line in ipairs(tooltip and tooltip.lines or {}) do
        local text = line.leftText
        if type(text) == "string" then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " ")
            if text:lower():find("well fed", 1, true) then wellFed = true end
            if text:match("^Use:") then
                local overTime = text:match("over %d+ sec")
                if instant and not overTime then
                    local restoredHealth, restoredMana = InstantRestoration(text)
                    health, mana = restoredHealth or health, restoredMana or mana
                elseif not instant and overTime then
                    health = Amount(text:match("Restores ([%d,.]+) health")) or health
                    mana = Amount(text:match("([%d,.]+) mana over")) or mana
                end
            end
        end
    end
    return health, mana, wellFed
end

local function HasWellFed()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then
        return false
    end
    local wellFedName = addon.SpellSearch.SpellInfo(19705) or "Well Fed"
    for i = 1, 40 do
        local name, spellID
        if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
            local aura = C_UnitAuras.GetBuffDataByIndex("player", i)
            if not aura then break end
            name, spellID = aura.name, aura.spellId
        elseif UnitBuff then
            local icon, count, debuffType, duration, expiration, source, stealable, personal
            name, icon, count, debuffType, duration, expiration, source, stealable, personal, spellID = UnitBuff("player", i)
        else
            break
        end
        if not name then break end
        if spellID == 19705 or name == wellFedName then return true end
    end
    return false
end

function mod:FindBestConsumables(level)
    local best = {}
    level = level or UnitLevel("player")
    local hasWellFed = HasWellFed()
    self.foodWellFedActive = hasWellFed
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local item = C_Container.GetContainerItemInfo(bag, slot)
            if item and not item.isLocked and item.stackCount > 0 then
                local name, _, _, _, minLevel, _, _, _, _, _, _, classID, subclassID = C_Item.GetItemInfo(item.itemID)
                if not name then
                    C_Item.RequestLoadItemDataByID(item.itemID)
                elseif classID == 0 and (subclassID == 5 or subclassID == 1 or healthstones[item.itemID])
                    and minLevel <= level
                    and C_Item.IsUsableItem(item.itemID) then
                    local instant = subclassID ~= 5
                    local health, mana, wellFed = Restoration(bag, slot, instant)
                    local amounts = instant and { BestHpPotion = health, BestManaPotion = mana }
                        or { BestFood = health, BestDrink = mana }
                    if healthstones[item.itemID] then amounts.BestHealthstone = health end
                    for kind, amount in pairs(amounts) do
                        local current = best[kind]
                        local preferred = (kind == "BestFood" or kind == "BestDrink") and wellFed and not hasWellFed
                        if amount > 0 and (not current or (preferred and not current.wellFed)
                            or (preferred == current.wellFed and (amount > current.amount
                                or (amount == current.amount and item.itemID < current.id)))) then
                            best[kind] = { id = item.itemID, amount = amount, wellFed = preferred }
                        end
                    end
                end
            end
        end
    end
    return best
end

function mod:GetConsumableMacroBody(kind)
    if not InCombatLockdown() then self.bestConsumables = self:FindBestConsumables() end
    return MacroBody(kind, self.bestConsumables and self.bestConsumables[kind])
end

function mod:RefreshConsumableMacros(level)
    if InCombatLockdown() then return end
    local managed = {}
    local limit = (MAX_ACCOUNT_MACROS or 120) + (MAX_CHARACTER_MACROS or 18)
    for index = 1, limit do
        local _, _, body = GetMacroInfo(index)
        local kind = self:GetManagedConsumableMacroKind(body)
        if kind then managed[#managed + 1] = { index = index, kind = kind, body = body } end
    end
    if #managed == 0 then return end
    self.bestConsumables = self:FindBestConsumables(level)
    for _, macro in ipairs(managed) do
        local body = MacroBody(macro.kind, self.bestConsumables[macro.kind])
        if macro.body:gsub("\n$", "") ~= body then EditMacro(macro.index, nil, nil, body) end
    end
end

function mod:OnEnable()
    local function Refresh(self, level)
        self:RefreshConsumableMacros(level)
        self:RefreshEquipmentMacros(level)
    end
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
        "UPDATE_MACROS" }) do
        self:RegisterEvent(event, function(self) Refresh(self) end)
    end
    self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function(self) self:RefreshEquipmentMacros() end)
    self:RegisterEvent("UNIT_AURA", function(self, _, unit)
        if unit == "player" and not InCombatLockdown() and HasWellFed() ~= self.foodWellFedActive then
            self:RefreshConsumableMacros()
        end
    end)
    self:RegisterEvent("PLAYER_LEVEL_UP", function(self, _, level) Refresh(self, level) end)
    self:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(self, _, _, success)
        if success then Refresh(self) end
    end)
    Refresh(self)
end
