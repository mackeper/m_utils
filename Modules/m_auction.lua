local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_auction",
    description = "Buys from a bar below the auction house results, and lists what you can sell with its prices.",
    defaultEnabled = true,
})

mod.configHelp = "To buy, choose a search result, set the amount in the bar below and press Buy. Details opens Blizzard's own page, "
    .. "with every auction and bidding. With a controller the cursor stays in the results, "
    .. "and the bar shows the button for each action.\n\n"
    .. "To sell, choose an item from the list, on any tab. It goes into Blizzard's sell form with all you have of it "
    .. "(gear one at a time) at the current minimum buyout, and Create Auction posts it. Items that sell for the most above "
    .. "their vendor price come first. An orange vendor price means that a "
    .. "vendor pays more than the auction house would after its 5% cut."

local WIDTH, ROW_HEIGHT = 330, 52
local MAX_KEYS = 100     -- the most items one price request may ask for
local PRICE_WAIT = 10    -- seconds before an unanswered price request is given up
local CUT = 0.05
local UNKNOWN = "unknown"
local BROWSE_EVENTS = { "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE" }

local function Money(copper) return C_CurrencyInfo.GetCoinTextureString(copper) end

local function KeyText(key)
    return table.concat({ key.itemID, key.itemLevel or 0, key.itemSuffix or 0, key.battlePetSpeciesID or 0 }, ":")
end

mod.KeyText = KeyText

local function Selling(window)
    return window and window:IsShown() and window:IsListingAuctions()
end

-- Items -------------------------------------------------------------------------------------------------------------

-- One entry per item. Stacks of the same commodity are sold together, so they share an entry.
function mod:FindItems()
    local items, byKey = {}, {}
    self.incomplete = false
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
            if C_Item.DoesItemExist(location) and C_AuctionHouse.IsSellItemValid(location, false) then
                local status = C_AuctionHouse.GetItemCommodityStatus(location)
                local itemKey = status ~= Enum.ItemCommodityStatus.Unknown and C_AuctionHouse.GetItemKeyFromItem(location)
                if itemKey then
                    local commodity = status == Enum.ItemCommodityStatus.Commodity
                    local key = commodity and tostring(itemKey.itemID) or KeyText(itemKey)
                    local item = byKey[key]
                    if not item then
                        item = { key = key, itemKey = itemKey, id = itemKey.itemID, commodity = commodity, count = 0,
                            location = location, bag = bag, slot = slot,
                            name = C_Item.GetItemName(location) or "", quality = C_Item.GetItemQuality(location) or 1,
                            icon = C_Item.GetItemIcon(location),
                            vendor = select(11, C_Item.GetItemInfo(C_Item.GetItemLink(location))) }
                        if not item.vendor then self.incomplete = true end
                        byKey[key] = item
                        items[#items + 1] = item
                    end
                    item.count = item.count + C_Item.GetStackCount(location)
                else
                    self.incomplete = true -- listed once GET_ITEM_INFO_RECEIVED arrives
                    C_Item.RequestLoadItemData(location)
                end
            end
        end
    end
    return items
end

-- The items that sell for the most above their vendor price come first, and those without a price last. While a price is
-- asked for again the item keeps its place.
function mod:SortItems()
    local gains = self.gains
    for _, item in ipairs(self.items) do
        local price = self.prices[item.key]
        if type(price) == "number" then
            gains[item.key] = price - (item.vendor or 0)
        elseif price ~= nil then
            gains[item.key] = nil
        end
    end
    table.sort(self.items, function(a, b)
        local gainA, gainB = gains[a.key], gains[b.key]
        if gainA ~= gainB then
            if gainA and gainB then return gainA > gainB end
            return gainA ~= nil
        end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    for index, item in ipairs(self.items) do
        if item.key == self.chosen then self.chosenIndex = index end
    end
end

-- Prices ------------------------------------------------------------------------------------------------------------
-- self.prices[key] is the minimum buyout for one, false when nobody sells the item, UNKNOWN when that could not be
-- settled, and nil while it is still being asked for.

-- The answer to a price request looks like the answer to a search, so Blizzard's results list must not hear it.
function mod:MuteBrowseList(muted)
    local list = self.window.BrowseResultsFrame
    for _, event in ipairs(BROWSE_EVENTS) do
        if muted then list:UnregisterEvent(event) else list:RegisterEvent(event) end
    end
end

-- A price request replaces the search the game remembers. On the buying pages it waits for a running search, and leaves
-- a long one that loads as you scroll alone.
function mod:MayRequest()
    if self.searching or self.purchase then return false end
    local window = self.window
    if Selling(window) or window:GetDisplayMode() == AuctionHouseFrameDisplayMode.Auctions then return true end
    return #(window.BrowseResultsFrame.browseResults or {}) == 0 or C_AuctionHouse.HasFullBrowseResults()
end

-- Your own search was sent. The mark is dropped after a while in case no answer comes.
function mod:OnSearch()
    local mark = {}
    self.searching = mark
    C_Timer.After(PRICE_WAIT, function()
        if self.searching ~= mark then return end
        self.searching = nil
        self:RequestPrices()
    end)
end

-- Sends your last search again when its results were lost to a price request.
function mod:RepeatSearch()
    local window = self.window
    if not self.repeatSearch or self.pending or not window:IsShown()
        or window:GetDisplayMode() ~= AuctionHouseFrameDisplayMode.Buy then return end
    self.repeatSearch = nil
    local search = window.activeSearches[window:GetBrowseSearchContext()]
    if not search then return end
    if search[2] then
        window:SendBrowseQueryInternal((unpack or table.unpack)(search))
    else
        window:QueryAll(search[1]) -- favorites
    end
end

function mod:RequestPrices()
    if self.pending or not self.picker or not self.picker:IsShown() or not self:MayRequest() then return end
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then return end -- asked again when the game is ready
    local asked, keys = {}, {}
    for _, item in ipairs(self.items) do
        if self.prices[item.key] == nil and #keys < MAX_KEYS then
            asked[#asked + 1], keys[#keys + 1] = item, item.itemKey
        end
    end
    if #keys == 0 then return end
    -- A long search loads as you scroll, and the game forgets the rest of it now. RepeatSearch brings it back.
    if #(self.window.BrowseResultsFrame.browseResults or {}) > 0 and not C_AuctionHouse.HasFullBrowseResults() then
        self.repeatSearch = true
    end
    self.pending = asked
    self:MuteBrowseList(true)
    C_AuctionHouse.SearchForItemKeys(keys, { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } })
    C_Timer.After(PRICE_WAIT, function()
        if self.pending == asked then self:FinishRequest(true) end
    end)
end

-- lost: the answer was to your own search, which Blizzard's list has now missed.
function mod:FinishRequest(failed, lost)
    local asked = self.pending
    self.pending = nil
    if self.searching and (failed or lost) then self.repeatSearch = true end
    -- Not right away: Blizzard's list would still hear the event that is being handled now.
    C_Timer.After(0, function()
        if self.pending then return end
        self:MuteBrowseList(false)
        self:RepeatSearch()
    end)
    if failed then
        for _, item in ipairs(asked) do self.prices[item.key] = UNKNOWN end
    end
    self:SortItems()
    self:Draw()
    self:ChooseWaiting()
    self:RequestPrices()
end

function mod:OnBrowseResults()
    if not self.pending then
        self.searching = nil
        -- Later, because Blizzard's list may not have read these results yet.
        C_Timer.After(0, function()
            self:GoToResults()
            self:RequestPrices()
        end)
        return
    end
    local wanted, exact, byID = {}, {}, {}
    for _, item in ipairs(self.pending) do wanted[item.id] = true end
    for _, result in ipairs(C_AuctionHouse.GetBrowseResults()) do
        local id = result.itemKey.itemID
        if not wanted[id] then -- the answer to your search, or to another addon's
            if self.searching then self:FinishRequest(false, true) end
            return
        end
        exact[KeyText(result.itemKey)] = result.minPrice
        byID[id] = math.min(byID[id] or math.huge, result.minPrice)
    end
    local complete = C_AuctionHouse.HasFullBrowseResults()
    for _, item in ipairs(self.pending) do
        local price = exact[item.key]
        if item.commodity then price = byID[item.id] end
        if not price or price <= 0 then
            -- Other versions of the same gear are for sale, or only part of the answer arrived.
            price = (byID[item.id] or not complete) and UNKNOWN or false
        end
        self.prices[item.key] = price
    end
    self:FinishRequest()
end

-- Blizzard's form looks up the chosen commodity too, and that price is the newest.
function mod:OnCommodityResults(id)
    if not self.items then return end
    local first = C_AuctionHouse.GetCommoditySearchResultInfo(id, 1)
    for _, item in ipairs(self.items) do
        if item.commodity and item.id == id and self.prices[item.key] ~= nil then
            self.prices[item.key] = first and first.unitPrice or false
            local input = self.window.CommoditiesSellFrame.PriceInput
            -- A price you typed yourself stays.
            if first and self.chosen == item.key and self.filled and input:GetAmount() == self.filled then
                self.filled = first.unitPrice
                input:SetAmount(first.unitPrice)
            end
        end
    end
    self:Draw()
end

-- Cursor ------------------------------------------------------------------------------------------------------------

-- The cursor knows just the buttons that existed when the window opened, so it has to look again for new ones.
-- Blizzard allows these calls outside combat only.
function mod:FindButtons()
    if not SmartNavigation or InCombatLockdown() then return false end
    if not self:UsesPad() then return false end
    SmartNavigation:RefreshButtonGroups(self.window)
    return true
end

function mod:MoveCursor(button)
    if button and self:FindButtons() then SmartNavigation:SetTargetButtonForFrame(self.window, button) end
end

function mod:GoToRow(index)
    index = math.min(index, #self.items)
    if index < 1 then return end
    local scroll = self.picker.scroll
    local top, height = (index - 1) * ROW_HEIGHT, scroll:GetHeight()
    local offset = scroll:GetVerticalScroll()
    if top < offset then
        scroll:SetVerticalScroll(top)
    elseif top + ROW_HEIGHT > offset + height then
        scroll:SetVerticalScroll(top + ROW_HEIGHT - height)
    end
    self:MoveCursor(self.picker.rows[index])
end

-- Selling -----------------------------------------------------------------------------------------------------------

-- Changing tabs closes Blizzard's purchase and cancel dialogs, so an open one is answered first.
local function DialogOpen(window)
    if window.BuyDialog:IsShown() then return true end
    for _, popup in ipairs(AuctionHouseFramePopups) do
        if StaticPopup_Visible(popup) then return true end
    end
    return false
end

-- Puts the item in Blizzard's form. Posting is left to its Create Auction button.
function mod:Choose(index)
    local item, window = self.items[index], self.window
    if not item then return end
    if not Selling(window) then
        if DialogOpen(window) then return end
        -- The Sell tab asks for the prices again, so the one that goes into the form is never old.
        self.waiting = item.key
        window:SetDisplayMode(AuctionHouseFrameDisplayMode.ItemSell)
        return
    end
    local price = self.prices[item.key]
    if price == nil then
        self.waiting = item.key
        return self:Draw()
    end
    if not C_Item.DoesItemExist(item.location) or C_Item.GetItemID(item.location) ~= item.id then return self:Refresh() end
    window:SetPostItem(item.location)
    local form = item.commodity and window.CommoditiesSellFrame or window.ItemSellFrame
    if not form:GetItem() then return end -- refused, for example while several items are still being posted
    if item.commodity then form:SetToMaxQuantity() end
    -- Blizzard starts at 1.5 times the vendor price, which can be far too cheap. It stays only when nobody sells the
    -- item. When the price is unknown the field is emptied, so nothing can be posted until you fill it in.
    self.chosen, self.chosenIndex, self.filled = item.key, index, nil
    if price then
        self.filled = price == UNKNOWN and 0 or price
        form.PriceInput:SetAmount(self.filled)
        form:UpdatePostState()
    end
    self:Draw()
    self:MoveCursor(form.PostButton)
end

-- Goes on with the item that was chosen before its price was known.
function mod:ChooseWaiting()
    if not self.waiting or not Selling(self.window) then return end
    for index, item in ipairs(self.items) do
        if item.key == self.waiting then
            if self.prices[item.key] ~= nil then self:Choose(index) end
            return
        end
    end
    self.waiting = nil
end

function mod:OnPosted()
    if not self.chosen then return end
    -- The item needs a moment to leave the bags.
    C_Timer.After(0.3, function()
        if not self.chosen or not Selling(self.window) then return end
        self.chosen, self.filled = nil, nil
        self:Refresh()
        self:GoToRow(self.chosenIndex)
    end)
end

-- Window ------------------------------------------------------------------------------------------------------------

function mod:CreateRow(index)
    local row = CreateFrame("Button", nil, self.picker.content)
    row:SetSize(WIDTH - 46, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints()
    row.selected:SetColorTexture(1, 0.82, 0, 0.2)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("LEFT", 6, 0)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 46, -5)
    row.name:SetPoint("RIGHT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    for i, field in ipairs({ "min", "vendor" }) do
        local y = -7 - i * 14
        local label = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        label:SetPoint("TOPLEFT", 46, y)
        label:SetText(i == 1 and "Min buyout, each" or "Vendor, each")
        row[field] = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row[field]:SetPoint("TOPRIGHT", -6, y)
    end
    row:SetScript("OnClick", function() self:Choose(index) end)
    row:SetScript("OnEnter", function()
        local item = self.items[index]
        if not item then return end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(item.bag, item.slot)
        if row.vendorBetter then GameTooltip:AddLine("A vendor pays more than the auction house after its 5% cut.", 1, 0.6, 0.3, true) end
        if self.prices[item.key] == UNKNOWN then
            GameTooltip:AddLine("No sure price. Pick one from the auctions beside the form, or type it.", 1, 0.82, 0, true)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.picker.rows[index] = row
    return row
end

function mod:CreatePicker()
    local window = AuctionHouseFrame
    self.window = window
    -- A child of Blizzard's window, so the controller cursor moves between the two by itself.
    local picker = CreateFrame("Frame", "m_utilsAuctionSell", window, "DefaultPanelTemplate")
    picker:SetSize(WIDTH, 538)
    picker:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
    picker:SetFrameStrata("HIGH") -- above open bags
    picker:EnableMouse(true)
    if picker.SetTitle then picker:SetTitle("Items to sell") end
    picker.scroll = CreateFrame("ScrollFrame", nil, picker, "UIPanelScrollFrameTemplate")
    picker.scroll:SetPoint("TOPLEFT", 12, -28)
    picker.scroll:SetSize(WIDTH - 46, 500)
    picker.content = CreateFrame("Frame", nil, picker.scroll)
    picker.content:SetSize(WIDTH - 46, 1)
    picker.scroll:SetScrollChild(picker.content)
    -- The list scrolls with the cursor, so the cursor should not stop at the scroll bar.
    if picker.scroll.ScrollBar and SmartNavigation_MarkFrameIgnored and not InCombatLockdown() then
        SmartNavigation_MarkFrameIgnored(picker.scroll.ScrollBar)
    end
    picker.empty = picker:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    picker.empty:SetPoint("TOP", 0, -60)
    picker.empty:SetText("Nothing in your bags to sell")
    picker.rows = {}
    picker:Hide()
    self.picker = self:TrackFrame(picker)
    self.gains = {} -- by item key: the last known minimum buyout minus the vendor price
    hooksecurefunc(window, "SetDisplayMode", function() self:UpdateShown() end)
    hooksecurefunc(window, "SetPostItem", function() self.waiting = nil end)
    hooksecurefunc(window, "SendBrowseQueryInternal", function()
        self.toResults = true
        self:OnSearch()
    end)
    hooksecurefunc(window, "QueryAll", function(_, context)
        if context == AuctionHouseSearchContext.AllFavorites then self:OnSearch() end
    end)
    -- Blizzard looks up your favorites as the window opens, before these hooks exist.
    local list = window.BrowseResultsFrame
    if list.searchStarted and #(list.browseResults or {}) == 0 then self:OnSearch() end
    window:HookScript("OnHide", function() self:Close() end)
    self:CreateBuyBar()
end

function mod:Draw()
    local picker = self.picker
    local loading = self.pending or self.searching or self:MayRequest()
    for index, item in ipairs(self.items) do
        local row = picker.rows[index] or self:CreateRow(index)
        local price = self.prices[item.key]
        local color = ITEM_QUALITY_COLORS[item.quality]
        row.icon:SetTexture(item.icon)
        row.name:SetText(item.count > 1 and item.name .. " x" .. item.count or item.name)
        row.name:SetTextColor(color.r, color.g, color.b)
        row.min:SetText(price == nil and (loading and "Loading..." or "Not loaded") or price == false and "No auctions" or price == UNKNOWN and "Not sure" or Money(price))
        row.vendorBetter = type(price) == "number" and (item.vendor or 0) > price * (1 - CUT)
        row.vendor:SetText((item.vendor or 0) > 0 and Money(item.vendor) or "-")
        if row.vendorBetter then row.vendor:SetTextColor(1, 0.6, 0.3) else row.vendor:SetTextColor(1, 1, 1) end
        if item.key == (self.waiting or self.chosen) then row.selected:Show() else row.selected:Hide() end
        row:Show()
    end
    for index = #self.items + 1, #picker.rows do picker.rows[index]:Hide() end
    picker.content:SetHeight(math.max(1, #self.items * ROW_HEIGHT))
    if #self.items == 0 then picker.empty:Show() else picker.empty:Hide() end
end

function mod:Refresh()
    if not self.picker or not self.picker:IsShown() then return end
    self.items = self:FindItems()
    self:SortItems()
    self:Draw()
    if #self.items ~= self.knownRows then
        self.knownRows = #self.items
        self:FindButtons()
    end
    self:RequestPrices()
end

function mod:UpdateShown()
    if not self.enabled or not self.picker or not self.window:IsShown() then return end
    self:UpdateBuyBar()
    local selling = Selling(self.window)
    local opened, entered = not self.picker:IsShown(), selling and not self.selling
    self.selling = selling
    if not selling then self.chosen, self.filled, self.waiting = nil, nil, nil end
    if opened or entered then
        self.prices, self.chosen, self.filled = {}, nil, nil
        self.picker:Show()
        self:Refresh()
    end
    if entered and not self.waiting then
        -- Later, because an item can be on its way into the form (a right-click in the bags).
        C_Timer.After(0, function()
            local window = self.window
            if Selling(window) and not self.waiting and not window.ItemSellFrame:GetItem()
                and not window.CommoditiesSellFrame:GetItem() then
                self:GoToRow(1)
            end
        end)
    elseif not selling then
        self:Draw()
        self:RepeatSearch()
        self:RequestPrices()
    end
end

function mod:Close()
    if not self.picker then return end
    self.picker:Hide()
    self:CloseBuyBar()
    self.pending, self.chosen, self.filled, self.repeatSearch = nil, nil, nil, nil
    self.waiting, self.searching, self.selling, self.knownRows, self.toResults = nil, nil, nil, nil, nil
    self:MuteBrowseList(false)
end

function mod:OnEnable()
    self.db.padLog = nil -- left by the removed /ahpad check
    local function Open()
        -- Blizzard loads its window on demand, and may do so after this event.
        C_Timer.After(0, function()
            if not self.enabled or not AuctionHouseFrame then return end
            if not self.picker then self:CreatePicker() end
            self:UpdateShown()
        end)
    end
    self:RegisterEvent("AUCTION_HOUSE_SHOW", Open)
    self:RegisterEvent("BAG_UPDATE_DELAYED", self.Refresh)
    self:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
        if self.incomplete then self:Refresh() end
    end)
    self:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", self.RequestPrices)
    self:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", self.OnBrowseResults)
    self:RegisterEvent("AUCTION_HOUSE_BROWSE_FAILURE", function() if self.pending then self:FinishRequest(true) end end)
    self:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, _, id)
        if self.picker and self.picker:IsShown() then self:OnCommodityResults(id) end
    end)
    self:RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED", self.OnPosted)
    self:RegisterBuyEvents()
    if AuctionHouseFrame and AuctionHouseFrame:IsShown() then Open() end
end

function mod:OnDisable()
    self:Close()
end
