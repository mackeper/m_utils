local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_supplies",
    description = "Buys the items you list from vendors, warns when they run low, and opens looted containers.",
    defaultEnabled = true,
})

mod.configHelp = "Each time you open a vendor, items with Buy checked are bought once, up to Keep. Items sold in bundles, such as "
    .. "arrows, are bought in whole bundles, so you can end up with slightly more. Set Warn below to 0 for no "
    .. "warning. Only items in your bags are counted, not the bank."

local BUY_GAP = 0.35     -- seconds between purchases
local ARRIVE_WAIT = 5    -- how long bought items may take to reach the bags
local LOGIN_WAIT = 2     -- bags can look empty right after login
local ICON_SIZE, MAX_AMOUNT = 40, 9999
local ROW_HEIGHT = 34

local function On(value) return value ~= false end -- settings are on until turned off

local function Items()
    mod.db.items = mod.db.items or {}
    return mod.db.items
end

local function Count(id) return C_Item.GetItemCount(id) or 0 end

local function ItemName(id)
    local name = C_Item.GetItemNameByID(id)
    if not name then C_Item.RequestLoadItemDataByID(id) end
    return name or "Item " .. id
end

local function StackSize(id)
    return math.max(1, select(8, C_Item.GetItemInfo(id)) or 1)
end

local function FormatMoney(copper)
    local parts = {}
    for _, unit in ipairs({ { 10000, "g" }, { 100, "s" }, { 1, "c" } }) do
        local amount = math.floor(copper / unit[1])
        copper = copper % unit[1]
        if amount > 0 then parts[#parts + 1] = amount .. unit[2] end
    end
    return #parts > 0 and table.concat(parts, " ") or "0c"
end

local function FindItem(id)
    for index, item in ipairs(Items()) do
        if item.id == id then return item, index end
    end
end

-- A new item starts with one full stack, and a warning at a quarter of it.
function mod:AddItem(id)
    if FindItem(id) then self:Print(ItemName(id) .. " is already on the list."); return end
    local stack = StackSize(id)
    table.insert(Items(), { id = id, keep = stack, warn = math.max(1, math.floor(stack / 4)) })
    self:Refresh()
end

function mod:RemoveItem(id)
    local _, index = FindItem(id)
    if index then table.remove(Items(), index) end
    if self.warned then self.warned[id] = nil end
    self:Refresh()
end

-- Buying ------------------------------------------------------------------------------------------------------------

-- price is for one bundle of count items; nil until the client has loaded it.
local function MerchantInfo(index)
    local info
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        info = C_MerchantFrame.GetItemInfo(index)
        if not info then return end
        return { price = info.price, count = info.stackCount, available = info.numAvailable,
            sold = info.isPurchasable ~= false and not info.hasExtendedCost }
    end
    local name, _, price, count, available, purchasable, _, extended = GetMerchantItemInfo(index)
    if not name then return end
    return { price = price, count = count, available = available, sold = purchasable ~= false and not extended }
end

-- Queues what is missing. Each item is planned once per visit: bought items can take a while to arrive, and counting
-- the bags again before that would buy them twice.
function mod:PlanPurchases()
    local visit = self.visit
    if not visit or visit.closed then return end
    for index = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID(index)
        local keep = id and visit.wanted[id]
        local info = keep and MerchantInfo(index)
        if info and not info.sold then
            visit.wanted[id] = nil
        elseif info and info.price and info.price > 0 then
            visit.wanted[id] = nil
            local bundle = math.max(1, info.count or 1)
            local before = Count(id)
            local missing = math.max(0, math.ceil((keep - before) / bundle))
            if info.available and info.available >= 0 then missing = math.min(missing, info.available) end
            local affordable = math.min(missing, math.floor(visit.money / info.price))
            visit.money = visit.money - affordable * info.price
            if missing > 0 then
                visit.results[#visit.results + 1] = {
                    id = id, before = before, ordered = 0, cost = 0, poor = affordable < missing,
                }
            end
            local result = visit.results[#visit.results]
            -- With a quantity, bundled items may be counted in bundles or in single items. Without one it is always
            -- one bundle, so bundles are bought one by one.
            local perCall = bundle > 1 and 1 or math.max(1, GetMerchantItemMaxStack(index) or 1)
            while affordable > 0 do
                local amount = math.min(affordable, perCall)
                visit.queue[#visit.queue + 1] = { id = id, index = index, amount = amount, bundle = bundle,
                    cost = amount * info.price, result = result }
                affordable = affordable - amount
            end
        end
    end
    self.updater:Show()
end

function mod:OnMerchantShow()
    self:ReportPurchases()
    self.visit = nil
    self:RememberVendor()
    local wanted = {}
    for _, item in ipairs(Items()) do
        if On(item.buy) and item.keep > 0 then wanted[item.id] = item.keep end
    end
    if next(wanted) then
        self.visit = { wanted = wanted, queue = {}, results = {}, money = GetMoney(), nextAt = 0 }
        self:PlanPurchases()
    end
end

function mod:OnMerchantClosed()
    if self.visit then self.visit.closed, self.visit.queue = true, {} end
end

local function BuyNext(visit)
    local buy = table.remove(visit.queue, 1)
    local item = FindItem(buy.id)
    if not item or not On(item.buy) then return end -- removed or unchecked while buying
    -- The vendor's list can change while buying.
    if GetMerchantItemID(buy.index) ~= buy.id then return end
    if GetMoney() < buy.cost then buy.result.poor = true; return end
    if buy.bundle > 1 then BuyMerchantItem(buy.index) else BuyMerchantItem(buy.index, buy.amount) end
    buy.result.ordered = buy.result.ordered + buy.amount * buy.bundle
    buy.result.cost = buy.result.cost + buy.cost
    visit.reportAt = GetTime() + ARRIVE_WAIT
end

-- Prints what reached the bags. The visit goes on, because the vendor may still load items it had not sent yet.
function mod:ReportPurchases()
    local visit = self.visit
    if not visit then return end
    for _, result in ipairs(visit.results) do
        local name = ItemName(result.id)
        if result.ordered > 0 then
            local arrived = math.max(0, math.min(result.ordered, Count(result.id) - result.before))
            if arrived > 0 then
                self:Print(string.format("Bought %d %s for %s.", arrived, name,
                    FormatMoney(math.floor(result.cost * arrived / result.ordered + 0.5))))
            end
            if arrived < result.ordered then
                self:Print(string.format("%d of %d %s did not arrive. Check your bag space.",
                    result.ordered - arrived, result.ordered, name))
            end
        end
        if result.poor then self:Print("Not enough money for all the " .. name .. " you want to keep.") end
    end
    visit.results, visit.money = {}, GetMoney()
end

local function AllArrived(visit)
    for _, result in ipairs(visit.results) do
        if Count(result.id) - result.before < result.ordered then return false end
    end
    return true
end

function mod:UpdateVisit(now)
    local visit = self.visit
    if not visit then return end
    if visit.queue[1] then
        if now >= visit.nextAt then
            visit.nextAt = now + BUY_GAP
            BuyNext(visit)
        end
    elseif #visit.results > 0 and (AllArrived(visit) or now >= (visit.reportAt or 0)) then
        self:ReportPurchases()
    elseif visit.closed and #visit.results == 0 then
        self.visit = nil
    end
end

-- Warnings ----------------------------------------------------------------------------------------------------------

function mod:CreateDisplay()
    local display = self:TrackFrame(CreateFrame("Frame", "m_utilsSuppliesFrame", UIParent))
    display:SetSize(ICON_SIZE, ICON_SIZE)
    display:SetMovable(true)
    display:SetClampedToScreen(true)
    display:SetScript("OnHide", function() self:StopMoving() end)
    display:Hide()
    self.display, self.icons = display, {}
    local position = self.db.position or { x = 0, y = -160 }
    display:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
end

function mod:StopMoving()
    if not self.dragging then return end
    self.dragging = false
    self.display:StopMovingOrSizing()
    local x, y = self.display:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    self.db.position = { x = x - parentX, y = y - parentY }
    self.display:ClearAllPoints()
    self.display:SetPoint("CENTER", UIParent, "CENTER", self.db.position.x, self.db.position.y)
end

function mod:CreateIcon(index)
    local icon = CreateFrame("Frame", nil, self.display)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("LEFT", (index - 1) * (ICON_SIZE + 4), 0)
    icon:EnableMouse(true)
    icon:RegisterForDrag("LeftButton")
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints()
    icon.count = icon:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    icon.count:SetPoint("BOTTOMRIGHT", -2, 2)
    icon.count:SetTextColor(1, 0.35, 0.25)
    icon:SetScript("OnDragStart", function()
        if self.db.lockIcons then return end
        self.dragging = true
        self.display:StartMoving()
    end)
    icon:SetScript("OnDragStop", function() self:StopMoving() end)
    icon:SetScript("OnEnter", function()
        GameTooltip:SetOwner(icon, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(icon.item.id)
        GameTooltip:AddLine("Low: warns below " .. icon.item.warn .. ".", 1, 0.35, 0.25)
        GameTooltip:Show()
    end)
    icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return icon
end

function mod:RefreshWarnings()
    if not self.display or not self.ready then return end
    local shown = 0
    for _, item in ipairs(Items()) do
        local count = Count(item.id)
        if count >= item.warn then
            self.warned[item.id] = nil
        else
            if not self.warned[item.id] then
                self.warned[item.id] = true
                if On(self.db.warnChat) then
                    self:Print("|cFFFF6644Low:|r " .. ItemName(item.id) .. ", " .. count .. " left.")
                end
            end
            if On(self.db.warnIcons) then
                shown = shown + 1
                local icon = self.icons[shown] or self:CreateIcon(shown)
                self.icons[shown] = icon
                icon.item = item
                icon.texture:SetTexture(C_Item.GetItemIconByID(item.id))
                icon.count:SetText(tostring(count))
                icon:Show()
            end
        end
    end
    for i = shown + 1, #self.icons do self.icons[i]:Hide() end
    if shown > 0 then
        self.display:SetSize(shown * (ICON_SIZE + 4) - 4, ICON_SIZE)
        self.display:Show()
    else
        self.display:Hide()
    end
end

-- Lifecycle ---------------------------------------------------------------------------------------------------------

function mod:Refresh()
    self:RefreshWarnings()
    self:RefreshList()
end

function mod:Update()
    local now = GetTime()
    if not self.ready and now >= self.readyAt then
        self.ready = true
        self:Refresh()
    end
    self:UpdateVisit(now)
    self:UpdateOpener(now)
    if self.ready and not self.visit and not self:HasContainersToOpen() then self.updater:Hide() end
end

function mod:OnEnable()
    if not self.display then
        self:CreateDisplay()
        self.updater = self:TrackFrame(CreateFrame("Frame"))
        self.updater:SetScript("OnUpdate", function() self:Update() end)
    end
    self.warned, self.visit = {}, nil
    local function Wait()
        self.ready, self.readyAt = false, GetTime() + LOGIN_WAIT
        self.updater:Show()
    end
    Wait()
    self:RegisterEvent("PLAYER_ENTERING_WORLD", Wait)
    self:RegisterEvent("BAG_UPDATE_DELAYED", self.Refresh)
    self:RegisterEvent("MERCHANT_SHOW", self.OnMerchantShow)
    self:RegisterEvent("MERCHANT_UPDATE", function()
        self:RememberVendor()
        self:PlanPurchases()
    end)
    self:RegisterEvent("MERCHANT_CLOSED", self.OnMerchantClosed)
    self:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, _, id)
        if FindItem(id) then self:RefreshList() end
    end)
    self:EnableOpener()
end

function mod:OnDisable()
    self.visit, self.ready = nil, false
    self:DisableOpener()
end

-- Settings ----------------------------------------------------------------------------------------------------------

-- The last vendor's items, so they can be added after leaving it.
function mod:RememberVendor()
    local ids = {}
    for index = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID(index)
        if id then ids[#ids + 1] = id end
    end
    self.vendorItems = ids
end

local function FillAddMenu(_, root)
    local listed, any = {}, false
    for _, item in ipairs(Items()) do listed[item.id] = true end
    local function Add(id, source)
        if listed[id] then return end
        listed[id], any = true, true
        local icon = C_Item.GetItemIconByID(id) or 134400
        root:CreateButton("|T" .. icon .. ":16:16|t " .. ItemName(id) .. "  |cff8a9296" .. source .. "|r",
            function() mod:AddItem(id) end)
    end
    for _, id in ipairs(mod.vendorItems or {}) do Add(id, "Vendor") end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and StackSize(id) > 1 then Add(id, "Bags") end
        end
    end
    if not any then root:CreateButton("Nothing to add. Visit a vendor first.", function() end) end
end

local function DropItem()
    local kind, value = GetCursorInfo()
    local id = kind == "item" and value or kind == "merchant" and GetMerchantItemID(value)
    if not id then
        if kind then mod:Print("Drop an item from your bags or a vendor here.") end
        return
    end
    ClearCursor()
    mod:AddItem(id)
end

local function Clamp(value) return math.max(0, math.min(MAX_AMOUNT, math.floor(value))) end

-- A number box between - and +. field is "keep" or "warn" in the row's item.
local function CreateAmount(row, x, field, title)
    local edit = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    local function Set(value)
        row.item[field] = Clamp(value)
        edit:SetText(tostring(row.item[field]))
        mod:RefreshWarnings()
    end
    local function Step(direction)
        edit:ClearFocus()
        local step = math.max(1, math.floor(StackSize(row.item.id) / 4))
        local value = row.item[field] / step
        Set((direction > 0 and math.floor(value) + 1 or math.ceil(value) - 1) * step)
    end
    for _, info in ipairs({ { "-", 0, -1, "Less" }, { "+", 86, 1, "More" } }) do
        local button = addon:CreateButton("action", nil, row)
        button:SetPoint("LEFT", x + info[2], 0)
        button:SetSize(26, 26)
        button:SetText(info[1])
        button.configHint = info[4]
        button:SetScript("OnClick", function() Step(info[3]) end)
        row[field .. info[4]] = button
    end
    edit:SetPoint("LEFT", x + 34, 0)
    edit:SetSize(46, 26)
    edit:SetAutoFocus(false)
    edit:SetJustifyH("CENTER")
    edit:SetScript("OnEnterPressed", function() edit:ClearFocus() end)
    edit:SetScript("OnEscapePressed", function()
        edit:SetText(tostring(row.item[field]))
        edit:ClearFocus()
    end)
    edit:SetScript("OnEditFocusLost", function() Set(tonumber(edit:GetText()) or row.item[field]) end)
    edit:SetScript("OnHide", function() edit:ClearFocus() end)
    edit:SetScript("OnEnter", function()
        GameTooltip:SetOwner(edit, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip:Show()
    end)
    edit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row[field] = edit
end

local function CreateRow(index)
    local content = mod.content
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(content:GetWidth(), ROW_HEIGHT - 2)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetSize(26, 26)
    row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.label:SetPoint("LEFT", 34, 0)
    row.label:SetWidth(226)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)
    row.buy = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.buy:SetPoint("LEFT", 266, 0)
    row.buy:SetSize(28, 28)
    row.buy:SetScript("OnClick", function(check) row.item.buy = check:GetChecked() == true end)
    row.buy:SetScript("OnEnter", function(check)
        GameTooltip:SetOwner(check, "ANCHOR_RIGHT")
        GameTooltip:SetText("Buy automatically at vendors")
        GameTooltip:Show()
    end)
    row.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
    CreateAmount(row, 308, "keep", "Buy until you have this many")
    CreateAmount(row, 440, "warn", "Warn when you have fewer than this")
    row.remove = addon:CreateButton("danger", nil, row)
    row.remove:SetPoint("RIGHT", 0, 0)
    row.remove:SetSize(84, 26)
    row.remove:SetText("Remove")
    row.remove:SetScript("OnClick", function()
        -- Leaving a box saves it, so do that while the row still shows this item.
        for _, other in ipairs(mod.rows) do other.keep:ClearFocus(); other.warn:ClearFocus() end
        mod:RemoveItem(row.item.id)
    end)
    return row
end

function mod:RefreshList()
    if not self.content then return end
    local items = Items()
    for i, item in ipairs(items) do
        local row = self.rows[i] or CreateRow(i)
        self.rows[i] = row
        row.item = item
        row.icon:SetTexture(C_Item.GetItemIconByID(item.id) or 134400)
        row.label:SetText(ItemName(item.id) .. "  |cff8a9296(" .. Count(item.id) .. ")|r")
        row.buy:SetChecked(On(item.buy))
        for _, field in ipairs({ "keep", "warn" }) do
            if not row[field]:HasFocus() then row[field]:SetText(tostring(item[field])) end
        end
        row:Show()
    end
    for i = #items + 1, #self.rows do self.rows[i]:Hide() end
    self.content:SetSize(self.content:GetWidth(), math.max(1, #items * ROW_HEIGHT))
    self.empty:SetText(#items == 0 and "No items yet. Add food, water, ammo or anything else a vendor sells." or "")
end

function mod:BuildConfigUI(parent, offset)
    local function Check(name, text, help, get, set)
        local check = CreateFrame("CheckButton", name, parent, "UICheckButtonTemplate")
        local label = _G[name .. "Text"]
        label:SetText(text)
        check:SetChecked(get())
        check:SetScript("OnClick", function(button)
            set(button:GetChecked() == true)
            self:RefreshWarnings()
        end)
        offset = addon:PlaceConfigCheck(parent, offset, check, label, help)
    end
    local function Setting(name, key, text, help)
        Check(name, text, help, function() return On(self.db[key]) end, function(on) self.db[key] = on end)
    end
    Setting("m_utilsSuppliesWarnIcons", "warnIcons", "Show icons for low items",
        "Shows how many are left. Drag an icon to move them all.")
    Check("m_utilsSuppliesLockIcons", "Lock the icons", "Stops them from being dragged.",
        function() return self.db.lockIcons == true end, function(on) self.db.lockIcons = on end)
    Setting("m_utilsSuppliesWarnChat", "warnChat", "Tell me in chat",
        "One message when an item runs low, and again only after you have restocked it.")
    Setting("m_utilsSuppliesOpen", "openContainers", "Open looted containers",
        "Opens clams, bags and boxes you loot, outside combat and with a free bag slot. Skips locked ones.")

    offset = offset - 12
    self.addDropdown = addon:CreateMenuDropdown("m_utilsSuppliesAdd", parent, {}, FillAddMenu)
    self.addDropdown:SetPoint("TOPLEFT", 16, offset)
    self.addDropdown:SetSize(130, 28)
    self.addDropdown:SetText("Add item")
    -- On a controller, up and down would otherwise pass this narrow control for the wider rows around it.
    local addRow = parent:CreateTexture(nil, "BACKGROUND")
    addRow:SetPoint("TOPLEFT", 4, offset + 3)
    addRow:SetSize(parent:GetWidth() - 8, 34)
    addRow:SetColorTexture(1, 0.82, 0, 0.10)
    addRow:Hide()
    self.addDropdown.configRow = addRow
    self.dropBox = addon:CreateButton("choice", "m_utilsSuppliesDrop", parent)
    self.dropBox:SetPoint("TOPLEFT", 152, offset)
    self.dropBox:SetSize(116, 28)
    self.dropBox:SetText("or drop it here")
    self.dropBox.configSkip = true
    self.dropBox:SetScript("OnReceiveDrag", DropItem)
    self.dropBox:SetScript("OnClick", DropItem)
    for _, heading in ipairs({ { "Buy", 272, 48 }, { "Keep", 336 }, { "Warn below", 456 } }) do
        local text = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        text:SetPoint("TOPLEFT", heading[2], offset - 9)
        text:SetWidth(heading[3] or 98)
        text:SetText(heading[1])
    end

    offset = offset - 36
    self.empty = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.empty:SetPoint("TOPLEFT", 16, offset - 8)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, offset)
    scroll:SetSize(parent:GetWidth() - 62, parent:GetHeight() + offset - 8)
    self.content = CreateFrame("Frame", nil, scroll)
    self.content:SetSize(scroll:GetWidth(), 1)
    scroll:SetScrollChild(self.content)
    self.rows = {}
    parent:HookScript("OnShow", function() self:RefreshList() end)
    self:RefreshList()
end
