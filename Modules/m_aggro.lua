local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_aggro",
    description = "Show threat on nameplates, with optional party-member highlights and a portrait panel.",
    defaultEnabled = true,
})

function mod:SeedNameplates()
    self.nameplates = {}
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            if plate.namePlateUnitToken then self.nameplates[plate.namePlateUnitToken] = true end
        end
    end
end

function mod:CollectTargets()
    local members = {}
    local function AddMember(unit)
        if not UnitExists(unit) or UnitIsDeadOrGhost(unit) then return end
        local guid = UnitGUID(unit)
        if guid then members[guid] = UnitName(unit) or unit end
    end
    if self.db.includeSelf == true then AddMember("player") end
    for i = 1, 4 do AddMember("party" .. i) end

    local candidates = { "target", "targettarget", "focus", "focustarget", "mouseover", "mouseovertarget" }
    for i = 1, 4 do candidates[#candidates + 1] = "party" .. i .. "target" end
    for i = 1, 5 do candidates[#candidates + 1] = "boss" .. i end
    for unit in pairs(self.nameplates) do candidates[#candidates + 1] = unit end

    local entries, seen = {}, {}
    for _, unit in ipairs(candidates) do
        if UnitExists(unit) and UnitCanAttack("player", unit) and not UnitIsDeadOrGhost(unit)
            and UnitAffectingCombat(unit) then
            local guid, targetGUID = UnitGUID(unit), UnitGUID(unit .. "target")
            local targetName = targetGUID and members[targetGUID]
            if guid and targetName and not seen[guid] then
                entries[#entries + 1] = {
                    guid = guid, unit = unit, name = UnitName(unit) or "Unknown enemy",
                    targetGUID = targetGUID, targetName = targetName,
                }
                seen[guid] = true
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.targetName ~= b.targetName then return a.targetName < b.targetName end
        if a.name ~= b.name then return a.name < b.name end
        return a.guid < b.guid
    end)
    return entries
end

local function ShowPortraitTooltip(frame)
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:SetText(frame.entry.name)
    GameTooltip:AddLine("Target: " .. frame.entry.targetName)
    GameTooltip:Show()
end

local function ThreatStateLabel(state)
    if state == 0 then return "OK", 0.4, 1, 0.4 end
    if state == 1 then return "!", 1, 1, 0.25 end
    if state == 2 then return "!!", 1, 0.6, 0 end
    if state == 3 then return "!", 1, 0.15, 0.15 end
end

-- Your hold on a mob: 100% nobody is close, 0% you have lost it. The client only
-- exposes readable threat values for your current target; other nameplates use
-- the coarse lead state instead.
local function HoldPercentage(unit)
    if not UnitThreatPercentageOfLead or not UnitThreatSituation then return nil end
    if not UnitIsUnit or not UnitIsUnit(unit, "target") then return nil end
    local status = UnitThreatSituation("player", "target")
    local pct = UnitThreatPercentageOfLead("player", "target")
    if status == nil or pct == nil then return nil end
    if issecretvalue and (issecretvalue(status) or issecretvalue(pct)) then return nil end
    if status == 0 or status == 1 then return 0 end
    if pct == 0 then return 100 end
    return math.max(0, 100 - math.min(100, 10000 / pct / 1.1))
end

local function PulseChevron(marker, elapsed)
    marker.pulseElapsed = marker.pulseElapsed + elapsed
    if marker.pulseElapsed >= 1 then
        marker.arrow:SetAlpha(1)
        marker:SetScript("OnUpdate", nil)
        return
    end
    marker.arrow:SetAlpha(0.775 + 0.225 * math.cos(marker.pulseElapsed * math.pi * 4))
end

function mod:UpdateNameplateMarkers()
    local active, threatActive = {}, {}
    local playerGUID = UnitGUID("player")
    local wanted = {}
    if self.db.highlightOthers == true then
        for _, entry in ipairs(self.entries) do
            if entry.targetGUID ~= playerGUID then wanted[entry.guid] = entry end
        end
    end
    if C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        for unit in pairs(self.nameplates) do
            local guid = UnitGUID(unit)
            local plate = guid and C_NamePlate.GetNamePlateForUnit(unit)
            if plate and UnitExists(unit) and UnitCanAttack("player", unit)
                and not UnitIsDeadOrGhost(unit) and UnitAffectingCombat(unit) then
                local targetGUID = UnitGUID(unit .. "target")
                local entry = wanted[guid]
                if entry and targetGUID == entry.targetGUID then
                    local marker = self.markers[plate]
                    if not marker then
                        marker = self:TrackFrame(CreateFrame("Frame", nil, plate))
                        marker:SetSize(140, 22)
                        marker:EnableMouse(false)
                        marker.label = marker:CreateFontString(nil, "ARTWORK", "GameFontNormal")
                        marker.label:SetPoint("CENTER")
                        marker.label:SetSize(132, 20)
                        marker.label:SetTextColor(1, 0.25, 0.25)
                        marker.arrow = marker:CreateTexture(nil, "OVERLAY")
                        marker.arrow:SetTexture("Interface\\AddOns\\m_utils\\Textures\\AggroChevron")
                        marker.arrow:SetSize(48, 24)
                        marker.arrow:SetPoint("BOTTOM", marker, "TOP", 0, 0)
                        marker:SetScript("OnHide", function(frame)
                            frame:SetScript("OnUpdate", nil)
                            frame.arrow:SetAlpha(1)
                            frame.guid, frame.targetGUID = nil, nil
                        end)
                        self.markers[plate] = marker
                    end
                    marker:ClearAllPoints()
                    marker:SetPoint("BOTTOM", plate.UnitFrame or plate, "TOP", 0, 0)
                    if marker.guid ~= entry.guid or marker.targetGUID ~= entry.targetGUID then
                        marker.pulseElapsed = 0
                        marker.arrow:SetAlpha(1)
                        marker:SetScript("OnUpdate", PulseChevron)
                    end
                    marker.guid, marker.targetGUID = entry.guid, entry.targetGUID
                    marker.label:SetText("! Attacking " .. entry.targetName)
                    marker:Show()
                    active[marker] = true
                end
                if self.db.showThreat ~= false and targetGUID and targetGUID == playerGUID and not UnitIsDeadOrGhost("player")
                    and UnitThreatLeadSituation then
                    local state = UnitThreatLeadSituation("player", unit)
                    local hold = HoldPercentage(unit)
                    local text, r, g, b
                    if hold then
                        text = math.floor(hold + 0.5) .. "%"
                        if hold >= 60 then r, g, b = 0.4, 1, 0.4
                        elseif hold >= 25 then r, g, b = 1, 1, 0.25
                        else r, g, b = 1, 0.2, 0.2 end
                    elseif not (issecretvalue and state ~= nil and issecretvalue(state)) then
                        local status = UnitThreatSituation and UnitThreatSituation("player", unit)
                        if status ~= nil and not (issecretvalue and issecretvalue(status)) then
                            -- A secure tank can briefly report lead 3 with no other threat.
                            if status == 3 and state == 3 then state = 0
                            elseif status == 0 or status == 1 then state = 3 end
                        end
                        text, r, g, b = ThreatStateLabel(state)
                    end
                    if text then
                        local threat = self.threatMarkers[plate]
                        if not threat then
                            threat = self:TrackFrame(CreateFrame("Frame", nil, plate, "BackdropTemplate"))
                            threat:SetSize(52, 18)
                            threat:EnableMouse(false)
                            threat:SetBackdrop({
                                bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                                tile = true, tileSize = 16, edgeSize = 8,
                                insets = { left = 2, right = 2, top = 2, bottom = 2 },
                            })
                            threat:SetBackdropColor(0.05, 0.05, 0.05, 0.85)
                            threat:SetBackdropBorderColor(0.2, 0.2, 0.2, 0.9)
                            threat.label = threat:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                            threat.label:SetPoint("CENTER")
                            threat.label:SetSize(48, 16)
                            self.threatMarkers[plate] = threat
                        end
                        threat:ClearAllPoints()
                        threat:SetPoint("BOTTOM", plate.UnitFrame or plate, "TOP", 0, 0)
                        threat.label:SetText(text)
                        threat.label:SetTextColor(r, g, b)
                        threat:Show()
                        threatActive[threat] = true
                    end
                end
            end
        end
    end
    for _, marker in pairs(self.markers) do
        if not active[marker] then
            marker:Hide()
            marker.guid, marker.targetGUID = nil, nil
        end
    end
    for _, threat in pairs(self.threatMarkers) do
        if not threatActive[threat] then threat:Hide() end
    end
end

function mod:UpdateTargets()
    self.entries = self:CollectTargets()
    self:UpdateNameplateMarkers()
    if self.db.showPortraits ~= true then
        self.display:Hide()
        return
    end
    for i, entry in ipairs(self.entries) do
        local icon = self.icons[i]
        if not icon then
            icon = CreateFrame("Frame", nil, self.content)
            icon:SetSize(48, 48)
            icon:SetPoint("TOPLEFT", (i - 1) % 6 * 52, -math.floor((i - 1) / 6) * 52)
            icon.texture = icon:CreateTexture(nil, "ARTWORK")
            icon.texture:SetAllPoints()
            icon.targetName = icon:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            icon.targetName:SetPoint("TOP", 0, -2)
            icon.targetName:SetWidth(48)
            icon:EnableMouse(true)
            icon:SetScript("OnEnter", function(frame)
                frame.hovered = true
                ShowPortraitTooltip(frame)
            end)
            icon:SetScript("OnLeave", function(frame)
                frame.hovered = false
                GameTooltip:Hide()
            end)
            icon:SetScript("OnHide", function(frame)
                if frame.hovered then GameTooltip:Hide() end
                frame.hovered = false
            end)
            self.icons[i] = icon
        end
        icon.entry = entry
        icon.targetName:SetText(entry.targetName)
        icon.texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        SetPortraitTexture(icon.texture, entry.unit)
        if icon.hovered then ShowPortraitTooltip(icon) end
        icon:Show()
    end
    for i = #self.entries + 1, #self.icons do self.icons[i]:Hide() end
    local height = math.max(48, math.ceil(#self.entries / 6) * 52 - 4)
    self.content:SetSize(308, height)
    self.scroll:SetSize(308, math.min(152, height))
    self.display:SetSize(356, math.min(152, height) + 46)
    self.title:SetText("Party aggro (" .. #self.entries .. ")")
    if #self.entries > 0 then self.display:Show() else self.display:Hide() end
end

function mod:StopMoving()
    if not self.dragging then return end
    self.display:StopMovingOrSizing()
    self.dragging = false
    local x, y = self.display:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    self.db.position = { x = x - parentX, y = y - parentY }
    self.display:ClearAllPoints()
    self.display:SetPoint("CENTER", UIParent, "CENTER", self.db.position.x, self.db.position.y)
end

function mod:OnEnable()
    if not self.display then
        self.display = self:TrackFrame(CreateFrame("Frame", "m_utilsAggroFrame", UIParent))
        self.display:SetMovable(true)
        self.display:SetClampedToScreen(true)
        self.display:SetScript("OnHide", function() self:StopMoving() end)
        local handle = CreateFrame("Frame", nil, self.display)
        handle:SetPoint("TOPLEFT", 8, -4)
        handle:SetSize(340, 26)
        handle:EnableMouse(true)
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart", function()
            self.display:StartMoving()
            self.dragging = true
        end)
        handle:SetScript("OnDragStop", function() self:StopMoving() end)
        self.handle = handle
        self.title = handle:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        self.title:SetPoint("LEFT", 4, 0)
        self.scroll = CreateFrame("ScrollFrame", nil, self.display, "UIPanelScrollFrameTemplate")
        self.scroll:SetPoint("TOPLEFT", 12, -34)
        self.content = CreateFrame("Frame", nil, self.scroll)
        self.scroll:SetScrollChild(self.content)
        self.icons = {}
        -- Keep polling even while an empty display is hidden.
        self.updater = self:TrackFrame(CreateFrame("Frame", nil, UIParent))
    end
    local position = self.db.position or { x = -320, y = 80 }
    self.display:ClearAllPoints()
    self.display:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
    self.markers = self.markers or {}
    self.threatMarkers = self.threatMarkers or {}
    self:SeedNameplates()
    self:RegisterEvent("NAME_PLATE_UNIT_ADDED", function(self, _, unit)
        self.nameplates[unit] = true
        self:UpdateTargets()
    end)
    self:RegisterEvent("NAME_PLATE_UNIT_REMOVED", function(self, _, unit)
        self.nameplates[unit] = nil
        self:UpdateTargets()
    end)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", function(self)
        self:SeedNameplates()
        self:UpdateTargets()
    end)
    for _, event in ipairs({
        "UNIT_TARGET", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT",
        "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "UNIT_FLAGS", "UNIT_HEALTH", "UNIT_PORTRAIT_UPDATE",
        "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE",
    }) do
        self:RegisterEvent(event, self.UpdateTargets)
    end
    self.elapsed = 0
    self.updater:SetScript("OnUpdate", function(_, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed >= 0.25 then
            self.elapsed = 0
            self:UpdateTargets()
        end
    end)
    self.updater:Show()
    self:UpdateTargets()
end

function mod:OnDisable()
    self.updater:SetScript("OnUpdate", nil)
end

function mod:BuildConfigUI(parent, offset)
    local includeSelf = CreateFrame("CheckButton", "m_utilsAggroIncludeSelf", parent, "UICheckButtonTemplate")
    includeSelf:SetPoint("TOPLEFT", 18, offset)
    includeSelf:SetSize(36, 36)
    _G.m_utilsAggroIncludeSelfText:SetText("Include yourself")
    includeSelf:SetChecked(self.db.includeSelf == true)
    includeSelf:SetScript("OnClick", function(check)
        self.db.includeSelf = check:GetChecked() == true
        if self.enabled then self:UpdateTargets() end
    end)
    local portraits = CreateFrame("CheckButton", "m_utilsAggroShowPortraits", parent, "UICheckButtonTemplate")
    portraits:SetPoint("TOPLEFT", 18, offset - 44)
    portraits:SetSize(36, 36)
    _G.m_utilsAggroShowPortraitsText:SetText("Show portrait panel")
    portraits:SetChecked(self.db.showPortraits == true)
    portraits:SetScript("OnClick", function(check)
        self.db.showPortraits = check:GetChecked() == true
        if self.enabled then self:UpdateTargets() end
    end)
    local highlight = CreateFrame("CheckButton", "m_utilsAggroHighlightOthers", parent, "UICheckButtonTemplate")
    highlight:SetPoint("TOPLEFT", 18, offset - 88)
    highlight:SetSize(36, 36)
    _G.m_utilsAggroHighlightOthersText:SetText("Highlight enemies targeting other party members")
    highlight:SetChecked(self.db.highlightOthers == true)
    highlight:SetScript("OnClick", function(check)
        self.db.highlightOthers = check:GetChecked() == true
        if self.enabled then self:UpdateTargets() end
    end)
    local threat = CreateFrame("CheckButton", "m_utilsAggroShowThreat", parent, "UICheckButtonTemplate")
    threat:SetPoint("TOPLEFT", 18, offset - 132)
    threat:SetSize(36, 36)
    _G.m_utilsAggroShowThreatText:SetText("Show threat on nameplates")
    threat:SetChecked(self.db.showThreat ~= false)
    threat:SetScript("OnClick", function(check)
        self.db.showThreat = check:GetChecked() == true
        if self.enabled then self:UpdateTargets() end
    end)
    local help = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    help:SetPoint("TOPLEFT", 24, offset - 180)
    help:SetWidth(parent:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("Red nameplate markers identify mobs attacking another party member and show their target. "
        .. "Show threat on nameplates independently displays how close you are to losing mobs attacking you: a percentage on your current "
        .. "target (100% safe, 0% lost) and a colored OK/!/!! badge on other nameplates.\n\n"
        .. "Enable enemy nameplates (V). Markers do not block normal nameplate clicks. "
        .. "WoW cannot expose every nearby mob, and some clients hide threat numbers outside your target.\n\n"
        .. "Only threat indicators are enabled by default; the panel, party-member highlights, and Include yourself are optional. "
        .. "Hover portraits for details; "
        .. "drag the panel title to move it.")
end
