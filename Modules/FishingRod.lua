local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_professions")

local function SafeBinding(location)
    if C_Item.IsBound(location) == true then return true end
    local link = C_Item.GetItemLink(location)
    -- Bind type 0 explicitly means non-bindable; white quality alone does not.
    return link and select(14, C_Item.GetItemInfo(link)) == 0
end

local function FishingBonus(tooltip)
    if not tooltip or not tooltip.lines or #tooltip.lines == 0 then return end
    local bonus = 0
    for _, line in ipairs(tooltip.lines) do
        for _, color in ipairs({ line.leftColor or {}, line.rightColor or {} }) do
            if color.r and color.r > 0.9 and color.g < 0.2 and color.b < 0.2 then return end
        end
        local text = line.leftText
        if type(text) == "string" then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " ")
            -- Read permanent English equipment bonuses, not temporary lures.
            local amount = text:match("^[Ff]ishing %+([%d,]+)%.?$")
                or text:match("^%+([%d,]+) [Ff]ishing$")
            if text:match("^Equip:") then
                amount = text:match("[Ff]ishing %+([%d,]+)")
                    or text:match("[Ff]ishing skill by ([%d,]+)")
                    or text:match("[Ff]ishing by ([%d,]+)")
            end
            if amount then bonus = bonus + tonumber((amount:gsub(",", ""))) end
        end
    end
    return bonus
end

function mod:FindBestFishingRod()
    if InCombatLockdown() or not C_Item.IsBound or not ItemLocation then return end
    local best
    local level = UnitLevel("player")
    local function Consider(location, bag, slot)
        if not C_Item.DoesItemExist(location) or C_Item.IsLocked(location) then return end
        local link = C_Item.GetItemLink(location)
        if not link then return end
        local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(link)
        if class ~= 2 or subclass ~= 20 then return end
        if bag and not SafeBinding(location) then return end
        local name, _, _, _, minimumLevel = C_Item.GetItemInfo(link)
        if not name then C_Item.RequestLoadItemDataByID(C_Item.GetItemID(location)); return end
        if minimumLevel > level or not C_Item.IsEquippableItem(link) then return end
        local tooltip
        if bag then tooltip = C_TooltipInfo.GetBagItem(bag, slot)
        else tooltip = C_TooltipInfo.GetInventoryItem("player", slot) end
        local bonus = FishingBonus(tooltip)
        local guid = C_Item.GetItemGUID(location)
        if bonus and guid and (not best or bonus > best.bonus) then
            best = { id = C_Item.GetItemID(location), guid = guid, location = location,
                bag = bag, slot = slot, bonus = bonus }
        end
    end
    -- Keep the equipped rod on ties, including a manually equipped unbound rod.
    Consider(ItemLocation:CreateFromEquipmentSlot(16), nil, 16)
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            Consider(ItemLocation:CreateFromBagAndSlot(bag, slot), bag, slot)
        end
    end
    return best
end

function mod:RefreshFishingRod()
    if not InCombatLockdown() then self.bestFishingRod = self:FindBestFishingRod() end
end

function mod:EquipFishingRod()
    if not self.active or InCombatLockdown() then return end
    if GetCursorInfo() then self:Print("Clear your cursor before equipping a fishing rod."); return end
    local rod = self:FindBestFishingRod()
    if not rod or not rod.bag then return end
    -- Recheck the exact instance and its binding safety immediately before
    -- pickup, never by name or ID (an unbound duplicate could be selected).
    if not C_Item.DoesItemExist(rod.location) or C_Item.GetItemGUID(rod.location) ~= rod.guid
        or not SafeBinding(rod.location) or C_Item.IsLocked(rod.location) then return end
    C_Container.PickupContainerItem(rod.bag, rod.slot)
    local kind, id = GetCursorInfo()
    if kind ~= "item" or id ~= rod.id then ClearCursor(); return end
    EquipCursorItem(16)
    ClearCursor()
    if C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(16)) ~= rod.guid then
        self:Print("Rod could not be equipped. Check bag space and press again.")
    end
    self:RefreshFishingRod()
    self:SyncFishing()
end
