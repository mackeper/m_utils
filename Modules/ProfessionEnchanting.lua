local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_professions")

-- Auctionator's table also includes later expansions; never value Era gear
-- using a row that produces TBC/Retail materials.
local eraMaterials = {
    [10940] = true, [11083] = true, [11137] = true, [11176] = true, [16204] = true,
    [10938] = true, [10939] = true, [10998] = true, [11082] = true,
    [11134] = true, [11135] = true, [11174] = true, [11175] = true,
    [16202] = true, [16203] = true,
    [10978] = true, [11084] = true, [11138] = true, [11139] = true,
    [11177] = true, [11178] = true, [14343] = true, [14344] = true, [20725] = true,
}

function mod:GetExpectedDisenchantValue(link, data)
    for _, line in ipairs(data and data.lines or {}) do
        if ITEM_DISENCHANT_NOT_DISENCHANTABLE and line.leftText == ITEM_DISENCHANT_NOT_DISENCHANTABLE then
            return
        end
    end
    local name, _, quality, _, _, _, _, _, equipLoc, _, _, classID, subclassID = C_Item.GetItemInfo(link)
    if not name then return end
    local qualities = Enum.ItemQuality
    if (classID ~= 2 and classID ~= 4) or quality < (qualities.Good or qualities.Uncommon)
        or quality > qualities.Epic or not equipLoc or equipLoc == ""
        or equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD"
        or (classID == 2 and subclassID == 20) then return end

    local getPrice = Auctionator and Auctionator.API and Auctionator.API.v1
        and Auctionator.API.v1.GetAuctionPriceByItemID
    if type(getPrice) ~= "function" then return nil, "Auctionator required" end
    local probabilities = Auctionator.Constants and Auctionator.Constants.DisenchantingProbability
    local byClass = probabilities and probabilities[classID]
    local entries = byClass and byClass[quality]
    local itemLevel = C_Item.GetDetailedItemLevelInfo(link)
    if not itemLevel then return nil, "Item data unavailable" end
    local entry
    for _, candidate in ipairs(entries or {}) do
        if itemLevel >= candidate[1] and itemLevel <= candidate[2] then entry = candidate; break end
    end
    if not entry then return nil, "No probability data" end

    local expectedQuantities = {}
    for i = 3, #entry, 3 do
        local chance, quantity, material = entry[i], entry[i + 1], entry[i + 2]
        if chance > 0 then
            if not eraMaterials[material] then return nil, "No Era probability data" end
            expectedQuantities[material] = (expectedQuantities[material] or 0) + chance / 100 * quantity
        end
    end
    local value = 0
    for material, quantity in pairs(expectedQuantities) do
        local price = getPrice("m_utils", material)
        -- A partial sum is not an expected value for the whole item.
        if type(price) ~= "number" or price <= 0 then return nil, "Unpriced materials" end
        value = value + quantity * price
    end
    return value
end

function mod:AddDisenchantTooltip(tooltip, data)
    if not self.active or tooltip:IsForbidden() or tooltip.m_utilsDisenchantAdded then return end
    local _, link = tooltip:GetItem()
    if (issecretvalue and issecretvalue(link)) or type(link) ~= "string" then return end
    local value, unavailable = self:GetExpectedDisenchantValue(link, data)
    if value == nil and not unavailable then return end
    tooltip:AddDoubleLine("Expected disenchant (est.)", value and self:FormatProfessionMoney(value) or unavailable,
        0.65, 0.8, 1, 1, 1, 1)
    tooltip.m_utilsDisenchantAdded = true
    tooltip:Show()
end

function mod:EnableEnchantingTooltips()
    if self.enchantingHooked or not TooltipDataProcessor then return end
    self.enchantingHooked = true
    for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
        tooltip:HookScript("OnTooltipCleared", function(frame) frame.m_utilsDisenchantAdded = nil end)
    end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if tooltip == GameTooltip or tooltip == ItemRefTooltip then self:AddDisenchantTooltip(tooltip, data) end
    end)
end

function mod:BuildEnchantingConfigUI(parent, offset)
    local title = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 24, offset)
    title:SetText("Expected disenchant value")
    local help = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", 24, offset - 30)
    help:SetWidth(parent:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("While m_professions is enabled, hover disenchantable weapons or armor to see their expected material value.\n\n"
        .. "Requires Auctionator and saved auction prices for every possible material. No scans are started. "
        .. "Missing prices or probability data are shown as unavailable, not as a misleading partial value.\n\n"
        .. "Calculation per item: sum of each outcome's probability x quantity x material price. "
        .. "No Auction House cut, setup costs, item purchase price, or Arcane Salvager bonuses are applied.\n\n"
        .. "Probabilities come from Auctionator's installed tables, selected by item level, quality, and weapon/armor class. "
        .. "These are estimates, not guaranteed Forever drop rates. Entries producing non-Era materials are excluded.\n\n"
        .. "This only adds tooltip information; it never disenchants or changes equipment.")
end
