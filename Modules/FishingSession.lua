local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_professions")

local SEALED_TRUNK = 20708

local function BagTrunks()
    local trunks = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            if C_Container.GetContainerItemID(bag, slot) == SEALED_TRUNK then
                local guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
                if guid then trunks[guid] = true end
            end
        end
    end
    return trunks
end

function mod:TrackFishingTrunks()
    local session = self.fishingSession
    if not session then return end
    for guid in pairs(BagTrunks()) do
        if not session.seenTrunks[guid] then
            session.seenTrunks[guid] = true
            if session.pendingTrunks > 0 then
                session.trunks[guid] = { replaced = false }
                session.pendingTrunks = session.pendingTrunks - 1
            end
        end
    end
end

local function HideItemTooltip(row)
    if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function FishingSkill()
    if not GetProfessions or not GetProfessionInfo then return end
    for _, index in pairs({ GetProfessions() }) do
        local _, _, rank, maximum, _, _, skillLine = GetProfessionInfo(index)
        if skillLine == 356 then return rank, maximum end
    end
end

function mod:RefreshFishingSkill()
    local session = self.fishingSession
    if not session then return end
    local rank, maximum = FishingSkill()
    if rank and maximum then
        session.startSkill = session.startSkill or rank
        self.sessionSkill:SetText(string.format("Skill: %d/%d (+%d)",
            rank, maximum, math.max(0, rank - session.startSkill)))
    else
        self.sessionSkill:SetText("Skill: unavailable")
    end
end

function mod:CreateFishingSessionFrame()
    local frame = self:TrackFrame(CreateFrame("Frame", "m_utilsFishingSessionFrame", UIParent, "BackdropTemplate"))
    frame:SetSize(500, 346)
    frame:SetScale(0.7)
    frame:SetPoint("CENTER", UIParent, "CENTER", 280, 0)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnHide", frame.StopMovingOrSizing)
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.06, 0.06, 0.10, 0.9)
    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("Fishing session")
    self.sessionTimer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.sessionTimer:SetPoint("TOPLEFT", 14, -38)
    self.sessionTimer:SetSize(240, 18)
    self.sessionTimer:SetJustifyH("LEFT")
    self.sessionSkill = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.sessionSkill:SetPoint("TOPRIGHT", -14, -38)
    self.sessionSkill:SetSize(200, 18)
    self.sessionSkill:SetJustifyH("RIGHT")
    local itemHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    itemHeader:SetPoint("TOPLEFT", 14, -90)
    itemHeader:SetText("Item")
    local vendorHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    vendorHeader:SetPoint("TOPLEFT", 214, -90)
    vendorHeader:SetSize(110, 18)
    vendorHeader:SetJustifyH("RIGHT")
    vendorHeader:SetText("Vendor total")
    self.sessionAuctionHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    self.sessionAuctionHeader:SetPoint("TOPLEFT", 340, -90)
    self.sessionAuctionHeader:SetSize(120, 18)
    self.sessionAuctionHeader:SetJustifyH("RIGHT")
    self.sessionAuctionHeader:SetText("Auction total (est.)")
    self.sessionItemCount = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.sessionItemCount:SetPoint("BOTTOMLEFT", itemHeader, "TOPLEFT", 0, 8)
    self.sessionItemCount:SetSize(160, 18)
    self.sessionItemCount:SetJustifyH("LEFT")
    self.sessionVendorValue = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.sessionVendorValue:SetPoint("BOTTOMRIGHT", vendorHeader, "TOPRIGHT", 0, 8)
    self.sessionVendorValue:SetSize(110, 18)
    self.sessionVendorValue:SetJustifyH("RIGHT")
    self.sessionAuctionValue = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    self.sessionAuctionValue:SetPoint("BOTTOMRIGHT", self.sessionAuctionHeader, "TOPRIGHT", 0, 8)
    self.sessionAuctionValue:SetSize(120, 18)
    self.sessionAuctionValue:SetJustifyH("RIGHT")

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -112)
    scroll:SetSize(446, 184)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(446, 184)
    scroll:SetScrollChild(content)
    self.sessionContent, self.sessionRows = content, {}
    local finish = CreateFrame("Button", "m_utilsFishingEndSession", frame, "UIPanelButtonTemplate")
    finish:SetPoint("BOTTOM", 0, 12)
    finish:SetSize(140, 26)
    finish:SetText("End session")
    finish:SetScript("OnClick", function() self:EndFishingSession() end)
    self.sessionFrame, self.sessionScroll = frame, scroll
    frame:Hide()
end

function mod:RefreshFishingValues()
    local vendor, auction, vendorMissing, auctionMissing = 0, 0, 0, 0
    local getPrice = Auctionator and Auctionator.API and Auctionator.API.v1
        and Auctionator.API.v1.GetAuctionPriceByItemID
    for index, item in ipairs(self.fishingSession.items) do
        local row = self.sessionRows[index]
        local _, _, _, _, icon = C_Item.GetItemInfoInstant(item.id)
        row.icon:SetTexture(icon or 134400)
        local sellPrice = select(11, C_Item.GetItemInfo(item.link))
        if type(sellPrice) == "number" and sellPrice >= 0 then
            vendor = vendor + sellPrice * item.quantity
            row.vendor:SetText(self:FormatProfessionMoney(sellPrice * item.quantity))
        else
            vendorMissing = vendorMissing + item.quantity
            row.vendor:SetText("Unpriced")
        end
        if type(getPrice) == "function" then
            local price = getPrice("m_utils", item.id)
            if type(price) == "number" and price > 0 then
                auction = auction + price * item.quantity
                row.auction:SetText(self:FormatProfessionMoney(price * item.quantity))
            else
                auctionMissing = auctionMissing + item.quantity
                row.auction:SetText("Unpriced")
            end
            row.auction:Show()
        else
            row.auction:Hide()
        end
    end
    self.sessionVendorValue:SetText(self:FormatProfessionMoney(vendor, vendorMissing))
    if type(getPrice) == "function" then
        self.sessionAuctionValue:SetText(self:FormatProfessionMoney(auction, auctionMissing))
        self.sessionAuctionValue:Show()
        self.sessionAuctionHeader:Show()
    else
        self.sessionAuctionValue:Hide()
        self.sessionAuctionHeader:Hide()
    end
end

function mod:UpdateFishingSession()
    local session = self.fishingSession
    if not session or not self.active then
        if self.sessionFrame then self.sessionFrame:Hide() end
        return
    end
    if not self.sessionFrame then self:CreateFishingSessionFrame() end
    local elapsed = math.max(0, math.floor(GetTime() - session.startedAt))
    self.sessionTimer:SetText(string.format("Elapsed: %d:%02d",
        math.floor(elapsed / 60), elapsed % 60))
    self.sessionItemCount:SetText(tostring(session.total))
    -- Retry uncached item data and notice Auctionator price updates without
    -- querying every item on each tenth-second timer tick.
    if not session.valuesUpdatedAt or GetTime() - session.valuesUpdatedAt >= 1 then
        self:RefreshFishingSkill()
        self:RefreshFishingValues()
        session.valuesUpdatedAt = GetTime()
    end
    self.sessionFrame:Show()
end

function mod:RefreshFishingItems()
    local session = self.fishingSession
    if not session then return end
    local count = math.max(1, #session.items)
    for i = 1, count do
        local row = self.sessionRows[i]
        if not row then
            row = CreateFrame("Button", nil, self.sessionContent)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * 34)
            row:SetSize(446, 32)
            row:EnableMouse(true)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("LEFT", 0, 0)
            row.icon:SetSize(28, 28)
            row.quantity = row:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
            row.quantity:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", -1, 1)
            row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            row.name:SetPoint("LEFT", 34, 0)
            row.name:SetSize(160, 28)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.vendor = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            row.vendor:SetPoint("LEFT", 200, 0)
            row.vendor:SetSize(110, 28)
            row.vendor:SetJustifyH("RIGHT")
            row.auction = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            row.auction:SetPoint("LEFT", 326, 0)
            row.auction:SetSize(120, 28)
            row.auction:SetJustifyH("RIGHT")
            row:SetScript("OnEnter", function(button)
                if not button.item then return end
                GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(button.item.link)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", HideItemTooltip)
            row:SetScript("OnHide", HideItemTooltip)
            self.sessionRows[i] = row
        end
        local item = session.items[i]
        if row.item ~= item then HideItemTooltip(row) end
        row.item = item
        row.name:SetText(item and item.link or "No items caught yet.")
        row.quantity:SetText(item and tostring(item.quantity) or "")
        if item then
            row.icon:Show()
        else
            row.icon:Hide()
            row.vendor:SetText("")
            row.auction:Hide()
        end
        row:Show()
    end
    for i = count + 1, #self.sessionRows do self.sessionRows[i]:Hide() end
    self.sessionContent:SetSize(446, math.max(184, count * 34))
    self:UpdateFishingSession()
end

function mod:StartFishingSession()
    if self.fishingSession then return end
    self.fishingSession = {
        startedAt = GetTime(), startSkill = FishingSkill(), total = 0, items = {}, byID = {},
        seenTrunks = BagTrunks(), trunks = {}, pendingTrunks = 0,
    }
    self:UpdateFishingSession()
    self.sessionScroll:SetVerticalScroll(0)
    self:RefreshFishingItems()
end

function mod:EndFishingSession()
    self.fishingSession, self.fishingLoot = nil, nil
    self:UpdateFishingSession()
end

function mod:CaptureFishingLoot()
    local session = self.fishingSession
    if not session then
        self.fishingLoot = nil
        return
    end
    local fishing = IsFishingLoot()
    if not fishing then self:TrackFishingTrunks() end
    -- LOOT_READY precedes auto-looting; LOOT_OPENED can repeat the same slots.
    local slots = self.fishingLoot or {}
    self.fishingLoot = slots
    for slot = 1, GetNumLootItems() do
        if slots[slot] == nil then
            local trunk
            if not fishing then
                local guid = GetLootSourceInfo(slot)
                if not (issecretvalue and issecretvalue(guid)) and type(guid) == "string" then
                    trunk = session.trunks[guid]
                end
            end
            local link = GetLootSlotLink(slot)
            local id = link and tonumber(link:match("item:(%d+)"))
            local _, _, quantity = GetLootSlotInfo(slot)
            if (fishing or trunk) and id and quantity and quantity > 0 then
                slots[slot] = { id = id, link = link, quantity = quantity, trunk = trunk }
            end
        end
    end
end

function mod:CollectFishingLoot(slot)
    local session = self.fishingSession
    local catch = self.fishingLoot and self.fishingLoot[slot]
    if not session or not catch then return end
    self.fishingLoot[slot] = false -- count a cleared slot only once
    if catch.trunk and not catch.trunk.replaced then
        local trunk = session.byID[SEALED_TRUNK]
        trunk.quantity = trunk.quantity - 1
        session.total = session.total - 1
        if trunk.quantity == 0 then
            session.byID[SEALED_TRUNK] = nil
            for i, item in ipairs(session.items) do
                if item == trunk then table.remove(session.items, i); break end
            end
        end
        catch.trunk.replaced = true
    end
    local item = session.byID[catch.id]
    if not item then
        item = { id = catch.id, link = catch.link, quantity = 0 }
        session.byID[catch.id] = item
        session.items[#session.items + 1] = item
    end
    item.quantity = item.quantity + catch.quantity
    session.total = session.total + catch.quantity
    if catch.id == SEALED_TRUNK and not catch.trunk then
        session.pendingTrunks = session.pendingTrunks + catch.quantity
        self:TrackFishingTrunks()
    end
    session.valuesUpdatedAt = nil
    self:RefreshFishingItems()
end
