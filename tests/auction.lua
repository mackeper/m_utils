-- The sell list of m_auction: it finds items, asks for prices, fills Blizzard's form, and never posts by itself.
local context = ...
local mod, fire = context.mod, context.fire
local names = { "AuctionHouseFrame", "AuctionHouseFrameDisplayMode", "SmartNavigation", "InputUtil", "C_Container", "C_Item",
    "C_AuctionHouse", "C_CurrencyInfo", "ItemLocation", "C_Timer", "InCombatLockdown", "Enum", "hooksecurefunc",
    "ITEM_QUALITY_COLORS", "AuctionHouseFramePopups", "AuctionHouseSearchContext", "StaticPopup_Visible", "GetMoney",
    "GetCurrentKeyBoardFocus", "GetTime" }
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
local padUI, typing, now, activeFrame = true, nil, 0, nil
InputUtil = { IsGamepadUIEnabled = function() return padUI end }
GetCurrentKeyBoardFocus = function() return typing end
GetTime = function() return now end
SmartNavigation = {
    GetCurrentButton = function() return cursor end,
    GetActiveFrame = function() return activeFrame or AuctionHouseFrame end,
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
AuctionHouseFramePopups, AuctionHouseSearchContext = { "BUYOUT_AUCTION" }, { AllFavorites = "favorites", AllBids = "bids",
    BuyCommodities = "commodities", BuyItems = "items" }
StaticPopup_Visible = function(which) return popup == which end
C_CurrencyInfo = { GetCoinTextureString = function(copper) return copper .. "c" end }
ITEM_QUALITY_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
Enum = { ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 }, AuctionHouseSortOrder = { Price = 0 } }
AuctionHouseFrameDisplayMode = { Buy = {}, ItemBuy = {}, CommoditiesBuy = {}, ItemSell = {}, CommoditiesSell = {}, Auctions = {} }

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
window.CategoriesList = CreateFrame("Frame", nil, window)
function window:SelectBrowseResult(result) -- opens the page for it, which asks for its auctions
    self:SetDisplayMode(AuctionHouseFrameDisplayMode[result.commodity and "CommoditiesBuy" or "ItemBuy"])
    self.asked = (self.asked or 0) + 1
end
function window:RefreshSearchResults() self.asked = (self.asked or 0) + 1 end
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
list.rows = {} -- what Blizzard's list shows now
list.ItemList = { ScrollBox = { ForEachFrame = function(_, fn) for _, row in ipairs(list.rows) do fn(row) end end } }
window.SearchBar = { SearchBox = CreateFrame("EditBox", nil, window) }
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

-- Buying from the bar -------------------------------------------------------------------------------------------------
local gold, quoteLeft, offers, calls = 100000, 30, {}, {}
GetMoney = function() return gold end
local function Call(name) return function(...) calls[#calls + 1] = { name, ... } end end
for _, name in ipairs({ "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase", "CancelCommoditiesPurchase", "PlaceBid",
    "RequestMoreCommoditySearchResults", "RequestMoreItemSearchResults" }) do C_AuctionHouse[name] = Call(name) end
C_AuctionHouse.GetItemKeyInfo = function(key)
    return { isCommodity = key.itemID == 1, itemName = key.itemID == 1 and "Linen" or "Boots", quality = 1, iconFileID = 1 }
end
C_AuctionHouse.GetNumCommoditySearchResults = function() return #offers end
C_AuctionHouse.GetCommoditySearchResultInfo = function(_, index) return offers[index] end
C_AuctionHouse.GetNumItemSearchResults = function() return #offers end
C_AuctionHouse.GetItemSearchResultInfo = function(_, index) return offers[index] end
local full = true
C_AuctionHouse.HasFullCommoditySearchResults = function() return full end
C_AuctionHouse.HasFullItemSearchResults = function() return full end
C_AuctionHouse.GetQuoteDurationRemaining = function() return quoteLeft end
C_Item.GetItemInfo = function() return nil, nil, nil, nil, nil, nil, nil, 20, nil, nil, 13 end
local function Last(name, a, b)
    local call = calls[#calls]
    return call and call[1] == name and (a == nil or call[2] == a) and (b == nil or call[3] == b)
end
local function Linen()
    offers = { { unitPrice = 10, quantity = 15, numOwnerItems = 3 }, { unitPrice = 12, quantity = 100, numOwnerItems = 0 } }
end
local linen = { itemKey = { itemID = 1, itemLevel = 0, itemSuffix = 0 }, commodity = true, minPrice = 10 }
local boots = { itemKey = { itemID = 2, itemLevel = 20, itemSuffix = 0 }, minPrice = 800 }

window.mode = Mode.Buy
window:Show()
fire("AUCTION_HOUSE_SHOW")
runTimers()
local bar = mod.buyBar
local function Press() bar.buy.scripts.OnClick() end
assert(bar:IsShown() and bar.empty:IsShown() and not bar.buy:IsShown() and list.point[5] > 0, "The results lie under the bar")

-- A search puts the cursor on its first result, unless you are typing again. Other answers leave it alone.
list.rows = { { rowData = boots }, { rowData = linen } }
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") -- the answer to the price request
runTimers()
assert(not mod.pending)
local function Search()
    cursor = nil
    window:SendBrowseQueryInternal("all", "other")
    fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    runTimers()
end
Search()
assert(cursor == list.rows[1], "The cursor did not go to the results")
typing = {}
Search()
assert(cursor == nil)
typing = nil
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
runTimers()
assert(cursor == nil)

-- A result goes into the bar. The list stays and so does the cursor, on the row that now holds the result.
Linen()
window:SelectBrowseResult(linen)
list.rows = { { rowData = linen }, { rowData = boots } }
runTimers()
assert(window.mode == Mode.Buy and bar.buy.text == "Loading..." and cursor == list.rows[1], "The cursor left the results")
Press()
assert(#calls == 0, "Something was bought before its price was known")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 99)
assert(not mod.buying.offers, "Another item's auctions were used")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
assert(bar.buy.text == "Buy" and bar.total.text == "10c" and mod.buying.available == 112, "Your own auctions were counted")

-- The amount goes in steps of five, by stacks or typed, up to what is for sale, and the total follows the price steps.
bar.more.scripts.OnClick()
assert(mod.buying.amount == 5)
bar.less.scripts.OnClick()
assert(mod.buying.amount == 1)
bar.presets[3].scripts.OnClick()
assert(mod.buying.amount == 100 and bar.total.text == (120 + 88 * 12) .. "c")
bar.input.GetNumber = function() return 999 end
bar.input.scripts.OnTextChanged(bar.input, true)
assert(mod.buying.amount == 112)
bar.presets[2].scripts.OnClick()
assert(mod.buying.amount == 20 and bar.total.text == "216c")

-- With asking turned off, one press buys at the price you saw. The confirmation waits for the game, and price requests wait for the purchase.
assert(mod.db.askFirst == nil and mod:AsksFirst(), "Asking before buying is not the default")
mod.db.askFirst = false
Press()
Press()
assert(#calls == 1 and Last("StartCommoditiesPurchase", 1, 20) and bar.buy.text == "Buying...")
ready = false
fire("COMMODITY_PRICE_UPDATED", 11, 216)
assert(#calls == 1, "The confirmation was sent while the game was busy")
ready = true
assert(not mod:MayRequest())
fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
runTimers()
assert(#calls == 2 and Last("ConfirmCommoditiesPurchase", 1, 20))
fire("AUCTION_HOUSE_SHOW_ERROR", 1)
assert(mod.purchase, "An error for something else ended a confirmed purchase")
fire("COMMODITY_PURCHASE_SUCCEEDED")
assert(not mod.purchase and bar.info.text == "Bought Linen x20 for 216c" and mod.buying.available == 92 and bar.total.text == "240c")
assert(mod.db.amounts[1] == 20)

-- A higher price is never paid without a second press, and changing the amount takes the offer back.
Press()
fire("COMMODITY_PRICE_UPDATED", 13, 260)
assert(Last("StartCommoditiesPurchase") and bar.buy.text == "Confirm" and bar.total.text == "260c")
bar.more.scripts.OnClick()
assert(Last("CancelCommoditiesPurchase") and not mod.purchase and bar.buy.text == "Buy")
Press()
fire("COMMODITY_PRICE_UPDATED", 13, 999)
Press()
assert(Last("ConfirmCommoditiesPurchase", 1, 25))
fire("COMMODITY_PURCHASE_FAILED")
assert(not mod.purchase and not mod.buying.offers and bar.buy.text == "Loading...")
fire("COMMODITY_PURCHASE_SUCCEEDED") -- late, or from Blizzard's own dialog
assert(not mod.purchase)

-- An offer that ran out is not confirmed.
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
Press()
fire("COMMODITY_PRICE_UPDATED", 13, 999)
quoteLeft = 0
Press()
assert(Last("CancelCommoditiesPurchase") and not mod.purchase)
quoteLeft = 30

-- Leaving the results, or no answer, takes an unconfirmed purchase back.
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
Press()
window:SetDisplayMode(Mode.Auctions)
assert(Last("CancelCommoditiesPurchase") and not mod.purchase and not bar:IsShown())
window:SetDisplayMode(Mode.Buy)
timers = {}
Press()
for _, timer in ipairs(timers) do timer.fn() end
assert(Last("CancelCommoditiesPurchase") and not mod.purchase and bar.info.text == "No answer. Nothing was bought.")
timers = {}

-- Too little gold, or a busy game, starts nothing.
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
local count = #calls
gold = 5
Press()
gold, ready = 100000, false
Press()
ready = true
assert(#calls == count)

-- More of a long list is asked for when you want more than is loaded.
full = false
mod:ReadOffers()
mod:SetAmount(500)
assert(Last("RequestMoreCommoditySearchResults", 1))
local asked = #calls
mod:SetAmount(500)
assert(#calls == asked, "A held button asks for the same part of the list again and again")
full = true

-- Gear: the cheapest auction that is not yours and has a buyout. The steps choose another one.
window:SelectBrowseResult(boots)
runTimers()
offers = { { auctionID = 5, buyoutAmount = 900 }, { auctionID = 6, minBid = 1 }, { auctionID = 7, buyoutAmount = 700, containsOwnerItem = true },
    { auctionID = 8, buyoutAmount = 800 } }
fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 2, itemLevel = 25, itemSuffix = 0 })
assert(not mod.buying.offers, "Another version's auctions were used")
fire("ITEM_SEARCH_RESULTS_UPDATED", boots.itemKey)
assert(bar.total.text == "800c" and bar.which.text == "Auction 1 of 2" and not bar.input:IsShown())
bar.more.scripts.OnClick()
assert(bar.total.text == "900c")
bar.less.scripts.OnClick()
Press()
Press()
assert(#calls == count + 2 and Last("PlaceBid", 8, 800))
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 99)
assert(mod.purchase)
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 8)
assert(not mod.purchase and bar.which.text == "Auction 1 of 1" and bar.total.text == "900c")

-- Ask before buying: the second press buys the auction you saw, also when a cheaper one has appeared.
mod.db.askFirst = nil -- the default
count = #calls
Press()
assert(#calls == count and bar.buy.text == "Confirm")
offers = { { auctionID = 9, buyoutAmount = 100 }, { auctionID = 5, buyoutAmount = 900 } }
fire("ITEM_SEARCH_RESULTS_UPDATED", boots.itemKey)
Press()
assert(Last("PlaceBid", 5, 900))
fire("AUCTION_HOUSE_SHOW_ERROR", 1)
assert(not mod.purchase and bar.info.text == "The purchase failed.")
Linen()
window:SelectBrowseResult(linen)
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1)
assert(mod.buying.amount == 20, "The last amount was forgotten")
Press()
fire("COMMODITY_PRICE_UPDATED", 11, 216)
assert(Last("StartCommoditiesPurchase") and bar.buy.text == "Confirm")

-- With a controller every step works from the list. Each press says whether the game gets it too.
local function Pad(button, release)
    bar.scripts.OnGamePadButtonDown(bar, button)
    local used = not bar.propagateKeyboard
    if release ~= false then bar.scripts.OnGamePadButtonUp(bar, button) end
    return used
end
cursor, count = nil, #calls
assert(bar.hints.text:find("Confirm") and Pad("PAD2") and Last("CancelCommoditiesPurchase") and not mod.purchase, "B did not take the purchase back")
assert(not Pad("PAD2") and not Pad("PAD1") and not Pad("PADLTRIGGER"), "The cursor's own buttons were taken")
assert(Pad("PADRSHOULDER") and mod.buying.amount == 21 and Pad("PADLSHOULDER") and mod.buying.amount == 20)
Pad("PADRSHOULDER", false)
bar.scripts.OnUpdate(bar)
assert(mod.buying.amount == 21, "It repeated at once")
now = 1
bar.scripts.OnUpdate(bar)
bar.scripts.OnUpdate(bar)
assert(mod.buying.amount == 25, "Holding does not go in fives")
bar.scripts.OnGamePadButtonUp(bar, "PADRSHOULDER")
now = 2
bar.scripts.OnUpdate(bar)
assert(mod.buying.amount == 25 and bar.propagateKeyboard, "It went on after the button was released")
assert(Pad("PAD3") and Last("StartCommoditiesPurchase", 1, 25))
fire("COMMODITY_PRICE_UPDATED", 12, 276)
assert(Pad("PAD3") and Last("ConfirmCommoditiesPurchase", 1, 25))
assert(not Pad("PAD2") and mod.purchase, "B took back a purchase that was already paid")
fire("COMMODITY_PURCHASE_SUCCEEDED")
assert(not mod.purchase and cursor == nil, "The cursor moved while buying")

-- The D-pad steps through the results, also past the rows that are on screen, because the game's cursor cannot.
local all, other, nearest = {}, CreateFrame("Button", nil, window), nil
for index = 1, 6 do all[index] = { itemKey = { itemID = 100 + index } } end
list.browseResults = all
local function ShowFrom(first)
    list.rows = {}
    for index = first, first + 2 do
        local row = CreateFrame("Button", nil, list)
        row.rowData = all[index]
        list.rows[#list.rows + 1] = row
    end
end
function list.ItemList:ScrollToEntryIndex(index) ShowFrom(math.max(1, math.min(index - 1, 4))) end
SmartNavigation.GetButtonInfoInDirection = function() return nearest end
ShowFrom(1)
cursor = list.rows[1]
for index = 2, 6 do assert(Pad("PADDDOWN") and cursor.rowData == all[index], "The cursor cannot move through the results") end
assert(Pad("PADDDOWN") and cursor.rowData == all[6], "It left the list at the end")
assert(Pad("PADDUP") and cursor.rowData == all[5])
-- Held, it repeats and stops on release. At the top the game takes over.
Pad("PADDUP", false)
now = 3
bar.scripts.OnUpdate(bar)
assert(cursor.rowData == all[3])
bar.scripts.OnGamePadButtonUp(bar, "PADDUP")
now = 4
bar.scripts.OnUpdate(bar)
assert(cursor.rowData == all[3])
Pad("PADDUP"); Pad("PADDUP")
assert(cursor.rowData == all[1] and not Pad("PADDUP"), "The column headers cannot be reached")
-- A button inside a row counts as that row.
cursor = CreateFrame("Button", nil, list.rows[1])
assert(Pad("PADDDOWN") and cursor.rowData == all[2])
-- From elsewhere it goes to a row only when that is where the press leads.
cursor, nearest = other, { button = other }
assert(not Pad("PADDRIGHT") and cursor == other)
nearest = { button = list.rows[2], scrollFrame = list.ItemList.ScrollBox }
assert(Pad("PADDRIGHT") and cursor == list.rows[2], "The results cannot be reached from the side")
cursor = nil
assert(Pad("PADDDOWN") and cursor == list.rows[1], "A lost cursor does not come back")
list.browseResults = {}
assert(not Pad("PADDDOWN"))
cursor = nil

-- Typing, another window, combat and the mouse interface leave the buttons to the game.
count = #calls
typing = {}
assert(not Pad("PAD3"))
typing, activeFrame = nil, {}
assert(not Pad("PAD3"))
activeFrame, padUI = nil, false
assert(not Pad("PAD3"))
padUI, combat = true, true
assert(not Pad("PAD3"))
combat = false
assert(#calls == count and not mod.purchase, "Something was bought by a button meant for something else")

-- Y goes to the search box, and the right stick button to Blizzard's page.
local box, searched = window.SearchBar.SearchBox, 0
function window.SearchBar:StartSearch() searched = searched + 1 end
box:SetText("")
assert(Pad("PAD4") and cursor == box and box:HasFocus())
-- Y again searches once there is text, while typing or with just the cursor there. From elsewhere it only goes there.
typing = box
assert(not Pad("PAD3") and not Pad("PAD4") and searched == 0 and box:HasFocus(), "It searched for nothing")
box:SetText("linen")
assert(Pad("PAD4") and searched == 1 and not box:HasFocus())
typing = nil
assert(Pad("PAD4") and searched == 2)
cursor = list.rows[1]
assert(Pad("PAD4") and searched == 2 and cursor == box and box:HasFocus())
box:ClearFocus()
assert(Pad("PADRSTICK") and window.mode == Mode.CommoditiesBuy)
window:SetDisplayMode(Mode.Buy)
Pad("PAD3")
fire("COMMODITY_PRICE_UPDATED", 11, 276)

-- Closing takes it back. Details opens Blizzard's own page.
window:Hide()
assert(Last("CancelCommoditiesPurchase") and not mod.purchase and not mod.buying and list.point[5] == 0)
window:Show()
window:SetDisplayMode(Mode.Buy)
window:SelectBrowseResult(linen)
bar.details.scripts.OnClick()
assert(window.mode == Mode.CommoditiesBuy and not bar:IsShown())
window:Hide()

for _, name in ipairs(names) do _G[name] = saved[name] end
