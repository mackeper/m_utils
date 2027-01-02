local addon = _G.m_utils
local mod = addon and addon:GetModule("m_auction")
if not mod then return end

-- The buy bar below Blizzard's search results. Choosing a result loads its auctions and stays on the list.
local BAR_HEIGHT, HINT_HEIGHT = 84, 18
local BUY_WAIT = 15 -- seconds before an unanswered purchase is given up
local LOOK_EVERY = 0.5

local function Money(copper) return C_CurrencyInfo.GetCoinTextureString(copper) end

-- On unless you turned it off.
function mod:AsksFirst() return self.db.askFirst ~= false end

-- Auctions ----------------------------------------------------------------------------------------------------------

-- Reads what the game has loaded for the chosen item. Your own auctions cannot be bought.
function mod:ReadOffers()
    local buying = self.buying
    local offers, available = {}, 0
    if buying.commodity then
        for index = 1, C_AuctionHouse.GetNumCommoditySearchResults(buying.id) do
            local result = C_AuctionHouse.GetCommoditySearchResultInfo(buying.id, index)
            local count = result and result.quantity - (result.numOwnerItems or 0) or 0
            if count > 0 then
                offers[#offers + 1] = { price = result.unitPrice, count = count }
                available = available + count
            end
        end
        buying.full = C_AuctionHouse.HasFullCommoditySearchResults(buying.id)
    else
        for index = 1, C_AuctionHouse.GetNumItemSearchResults(buying.itemKey) do
            local result = C_AuctionHouse.GetItemSearchResultInfo(buying.itemKey, index)
            if result and (result.buyoutAmount or 0) > 0 and not result.containsOwnerItem and not result.containsAccountItem then
                offers[#offers + 1] = { price = result.buyoutAmount, count = 1, auctionID = result.auctionID, link = result.itemLink }
            end
        end
        table.sort(offers, function(a, b)
            if a.price ~= b.price then return a.price < b.price end
            return a.auctionID < b.auctionID
        end)
        available = #offers
        buying.full = C_AuctionHouse.HasFullItemSearchResults(buying.itemKey)
        -- The rest can hold a cheaper one when you sorted Blizzard's own page differently.
        if not buying.full then C_AuctionHouse.RequestMoreItemSearchResults(buying.itemKey) end
    end
    buying.offers, buying.available = offers, available
    self:SetAmount(buying.amount)
end

function mod:CostOf(amount)
    local total = 0
    for _, offer in ipairs(self.buying.offers) do
        local count = math.min(amount, offer.count)
        total, amount = total + count * offer.price, amount - count
        if amount == 0 then break end
    end
    return total
end

-- For gear the amount is which of the auctions is chosen, the cheapest first.
function mod:SetAmount(amount)
    local buying = self.buying
    if not buying then return end
    if self.purchase and self.purchase.phase == "asking" and amount ~= buying.amount then self:DropPurchase() end
    if buying.offers then
        -- Once for each part of the list, because a held button gets here many times.
        if buying.commodity and amount > buying.available and not buying.full and buying.askedAt ~= buying.available then
            buying.askedAt = buying.available
            C_AuctionHouse.RequestMoreCommoditySearchResults(buying.id)
        end
        amount = math.min(amount, buying.available)
    end
    buying.amount = math.max(1, amount)
    self:DrawBuyBar()
end

function mod:StepAmount(step)
    local buying = self.buying
    if not buying or not buying.offers then return end
    local amount = buying.amount
    if not buying.commodity then return self:SetAmount(amount + step) end
    self:SetAmount(step > 0 and (math.floor(amount / 5) + 1) * 5 or (math.ceil(amount / 5) - 1) * 5)
end

-- Blizzard has just opened its page for this result and asked for the auctions. Only the page is not wanted.
function mod:SelectToBuy(result)
    local window = self.window
    if not self.enabled or not self.buyBar or self.openDetails then return end
    local mode = window:GetDisplayMode()
    if mode ~= AuctionHouseFrameDisplayMode.CommoditiesBuy and mode ~= AuctionHouseFrameDisplayMode.ItemBuy then return end
    local info = C_AuctionHouse.GetItemKeyInfo(result.itemKey)
    if not info then return end
    window:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
    if self.purchase then return end -- already being paid for
    local id = result.itemKey.itemID
    self.buyNote = nil
    self.buying = { result = result, itemKey = result.itemKey, key = self.KeyText(result.itemKey), id = id,
        commodity = info.isCommodity, name = info.itemName, quality = info.quality, icon = info.iconFileID,
        stack = math.max(1, select(8, C_Item.GetItemInfo(id)) or 1),
        amount = info.isCommodity and self.db.amounts and self.db.amounts[id] or 1 }
    self:DrawBuyBar()
    -- Later, because the press that chose the row is still being handled.
    C_Timer.After(0, function()
        -- The list was hidden for a moment, which can take the cursor off its row.
        if self.buyBar:IsShown() and self.buying then self:MoveCursor(self:FindResultRow(self.buying.key)) end
    end)
end

-- Blizzard's own page for the chosen item.
function mod:OpenDetails()
    if not self.buying or self.purchase then return end
    self.openDetails = true
    self.window:SelectBrowseResult(self.buying.result)
    self.openDetails = nil
end

function mod:ReloadOffers()
    local buying = self.buying
    if not buying then return end
    buying.offers, buying.askedAt = nil, nil
    self.window:RefreshSearchResults(
        buying.commodity and AuctionHouseSearchContext.BuyCommodities or AuctionHouseSearchContext.BuyItems, buying.itemKey)
end

-- Purchase ----------------------------------------------------------------------------------------------------------
-- self.purchase.phase: "quote" while the game works out the final price, "asking" when you have to press again, "ready"
-- while waiting to send the confirmation, and "sent" once it can no longer be taken back.

function mod:DropPurchase(note)
    local purchase = self.purchase
    self.purchase, self.buyNote = nil, note
    if purchase and purchase.commodity and purchase.phase ~= "sent" then C_AuctionHouse.CancelCommoditiesPurchase() end
end

function mod:FailPurchase(note)
    self:DropPurchase(note)
    self:ReloadOffers()
    self:DrawBuyBar()
end

function mod:SendConfirmation()
    local purchase = self.purchase
    if not purchase or purchase.phase ~= "ready" then return end
    if C_AuctionHouse.IsThrottledMessageSystemReady() then
        purchase.phase = "sent"
        C_AuctionHouse.ConfirmCommoditiesPurchase(purchase.id, purchase.amount)
    else
        C_Timer.After(LOOK_EVERY, function()
            if self.purchase == purchase then self:SendConfirmation() end
        end)
    end
end

-- Runs from your press only: the game refuses to start a purchase in any other way.
function mod:Buy()
    local buying, purchase = self.buying, self.purchase
    if not buying or not buying.offers or buying.available == 0 then return end
    if purchase and purchase.phase ~= "asking" then return end
    local total = purchase and purchase.total or buying.commodity and self:CostOf(buying.amount) or buying.offers[buying.amount].price
    if total > GetMoney() then
        self:DropPurchase("You do not have enough gold.")
        return self:DrawBuyBar()
    end
    if purchase and purchase.commodity then
        if C_AuctionHouse.GetQuoteDurationRemaining() <= 0 then return self:FailPurchase("The price expired. Buy again.") end
        purchase.phase = "ready"
        self:SendConfirmation()
    elseif not C_AuctionHouse.IsThrottledMessageSystemReady() then
        return -- the button says so
    elseif buying.commodity then
        purchase = { commodity = true, phase = "quote", id = buying.id, amount = buying.amount, total = total, name = buying.name }
        self.purchase = purchase
        C_AuctionHouse.StartCommoditiesPurchase(purchase.id, purchase.amount)
    elseif self:AsksFirst() and not purchase then
        -- The auction is kept here too, because the list can be read again before the second press.
        self.purchase = { phase = "asking", auctionID = buying.offers[buying.amount].auctionID, total = total, name = buying.name, amount = 1 }
        self.buyNote = "Press again to buy."
        return self:DrawBuyBar()
    else
        purchase = purchase or { auctionID = buying.offers[buying.amount].auctionID, total = total, name = buying.name, amount = 1 }
        purchase.phase = "sent"
        self.purchase = purchase
        C_AuctionHouse.PlaceBid(purchase.auctionID, total)
    end
    self.buyNote = nil
    self:DrawBuyBar()
    C_Timer.After(BUY_WAIT, function()
        if self.purchase ~= purchase or purchase.phase == "asking" then return end
        self:FailPurchase(purchase.phase == "sent" and "No answer. Check your mail before you buy again." or "No answer. Nothing was bought.")
    end)
end

-- The final price. It is paid without asking only when you turned asking off and it is not higher than the one on the bar.
function mod:OnQuote(total)
    local purchase = self.purchase
    if not purchase or purchase.phase ~= "quote" then return end
    local raised = total > purchase.total
    purchase.total = total
    if raised or self:AsksFirst() then
        purchase.phase = "asking"
        self.buyNote = raised and "The price went up. Press again to buy." or "Press again to buy."
    else
        purchase.phase = "ready"
        self:SendConfirmation()
    end
    self:DrawBuyBar()
end

function mod:OnBought()
    local purchase, buying = self.purchase, self.buying
    self.purchase = nil
    self.buyNote = ("Bought %s for %s"):format(purchase.amount > 1 and purchase.name .. " x" .. purchase.amount or purchase.name, Money(purchase.total))
    if purchase.commodity then
        self.db.amounts = self.db.amounts or {}
        self.db.amounts[purchase.id] = purchase.amount
    end
    if buying.offers then
        local left = purchase.amount
        for index = #buying.offers, 1, -1 do
            if buying.offers[index].auctionID and buying.offers[index].auctionID == purchase.auctionID then
                table.remove(buying.offers, index)
                buying.available = buying.available - 1
            end
        end
        while purchase.commodity and left > 0 and buying.offers[1] do
            local offer = buying.offers[1]
            local count = math.min(left, offer.count)
            offer.count, left, buying.available = offer.count - count, left - count, buying.available - count
            if offer.count == 0 then table.remove(buying.offers, 1) end
        end
        if not purchase.commodity then buying.amount = 1 end
        if buying.available == 0 and not buying.full then self:ReloadOffers() end
    end
    self:SetAmount(buying.amount)
end

-- Bar ---------------------------------------------------------------------------------------------------------------

function mod:ShowBuyTooltip(owner)
    local buying = self.buying
    if not buying then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local offer = not buying.commodity and buying.offers and buying.offers[buying.amount]
    if offer and offer.link then
        GameTooltip:SetHyperlink(offer.link)
    else
        local key = buying.itemKey
        GameTooltip:SetItemKey(key.itemID, key.itemLevel, key.itemSuffix, C_AuctionHouse.GetItemKeyRequiredLevel(key))
    end
    GameTooltip:Show()
end

-- Blizzard's results end above the bar while it is there.
function mod:PlaceResults(above)
    local list = self.window.BrowseResultsFrame
    list:SetPoint("BOTTOMLEFT", self.window.CategoriesList, "BOTTOMRIGHT", 8, above and self.buyBar:GetHeight() + 4 or 0)
end

function mod:CreateBuyBar()
    local window = self.window
    local bar = CreateFrame("Frame", "m_utilsAuctionBuy", window, "BackdropTemplate")
    bar:SetPoint("BOTTOMLEFT", window.CategoriesList, "BOTTOMRIGHT", 4, 0)
    bar:SetPoint("RIGHT", window, "RIGHT", -6, 0)
    bar:SetHeight(BAR_HEIGHT)
    bar:SetFrameLevel(window.BrowseResultsFrame:GetFrameLevel() + 20)
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    bar:SetBackdropColor(0.07, 0.06, 0.05, 1)
    bar:SetBackdropBorderColor(0.62, 0.55, 0.36)
    bar:EnableMouse(true)

    local function Text(font, justify)
        local text = bar:CreateFontString(nil, "OVERLAY", font)
        text:SetJustifyH(justify)
        text:SetWordWrap(false)
        return text
    end
    local function Button(look, text, width, onClick)
        local button = addon:CreateButton(look, nil, bar)
        button:SetSize(width, 28)
        button:SetText(text)
        button:SetScript("OnClick", onClick)
        return button
    end
    bar.icon = bar:CreateTexture(nil, "ARTWORK")
    bar.icon:SetSize(28, 28)
    bar.icon:SetPoint("TOPLEFT", 10, -9)
    bar.name = Text("GameFontHighlight", "LEFT")
    bar.name:SetPoint("TOPLEFT", 46, -9)
    bar.name:SetPoint("RIGHT", bar, "RIGHT", -110, 0)
    bar.info = Text("GameFontDisableSmall", "LEFT")
    bar.info:SetPoint("TOPLEFT", 46, -25)
    bar.info:SetPoint("RIGHT", bar, "RIGHT", -110, 0)
    bar.empty = Text("GameFontDisable", "CENTER")
    bar.empty:SetPoint("TOP", 0, -16)

    bar.details = Button("action", "Details", 92, function() self:OpenDetails() end)
    bar.details:SetPoint("TOPRIGHT", -10, -9)
    bar.buy = Button("primary", "Buy", 92, function() self:Buy() end)
    bar.buy:SetPoint("BOTTOMRIGHT", -10, 9)
    for _, button in ipairs({ bar.details, bar.buy }) do
        button:SetScript("OnEnter", function() self:ShowBuyTooltip(button) end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    bar.less = Button("action", "-", 28, function() self:StepAmount(-1) end)
    bar.less:SetPoint("BOTTOMLEFT", 10, 9)
    bar.input = CreateFrame("EditBox", "m_utilsAuctionBuyAmount", bar, "InputBoxTemplate")
    bar.input:SetAutoFocus(false)
    bar.input:SetNumeric(true)
    bar.input:SetMaxLetters(5)
    bar.input:SetJustifyH("CENTER")
    bar.input:SetSize(44, 26)
    bar.input:SetPoint("LEFT", bar.less, "RIGHT", 9, 0)
    bar.input:SetScript("OnTextChanged", function(input, typed)
        if typed and input:GetNumber() > 0 then self:SetAmount(input:GetNumber()) end
    end)
    bar.input:SetScript("OnEnterPressed", function(input) input:ClearFocus() end)
    bar.input:SetScript("OnEscapePressed", function(input) input:ClearFocus() end)
    bar.input:SetScript("OnEditFocusLost", function() self:DrawBuyBar() end)
    bar.which = Text("GameFontHighlightSmall", "CENTER")
    bar.which:SetPoint("LEFT", bar.less, "RIGHT", 4, 0)
    bar.which:SetWidth(100)
    bar.more = Button("action", "+", 28, function() self:StepAmount(1) end)
    bar.presets = {}
    for index, preset in ipairs({ { "1", 30 }, { "Stack", 54, 1 }, { "5 stacks", 70, 5 } }) do
        local button = Button("action", preset[1], preset[2], function()
            if self.buying then self:SetAmount(preset[3] and preset[3] * self.buying.stack or 1) end
        end)
        button:SetPoint("LEFT", index == 1 and bar.more or bar.presets[index - 1], "RIGHT", index == 1 and 8 or 4, 0)
        bar.presets[index] = button
    end
    bar.total = Text("GameFontHighlight", "RIGHT")
    bar.total:SetPoint("RIGHT", bar.buy, "LEFT", -10, 0)
    bar.hints = Text("GameFontHighlightSmall", "LEFT")
    bar.hints:SetPoint("BOTTOMLEFT", 10, 42)
    bar.hints:SetPoint("BOTTOMRIGHT", -10, 42)
    self:AttachPad(bar)
    bar:Hide()
    self.buyBar = self:TrackFrame(bar)
    hooksecurefunc(window, "SelectBrowseResult", function(_, result) self:SelectToBuy(result) end)
end

local function SetShown(shown, ...)
    for _, region in ipairs({ ... }) do
        if shown then region:Show() else region:Hide() end
    end
end

function mod:DrawBuyBar()
    local bar, buying, purchase = self.buyBar, self.buying, self.purchase
    if not bar then return end
    local commodity = buying and buying.commodity
    SetShown(buying, bar.icon, bar.name, bar.info, bar.details, bar.buy, bar.less, bar.more, bar.total)
    SetShown(commodity, bar.input, (unpack or table.unpack)(bar.presets))
    SetShown(buying and not commodity, bar.which)
    SetShown(not buying, bar.empty)
    local pad = self:UsesPad()
    SetShown(pad, bar.hints)
    if pad then bar.hints:SetText(self:PadHints()) end
    if not buying then
        return bar.empty:SetText("Choose an item above to buy it here")
    end
    local color = ITEM_QUALITY_COLORS[buying.quality]
    bar.icon:SetTexture(buying.icon)
    bar.name:SetText(buying.name)
    bar.name:SetTextColor(color.r, color.g, color.b)
    bar.more:ClearAllPoints()
    bar.more:SetPoint("LEFT", commodity and bar.input or bar.which, "RIGHT", 4, 0)
    if not bar.input:HasFocus() then bar.input:SetText(tostring(buying.amount)) end

    local offers = buying.offers
    local offer = offers and not commodity and offers[buying.amount]
    local total = purchase and purchase.total
        or offers and buying.available > 0 and (commodity and self:CostOf(buying.amount) or offer.price) or nil
    bar.which:SetText(offer and ("Auction %d of %d"):format(buying.amount, buying.available) or "")
    bar.total:SetText(total and Money(total) or "")
    if total and total > GetMoney() then bar.total:SetTextColor(1, 0.3, 0.25) else bar.total:SetTextColor(1, 1, 1) end
    bar.info:SetText(self.buyNote or not offers and "Loading..." or buying.available == 0 and "Nothing to buy out"
        or commodity and ("%s each, %d%s for sale"):format(Money(math.ceil(total / (purchase and purchase.amount or buying.amount))),
            buying.available, buying.full and "" or "+")
        or "")
    if self.buyNote then bar.info:SetTextColor(1, 0.82, 0) else bar.info:SetTextColor(0.72, 0.68, 0.6) end
    bar.buy:SetText(purchase and (purchase.phase == "asking" and "Confirm" or "Buying...")
        or not offers and "Loading..." or buying.available == 0 and "Sold out"
        or not C_AuctionHouse.IsThrottledMessageSystemReady() and "Wait..." or "Buy")
end

-- The bar belongs to the search results. Leaving them takes back a purchase that is not confirmed yet.
function mod:UpdateBuyBar()
    if not self.buyBar then return end
    local shown = self.window:GetDisplayMode() == AuctionHouseFrameDisplayMode.Buy
    if shown then
        self.buyBar:SetHeight(self:UsesPad() and BAR_HEIGHT + HINT_HEIGHT or BAR_HEIGHT)
        self:PlaceResults(true)
        self.buyBar:Show()
    else
        if self.purchase and self.purchase.phase ~= "sent" then self:DropPurchase() end
        self.buyBar:Hide()
    end
    self:DrawBuyBar()
end

function mod:CloseBuyBar()
    if not self.buyBar then return end
    self:DropPurchase()
    self.buying = nil
    self.buyBar:Hide()
    self:PlaceResults(false)
end

function mod:RegisterBuyEvents()
    local function OnCommodity(_, _, id)
        if self.buying and self.buying.commodity and (not id or self.buying.id == id) then self:ReadOffers() end
    end
    self:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED", OnCommodity)
    self:RegisterEvent("COMMODITY_SEARCH_RESULTS_ADDED", OnCommodity)
    local function OnItem(_, _, key)
        if self.buying and not self.buying.commodity and self.KeyText(key) == self.buying.key then self:ReadOffers() end
    end
    self:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED", OnItem)
    self:RegisterEvent("ITEM_SEARCH_RESULTS_ADDED", OnItem)
    self:RegisterEvent("COMMODITY_PRICE_UPDATED", function(_, _, _, total) self:OnQuote(total) end)
    local function OnFailed()
        if self.purchase and self.purchase.commodity then self:FailPurchase("No longer available at that price. Nothing was bought.") end
    end
    self:RegisterEvent("COMMODITY_PRICE_UNAVAILABLE", OnFailed)
    self:RegisterEvent("COMMODITY_PURCHASE_FAILED", OnFailed)
    self:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED", function()
        if self.purchase and self.purchase.commodity and self.purchase.phase == "sent" then self:OnBought() end
    end)
    self:RegisterEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", function(_, _, auctionID)
        if self.purchase and self.purchase.auctionID == auctionID then self:OnBought() end
    end)
    -- Blizzard shows the error itself. Once a commodity is confirmed only its own events say how it ended.
    self:RegisterEvent("AUCTION_HOUSE_SHOW_ERROR", function()
        local purchase = self.purchase
        if purchase and purchase.phase ~= "asking" and not (purchase.commodity and purchase.phase == "sent") then
            self:FailPurchase("The purchase failed.")
        end
    end)
    local function OnThrottle()
        self:SendConfirmation()
        if self.buying then self:DrawBuyBar() end
    end
    self:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", OnThrottle)
    self:RegisterEvent("PLAYER_MONEY", OnThrottle)
end

function mod:BuildConfigUI(parent, offset)
    local check = CreateFrame("CheckButton", "m_utilsAuctionAsk", parent, "UICheckButtonTemplate")
    local label = _G.m_utilsAuctionAskText
    label:SetText("Ask before buying")
    check:SetChecked(self:AsksFirst())
    check:SetScript("OnClick", function(button) self.db.askFirst = button:GetChecked() == true end)
    addon:PlaceConfigCheck(parent, offset, check, label,
        "Buy needs a second press. When off, it still asks if the price went up after you saw it.")
end
