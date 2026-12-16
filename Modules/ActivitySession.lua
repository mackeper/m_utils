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
    if self.db.sessionShowTotals then self.sessionSkill:SetText(self.sessionSkillTotalText) end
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
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    self.db.sessionPosition = { x = x * ratio - parentX, y = y * ratio - parentY }
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", self.db.sessionPosition.x / ratio, self.db.sessionPosition.y / ratio)
end

function mod:ApplyActivityScale()
    local frame = self.sessionFrame
    if not frame then return end
    self:StopMovingActivityFrame()
    frame:SetScale(self.db.sessionScale or 1)
    local position = self.db.sessionPosition or { x = 196, y = 0 }
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", position.x / ratio, position.y / ratio)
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
        "seenTrunks", "trunks", "pendingTrunks", "zone", "excludedItemIDs", "gold", "xp" }) do
        saved[key] = CopySessionValue(session[key])
    end
    saved.elapsed, saved.paused = self:ActivityElapsed(), true
    self.db.activitySession = saved
end

function mod:RestoreActivitySession()
    if self.activitySession or not self.db.activitySession then return end
    local session = CopySessionValue(self.db.activitySession)
    session.paused, session.byID = true, {}
    session.gold = session.gold or 0
    session.xp = session.xp or 0
    if type(session.excludedItemIDs) ~= "table" then session.excludedItemIDs = {} end
    for _, item in ipairs(session.items) do session.byID[item.id] = item end
    self.activitySession = session
    if not self.sessionFrame then self:CreateActivitySessionFrame() end
    self:RefreshActivityItems()
end

function mod:SeedActivityXP()
    local session = self.activitySession
    if not session or not UnitXP or not UnitXPMax then return end
    local xp, maxXP = UnitXP("player"), UnitXPMax("player")
    local level = UnitLevel and UnitLevel("player")
    if issecretvalue and (issecretvalue(xp) or issecretvalue(maxXP) or issecretvalue(level))
        or type(xp) ~= "number" or type(maxXP) ~= "number" then
        session.lastXP, session.lastXPMax, session.lastXPLevel = nil, nil, nil
        return
    end
    if type(level) ~= "number" then level = nil end
    session.lastXP, session.lastXPMax, session.lastXPLevel = xp, maxXP, level
    session.xpWrappedBeforeLevel = nil
end

function mod:NoteActivityXP()
    local session = self.activitySession
    if not self.active or not session or session.paused and not session.autoPaused
        or not UnitXP or not UnitXPMax then return end
    local xp, maxXP = UnitXP("player"), UnitXPMax("player")
    local level = UnitLevel and UnitLevel("player")
    if issecretvalue and (issecretvalue(xp) or issecretvalue(maxXP) or issecretvalue(level))
        or type(xp) ~= "number" or type(maxXP) ~= "number" then return end
    if type(level) ~= "number" then level = nil end
    if type(session.lastXP) ~= "number" or type(session.lastXPMax) ~= "number" then
        self:SeedActivityXP()
        return
    end
    local leveled = level and session.lastXPLevel and level > session.lastXPLevel
    if leveled and session.xpWrappedBeforeLevel then
        leveled, session.xpWrappedBeforeLevel = false, nil
    elseif not leveled and xp < session.lastXP and level and session.lastXPLevel == level then
        session.xpWrappedBeforeLevel = true
    end
    local delta = (leveled or xp < session.lastXP)
        and math.max(0, session.lastXPMax - session.lastXP) + xp or xp - session.lastXP
    session.lastXP, session.lastXPMax, session.lastXPLevel = xp, maxXP, level
    if delta <= 0 then return end
    self:CheckActivityInactivity()
    if session.autoPaused and self.db.sessionAutoPause ~= false then
        local wrapped = session.xpWrappedBeforeLevel
        self:ResumeActivitySession()
        session.xpWrappedBeforeLevel = wrapped
    end
    if session.paused then return end
    session.xp = (session.xp or 0) + delta
    session.lastActivityAt = GetTime()
    self:RefreshActivityRates()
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
    self:SeedActivityXP()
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
    GameTooltip:AddLine(self.db.sessionShowRates and "ON" or "OFF")
    GameTooltip:Show()
end

function mod:ShowActivityTotalToggleTooltip()
    local button = self.sessionTotalToggle
    if not GameTooltip:IsOwned(button) then GameTooltip:SetOwner(button, "ANCHOR_RIGHT") end
    GameTooltip:SetText("Toggle totals")
    GameTooltip:AddLine(self.db.sessionShowTotals and "ON" or "OFF")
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
    local totals, rates = self.db.sessionShowTotals, self.db.sessionShowRates
    local both, any = totals and rates, totals or rates
    local ah = self.sessionAuctionAvailable == true
    local offset = any and (both and 72 or 54) or 0
    self.sessionFrame:SetSize(320, (minimized and 34 or 194.2) + offset)
    for _, widget in ipairs({ self.sessionTitle, self.sessionScroll, self.sessionPauseButton,
        self.sessionEndButton, self.sessionItemHeader, self.sessionVendorHeader,
        self.sessionItemHeaderButton, self.sessionVendorHeaderButton }) do
        if minimized then widget:Hide() else widget:Show() end
    end
    for _, widget in ipairs({ self.sessionAuctionHeader, self.sessionAuctionHeaderButton }) do
        if not minimized and ah then widget:Show() else widget:Hide() end
    end
    self.sessionTimer:ClearAllPoints()
    self.sessionTimer:SetPoint("TOPLEFT", 9.8, minimized and -8.4 or -26.6)
    self.sessionTimer:SetSize(minimized and 88 or 120, 18)
    self.sessionTimer:Show()
    local skillX, skillY, skillWidth = minimized and 98 or 128, minimized and -8.4 or -26.6,
        both and (minimized and 70 or 114) or (minimized and 126 or 182)
    for _, entry in ipairs({
        { self.sessionSkill, self.sessionSkillHover, any, skillX, skillWidth },
        { self.sessionSkillRate, self.sessionSkillRateHover, both, minimized and 170 or 245, minimized and 52 or 64 },
    }) do
        for i = 1, 2 do
            local widget = entry[i]
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT", entry[4], skillY)
            widget:SetSize(entry[5], 18)
            if entry[3] then widget:Show() else widget:Hide() end
        end
    end
    for _, entry in ipairs({
        { self.sessionItemHeader, self.sessionItemHeaderButton, 9.8, 98 },
        { self.sessionVendorHeader, self.sessionVendorHeaderButton, 133.6, 70 },
        { self.sessionAuctionHeader, self.sessionAuctionHeaderButton, 213.6, 76 },
    }) do
        for i = 1, 2 do
            entry[i]:ClearAllPoints()
            entry[i]:SetPoint("TOPLEFT", entry[3], -63 - offset)
            entry[i]:SetSize(entry[4], 18)
        end
    end
    self.sessionScroll:ClearAllPoints()
    self.sessionScroll:SetPoint("TOPLEFT", 9.8, -78.4 - offset)
    self.sessionSummaryBackground:ClearAllPoints()
    self.sessionSummaryBackground:SetPoint("TOPLEFT", 7, (minimized and -27 or -43))
    self.sessionSummaryBackground:SetSize(302, both and 76 or 58)
    if any then self.sessionSummaryBackground:Show() else self.sessionSummaryBackground:Hide() end
    for _, entry in ipairs({
        { self.sessionItemCount, self.sessionItemHover, self.sessionItemRate, self.sessionItemRateHover, self.sessionItemLabel, 9.8, true },
        { self.sessionVendorValue, self.sessionVendorHover, self.sessionVendorRate, self.sessionVendorRateHover, self.sessionVendorLabel, 84, true },
        { self.sessionAuctionValue, self.sessionAuctionHover, self.sessionAuctionRate, self.sessionAuctionRateHover, self.sessionAuctionLabel, 158, ah },
        { self.sessionGoldValue, self.sessionGoldHover, self.sessionGoldRate, self.sessionGoldRateHover, self.sessionGoldLabel, 232, true },
    }) do
        local labelY = minimized and -29 or -45
        for i = 1, 4 do
            local widget = entry[i]
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT", entry[6], labelY - 18 - (i > 2 and 18 or 0))
            widget:SetSize(70, 18)
            local visible = entry[7] and (i <= 2 and any or i > 2 and both)
            if visible then widget:Show() else widget:Hide() end
        end
        entry[5]:ClearAllPoints()
        entry[5]:SetPoint("TOPLEFT", entry[6], labelY)
        entry[5]:SetSize(70, 18)
        if entry[7] and any then entry[5]:Show() else entry[5]:Hide() end
    end
    for _, widget in ipairs({ self.sessionXP, self.sessionXPHover }) do
        widget:ClearAllPoints()
        widget:SetPoint("TOPLEFT", 9.8, (minimized and -29 or -45) - (both and 54 or 36))
        widget:SetSize(290, 18)
        if any then widget:Show() else widget:Hide() end
    end
    self.sessionMinimizeIcon:SetTexture(minimized
        and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    if GameTooltip:IsOwned(self.sessionMinimizeToggle) then self:ShowActivityMinimizeTooltip() end
end

function mod:CreateActivitySessionFrame()
    local frame = self:TrackFrame(CreateFrame("Frame", "m_utilsActivitySessionFrame", UIParent, "BackdropTemplate"))
    frame:SetSize(320, 194.2)
    self.sessionFrame = frame
    self:ApplyActivityScale()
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
        self.db.sessionShowRates = not self.db.sessionShowRates
        self:RefreshActivitySessionLayout()
        self:UpdateActivitySession()
    end)
    rateToggle:SetScript("OnEnter", function() self:ShowActivityRateToggleTooltip() end)
    rateToggle:SetScript("OnLeave", HideItemTooltip)
    rateToggle:SetScript("OnHide", HideItemTooltip)
    self.sessionRateToggle = rateToggle
    local totalToggle = CreateFrame("Button", "m_utilsActivityTotalToggle", frame)
    totalToggle:SetPoint("TOPRIGHT", -53.8, -7)
    totalToggle:SetSize(16, 16)
    local totalIcon = totalToggle:CreateTexture(nil, "ARTWORK")
    totalIcon:SetAllPoints()
    totalIcon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    totalToggle:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    totalToggle:SetScript("OnClick", function()
        self.db.sessionShowTotals = not self.db.sessionShowTotals
        self:RefreshActivitySessionLayout()
        self:UpdateActivitySession()
    end)
    totalToggle:SetScript("OnEnter", function() self:ShowActivityTotalToggleTooltip() end)
    totalToggle:SetScript("OnLeave", HideItemTooltip)
    totalToggle:SetScript("OnHide", HideItemTooltip)
    self.sessionTotalToggle, self.sessionTotalIcon = totalToggle, totalIcon
    local autoToggle = CreateFrame("Button", "m_utilsActivityAutoPauseToggle", frame)
    autoToggle:SetPoint("TOPRIGHT", -75.8, -7)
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
    itemHeader:SetJustifyH("LEFT")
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
    self.sessionSummaryBackground = frame:CreateTexture(nil, "BACKGROUND")
    self.sessionSummaryBackground:SetTexture("Interface\\Buttons\\WHITE8X8")
    self.sessionSummaryBackground:SetVertexColor(0.10, 0.10, 0.09, 0.7)
    self.sessionGoldValue = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.sessionXP = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.sessionXP:SetJustifyH("LEFT")
    self.sessionXP:SetWordWrap(false)
    for _, entry in ipairs({
        { "sessionItemLabel", "Items" }, { "sessionVendorLabel", "Vendor" },
        { "sessionAuctionLabel", "AH est." }, { "sessionGoldLabel", "Looted" },
    }) do
        local label = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        label:SetText(entry[2])
        label:SetJustifyH("CENTER")
        self[entry[1]] = label
    end
    for _, label in ipairs({ self.sessionItemCount, self.sessionVendorValue, self.sessionAuctionValue, self.sessionGoldValue }) do
        label:SetJustifyH("CENTER")
        label:SetWordWrap(false)
    end

    for _, entry in ipairs({
        { "sessionSkillRate", "sessionSkillRateHover", "skill", 64, "RIGHT" },
        { "sessionItemRate", "sessionItemRateHover", "items", 78, "CENTER" },
        { "sessionVendorRate", "sessionVendorRateHover", "vendor", 78, "CENTER" },
        { "sessionAuctionRate", "sessionAuctionRateHover", "auction", 78, "CENTER" },
        { "sessionGoldRate", "sessionGoldRateHover", "gold", 78, "CENTER" },
    }) do
        local label = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        label:SetSize(entry[4], 18)
        label:SetJustifyH(entry[5])
        label:SetWordWrap(false)
        local hover = CreateFrame("Frame", nil, frame)
        hover:EnableMouse(true)
        hover.rateKind = entry[3]
        hover:SetScript("OnEnter", function(button)
            self.sessionRateHover = button
            self:ShowActivityRateTooltip()
        end)
        hover:SetScript("OnLeave", HideItemTooltip)
        hover:SetScript("OnHide", HideItemTooltip)
        self[entry[1]], self[entry[2]] = label, hover
    end
    for _, entry in ipairs({
        { "sessionItemHeaderButton", "items", 112 },
        { "sessionVendorHeaderButton", "vendor", 77 },
        { "sessionAuctionHeaderButton", "auction", 84 },
    }) do
        local button = CreateFrame("Button", nil, frame)
        button:SetSize(entry[3], 18)
        button:RegisterForClicks("LeftButtonUp")
        button:SetScript("OnClick", function(target, mouseButton)
            if mouseButton ~= "LeftButton" or not target:IsVisible() or not self.activitySession then return end
            local session = self.activitySession
            if session.sortColumn == entry[2] then
                session.sortDirection = session.sortDirection == "descending" and "ascending" or "descending"
            else
                session.sortColumn, session.sortDirection = entry[2], "descending"
            end
            self:BindActivityItems()
            self:RefreshActivityRates()
        end)
        self[entry[1]] = button
    end
    for _, entry in ipairs({
        { "sessionItemHover", self.sessionItemCount, "items" },
        { "sessionVendorHover", self.sessionVendorValue, "vendor" },
        { "sessionAuctionHover", self.sessionAuctionValue, "auction" },
        { "sessionGoldHover", self.sessionGoldValue, "gold" },
        { "sessionXPHover", self.sessionXP, "xp" },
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
    scroll:SetSize(282.2, 80.8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(282.2, 80.8)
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
        self.sessionAuctionHeader, self.sessionItemCount, self.sessionVendorValue, self.sessionAuctionValue,
        self.sessionSkillRate, self.sessionItemRate, self.sessionVendorRate, self.sessionAuctionRate,
        self.sessionGoldValue, self.sessionGoldRate, self.sessionItemLabel, self.sessionVendorLabel,
        self.sessionAuctionLabel, self.sessionGoldLabel, self.sessionXP }
    self:ApplyActivityFontSize()
    self:RefreshActivitySessionLayout()
    frame:Hide()
end

function mod:RefreshActivityValues()
    local getPrice = self:GetActivityAuctionPriceLookup()
    local metrics = {}
    for _, item in ipairs(self.activitySession.items) do
        local _, _, _, _, icon = C_Item.GetItemInfoInstant(item.id)
        local sellPrice = select(11, C_Item.GetItemInfo(item.link))
        local metric = { icon = icon or 134400 }
        if type(sellPrice) == "number" and sellPrice >= 0 then metric.vendor = sellPrice * item.quantity end
        if type(getPrice) == "function" then
            local price = getPrice(item)
            if type(price) == "number" and price > 0 then metric.auction = price * item.quantity end
        end
        metrics[item.id] = metric
    end
    self.sessionMetrics = metrics
    local available = type(getPrice) == "function"
    local changed = self.sessionAuctionAvailable ~= available
    self.sessionAuctionAvailable = available
    self:BindActivityItems()
    if changed then self:RefreshActivitySessionLayout() end
end

function mod:RefreshActivityItemView()
    local session, metrics = self.activitySession, self.sessionMetrics or {}
    local vendor, auction, vendorMissing, auctionMissing, includedTotal = 0, 0, 0, 0, 0
    local view = {}
    for index, item in ipairs(session.items) do
        local metric = metrics[item.id] or {}
        view[#view + 1] = { item = item, index = index, metric = metric }
        if not session.excludedItemIDs[item.id] then
            includedTotal = includedTotal + item.quantity
            if metric.vendor ~= nil then vendor = vendor + metric.vendor else vendorMissing = vendorMissing + item.quantity end
            if metric.auction ~= nil then auction = auction + metric.auction else auctionMissing = auctionMissing + item.quantity end
        end
    end
    local column = session.sortColumn
    if column and (column ~= "auction" or self.sessionAuctionAvailable) then
        table.sort(view, function(a, b)
            local av = column == "items" and a.item.quantity or a.metric[column]
            local bv = column == "items" and b.item.quantity or b.metric[column]
            if av == nil then return bv == nil and a.index < b.index end
            if bv == nil then return true end
            if av == bv then return a.index < b.index end
            if session.sortDirection == "ascending" then return av < bv end
            return av > bv
        end)
    end
    self.sessionItemView = view
    self.sessionValueTotals = {
        includedTotal = includedTotal, vendor = vendor, auction = self.sessionAuctionAvailable and auction or nil,
        vendorMissing = vendorMissing, auctionMissing = auctionMissing,
    }
end

function mod:ShowActivityRateTooltip()
    local hover, session = self.sessionRateHover, self.activitySession
    if not hover or not session then return end
    local kind = hover.rateKind
    local rate = self.sessionRates and self.sessionRates[kind]
    if not rate then HideItemTooltip(hover); return end
    if not GameTooltip:IsOwned(hover) then GameTooltip:SetOwner(hover, "ANCHOR_RIGHT") end
    local titles = { skill = "Profession skill gains", items = "Items acquired",
        vendor = "Vendor value", auction = "Auction estimate", gold = "Gold looted", xp = "Experience gained" }
    GameTooltip:SetText(titles[kind])
    if kind == "xp" then
        GameTooltip:AddLine("Total: " .. (session.xp or 0) .. " XP")
    elseif kind == "gold" then
        GameTooltip:AddLine("Total: " .. self:FormatProfessionMoney(session.gold or 0))
    elseif kind == "vendor" then
        GameTooltip:AddLine("Total: " .. self:FormatProfessionMoney(self.sessionValueTotals.vendor, self.sessionValueTotals.vendorMissing))
    elseif kind == "auction" and self.sessionValueTotals.auction then
        GameTooltip:AddLine("Total: " .. self:FormatProfessionMoney(self.sessionValueTotals.auction, self.sessionValueTotals.auctionMissing))
    end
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
    local itemRate = factor and string.format("%.1f", totals.includedTotal * factor) or "--"
    local vendorRate = factor and self:FormatProfessionMoney(totals.vendor * factor, totals.vendorMissing) or "--"
    local auctionRate = totals.auction and (factor
        and self:FormatProfessionMoney(totals.auction * factor, totals.auctionMissing) or "--") or nil
    local goldRate = factor and self:FormatProfessionMoney((session.gold or 0) * factor) or "--"
    local xpRate = factor and string.format("%.1f", (session.xp or 0) * factor) or "--"
    self.sessionRates = {
        skill = "Skill/h: " .. skillRate, items = "Items/h: " .. itemRate,
        vendor = "Vendor/h: " .. vendorRate, auction = auctionRate and ("AH est./h: " .. auctionRate) or nil,
        gold = "Gold looted/h: " .. goldRate, xp = "XP/h: " .. xpRate,
    }
    local function hourlyText(value)
        return value == "--" and value or value .. "/h"
    end
    local hourly = not self.db.sessionShowTotals and self.db.sessionShowRates
    self.sessionXP:SetText(self.db.sessionShowTotals and ("XP: " .. (session.xp or 0)
        .. (self.db.sessionShowRates and ("   XP/h: " .. xpRate) or "")) or ("XP/h: " .. xpRate))
    self.sessionSkill:SetText(hourly and self.sessionRates.skill or self.sessionSkillTotalText or "")
    self.sessionItemCount:SetText(hourly and hourlyText(itemRate) or tostring(totals.includedTotal))
    self.sessionVendorValue:SetText(hourly and hourlyText(vendorRate)
        or self:FormatProfessionMoney(totals.vendor, totals.vendorMissing))
    self.sessionAuctionValue:SetText(hourly and (auctionRate and hourlyText(auctionRate) or "")
        or (totals.auction and self:FormatProfessionMoney(totals.auction, totals.auctionMissing) or ""))
    self.sessionGoldValue:SetText(hourly and hourlyText(goldRate) or self:FormatProfessionMoney(session.gold or 0))
    self.sessionSkillRate:SetText(hourlyText(skillRate))
    self.sessionItemRate:SetText(hourlyText(itemRate))
    self.sessionVendorRate:SetText(hourlyText(vendorRate))
    self.sessionAuctionRate:SetText(auctionRate and hourlyText(auctionRate) or "")
    self.sessionGoldRate:SetText(hourlyText(goldRate))
    for _, entry in ipairs({
        { self.sessionItemHeader, "Items", "items" },
        { self.sessionVendorHeader, "Vendor", "vendor" },
        { self.sessionAuctionHeader, "AH est.", "auction" },
    }) do
        local arrow = session.sortColumn == entry[3] and (session.sortDirection == "ascending" and " ▲" or " ▼") or ""
        entry[1]:SetText(entry[2] .. arrow)
    end
    SetToggleAppearance(self.sessionRateToggle, self.sessionRateIcon, self.db.sessionShowRates)
    SetToggleAppearance(self.sessionTotalToggle, self.sessionTotalIcon, self.db.sessionShowTotals)
    SetToggleAppearance(self.sessionAutoPauseToggle, self.sessionAutoPauseIcon, self.db.sessionAutoPause ~= false)
    if GameTooltip:IsOwned(self.sessionRateToggle) then self:ShowActivityRateToggleTooltip() end
    if GameTooltip:IsOwned(self.sessionTotalToggle) then self:ShowActivityTotalToggleTooltip() end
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
    -- Retry uncached item data and notice auction price updates without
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
    if not session.valuesUpdatedAt then
        self:RefreshActivitySkills()
        self:RefreshActivityValues()
        session.valuesUpdatedAt = GetTime()
    else
        self:BindActivityItems()
    end
    self:UpdateActivitySession()
end

function mod:BindActivityItems()
    local session = self.activitySession
    if not session then return end
    self:RefreshActivityItemView()
    local count = math.max(1, #session.items)
    for i = 1, count do
        local row = self.sessionRows[i]
        if not row then
            row = CreateFrame("Button", nil, self.sessionContent)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * 23.8)
            row:SetSize(282.2, 22.4)
            row:EnableMouse(true)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetPoint("LEFT", 0, 0)
            row.icon:SetSize(19.6, 19.6)
            row.quantity = row:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            row.quantity:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", -1, 1)
            row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.name:SetPoint("LEFT", 23.8, 0)
            row.name:SetSize(98, 19.6)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.vendor = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.vendor:SetPoint("LEFT", 123.8, 0)
            row.vendor:SetSize(70, 19.6)
            row.vendor:SetJustifyH("RIGHT")
            row.auction = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.auction:SetPoint("LEFT", 203.8, 0)
            row.auction:SetSize(76, 19.6)
            row.auction:SetJustifyH("RIGHT")
            row.originalColors = {}
            for _, key in ipairs({ "quantity", "name", "vendor", "auction" }) do
                local font = row[key]
                if font.GetTextColor then
                    row.originalColors[key] = { font:GetTextColor() }
                else
                    row.originalColors[key] = { 1, 1, 1 }
                end
            end
            row:SetScript("OnEnter", function(button)
                if not button.item then return end
                GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(button.item.link)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", HideItemTooltip)
            row:SetScript("OnHide", HideItemTooltip)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row:SetScript("OnClick", function(button, mouseButton)
                local item = button.item
                if mouseButton ~= "RightButton" or not item or not self.activitySession then return end
                local excluded = self.activitySession.excludedItemIDs
                excluded[item.id] = not excluded[item.id] and true or nil
                self:BindActivityItems()
                self:RefreshActivityRates()
                self:SaveActivitySession()
            end)
            self.sessionRows[i] = row
            for _, key in ipairs({ "quantity", "name", "vendor", "auction" }) do
                SetSessionFont(row[key], self.db.sessionFontSize or 12)
            end
        end
        local entry = self.sessionItemView[i]
        local item = entry and entry.item
        if row.item ~= item then HideItemTooltip(row) end
        row.item = item
        row.name:SetText(item and item.link or "No items acquired yet.")
        row.quantity:SetText(item and tostring(item.quantity) or "")
        if item then
            local metric = entry.metric
            local excluded = session.excludedItemIDs[item.id]
            if excluded then
                local name = item.link:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                row.name:SetText(name)
            end
            for _, key in ipairs({ "quantity", "name", "vendor", "auction" }) do
                if excluded then
                    row[key]:SetTextColor(0.5, 0.5, 0.5)
                else
                    local color = row.originalColors[key]
                    row[key]:SetTextColor(color[1], color[2], color[3], color[4] or 1)
                end
            end
            row.icon:SetDesaturated(excluded == true)
            row.icon:SetTexture(metric.icon or 134400)
            row.vendor:SetText(metric.vendor ~= nil and self:FormatProfessionMoney(metric.vendor) or "Unpriced")
            row.auction:SetText(metric.auction ~= nil and self:FormatProfessionMoney(metric.auction) or "Unpriced")
            if self.sessionAuctionAvailable then row.auction:Show() else row.auction:Hide() end
            row.icon:Show()
        else
            row.icon:Hide()
            row.icon:SetTexture(nil)
            row.icon:SetDesaturated(false)
            for _, key in ipairs({ "quantity", "name", "vendor", "auction" }) do
                local color = row.originalColors[key]
                row[key]:SetTextColor(color[1], color[2], color[3], color[4] or 1)
            end
            row.vendor:SetText("")
            row.auction:SetText("")
            row.auction:Hide()
        end
        row:Show()
    end
    for i = count + 1, #self.sessionRows do
        local row = self.sessionRows[i]
        HideItemTooltip(row)
        row.item = nil
        for _, key in ipairs({ "quantity", "name", "vendor", "auction" }) do
            row[key]:SetText("")
            local color = row.originalColors[key]
            row[key]:SetTextColor(color[1], color[2], color[3], color[4] or 1)
        end
        row.icon:SetDesaturated(false)
        row.icon:SetTexture(nil)
        row.icon:Hide()
        row:Hide()
    end
    self.sessionContent:SetSize(282.2, math.max(80.8, count * 23.8))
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
        startedAt = GetTime(), skills = skills, startSkills = starts, total = 0, gold = 0, xp = 0, items = {}, byID = {}, excludedItemIDs = {},
        lastActivityAt = GetTime(),
        seenTrunks = baselineTrunks or BagTrunks(), trunks = {}, pendingTrunks = 0,
        lastSkill = self:ActivitySkillLine(kind), kind = kind, elapsed = 0,
    }
    self:SeedActivityXP()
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
    self:Print(string.format("Activity ended: %s | Elapsed: %d:%02d | Items: %d | Skill gain: +%d | XP: %d | Vendor: %s | AH est.: %s | Gold looted: %s",
        entry.zone, math.floor(entry.elapsed / 60), math.floor(entry.elapsed % 60), entry.total, entry.skillGain, entry.xp,
        self:FormatProfessionMoney(entry.vendor, entry.vendorMissing),
        entry.auction and self:FormatProfessionMoney(entry.auction, entry.auctionMissing) or "Unavailable",
        self:FormatProfessionMoney(entry.gold)))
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

function mod:CollectActivityGold(copper)
    self:CheckActivityInactivity()
    local session = self.activitySession
    if session and session.autoPaused and self.db.sessionAutoPause ~= false then self:ResumeActivitySession() end
    if not session or session.paused then return end
    session.gold = (session.gold or 0) + copper
    session.lastActivityAt = GetTime()
    self:RefreshActivityRates()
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
