local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_professions")

function mod:ArchiveActivitySession()
    local session = self.activitySession
    self:RefreshActivitySkills()
    self:RefreshActivityZone()
    local entry = {
        zone = session.zone or "Unknown zone", total = 0, elapsed = self:ActivityElapsed(),
        items = {}, skills = {}, skillGain = 0, vendor = 0, vendorMissing = 0,
        auction = 0, auctionMissing = 0, gold = session.gold or 0, xp = session.xp or 0,
    }
    local getPrice = self:GetActivityAuctionPriceLookup()
    if type(getPrice) ~= "function" then entry.auction = nil end
    for _, item in ipairs(session.items) do
        local saved = { id = item.id, link = item.link, quantity = item.quantity }
        local excluded = session.excludedItemIDs and session.excludedItemIDs[item.id]
        if excluded then saved.excluded = true else entry.total = entry.total + item.quantity end
        local vendor = select(11, C_Item.GetItemInfo(item.link))
        if type(vendor) == "number" and vendor >= 0 then
            saved.vendor = vendor * item.quantity
            if not excluded then entry.vendor = entry.vendor + saved.vendor end
        elseif not excluded then
            entry.vendorMissing = entry.vendorMissing + item.quantity
        end
        if entry.auction then
            local price = getPrice(item)
            if type(price) == "number" and price > 0 then
                saved.auction = price * item.quantity
                if not excluded then entry.auction = entry.auction + saved.auction end
            elseif not excluded then
                entry.auctionMissing = entry.auctionMissing + item.quantity
            end
        end
        entry.items[#entry.items + 1] = saved
    end
    for id, skill in pairs(session.skills) do
        local gain = math.max(0, skill.rank - session.startSkills[id])
        entry.skillGain = entry.skillGain + gain
        entry.skills[#entry.skills + 1] = {
            name = skill.name, rank = skill.rank, maximum = skill.maximum, gain = gain,
        }
    end
    table.sort(entry.skills, function(a, b) return a.name < b.name end)
    -- Exclusions affect summaries, not whether the session collected loot.
    if session.total > 0 or entry.gold > 0 or entry.skillGain > 0 or entry.xp > 0 then
        self.db.activityHistory = self.db.activityHistory or {}
        table.insert(self.db.activityHistory, 1, entry)
        self:RefreshActivityHistory()
    end
    return entry
end

local function Columns(parent, widths, labels, y)
    local columns, x = {}, 0
    for i, width in ipairs(widths) do
        local text = parent:CreateFontString(nil, "ARTWORK", labels and "GameFontNormal" or "GameFontHighlight")
        text:SetPoint("TOPLEFT", x, y)
        text:SetSize(width - 8, 24)
        text:SetJustifyH(i == 1 and "LEFT" or "RIGHT")
        text:SetWordWrap(false)
        if labels then text:SetText(labels[i]) end
        columns[i], x = text, x + width
    end
    return columns
end

local function HistoryScroll(parent, width, height, top)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 24, -top)
    scroll:SetSize(width, height)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, height)
    scroll:SetScrollChild(content)
    return scroll, content
end

local function HideHistoryTooltip(row)
    if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

function mod:ShowActivityHistoryEntry(entry)
    self.historyList:Hide()
    self.historyDetails:Show()
    self.historyDetailSummary:SetText(string.format("%s  |  Items: %d  |  Elapsed: %d:%02d",
        entry.zone, entry.total, math.floor(entry.elapsed / 60), math.floor(entry.elapsed % 60)))
    self.historyDetailXP:SetText(entry.xp ~= nil and ("XP: " .. entry.xp .. "  |  XP/h: "
        .. (entry.elapsed > 0 and string.format("%.1f", entry.xp * 3600 / entry.elapsed) or "--")) or "XP: —")
    self.historyDetailValues:SetText("Vendor: " .. self:FormatProfessionMoney(entry.vendor, entry.vendorMissing)
        .. "  |  AH est.: " .. (entry.auction and self:FormatProfessionMoney(entry.auction, entry.auctionMissing) or "Unavailable")
        .. "  |  Gold looted: " .. (entry.gold and self:FormatProfessionMoney(entry.gold) or "—"))
    local skills = {}
    for _, skill in ipairs(entry.skills) do
        if skill.gain > 0 then
            skills[#skills + 1] = string.format("%s: %d/%d (+%d)", skill.name, skill.rank, skill.maximum, skill.gain)
        end
    end
    self.historyDetailSkills:SetText(#skills > 0 and table.concat(skills, "; ") or "No skill gains.")
    for i, item in ipairs(entry.items) do
        local row = self.historyDetailRows[i]
        if not row then
            row = CreateFrame("Button", nil, self.historyDetailContent)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
            row:SetSize(self.historyWidth, 30)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("TOPLEFT", 0, 0)
            row.icon:SetSize(24, 24)
            row.columns = Columns(row, self.historyItemWidths, nil, -3)
            row.columns[1]:ClearAllPoints()
            row.columns[1]:SetPoint("TOPLEFT", 30, -3)
            row.columns[1]:SetWidth(self.historyItemWidths[1] - 38)
            row:SetScript("OnEnter", function(button)
                GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(button.item.link)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", HideHistoryTooltip)
            row:SetScript("OnHide", HideHistoryTooltip)
            self.historyDetailRows[i] = row
        end
        HideHistoryTooltip(row)
        row.item = item
        local _, _, _, _, icon = C_Item.GetItemInfoInstant(item.id)
        row.icon:SetTexture(icon or 134400)
        row.icon:SetDesaturated(item.excluded == true)
        local name = item.link
        if item.excluded then name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
        row.columns[1]:SetText(name)
        row.columns[2]:SetText(tostring(item.quantity))
        row.columns[3]:SetText(item.vendor and self:FormatProfessionMoney(item.vendor) or "Unpriced")
        row.columns[4]:SetText(item.auction and self:FormatProfessionMoney(item.auction) or "Unpriced")
        local color = item.excluded and 0.5 or 1
        for _, column in ipairs(row.columns) do column:SetTextColor(color, color, color) end
        row:Show()
    end
    for i = #entry.items + 1, #self.historyDetailRows do self.historyDetailRows[i]:Hide() end
    self.historyDetailEmpty:SetText(#entry.items == 0 and "No items acquired." or "")
    self.historyDetailContent:SetSize(self.historyWidth, math.max(self.historyDetailScroll:GetHeight(), #entry.items * 32))
    self.historyDetailScroll:SetVerticalScroll(0)
end

function mod:RefreshActivityHistory()
    if not self.historyList then return end
    local history = self.db.activityHistory or {}
    self.historyEmpty:SetText(#history == 0 and "No completed sessions yet. End a session to add it here." or "")
    for i, entry in ipairs(history) do
        local row = self.historyRows[i]
        if not row then
            row = CreateFrame("Button", nil, self.historyContent)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * 30)
            row:SetSize(self.historyWidth, 28)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row.columns = Columns(row, self.historyWidths, nil, -3)
            row:SetScript("OnClick", function(button) self:ShowActivityHistoryEntry(button.entry) end)
            self.historyRows[i] = row
        end
        row.entry = entry
        row.columns[1]:SetText(entry.zone)
        row.columns[2]:SetText(tostring(entry.total))
        row.columns[3]:SetText("+" .. entry.skillGain)
        row.columns[4]:SetText(self:FormatProfessionMoney(entry.vendor, entry.vendorMissing))
        row.columns[5]:SetText(entry.auction and self:FormatProfessionMoney(entry.auction, entry.auctionMissing) or "Unavailable")
        row:Show()
    end
    self.historyContent:SetSize(self.historyWidth, math.max(self.historyScroll:GetHeight(), #history * 30))
end

function mod:BuildActivityHistoryConfigUI(parent)
    local width = parent:GetWidth() - 72
    self.historyWidth = width
    self.historyWidths = { width * 0.30, width * 0.10, width * 0.12, width * 0.24, width * 0.24 }
    self.historyItemWidths = { width * 0.42, width * 0.10, width * 0.24, width * 0.24 }
    local list = CreateFrame("Frame", nil, parent)
    list:SetAllPoints()
    self.historyList, self.historyRows = list, {}
    local help = list:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", 24, 0)
    help:SetText("Completed sessions, newest first. Click one for its items.")
    parent.configHelp = "Details are read-only; excluded items are gray. Prices are saved at session end."
    local headers = CreateFrame("Frame", nil, list)
    headers:SetPoint("TOPLEFT", 24, -34)
    headers:SetSize(width, 24)
    Columns(headers, self.historyWidths, { "Zone", "Items", "Skill gain", "Vendor", "AH est." }, 0)
    self.historyScroll, self.historyContent = HistoryScroll(list, width, parent:GetHeight() - 90, 62)
    self.historyEmpty = self.historyContent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.historyEmpty:SetPoint("TOPLEFT", 0, 0)
    local details = CreateFrame("Frame", nil, parent)
    details:SetAllPoints()
    self.historyDetails, self.historyDetailRows = details, {}
    local back = CreateFrame("Button", "m_utilsActivityHistoryBack", details, "UIPanelButtonTemplate")
    back:SetPoint("TOPLEFT", 24, 0)
    back:SetSize(150, 26)
    back:SetText("Back to history")
    back:SetScript("OnClick", function() details:Hide(); list:Show() end)
    self.historyDetailSummary = details:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self.historyDetailSummary:SetPoint("TOPLEFT", 24, -36)
    self.historyDetailSummary:SetSize(width, 22)
    self.historyDetailSummary:SetJustifyH("LEFT")
    self.historyDetailValues = details:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.historyDetailValues:SetPoint("TOPLEFT", 24, -62)
    self.historyDetailValues:SetSize(width, 22)
    self.historyDetailValues:SetJustifyH("LEFT")
    self.historyDetailXP = details:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.historyDetailXP:SetPoint("TOPLEFT", 24, -90)
    self.historyDetailXP:SetSize(width, 22)
    self.historyDetailXP:SetJustifyH("LEFT")
    self.historyDetailSkills = details:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.historyDetailSkills:SetPoint("TOPLEFT", 24, -114)
    self.historyDetailSkills:SetSize(width, 44)
    self.historyDetailSkills:SetJustifyH("LEFT")
    local itemHeaders = CreateFrame("Frame", nil, details)
    itemHeaders:SetPoint("TOPLEFT", 24, -164)
    itemHeaders:SetSize(width, 24)
    Columns(itemHeaders, self.historyItemWidths, { "Item", "Quantity", "Vendor", "AH est." }, 0)
    self.historyDetailScroll, self.historyDetailContent = HistoryScroll(details, width, parent:GetHeight() - 220, 192)
    self.historyDetailEmpty = self.historyDetailContent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.historyDetailEmpty:SetPoint("TOPLEFT", 0, 0)
    details:Hide()
    self:RefreshActivityHistory()
end
