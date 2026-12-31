local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_professions")

-- A zone needs this much tracked time before it can be the best one, so a single lucky drop does not win.
local BEST_ZONE_SECONDS = 600

function mod:ArchiveActivitySession()
    local session = self.activitySession
    self:RefreshActivitySkills()
    self:RefreshActivityZone()
    local entry = {
        endedAt = time(), zone = session.zone or "Unknown zone", total = 0, elapsed = self:ActivityElapsed(),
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

local function PerHour(value, elapsed)
    return elapsed > 0 and value * 3600 / elapsed or nil
end

local function FormatXPRate(rate)
    if not rate then return "--" end
    return rate >= 10000 and string.format("%.1fk", rate / 1000) or string.format("%.0f", rate)
end

-- What the session earned for certain: coins, and what a vendor pays for the items.
local function EntryGold(entry)
    return (entry.gold or 0) + entry.vendor
end

function mod:GetBestActivityZones()
    local zones, bestGold, bestXP = {}, nil, nil
    for _, entry in ipairs(self.db.activityHistory or {}) do
        if entry.zone ~= "Unknown zone" then
            local zone = zones[entry.zone] or { name = entry.zone, elapsed = 0, gold = 0, xp = 0 }
            zones[entry.zone] = zone
            zone.elapsed = zone.elapsed + entry.elapsed
            zone.gold, zone.xp = zone.gold + EntryGold(entry), zone.xp + (entry.xp or 0)
        end
    end
    for _, zone in pairs(zones) do
        if zone.elapsed >= BEST_ZONE_SECONDS then
            zone.goldRate, zone.xpRate = PerHour(zone.gold, zone.elapsed), PerHour(zone.xp, zone.elapsed)
            if zone.gold > 0 and (not bestGold or zone.goldRate > bestGold.goldRate) then bestGold = zone end
            if zone.xp > 0 and (not bestXP or zone.xpRate > bestXP.xpRate) then bestXP = zone end
        end
    end
    return bestGold, bestXP
end

function mod:DeleteActivityHistoryEntry(entry)
    for i, saved in ipairs(self.db.activityHistory or {}) do
        if saved == entry then
            table.remove(self.db.activityHistory, i)
            break
        end
    end
    self:RefreshActivityHistory()
end

local function Columns(parent, widths, labels, y, left)
    local columns, x = {}, 0
    for i, width in ipairs(widths) do
        local text = parent:CreateFontString(nil, "ARTWORK", labels and "GameFontNormal" or "GameFontHighlight")
        text:SetPoint("TOPLEFT", x, y)
        text:SetSize(width - 8, 24)
        text:SetJustifyH(i <= (left or 1) and "LEFT" or "RIGHT")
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
    self.historyEntry = entry
    self:SetHistoryDeleteArmed(false)
    self.historyDetailSummary:SetText(string.format("%s%s  |  Items: %d  |  Elapsed: %d:%02d",
        entry.endedAt and date("%Y-%m-%d %H:%M  |  ", entry.endedAt) or "", entry.zone, entry.total, math.floor(entry.elapsed / 60), math.floor(entry.elapsed % 60)))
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

-- Deleting takes two presses of the same button.
function mod:SetHistoryDeleteArmed(armed)
    self.historyDeleteArmed = armed
    self.historyDelete:SetText(armed and "Confirm delete" or "Delete session")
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
            row.columns = Columns(row, self.historyWidths, nil, -3, 2)
            row:SetScript("OnClick", function(button) self:ShowActivityHistoryEntry(button.entry) end)
            self.historyRows[i] = row
        end
        row.entry = entry
        local goldRate = PerHour(EntryGold(entry), entry.elapsed)
        row.columns[1]:SetText(entry.endedAt and date("%Y-%m-%d", entry.endedAt) or "—")
        row.columns[2]:SetText(entry.zone)
        row.columns[3]:SetText(tostring(entry.total))
        row.columns[4]:SetText("+" .. entry.skillGain)
        row.columns[5]:SetText(entry.xp and FormatXPRate(PerHour(entry.xp, entry.elapsed)) or "—")
        row.columns[6]:SetText(goldRate and self:FormatProfessionMoney(goldRate, entry.vendorMissing) or "--")
        row.columns[7]:SetText(entry.auction and self:FormatProfessionMoney(entry.auction, entry.auctionMissing) or "Unavailable")
        row:Show()
    end
    for i = #history + 1, #self.historyRows do
        self.historyRows[i].entry = nil
        self.historyRows[i]:Hide()
    end
    local gold, xp = self:GetBestActivityZones()
    local best = {}
    if gold then best[1] = "Best gold: " .. gold.name .. ", " .. self:FormatProfessionMoney(gold.goldRate) .. "/h" end
    if xp then best[#best + 1] = "Best XP: " .. xp.name .. ", " .. FormatXPRate(xp.xpRate) .. "/h" end
    self.historyBest:SetText(#best > 0 and table.concat(best, "  |  ")
        or #history > 0 and "The best zone shows after 10 minutes in one zone." or "")
    self.historyContent:SetSize(self.historyWidth, math.max(self.historyScroll:GetHeight(), #history * 30))
end

function mod:BuildActivityHistoryConfigUI(parent)
    local width = parent:GetWidth() - 72
    self.historyWidth = width
    self.historyWidths = { width * 0.14, width * 0.23, width * 0.08, width * 0.08, width * 0.10, width * 0.18, width * 0.19 }
    self.historyItemWidths = { width * 0.42, width * 0.10, width * 0.24, width * 0.24 }
    local list = CreateFrame("Frame", nil, parent)
    list:SetAllPoints()
    self.historyList, self.historyRows = list, {}
    local help = list:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", 24, 0)
    help:SetText("Completed sessions, newest first. Click one for its items.")
    parent.configHelp = "Gold/h is looted gold plus the vendor value of the items. The best zone counts zones with at "
        .. "least 10 minutes in all their sessions together.\n\nExcluded items are gray. Prices are saved at session end."
    local headers = CreateFrame("Frame", nil, list)
    headers:SetPoint("TOPLEFT", 24, -52)
    headers:SetSize(width, 24)
    Columns(headers, self.historyWidths, { "Date", "Zone", "Items", "Skill", "XP/h", "Gold/h", "AH est." }, 0, 2)
    self.historyBest = list:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self.historyBest:SetPoint("TOPLEFT", 24, -22)
    self.historyBest:SetSize(width, 22)
    self.historyBest:SetJustifyH("LEFT")
    self.historyScroll, self.historyContent = HistoryScroll(list, width, parent:GetHeight() - 108, 80)
    self.historyEmpty = self.historyContent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.historyEmpty:SetPoint("TOPLEFT", 0, 0)
    local details = CreateFrame("Frame", nil, parent)
    details:SetAllPoints()
    self.historyDetails, self.historyDetailRows = details, {}
    local back = addon:CreateButton("action", "m_utilsActivityHistoryBack", details)
    back:SetPoint("TOPLEFT", 24, 0)
    back:SetSize(150, 26)
    back:SetText("Back to history")
    back:SetScript("OnClick", function() details:Hide(); list:Show() end)
    local delete = addon:CreateButton("danger", "m_utilsActivityHistoryDelete", details)
    delete:SetPoint("TOPRIGHT", -48, 0)
    delete:SetSize(150, 26)
    delete:SetScript("OnClick", function()
        if not self.historyDeleteArmed then return self:SetHistoryDeleteArmed(true) end
        local entry = self.historyEntry
        details:Hide()
        list:Show()
        self:DeleteActivityHistoryEntry(entry)
    end)
    details:SetScript("OnHide", function() self:SetHistoryDeleteArmed(false) end)
    self.historyDelete = delete
    self:SetHistoryDeleteArmed(false)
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
