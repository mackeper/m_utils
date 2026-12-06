local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_professions")

local SEALED_TRUNK = 20708
local INACTIVITY_TIMEOUT = 60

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

function mod:TrackSessionTrunks()
    local session = self.activitySession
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

local function SetToggleAppearance(button, icon, enabled)
    icon:SetDesaturated(not enabled)
    icon:SetAlpha(enabled and 1 or 0.45)
    if enabled then button:LockHighlight() else button:UnlockHighlight() end
end

function mod:RefreshActivitySkills()
    local session = self.activitySession
    if not session then return end
    local skills = session.paused and session.skills or self:GetActivitySkills()
    for id, skill in pairs(skills) do
        if not session.startSkills[id] then session.startSkills[id] = skill.rank end
        local previous = session.skills[id]
        if previous and skill.rank > previous.rank then session.lastSkill = id end
    end
    session.skills = skills
    local skill = skills[session.lastSkill]
    self.sessionSkillTotalText = skill and string.format("%s: %d/%d (+%d)", skill.name,
        skill.rank, skill.maximum, math.max(0, skill.rank - session.startSkills[session.lastSkill])) or ""
    if not self.db.sessionHourlyRates then self.sessionSkill:SetText(self.sessionSkillTotalText) end
end

function mod:ActivityElapsed()
    local session = self.activitySession
    if not session then return 0 end
    if session.paused then return session.elapsed or 0 end
    local untilTime = GetTime()
    if self.db.sessionAutoPause ~= false then
        untilTime = math.min(untilTime, (session.lastActivityAt or session.startedAt) + INACTIVITY_TIMEOUT)
    end
    return (session.elapsed or 0) + math.max(0, untilTime - session.startedAt)
end

function mod:CheckActivityInactivity()
    local session = self.activitySession
    if self.db.sessionAutoPause ~= false and self.active and session and not session.paused
        and GetTime() - session.lastActivityAt >= INACTIVITY_TIMEOUT then
        self:PauseActivitySession(true)
    end
end

function mod:OnActivityInput()
    local session = self.activitySession
    if not self.active or not session then return end
    -- Account for a missed timeout before marking the new press as active time.
    self:CheckActivityInactivity()
    if session.autoPaused and self.db.sessionAutoPause ~= false then
        self:ResumeActivitySession()
        session.inputResumedAt = GetTime()
    end
    if not session.paused then session.lastActivityAt = GetTime() end
end

function mod:RefreshActivityZone()
    local session = self.activitySession
    if not session or session.paused then return end
    local zone = GetRealZoneText()
    if zone and zone ~= "" then session.zone = zone end
end

function mod:StopMovingActivityFrame()
    if not self.activityDragging then return end
    local frame = self.sessionFrame
    frame:StopMovingOrSizing()
    self.activityDragging = false
    local x, y = frame:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    self.db.sessionPosition = { x = x - parentX, y = y - parentY }
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", self.db.sessionPosition.x, self.db.sessionPosition.y)
end

local function CopySessionValue(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, entry in pairs(value) do copy[key] = CopySessionValue(entry) end
    return copy
end

function mod:SaveActivitySession()
    self:StopMovingActivityFrame()
    local session = self.activitySession
    if not session then self.db.activitySession = nil; return end
    local saved = {}
    for _, key in ipairs({ "items", "total", "skills", "startSkills", "lastSkill", "kind",
        "seenTrunks", "trunks", "pendingTrunks", "zone" }) do
        saved[key] = CopySessionValue(session[key])
    end
    saved.elapsed, saved.paused = self:ActivityElapsed(), true
    self.db.activitySession = saved
end

function mod:RestoreActivitySession()
    if self.activitySession or not self.db.activitySession then return end
    local session = CopySessionValue(self.db.activitySession)
    session.paused, session.byID = true, {}
    for _, item in ipairs(session.items) do session.byID[item.id] = item end
    self.activitySession = session
    if not self.sessionFrame then self:CreateActivitySessionFrame() end
    self:RefreshActivityItems()
end

function mod:SuppressActivityReceipts()
    if self.activityAction then self.activityAction.suppressed = true end
    if self.activityLoot then self.activityLoot.suppressed = true end
    for _, item in ipairs(self.pendingActivityLoot or {}) do item.suppressed = true end
end

function mod:PauseActivitySession(automatic)
    local session = self.activitySession
    if not session or session.paused then return end
    self:RefreshActivitySkills()
    self:TrackSessionTrunks()
    session.elapsed = self:ActivityElapsed()
    session.paused = true
    session.autoPaused = automatic == true or nil
    -- Idle pauses must allow the next legitimate receipt to resume tracking.
    if not automatic then self:SuppressActivityReceipts() end
    self:SaveActivitySession()
    self:UpdateActivitySession()
end

function mod:ResumeActivitySession(kind)
    local session = self.activitySession
    if not self.active or not session or not session.paused then return end
    -- Move baselines past gains earned outside the running session.
    for id, skill in pairs(self:GetActivitySkills()) do
        local previous = session.skills[id]
        session.startSkills[id] = previous and session.startSkills[id] + skill.rank - previous.rank or skill.rank
    end
    session.skills = self:GetActivitySkills()
    session.startedAt, session.paused, session.valuesUpdatedAt = GetTime(), nil, nil
    session.lastActivityAt, session.autoPaused = GetTime(), nil
    self:RefreshActivityZone()
    if kind then session.kind = kind end
    if self.activityAction then self.activityAction.suppressed = nil end
    if self.activityLoot then self.activityLoot.suppressed = nil end
    if not kind then
        for _, item in ipairs(self.pendingActivityLoot or {}) do item.suppressed = nil end
    end
    self:UpdateActivitySession()
end

function mod:ToggleActivityPause()
    -- A mouse press may already have resumed the idle session before the
    -- Resume button's OnClick fires. Don't immediately pause it again.
    if self.activitySession and self.activitySession.inputResumedAt == GetTime() then
        self.activitySession.inputResumedAt = nil
        return
    end
    if self.activitySession and self.activitySession.paused then self:ResumeActivitySession()
    else self:PauseActivitySession() end
end

local function SetSessionFont(font, size)
    local file, _, flags = font:GetFont()
    font:SetFont(file, size, flags)
end

function mod:ApplyActivityFontSize()
    local size = self.db.sessionFontSize or 12
    for _, font in ipairs(self.sessionFonts or {}) do SetSessionFont(font, size) end
    for _, row in ipairs(self.sessionRows or {}) do
        for _, key in ipairs({ "quantity", "name", "vendor", "auction" }) do
            SetSessionFont(row[key], size)
        end
    end
end

function mod:ShowActivityRateToggleTooltip()
    local button = self.sessionRateToggle
    if not GameTooltip:IsOwned(button) then GameTooltip:SetOwner(button, "ANCHOR_RIGHT") end
    GameTooltip:SetText("Toggle hourly rates")
    GameTooltip:AddLine(self.db.sessionHourlyRates and "ON — showing hourly rates" or "OFF — showing totals")
    GameTooltip:Show()
end

function mod:ShowActivityAutoPauseTooltip()
    local button = self.sessionAutoPauseToggle
    if not GameTooltip:IsOwned(button) then GameTooltip:SetOwner(button, "ANCHOR_RIGHT") end
    GameTooltip:SetText("Toggle auto-pause/resume")
    GameTooltip:AddLine(self.db.sessionAutoPause ~= false
        and "ON — pause after 60 seconds idle; resume on input or tracked activity"
        or "OFF — inactivity pause/resume disabled")
    GameTooltip:Show()
end

function mod:ToggleActivityAutoPause()
    self:CheckActivityInactivity()
    local session = self.activitySession
    if session and not session.paused then
        -- Rebase before changing the timeout policy, without changing elapsed time.
        session.elapsed = self:ActivityElapsed()
        session.startedAt = GetTime()
    end
    self.db.sessionAutoPause = self.db.sessionAutoPause == false
    if session then
        session.lastActivityAt = GetTime()
        if session.autoPaused and not self.db.sessionAutoPause then self:ResumeActivitySession() end
    end
    self:UpdateActivitySession()
end

function mod:ShowActivityMinimizeTooltip()
    local button = self.sessionMinimizeToggle
    if not GameTooltip:IsOwned(button) then GameTooltip:SetOwner(button, "ANCHOR_RIGHT") end
    GameTooltip:SetText(self.db.sessionMinimized and "Expand activity session" or "Minimize activity session")
    GameTooltip:Show()
end

function mod:RefreshActivitySessionLayout()
    local minimized = self.db.sessionMinimized == true
    if self.sessionLayoutMinimized == minimized then return end
    self.sessionLayoutMinimized = minimized
    self.sessionFrame:SetSize(350, minimized and 60 or 242.2)
    for _, widget in ipairs({ self.sessionTitle, self.sessionScroll, self.sessionPauseButton,
        self.sessionEndButton, self.sessionItemHeader, self.sessionVendorHeader }) do
        if minimized then widget:Hide() else widget:Show() end
    end
    if not minimized and self.sessionValueTotals and self.sessionValueTotals.auction ~= nil then
        self.sessionAuctionHeader:Show()
    else
        self.sessionAuctionHeader:Hide()
    end
    self.sessionTimer:ClearAllPoints()
    self.sessionTimer:SetPoint("TOPLEFT", 9.8, minimized and -8.4 or -26.6)
    self.sessionTimer:SetSize(minimized and 110 or 168, 18)
    self.sessionSkill:ClearAllPoints()
    self.sessionSkillHover:ClearAllPoints()
    if minimized then
        self.sessionSkill:SetPoint("TOPLEFT", 129.8, -8.4)
        self.sessionSkillHover:SetPoint("TOPLEFT", 129.8, -8.4)
    else
        self.sessionSkill:SetPoint("TOPLEFT", 149.8, -26.6)
        self.sessionSkillHover:SetPoint("TOPLEFT", 149.8, -26.6)
    end
    self.sessionSkill:SetSize(minimized and 140 or 190.4, 18)
    self.sessionSkillHover:SetSize(minimized and 140 or 190.4, 18)
    self.sessionSkill:SetJustifyH("LEFT")
    self.sessionItemCount:ClearAllPoints()
    self.sessionVendorValue:ClearAllPoints()
    self.sessionAuctionValue:ClearAllPoints()
    if minimized then
        self.sessionItemCount:SetPoint("TOPLEFT", 9.8, -34)
        self.sessionVendorValue:SetPoint("TOPLEFT", 149.8, -34)
        self.sessionAuctionValue:SetPoint("TOPLEFT", 238, -34)
    else
        self.sessionItemCount:SetPoint("BOTTOMLEFT", self.sessionItemHeader, "TOPLEFT", 0, 2)
        self.sessionVendorValue:SetPoint("BOTTOMRIGHT", self.sessionVendorHeader, "TOPRIGHT", 0, 2)
        self.sessionAuctionValue:SetPoint("BOTTOMRIGHT", self.sessionAuctionHeader, "TOPRIGHT", 0, 2)
    end
    self.sessionMinimizeIcon:SetTexture(minimized
        and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    if GameTooltip:IsOwned(self.sessionMinimizeToggle) then self:ShowActivityMinimizeTooltip() end
end

function mod:CreateActivitySessionFrame()
    local frame = self:TrackFrame(CreateFrame("Frame", "m_utilsActivitySessionFrame", UIParent, "BackdropTemplate"))
    frame:SetSize(350, 242.2)
    frame:SetScale(1)
    local position = self.db.sessionPosition or { x = 196, y = 0 }
    frame:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function()
        self.activityDragging = true
        frame:StartMoving()
    end)
    frame:SetScript("OnDragStop", function() self:StopMovingActivityFrame() end)
    frame:SetScript("OnHide", function() self:StopMovingActivityFrame() end)
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 11.2, edgeSize = 11.2,
        insets = { left = 2.8, right = 2.8, top = 2.8, bottom = 2.8 },
    })
    frame:SetBackdropColor(0.06, 0.06, 0.10, 0.9)
    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 9.8, -8.4)
    title:SetText("Activity session")
    self.sessionTitle = title
    local rateToggle = CreateFrame("Button", "m_utilsActivityRateToggle", frame)
    rateToggle:SetPoint("TOPRIGHT", -31.8, -7)
    rateToggle:SetSize(16, 16)
    local rateIcon = rateToggle:CreateTexture(nil, "ARTWORK")
    rateIcon:SetPoint("LEFT", 0, 0)
    rateIcon:SetSize(16, 16)
    rateIcon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    self.sessionRateIcon = rateIcon
    rateToggle:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    rateToggle:SetScript("OnClick", function()
        self.db.sessionHourlyRates = not self.db.sessionHourlyRates
        self:UpdateActivitySession()
    end)
    rateToggle:SetScript("OnEnter", function() self:ShowActivityRateToggleTooltip() end)
    rateToggle:SetScript("OnLeave", HideItemTooltip)
    rateToggle:SetScript("OnHide", HideItemTooltip)
    self.sessionRateToggle = rateToggle
    local autoToggle = CreateFrame("Button", "m_utilsActivityAutoPauseToggle", frame)
    autoToggle:SetPoint("TOPRIGHT", -53.8, -7)
    autoToggle:SetSize(16, 16)
    local autoIcon = autoToggle:CreateTexture(nil, "ARTWORK")
    autoIcon:SetAllPoints()
    autoIcon:SetTexture("Interface\\Icons\\Spell_Nature_TimeStop")
    autoToggle:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    autoToggle:SetScript("OnClick", function() self:ToggleActivityAutoPause() end)
    autoToggle:SetScript("OnEnter", function() self:ShowActivityAutoPauseTooltip() end)
    autoToggle:SetScript("OnLeave", HideItemTooltip)
    autoToggle:SetScript("OnHide", HideItemTooltip)
    self.sessionAutoPauseToggle, self.sessionAutoPauseIcon = autoToggle, autoIcon
    local minimize = CreateFrame("Button", "m_utilsActivityMinimizeToggle", frame)
    minimize:SetPoint("TOPRIGHT", -9.8, -7)
    minimize:SetSize(16, 16)
    local minimizeIcon = minimize:CreateTexture(nil, "ARTWORK")
    minimizeIcon:SetAllPoints()
    minimize:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    minimize:SetScript("OnClick", function()
        self.db.sessionMinimized = not self.db.sessionMinimized
        self:RefreshActivitySessionLayout()
        self:UpdateActivitySession()
    end)
    minimize:SetScript("OnEnter", function() self:ShowActivityMinimizeTooltip() end)
    minimize:SetScript("OnLeave", HideItemTooltip)
    minimize:SetScript("OnHide", HideItemTooltip)
    self.sessionMinimizeToggle, self.sessionMinimizeIcon = minimize, minimizeIcon
    self.sessionTimer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
    self.sessionTimer:SetPoint("TOPLEFT", 9.8, -26.6)
    self.sessionTimer:SetSize(168, 18)
    self.sessionTimer:SetJustifyH("LEFT")
    self.sessionSkill = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.sessionSkill:SetPoint("TOPLEFT", 149.8, -26.6)
    self.sessionSkill:SetSize(190.4, 18)
    self.sessionSkill:SetJustifyH("LEFT")
    self.sessionSkill:SetWordWrap(false)
    local skillHover = CreateFrame("Frame", nil, frame)
    skillHover:SetPoint("TOPLEFT", 149.8, -26.6)
    skillHover:SetSize(190.4, 18)
    skillHover:EnableMouse(true)
    skillHover.rateKind = "skill"
    skillHover:SetScript("OnEnter", function(button)
        self.sessionRateHover = button
        self:ShowActivityRateTooltip()
    end)
    skillHover:SetScript("OnLeave", HideItemTooltip)
    skillHover:SetScript("OnHide", HideItemTooltip)
    self.sessionSkillHover = skillHover
    local itemHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    itemHeader:SetPoint("TOPLEFT", 9.8, -63)
    itemHeader:SetText("Item")
    local vendorHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    vendorHeader:SetPoint("TOPLEFT", 149.8, -63)
    vendorHeader:SetSize(77, 18)
    vendorHeader:SetJustifyH("RIGHT")
    vendorHeader:SetText("Vendor total")
    self.sessionItemHeader, self.sessionVendorHeader = itemHeader, vendorHeader
    self.sessionAuctionHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    self.sessionAuctionHeader:SetPoint("TOPLEFT", 238, -63)
    self.sessionAuctionHeader:SetSize(84, 18)
    self.sessionAuctionHeader:SetJustifyH("RIGHT")
    self.sessionAuctionHeader:SetText("AH est.")
    self.sessionItemCount = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.sessionItemCount:SetPoint("BOTTOMLEFT", itemHeader, "TOPLEFT", 0, 2)
    self.sessionItemCount:SetSize(112, 18)
    self.sessionItemCount:SetJustifyH("LEFT")
    self.sessionVendorValue = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.sessionVendorValue:SetPoint("BOTTOMRIGHT", vendorHeader, "TOPRIGHT", 0, 2)
    self.sessionVendorValue:SetSize(77, 18)
    self.sessionVendorValue:SetJustifyH("RIGHT")
    self.sessionAuctionValue = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.sessionAuctionValue:SetPoint("BOTTOMRIGHT", self.sessionAuctionHeader, "TOPRIGHT", 0, 2)
    self.sessionAuctionValue:SetSize(84, 18)
    self.sessionAuctionValue:SetJustifyH("RIGHT")

    for _, entry in ipairs({
        { "sessionItemHover", self.sessionItemCount, "items" },
        { "sessionVendorHover", self.sessionVendorValue, "vendor" },
        { "sessionAuctionHover", self.sessionAuctionValue, "auction" },
    }) do
        local hover = CreateFrame("Frame", nil, frame)
        hover:SetAllPoints(entry[2])
        hover:EnableMouse(true)
        hover.rateKind = entry[3]
        hover:SetScript("OnEnter", function(button)
            self.sessionRateHover = button
            self:ShowActivityRateTooltip()
        end)
        hover:SetScript("OnLeave", HideItemTooltip)
        hover:SetScript("OnHide", HideItemTooltip)
        self[entry[1]] = hover
    end

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 9.8, -78.4)
    scroll:SetSize(312.2, 128.8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(312.2, 128.8)
    scroll:SetScrollChild(content)
    self.sessionContent, self.sessionRows = content, {}
    local finish = CreateFrame("Button", "m_utilsActivityEndSession", frame, "UIPanelButtonTemplate")
    finish:SetPoint("BOTTOM", 54, 8.4)
    finish:SetSize(98, 18.2)
    finish:SetText("End session")
    finish:SetScript("OnClick", function() self:EndActivitySession() end)
    self.sessionEndButton = finish
    local pause = CreateFrame("Button", "m_utilsActivityPauseSession", frame, "UIPanelButtonTemplate")
    pause:SetPoint("BOTTOM", -54, 8.4)
    pause:SetSize(98, 18.2)
    pause:SetScript("OnClick", function() self:ToggleActivityPause() end)
    self.sessionPauseButton = pause
    self.sessionFrame, self.sessionScroll = frame, scroll
    self.sessionFonts = { title, self.sessionTimer, self.sessionSkill, itemHeader, vendorHeader,
        self.sessionAuctionHeader, self.sessionItemCount, self.sessionVendorValue, self.sessionAuctionValue }
    self:ApplyActivityFontSize()
    self:RefreshActivitySessionLayout()
    frame:Hide()
end

function mod:RefreshActivityValues()
    local vendor, auction, vendorMissing, auctionMissing = 0, 0, 0, 0
    local getPrice = Auctionator and Auctionator.API and Auctionator.API.v1
        and Auctionator.API.v1.GetAuctionPriceByItemID
    for index, item in ipairs(self.activitySession.items) do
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
    self.sessionValueTotals = {
        vendor = vendor, auction = type(getPrice) == "function" and auction or nil,
        vendorMissing = vendorMissing, auctionMissing = auctionMissing,
    }
    if type(getPrice) == "function" then
        self.sessionAuctionValue:Show()
        if self.db.sessionMinimized then self.sessionAuctionHeader:Hide() else self.sessionAuctionHeader:Show() end
        self.sessionAuctionHover:Show()
    else
        self.sessionAuctionValue:Hide()
        self.sessionAuctionHeader:Hide()
        self.sessionAuctionHover:Hide()
    end
end

function mod:ShowActivityRateTooltip()
    local hover, session = self.sessionRateHover, self.activitySession
    if not hover or not session then return end
    local kind = hover.rateKind
    local rate = self.sessionRates and self.sessionRates[kind]
    if not rate then HideItemTooltip(hover); return end
    if not GameTooltip:IsOwned(hover) then GameTooltip:SetOwner(hover, "ANCHOR_RIGHT") end
    local titles = { skill = "Profession skill gains", items = "Items acquired",
        vendor = "Vendor value", auction = "Auction estimate" }
    GameTooltip:SetText(titles[kind])
    if kind == "skill" then
        for _, activity in ipairs(self.activityKinds) do
            local skill = session.skills[activity.skillLine]
            if skill and activity.key ~= "disenchanting" then
                GameTooltip:AddLine(string.format("%s: %d/%d (+%d)", skill.name, skill.rank, skill.maximum,
                    math.max(0, skill.rank - session.startSkills[activity.skillLine])))
            end
        end
    end
    GameTooltip:AddLine(rate)
    GameTooltip:Show()
end

function mod:RefreshActivityRates()
    local session = self.activitySession
    local elapsed, gain = self:ActivityElapsed(), 0
    for id, skill in pairs(session.skills) do
        gain = gain + math.max(0, skill.rank - session.startSkills[id])
    end
    local factor = elapsed > 0 and 3600 / elapsed or nil
    local totals = self.sessionValueTotals
    local skillRate = factor and string.format("%.1f", gain * factor) or "--"
    local itemRate = factor and string.format("%.1f", session.total * factor) or "--"
    local vendorRate = factor and self:FormatProfessionMoney(totals.vendor * factor, totals.vendorMissing) or "--"
    local auctionRate = totals.auction and (factor
        and self:FormatProfessionMoney(totals.auction * factor, totals.auctionMissing) or "--") or nil
    self.sessionRates = {
        skill = "Skill/h: " .. skillRate, items = "Items/h: " .. itemRate,
        vendor = "Vendor/h: " .. vendorRate, auction = auctionRate and ("AH est./h: " .. auctionRate) or nil,
    }
    local hourly = self.db.sessionHourlyRates == true
    self.sessionSkill:SetText(hourly and self.sessionRates.skill or self.sessionSkillTotalText or "")
    self.sessionItemCount:SetText(hourly and itemRate or tostring(session.total))
    self.sessionVendorValue:SetText(hourly and vendorRate
        or self:FormatProfessionMoney(totals.vendor, totals.vendorMissing))
    self.sessionAuctionValue:SetText(hourly and (auctionRate or "")
        or (totals.auction and self:FormatProfessionMoney(totals.auction, totals.auctionMissing) or ""))
    self.sessionItemHeader:SetText(hourly and "Items/h" or "Item")
    self.sessionVendorHeader:SetText(hourly and "Vendor/h" or "Vendor total")
    self.sessionAuctionHeader:SetText(hourly and "AH est./h" or "AH est.")
    SetToggleAppearance(self.sessionRateToggle, self.sessionRateIcon, hourly)
    SetToggleAppearance(self.sessionAutoPauseToggle, self.sessionAutoPauseIcon, self.db.sessionAutoPause ~= false)
    if GameTooltip:IsOwned(self.sessionRateToggle) then self:ShowActivityRateToggleTooltip() end
    if GameTooltip:IsOwned(self.sessionAutoPauseToggle) then self:ShowActivityAutoPauseTooltip() end
    if self.sessionRateHover and GameTooltip:IsOwned(self.sessionRateHover) then
        self:ShowActivityRateTooltip()
    end
end

function mod:UpdateActivitySession()
    self:CheckActivityInactivity()
    local session = self.activitySession
    self:RefreshActivityControls()
    if not session or not self.active then
        if self.sessionFrame then self.sessionFrame:Hide() end
        return
    end
    if not self.sessionFrame then self:CreateActivitySessionFrame() end
    local elapsed = math.floor(self:ActivityElapsed())
    local timerFormat
    if self.db.sessionMinimized then
        timerFormat = session.autoPaused and "Idle: %d:%02d" or session.paused and "Paused: %d:%02d" or "%d:%02d"
    else
        timerFormat = session.autoPaused and "Auto-paused: %d:%02d"
            or session.paused and "Paused: %d:%02d" or "Elapsed: %d:%02d"
    end
    self.sessionTimer:SetText(string.format(timerFormat, math.floor(elapsed / 60), elapsed % 60))
    self.sessionPauseButton:SetText(session.paused and "Resume" or "Pause")
    -- Retry uncached item data and notice Auctionator price updates without
    -- querying every item on each tenth-second timer tick.
    if not session.valuesUpdatedAt or GetTime() - session.valuesUpdatedAt >= 1 then
        self:RefreshActivitySkills()
        self:RefreshActivityValues()
        session.valuesUpdatedAt = GetTime()
    end
    self:RefreshActivityRates()
    self.sessionFrame:Show()
end

function mod:RefreshActivityItems()
    local session = self.activitySession
    if not session then return end
    local count = math.max(1, #session.items)
    for i = 1, count do
        local row = self.sessionRows[i]
        if not row then
            row = CreateFrame("Button", nil, self.sessionContent)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * 23.8)
            row:SetSize(312.2, 22.4)
            row:EnableMouse(true)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("LEFT", 0, 0)
            row.icon:SetSize(19.6, 19.6)
            row.quantity = row:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            row.quantity:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", -1, 1)
            row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.name:SetPoint("LEFT", 23.8, 0)
            row.name:SetSize(112, 19.6)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.vendor = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.vendor:SetPoint("LEFT", 140, 0)
            row.vendor:SetSize(77, 19.6)
            row.vendor:SetJustifyH("RIGHT")
            row.auction = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.auction:SetPoint("LEFT", 228.2, 0)
            row.auction:SetSize(84, 19.6)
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
            for _, key in ipairs({ "quantity", "name", "vendor", "auction" }) do
                SetSessionFont(row[key], self.db.sessionFontSize or 12)
            end
        end
        local item = session.items[i]
        if row.item ~= item then HideItemTooltip(row) end
        row.item = item
        row.name:SetText(item and item.link or "No items acquired yet.")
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
    self.sessionContent:SetSize(312.2, math.max(128.8, count * 23.8))
    self:UpdateActivitySession()
end

function mod:StartActivitySession(kind, baselineTrunks)
    if not self.active or self.activitySession then return end
    -- Explicit Start can resume receiving from an open window; auto-start must
    -- still ignore an ended session's outstanding cast/loot.
    if not kind then
        if self.activityAction then self.activityAction.suppressed = nil end
        if self.activityLoot then self.activityLoot.suppressed = nil end
        for _, item in ipairs(self.pendingActivityLoot) do item.suppressed = nil end
    end
    local skills, starts = self:GetActivitySkills(), {}
    for id, skill in pairs(skills) do starts[id] = skill.rank end
    self.activitySession = {
        startedAt = GetTime(), skills = skills, startSkills = starts, total = 0, items = {}, byID = {},
        lastActivityAt = GetTime(),
        seenTrunks = baselineTrunks or BagTrunks(), trunks = {}, pendingTrunks = 0,
        lastSkill = self:ActivitySkillLine(kind), kind = kind, elapsed = 0,
    }
    self:RefreshActivityZone()
    self:UpdateActivitySession()
    self.sessionScroll:SetVerticalScroll(0)
    self:RefreshActivityItems()
end

function mod:EndActivitySession()
    if not self.activitySession then return end
    local entry = self:ArchiveActivitySession()
    self:SuppressActivityReceipts()
    self.activitySession = nil
    self.db.activitySession = nil
    self:UpdateActivitySession()
    self:Print(string.format("Activity ended: %s | Elapsed: %d:%02d | Items: %d | Skill gain: +%d | Vendor: %s | AH est.: %s",
        entry.zone, math.floor(entry.elapsed / 60), math.floor(entry.elapsed % 60), entry.total, entry.skillGain,
        self:FormatProfessionMoney(entry.vendor, entry.vendorMissing),
        entry.auction and self:FormatProfessionMoney(entry.auction, entry.auctionMissing) or "Unavailable"))
end

function mod:CaptureActivityLoot()
    self:PruneActivityLoot()
    local session = self.activitySession
    if session and not IsFishingLoot() then self:TrackSessionTrunks() end
    if not self.activityLoot then
        self.activityLoot = { slots = {}, baseline = not session and BagTrunks() or nil, action = self.activityAction }
    end
    -- LOOT_READY precedes auto-looting; LOOT_OPENED can repeat the same slots.
    local slots = self.activityLoot.slots
    for slot = 1, GetNumLootItems() do
        if slots[slot] == nil then
            local guid = GetLootSourceInfo(slot)
            if issecretvalue and issecretvalue(guid) then guid = nil end
            local kind, suppressed = self:ActivityLootKind(guid, self.activityLoot.action)
            local link = GetLootSlotLink(slot)
            if issecretvalue and issecretvalue(link) then link = nil end
            local id = link and tonumber(link:match("item:(%d+)"))
            local _, _, quantity = GetLootSlotInfo(slot)
            if not (issecretvalue and issecretvalue(quantity)) and id and quantity and quantity > 0 then
                local item = { id = id, link = link, quantity = quantity, remaining = quantity,
                    source = guid, kind = kind, suppressed = suppressed or self.activityLoot.suppressed,
                    baseline = self.activityLoot.baseline }
                slots[slot] = item
                self.pendingActivityLoot[#self.pendingActivityLoot + 1] = item
            end
        end
    end
end

function mod:CollectActivityItem(id, link, quantity, source)
    self:CheckActivityInactivity()
    local session = self.activitySession
    if session and session.autoPaused and self.db.sessionAutoPause ~= false then
        self:ResumeActivitySession(source and source.kind)
    end
    if not session or session.paused then return end
    session.lastActivityAt = GetTime()
    if source and source.kind then session.kind = source.kind end
    if id ~= SEALED_TRUNK then self:TrackSessionTrunks() end
    local origin = source and source.source
    local container = origin and session.trunks[origin]
    if container and not container.replaced then
        local trunk = session.byID[SEALED_TRUNK]
        trunk.quantity = trunk.quantity - 1
        session.total = session.total - 1
        if trunk.quantity == 0 then
            session.byID[SEALED_TRUNK] = nil
            for i, item in ipairs(session.items) do
                if item == trunk then table.remove(session.items, i); break end
            end
        end
        container.replaced = true
    end
    local item = session.byID[id]
    if not item then
        item = { id = id, link = link, quantity = 0 }
        session.byID[id] = item
        session.items[#session.items + 1] = item
    end
    item.quantity = item.quantity + quantity
    session.total = session.total + quantity
    if id == SEALED_TRUNK and not container then
        session.pendingTrunks = session.pendingTrunks + quantity
        self:TrackSessionTrunks()
    end
    session.valuesUpdatedAt = nil
    self:RefreshActivityItems()
end
