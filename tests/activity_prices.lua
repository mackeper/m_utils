local test = ...
local globals = { "C_Item", "C_Container", "C_Spell", "C_SpellBook", "TooltipDataProcessor",
    "Auctionator", "TSM_API", "GetTime", "GetProfessions", "GetProfessionInfo", "GetRealZoneText",
    "GetNumLootItems", "GameTooltip" }
local saved = {}
for _, name in ipairs(globals) do saved[name] = _G[name] end

local now, price, calls = 100, 125, 0
GetTime = function() return now end
GetProfessions = function() end
GetRealZoneText = function() return "Westfall" end
GetNumLootItems = function() return 0 end
C_SpellBook = { IsSpellKnown = function() return false end }
C_Spell = { GetSpellInfo = function() end }
C_Container = { GetContainerNumSlots = function() return 0 end }
C_Item = {
    GetItemInfoInstant = function(id) return id, nil, nil, nil, 134400 end,
    GetItemInfo = function() return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, 10 end,
}
TooltipDataProcessor = nil
GameTooltip = {
    SetOwner = function(self, owner) self.owner = owner end,
    IsOwned = function(self, owner) return self.owner == owner end,
    Hide = function(self) self.owner = nil end,
}
local link = "|cffFFFFFF|Hitem:100|h[Item 100]|h|r"
TSM_API = {
    ToItemString = function(itemLink)
        assert(itemLink == link)
        return "i:100"
    end,
    GetCustomPriceValue = function(source, itemString)
        assert(source == "DBMinBuyout" and itemString == "i:100")
        calls = calls + 1
        return price
    end,
}
local auctionCalls = 0
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
    assert(caller == "m_utils" and id == 100)
    auctionCalls = auctionCalls + 1
    return 200
end } } }

local mod, addon = test.reload(nil)
assert(mod:GetActivityAuctionProvider() == "tsm_min_buyout")
assert(mod.activityAuctionProviderChecks.tsm_min_buyout:GetChecked())
assert(addon:EnableModule(mod))
mod:StartActivitySession()
mod:CollectActivityItem(100, link, 3)
mod:RefreshActivityValues()
assert(mod.sessionMetrics[100].auction == 375 and auctionCalls == 0)
mod:PauseActivitySession()
local elapsed = mod:ActivityElapsed()
mod.activityAuctionProviderChecks.auctionator.scripts.OnClick()
assert(mod.sessionMetrics[100].auction == 600 and auctionCalls > 0)
assert(mod.activitySession.paused and mod:ActivityElapsed() == elapsed)
assert(mod.activityAuctionProviderChecks.auctionator:GetChecked()
    and not mod.activityAuctionProviderChecks.tsm_min_buyout:GetChecked())
mod:SetActivityAuctionProvider("tsm_min_buyout")
price = nil
local previousAuctionCalls = auctionCalls
mod:RefreshActivityValues()
assert(mod.sessionAuctionAvailable and not mod.sessionMetrics[100].auction
    and mod.sessionValueTotals.auctionMissing == 3)
assert(auctionCalls == previousAuctionCalls)
price = 0
assert(mod:GetActivityAuctionPriceLookup()({ id = 100, link = link }) == nil)
price = math.huge
assert(mod:GetActivityAuctionPriceLookup()({ id = 100, link = link }) == nil)
TSM_API.GetCustomPriceValue = function() error("unavailable item") end
assert(mod:GetActivityAuctionPriceLookup()({ id = 100, link = link }) == nil)
TSM_API = nil
mod:RefreshActivityValues()
assert(not mod.sessionAuctionAvailable and not mod.sessionAuctionValue:IsShown())
assert(auctionCalls == previousAuctionCalls)
TSM_API = {
    ToItemString = function() return "i:100" end,
    GetCustomPriceValue = function() calls = calls + 1; return 300 end,
}
mod:EndActivitySession()
assert(mod.db.activityHistory[1].auction == 900)
local db = m_utilsDB
mod:SetActivityAuctionProvider("auctionator")
assert(db.modules.m_professions.activityHistory[1].auction == 900)
mod, addon = test.reload(db)
assert(mod:GetActivityAuctionProvider() == "auctionator" and mod.db.activityHistory[1].auction == 900)
mod:SetActivityAuctionProvider("tsm_min_buyout")
TSM_API = nil
mod:StartActivitySession()
mod:CollectActivityItem(100, link, 1)
mod:EndActivitySession()
assert(mod.db.activityHistory[1].auction == nil and mod.db.activityHistory[2].auction == 900)
mod.db.activityAuctionProvider = "invalid"
assert(mod:GetActivityAuctionProvider() == "tsm_min_buyout")
mod:SetActivityAuctionProvider("invalid")
assert(mod.db.activityAuctionProvider == "invalid")
assert(calls > 0)
for _, name in ipairs(globals) do _G[name] = saved[name] end
