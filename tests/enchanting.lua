local test = ...
local saved = {}
local globals = { "C_Item", "Enum", "Auctionator", "TooltipDataProcessor", "GameTooltip", "ItemRefTooltip",
    "issecretvalue", "ITEM_DISENCHANT_NOT_DISENCHANTABLE", "GetCurrentKeyBoardFocus",
    "GetInventoryItemID", "GetNumLootItems" }
for _, name in ipairs(globals) do saved[name] = _G[name] end

local callbacks = {}
Enum = {
    TooltipDataType = { Item = 0 },
    -- Exercise Forever's extra quality name rather than assuming green == 2.
    ItemQuality = { Good = 2, Uncommon = 3, Rare = 4, Epic = 5, Legendary = 6 },
}
TooltipDataProcessor = { AddTooltipPostCall = function(kind, callback)
    assert(kind == Enum.TooltipDataType.Item)
    callbacks[#callbacks + 1] = callback
end }
local secret = {}
issecretvalue = function(value) return value == secret end
ITEM_DISENCHANT_NOT_DISENCHANTABLE = "Localized: Cannot be disenchanted"
GetCurrentKeyBoardFocus = function() end
GetInventoryItemID = function() end
GetNumLootItems = function() return 0 end

local function Tooltip()
    local tip = { scripts = {}, lines = {} }
    function tip:HookScript(event, callback)
        local previous = self.scripts[event]
        self.scripts[event] = function(...)
            if previous then previous(...) end
            callback(...)
        end
    end
    function tip:IsForbidden() return self.forbidden end
    function tip:GetItem() return "Item", self.link end
    function tip:AddDoubleLine(label, value) self.lines[#self.lines + 1] = { label = label, value = value } end
    function tip:Show() self.shown = true end
    function tip:SetHyperlink(link, data)
        self.lines = {}
        if self.scripts.OnTooltipCleared then self.scripts.OnTooltipCleared(self) end
        self.link = link
        for _, callback in ipairs(callbacks) do callback(self, data or {}) end
        return self.lines[#self.lines]
    end
    return tip
end
GameTooltip, ItemRefTooltip = Tooltip(), Tooltip()

local items = {
    [100] = { quality = 2, class = 4, level = 26, slot = "INVTYPE_CHEST" },
    [101] = { quality = 2, class = 2, level = 26, slot = "INVTYPE_WEAPON" },
    [102] = { quality = 4, class = 4, level = 56, slot = "INVTYPE_CHEST" },
    [103] = { quality = 5, class = 2, level = 61, slot = "INVTYPE_2HWEAPON" },
    [104] = { quality = 1, class = 4, level = 26, slot = "INVTYPE_CHEST" },
    [105] = { quality = 2, class = 7, level = 26, slot = "" },
    [106] = { quality = 2, class = 4, level = 26, slot = "INVTYPE_BODY" },
    [107] = { quality = 2, class = 4, level = 26, slot = "INVTYPE_TABARD" },
    [108] = { quality = 6, class = 2, level = 61, slot = "INVTYPE_2HWEAPON" },
    [109] = { quality = 2, class = 2, subclass = 20, level = 26, slot = "INVTYPE_2HWEAPON" },
    [110] = { quality = 2, class = 4, level = 4, slot = "INVTYPE_CHEST" },
    [111] = { quality = 2, class = 4, level = 66, slot = "INVTYPE_CHEST" },
    [112] = { quality = 2, class = 4, level = 26, slot = "INVTYPE_CHEST", uncached = true },
}
C_Item = {
    GetItemInfo = function(link)
        local item = items[tonumber(link:match("item:(%d+)"))]
        if not item or item.uncached then return end
        -- Required level and the plain item-info level are deliberately wrong
        -- for these fixtures: the lookup must use the detailed item level.
        return "Item", link, item.quality, 1, 60, nil, nil, 1, item.slot, nil, nil, item.class, item.subclass or 1
    end,
    GetDetailedItemLevelInfo = function(link)
        local item = items[tonumber(link:match("item:(%d+)"))]
        return item and item.level
    end,
}
local prices = { [11083] = 100, [11082] = 200, [10939] = 300, [11084] = 1000,
    [14344] = 10000, [20725] = 50000 }
local priceCalls = {}
-- Same percent/quantity/material triplet format as the installed Auctionator.
local probabilities = {
    [4] = {
        [2] = {
            { 26, 30, 37.5, 1, 11083, 37.5, 2, 11083, 10, 1, 11082, 10, 2, 11082, 5, 1, 11084 },
            { 66, 80, 100, 2, 22445 }, -- TBC Arcane Dust must never be used
        },
        [4] = { { 56, 65, 99.5, 1, 14344, 0.5, 1, 20725 } },
    },
    [2] = {
        [2] = { { 26, 30, 10, 1, 11083, 10, 2, 11083, 37.5, 1, 10939, 37.5, 2, 10939, 5, 1, 11084 } },
        [5] = { { 61, 80, 50, 1, 20725, 50, 2, 20725 } },
    },
}
local auctionator = {
    API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
        assert(caller == "m_utils" and type(id) == "number")
        priceCalls[id] = (priceCalls[id] or 0) + 1
        return prices[id]
    end } },
    Constants = { DisenchantingProbability = probabilities },
}
Auctionator = auctionator
local mod, addon = test.reload({ version = 1, modules = {
    m_professions = { enabled = false, fishingKey = "CTRL-G" },
} })
assert(not mod.enabled and #callbacks == 0, "Disabled professions installed tooltip hooks")
assert(not GameTooltip:SetHyperlink("item:100"))
assert(m_utilsProfessionsFishingTab.text == "Fishing" and m_utilsProfessionsEnchantingTab.text == "Enchanting")
assert(m_utilsProfessionsFishing:IsShown() and not m_utilsProfessionsEnchanting:IsShown())
assert(m_utilsProfessionsFishingTab.highlighted and not m_utilsProfessionsEnchantingTab.highlighted)
assert(m_utilsFishingBind.parent == m_utilsProfessionsFishing)
m_utilsConfigFrame:Show()
m_utilsFishingBind.scripts.OnClick()
assert(mod.capturing)
m_utilsProfessionsEnchantingTab.scripts.OnClick()
assert(not mod.capturing and not m_utilsFishingBind.keyboardEnabled)
assert(m_utilsProfessionsEnchanting:IsShown() and not m_utilsProfessionsFishing:IsShown())
assert(m_utilsProfessionsEnchantingTab.highlighted and not m_utilsProfessionsFishingTab.highlighted)
assert(mod.db.fishingKey == "CTRL-G" and not mod.enabled, "Switching profession pages changed settings or enabled the module")
m_utilsProfessionsFishingTab.scripts.OnClick()
assert(m_utilsProfessionsFishing:IsShown() and mod.db.fishingKey == "CTRL-G")
assert(addon:EnableModule(mod) and #callbacks == 1)
assert(math.abs(mod:GetExpectedDisenchantValue("item:100") - 222.5) < 0.00001)
assert(math.abs(mod:GetExpectedDisenchantValue("item:101") - 417.5) < 0.00001)
assert(mod:GetExpectedDisenchantValue("item:102") == 10200)
assert(mod:GetExpectedDisenchantValue("item:103") == 75000)
priceCalls = {}
local line = GameTooltip:SetHyperlink("item:100")
assert(line.label == "Expected disenchant (est.)")
assert(line.value == mod:FormatProfessionMoney(222.5), "Expected value was reduced by fees or other costs")
assert(priceCalls[11083] == 1 and priceCalls[11082] == 1 and priceCalls[11084] == 1,
    "Duplicate material outcomes were not combined")
for _, callback in ipairs(callbacks) do callback(GameTooltip, {}) end
assert(#GameTooltip.lines == 1, "Repeated processing duplicated the disenchant line")
assert(ItemRefTooltip:SetHyperlink("item:101").value == mod:FormatProfessionMoney(417.5))
local otherTooltip = Tooltip()
assert(not otherTooltip:SetHyperlink("item:100"), "Hidden/addon scanning tooltips were modified")
GameTooltip.forbidden = true
assert(not GameTooltip:SetHyperlink("item:100"))
GameTooltip.forbidden = false
assert(not GameTooltip:SetHyperlink(secret), "Restricted tooltip data was read")
assert(not GameTooltip:SetHyperlink(nil))
assert(not GameTooltip:SetHyperlink("item:100", {
    lines = { { leftText = ITEM_DISENCHANT_NOT_DISENCHANTABLE } },
}), "An explicitly non-disenchantable item received a value")
for _, id in ipairs({ 104, 105, 106, 107, 108, 109, 112 }) do
    assert(not GameTooltip:SetHyperlink("item:" .. id), "A non-disenchantable or uncached item received a value")
end
items[112].uncached = false
assert(GameTooltip:SetHyperlink("item:112").value == mod:FormatProfessionMoney(222.5))
assert(GameTooltip:SetHyperlink("item:110").value == "No probability data")
assert(GameTooltip:SetHyperlink("item:111").value == "No Era probability data")
assert(not priceCalls[22445], "A TBC material price was queried")
prices[11082] = nil
assert(GameTooltip:SetHyperlink("item:100").value == "Unpriced materials", "Missing prices produced a partial expected value")
prices[11082] = 0
assert(GameTooltip:SetHyperlink("item:100").value == "Unpriced materials")
prices[11082] = 400
assert(GameTooltip:SetHyperlink("item:100").value == mod:FormatProfessionMoney(282.5), "Material price changes were not used")
Auctionator = nil
assert(GameTooltip:SetHyperlink("item:100").value == "Auctionator required")
Auctionator = { API = auctionator.API }
assert(GameTooltip:SetHyperlink("item:100").value == "No probability data")
Auctionator = auctionator
assert(GameTooltip:SetHyperlink("item:100").value == mod:FormatProfessionMoney(282.5),
    "Loading Auctionator later left prices unavailable")
assert(addon:DisableModule(mod))
assert(not GameTooltip:SetHyperlink("item:100"), "Disabled professions still added tooltip values")
assert(addon:EnableModule(mod) and #callbacks == 1, "Re-enabling installed duplicate tooltip hooks")
assert(GameTooltip:SetHyperlink("item:100").value == mod:FormatProfessionMoney(282.5))
assert(next(mod._slashKeys) == nil, "Enchanting added unnecessary slash commands")
for _, name in ipairs(globals) do _G[name] = saved[name] end
