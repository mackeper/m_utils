-- The sell list of m_auction: it finds items, asks for prices, fills Blizzard's form, and never posts by itself.
local context = ...
local mod, fire = context.mod, context.fire
local names = { "AuctionHouseFrame", "AuctionHouseFrameDisplayMode", "SmartNavigation", "InputUtil", "C_Container", "C_Item",
    "C_AuctionHouse", "C_CurrencyInfo", "ItemLocation", "C_Timer", "InCombatLockdown", "Enum", "hooksecurefunc",
    "ITEM_QUALITY_COLORS", "AuctionHouseFramePopups", "AuctionHouseSearchContext", "StaticPopup_Visible" }
local saved = {}
for _, name in ipairs(names) do saved[name] = _G[name] end

local timers, combat, ready, popup, cursor = {}, false, true, nil, nil
local function runTimers() -- everything but the long give-up timers
    local due = timers
    timers = {}
    for _, timer in ipairs(due) do
        if timer.delay < 5 then timer.fn() else timers[#timers + 1] = timer end
    end
end
C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
InCombatLockdown = function() return combat end
InputUtil = { IsGamepadUIEnabled = function() return true end }
SmartNavigation = {
    RefreshButtonGroups = function(self) self.refreshed = true end,
    SetTargetButtonForFrame = function(self, frame, button)
        assert(self.refreshed and frame == AuctionHouseFrame, "The cursor was sent to a button it does not know")
        cursor = button
    end,
}
hooksecurefunc = function(object, name, hook)
    local original = object[name]
    object[name] = function(...) original(...) hook(...) end
end
AuctionHouseFramePopups, AuctionHouseSearchContext = { "BUYOUT_AUCTION" }, { AllFavorites = "favorites", AllBids = "bids" }
StaticPopup_Visible = function(which) return popup == which end
C_CurrencyInfo = { GetCoinTextureString = function(copper) return copper .. "c" end }
ITEM_QUALITY_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
Enum = { ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 }, AuctionHouseSortOrder = { Price = 0 } }
AuctionHouseFrameDisplayMode = { Buy = {}, ItemBuy = {}, ItemSell = {}, CommoditiesSell = {}, Auctions = {} }

-- id, name, count, commodity, item level, vendor price
local bags = {
    { 1, "Linen", 20, true, 0, 13 }, { 9, "Hearthstone", 1 }, { 1, "Linen", 5, true, 0, 13 }, { 2, "Boots", 1, false, 20, 800 },
    { 3, "Leather", 10, true, 0, 95 }, { 4, "Cape", 1, false, 15, 300 },
}
C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and #bags or 0 end }
ItemLocation = { CreateFromBagAndSlot = function(_, _, slot) return { slot = slot } end }
local function At(location) return bags[location.slot] end
C_Item = {
    DoesItemExist = function(location) return At(location) ~= nil end,
    GetItemID = function(location) return At(location)[1] end,
    GetItemName = function(location) return At(location)[2] end,
    GetStackCount = function(location) return At(location)[3] end,
    GetItemQuality = function() return 1 end,
    GetItemIcon = function() return 134400 end,
    GetItemLink = function(location) return location.slot end,
    GetItemInfo = function(slot) return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, bags[slot][6] end,
    RequestLoadItemData = function() end,
}
local searches, results, complete, commodity = {}, {}, true, {}
C_AuctionHouse = {
    IsSellItemValid = function(location) return At(location)[1] ~= 9 end,
    GetItemCommodityStatus = function(location) return At(location)[4] and 2 or 1 end,
    GetItemKeyFromItem = function(location) return { itemID = At(location)[1], itemLevel = At(location)[5], itemSuffix = 0 } end,
    IsThrottledMessageSystemReady = function() return ready end,
    HasFullBrowseResults = function() return complete end,
    SearchForItemKeys = function(keys) searches[#searches + 1] = keys end,
    GetBrowseResults = function() return results end,
    GetCommoditySearchResultInfo = function(id) return commodity[id] and { unitPrice = commodity[id] } end,
}
for _, name in ipairs({ "PostItem", "PostCommodity", "PlaceBid", "StartCommoditiesPurchase" }) do
    C_AuctionHouse[name] = function() error("The list used " .. name) end
end

local window = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
window:Hide()
local function Form(default)
    local form = { PostButton = {}, PriceInput = { amount = 0 }, UpdatePostState = function() end }
    function form:GetItem() return self.item end
    function form:SetToMaxQuantity() self.max = true end
    function form.PriceInput:SetAmount(amount) self.amount = amount end
    function form.PriceInput:GetAmount() return self.amount end
    form.default = default
    return form
end
window.ItemSellFrame, window.CommoditiesSellFrame = Form(450), Form(20)
window.BrowseResultsFrame = CreateFrame("Frame", nil, window)
local list = window.BrowseResultsFrame
for _, event in ipairs({ "UPDATED", "ADDED" }) do list:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_" .. event) end
list:RegisterEvent("AUCTION_HOUSE_BROWSE_FAILURE")
list.scripts.OnEvent = function() list.heard = true end
window.activeSearches, window.resent = { all = { "all", "cloth", 0, 0, {} } }, 0
function window:SetDisplayMode(mode) self.mode = mode end
function window:GetDisplayMode() return self.mode end
function window:IsListingAuctions()
    return self.mode == AuctionHouseFrameDisplayMode.ItemSell or self.mode == AuctionHouseFrameDisplayMode.CommoditiesSell
end
function window:QueryAll() end
window.BuyDialog = CreateFrame("Frame", nil, window)
window.BuyDialog:Hide()
function window:GetBrowseSearchContext() return "all" end
function window:SendBrowseQueryInternal(_, text) self.resent = self.resent + (text == "cloth" and 1 or 0) end
function window:SetPostItem(location)
    self.ItemSellFrame.item, self.CommoditiesSellFrame.item = nil, nil
    local isCommodity = At(location)[4]
    self:SetDisplayMode(AuctionHouseFrameDisplayMode[isCommodity and "CommoditiesSell" or "ItemSell"])
    local form = isCommodity and self.CommoditiesSellFrame or self.ItemSellFrame
    form.item, form.PriceInput.amount = location, form.default
end

-- The list shows on the Buy tab too, once the search for favorites has been answered. The cursor stays where it was.
local Mode = AuctionHouseFrameDisplayMode
window.mode, list.searchStarted, list.browseResults = Mode.Buy, true, {}
window:Show()
fire("AUCTION_HOUSE_SHOW")
runTimers()
local rows = mod.picker.rows
assert(mod.picker:IsShown() and #mod.items == 4 and #searches == 0, "A price request ran into the favorites")
assert(SmartNavigation.refreshed and cursor == nil)
list.heard = nil
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(list.heard and #searches == 0, "The prices replaced results that Blizzard's list may not have read")
runTimers()
assert(#searches == 1 and #searches[1] == 4)
assert(rows[4].name.text == "Linen x25" and rows[4].min.text == "Loading..." and rows[4].vendor.text == "13c")

-- Your search during a price request: when its answer comes instead, it is sent again.
list.heard = nil
window:SendBrowseQueryInternal("all", "other")
results = { { itemKey = { itemID = 77 }, minPrice = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(not mod.pending and not list.heard)
runTimers()
assert(window.resent == 1 and #searches == 1 and list.events.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED, "Your search was lost")
window.resent = 0

-- A long search that is only partly loaded is left alone.
list.browseResults, complete = { {} }, false
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
runTimers()
mod:Refresh()
assert(list.heard and #searches == 1 and rows[4].min.text == "Not loaded", "The rest of your search was lost")

-- The Sell tab always asks. It keeps the answer from Blizzard's results list.
window:SetDisplayMode(Mode.ItemSell)
assert(mod.picker:IsShown() and #searches == 2 and rows[4].min.text == "Loading...")
runTimers()
assert(cursor == rows[1], "The cursor did not go to the list")
list.heard = nil

-- Another addon's answer is not taken for ours.
results = { { itemKey = { itemID = 77 }, minPrice = 1 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(rows[4].min.text == "Loading..." and mod.pending)

complete = true
results = { { itemKey = { itemID = 1, itemLevel = 0, itemSuffix = 0 }, minPrice = 120 },
    { itemKey = { itemID = 2, itemLevel = 20, itemSuffix = 7 }, minPrice = 9000 },
    { itemKey = { itemID = 3, itemLevel = 0, itemSuffix = 0 }, minPrice = 99 } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(not list.heard, "Blizzard's results list was replaced by the prices")
runTimers()
assert(list.events.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED and list.events.AUCTION_HOUSE_BROWSE_FAILURE, "Blizzard's list stayed muted")
-- The largest difference to the vendor price comes first, and items without a price last.
assert(rows[3].min.text == "Not sure" and rows[4].min.text == "No auctions" and rows[2].min.text == "99c" and rows[1].min.text == "120c")
assert(rows[2].vendorBetter and not rows[1].vendorBetter, "The 5% cut is not counted")

-- Choosing fills the form and sends the cursor to Blizzard's button.
rows[1].scripts.OnClick()
local form = window.CommoditiesSellFrame
assert(form.max and form.PriceInput.amount == 120 and cursor == form.PostButton)
-- The form's own lookup is newer, but a price you typed stays.
commodity[1] = 110
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
assert(form.PriceInput.amount == 110 and rows[1].min.text == "110c")
form.PriceInput.amount, commodity[1] = 105, 90
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
assert(form.PriceInput.amount == 105 and rows[1].min.text == "90c")

-- Without a sure price the field is empty. With no auctions Blizzard's starting price stays.
rows[3].scripts.OnClick()
assert(window.ItemSellFrame.PriceInput.amount == 0)
rows[4].scripts.OnClick()
assert(window.ItemSellFrame.PriceInput.amount == 450)

-- After posting, the item leaves the list and the cursor stays at that place in the list.
table.remove(bags, 6)
fire("AUCTION_HOUSE_AUCTION_CREATED")
runTimers()
assert(#mod.items == 3 and cursor == rows[3] and rows[3].name.text == "Boots" and not rows[4]:IsShown() and #searches == 2)

-- In combat the cursor is left alone, because Blizzard blocks that.
combat, cursor = true, nil
rows[2].scripts.OnClick()
assert(form.PriceInput.amount == 99 and cursor == nil)
combat = false

-- Going back to Buy repeats the search whose remaining results were lost, once. The list stays.
window:SetDisplayMode(Mode.Buy)
window:SetDisplayMode(Mode.Buy)
assert(mod.picker:IsShown() and window.resent == 1 and mod.searching)
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
runTimers()
assert(not mod.searching and #searches == 2, "Known prices were asked for again")

-- Choosing on another tab waits for an open purchase, then opens the Sell tab and fills the form at a new price.
for _, mode in ipairs({ Mode.Buy, Mode.ItemBuy, Mode.Auctions }) do
    window:SetDisplayMode(mode)
    form.item, window.ItemSellFrame.item, form.PriceInput.amount, cursor = nil, nil, 0, nil
    popup = "BUYOUT_AUCTION"
    rows[1].scripts.OnClick()
    popup = nil
    window.BuyDialog:Show()
    rows[1].scripts.OnClick()
    window.BuyDialog:Hide()
    assert(window.mode == mode, "Choosing an item closed a purchase")
    local before = #searches
    rows[1].scripts.OnClick()
    runTimers()
    assert(window:IsListingAuctions() and #searches == before + 1 and not form.item and cursor == nil and rows[1].selected:IsShown(),
        "The item lost its place while its price was asked for again")
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    assert(form.item and form.PriceInput.amount == 120 and cursor == form.PostButton, "The chosen item was not filled in")
    runTimers()
end

-- An item you put in the form yourself is not replaced by the one that was waiting.
window:SetDisplayMode(Mode.Buy)
rows[1].scripts.OnClick()
window:SetPostItem({ slot = 5 })
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
assert(form.item.slot == 5)
runTimers()

-- A busy game is asked again later, and an unanswered request ends without a price.
window:SetDisplayMode(Mode.Buy)
timers, ready = {}, false
local before = #searches
window:SetDisplayMode(Mode.ItemSell)
assert(#searches == before)
ready = true
fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
assert(#searches == before + 1 and not list.events.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED)
for _ = 1, 2 do
    local due = timers
    timers = {}
    for _, timer in ipairs(due) do timer.fn() end
end
assert(rows[1].min.text == "Not sure" and #searches == before + 1 and list.events.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED)

-- A search that is never answered does not hold the prices back for good.
window:SetDisplayMode(Mode.Buy)
window:SendBrowseQueryInternal("all", "other")
window:SetDisplayMode(Mode.ItemSell)
assert(#searches == before + 1 and rows[1].min.text == "Loading...")
for _, timer in ipairs(timers) do timer.fn() end
assert(#searches == before + 2)

-- Closing or turning the module off while waiting gives Blizzard its events back.
window:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
window:SetDisplayMode(AuctionHouseFrameDisplayMode.ItemSell)
assert(not list.events.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED)
window:Hide()
assert(not mod.pending and list.events.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED)
window:Show()
window:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
assert(mod.picker:IsShown())
context.addon:DisableModule("m_auction")
window:SetDisplayMode(AuctionHouseFrameDisplayMode.ItemSell)
assert(not mod.picker:IsShown())
context.addon:EnableModule("m_auction")
runTimers()
assert(mod.picker:IsShown())
window:Hide()

for _, name in ipairs(names) do _G[name] = saved[name] end
