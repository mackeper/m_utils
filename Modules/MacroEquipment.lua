local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_macro")

local kinds = { Best1HandShield = true, Best2Hand = true, Best1HandOffhand = true, BestStaff = true }
local healingOrder = { "healing", "intellect", "crit", "mp5", "level", "rarity" }

local function MacroBody(kind, best)
    local tooltip = best and (" item:" .. best.main.id) or ""
    -- Never use /equip by item ID/name: it could choose an unbound duplicate.
    return "#showtooltip" .. tooltip .. "\n# m_utils:" .. kind
        .. '\n/run m_utils:GetModule("m_macro"):EquipBest("' .. kind .. '")'
end

function mod:GetManagedEquipmentMacroKind(body)
    if type(body) ~= "string" then return end
    body = body:gsub("\n$", "")
    local kind = body:match("\n# m_utils:(%w+)\n")
    if not kinds[kind] then return end
    local id = body:match("^#showtooltip item:(%d+)\n")
    if body == MacroBody(kind, id and { main = { id = tonumber(id) } }) then return kind end
end

local function Amount(text)
    return text and tonumber((text:gsub(",", "")))
end

local function IsRed(color)
    return color and color.r > 0.9 and color.g < 0.2 and color.b < 0.2
end

-- Classic's healing/crit/MP5 effects are tooltip spells, not just base stats.
-- Like the food/drink selector, these patterns read English client tooltips.
local function ReadStats(item, tooltip)
    if not tooltip or not tooltip.lines or #tooltip.lines == 0 then return false end
    item.healing, item.intellect, item.crit, item.mp5 = 0, 0, 0, 0
    for _, line in ipairs(tooltip.lines) do
        -- Equippable describes the item type, not whether this character meets
        -- its requirements. The client marks unmet class/skill requirements red.
        if IsRed(line.leftColor) or IsRed(line.rightColor) then return false end
        local text = line.leftText
        if type(text) == "string" then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " ")
            item.dps = Amount(text:match("([%d,.]+) damage per second")) or item.dps
            item.armor = Amount(text:match("^([%d,]+) Armor$")) or item.armor
            item.intellect = item.intellect + (Amount(text:match("%+([%d,]+) Intellect"))
                or Amount(text:match("^Intellect %+([%d,]+)$")) or 0)
            local healing = text:match("^Equip: Increases healing done by spells and effects by up to ([%d,]+)")
                or text:match("^Equip: Increases damage and healing done by magical spells and effects by up to ([%d,]+)")
                or text:match("^Healing Spells %+([%d,]+)$")
                or text:match("^%+([%d,]+) Healing Spells$")
            item.healing = item.healing + (Amount(healing) or 0)
            item.crit = item.crit + (Amount(text:match(
                "^Equip: Improves your chance to get a critical strike with spells by ([%d,.]+)%%.")) or 0)
            item.mp5 = item.mp5 + (Amount(text:match("^Equip: Restores ([%d,]+) mana per 5 sec%.")) or 0)
        end
    end
    return true
end

local function Better(item, current, order)
    if not current then return true end
    for _, stat in ipairs(order) do
        local a, b = item[stat] or 0, current[stat] or 0
        if a ~= b then return a > b end
    end
    -- Equipped items are visited first: keep them when scores tie.
    return false
end

function mod:FindBestEquipment(level)
    local best = {}
    -- Fail closed if the client cannot confirm the actual instance's binding.
    if not C_Item.IsBound or not ItemLocation then return best end
    level = level or UnitLevel("player")
    local oneHand, twoHand, shield, healingHand, offhand, staff
    local function Consider(location, bag, slot)
        if not C_Item.DoesItemExist(location) or C_Item.IsLocked(location)
            or C_Item.IsBound(location) ~= true then return end
        local link = C_Item.GetItemLink(location)
        if not link then return end
        local name, _, rarity, itemLevel, minLevel, _, _, _, equipLoc, _, _, classID, subclassID =
            C_Item.GetItemInfo(link)
        if not name then
            C_Item.RequestLoadItemDataByID(C_Item.GetItemID(location))
            return
        end
        -- IsUsableItem checks "Use" actions and is false for ordinary gear.
        if minLevel > level or not C_Item.IsEquippableItem(link) then return end
        local isOneHand = classID == 2 and (equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND")
        local isTwoHand = classID == 2 and equipLoc == "INVTYPE_2HWEAPON"
        local isShield = classID == 4 and equipLoc == "INVTYPE_SHIELD"
        local isOffhand = classID == 4 and equipLoc == "INVTYPE_HOLDABLE"
        if not (isOneHand or isTwoHand or isShield or isOffhand) then return end
        local item = {
            id = C_Item.GetItemID(location), guid = C_Item.GetItemGUID(location),
            location = location, bag = bag, slot = slot, level = itemLevel, rarity = rarity,
        }
        if not item.guid then return end
        local tooltip
        if bag then tooltip = C_TooltipInfo.GetBagItem(bag, slot)
        else tooltip = C_TooltipInfo.GetInventoryItem("player", slot) end
        if not ReadStats(item, tooltip) then return end
        if isOneHand then
            if item.dps and Better(item, oneHand, { "dps", "level", "rarity" }) then oneHand = item end
            if Better(item, healingHand, healingOrder) then healingHand = item end
        elseif isTwoHand then
            if item.dps and Better(item, twoHand, { "dps", "level", "rarity" }) then twoHand = item end
            if subclassID == 10 and Better(item, staff, healingOrder) then staff = item end
        elseif isShield then
            if item.armor and Better(item, shield, { "armor", "level", "rarity" }) then shield = item end
        elseif Better(item, offhand, healingOrder) then
            offhand = item
        end
    end
    for slot = 16, 17 do Consider(ItemLocation:CreateFromEquipmentSlot(slot), nil, slot) end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            Consider(ItemLocation:CreateFromBagAndSlot(bag, slot), bag, slot)
        end
    end
    if oneHand and shield then best.Best1HandShield = { main = oneHand, off = shield } end
    if twoHand then best.Best2Hand = { main = twoHand } end
    if healingHand and offhand then best.Best1HandOffhand = { main = healingHand, off = offhand } end
    if staff then best.BestStaff = { main = staff } end
    return best
end

function mod:GetEquipmentMacroBody(kind)
    if not kinds[kind] then return end
    if not InCombatLockdown() then self.bestEquipment = self:FindBestEquipment() end
    return MacroBody(kind, self.bestEquipment and self.bestEquipment[kind])
end

function mod:RefreshEquipmentMacros(level)
    if InCombatLockdown() then return end
    local managed = {}
    for index = 1, (MAX_ACCOUNT_MACROS or 120) + (MAX_CHARACTER_MACROS or 18) do
        local _, _, body = GetMacroInfo(index)
        local kind = self:GetManagedEquipmentMacroKind(body)
        if kind then managed[#managed + 1] = { index = index, kind = kind, body = body } end
    end
    if #managed == 0 then return end
    self.bestEquipment = self:FindBestEquipment(level)
    for _, macro in ipairs(managed) do
        local body = MacroBody(macro.kind, self.bestEquipment[macro.kind])
        if macro.body:gsub("\n$", "") ~= body then EditMacro(macro.index, nil, nil, body) end
    end
end

local function Equip(item, target)
    -- Revalidate the exact instance immediately before pickup, including the
    -- second item after a main-hand swap. Never resolve equipment by item ID.
    if not C_Item.DoesItemExist(item.location) or C_Item.GetItemGUID(item.location) ~= item.guid
        or C_Item.IsBound(item.location) ~= true
        or C_Item.IsLocked(item.location) then return false end
    if not item.bag and item.slot == target then return true end
    if item.bag then C_Container.PickupContainerItem(item.bag, item.slot)
    else PickupInventoryItem(item.slot) end
    local cursorType, id = GetCursorInfo()
    if cursorType ~= "item" or id ~= item.id then
        ClearCursor()
        return false
    end
    EquipCursorItem(target)
    -- Return displaced equipment (or a refused pickup) to its source.
    ClearCursor()
    return C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(target)) == item.guid
end

function mod:EquipBest(kind)
    if not self.enabled or not kinds[kind] then return end
    if InCombatLockdown() then self:Print("Equipment macros only work outside combat."); return end
    if GetCursorInfo() then self:Print("Clear your cursor before changing equipment."); return end
    local best = self:FindBestEquipment()[kind]
    if not best then self:Print("No complete usable, already-bound equipment set for " .. kind .. "."); return end
    if not Equip(best.main, 16) or (best.off and not Equip(best.off, 17)) then
        self:Print("Equipment changed or could not be equipped. Check bag space and press again.")
    end
end
