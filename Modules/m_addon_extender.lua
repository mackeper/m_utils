local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_addon_extender",
    description = "Optional extensions for installed addons.",
    defaultEnabled = true,
})

function mod:RefreshLayerSwapConfig()
    if self.db.layerSwapAutoAccept == nil then self.db.layerSwapAutoAccept = false end
    if not self.layerSwapStatus then return end
    self.layerSwapCheck:SetChecked(self.db.layerSwapAutoAccept)
    local status
    if not self.layerSwapKeyHooked and not self.layerSwapButtonHooked then
        status = "Unavailable: LayerSwap swap controls not found."
    elseif not self.active then
        status = "Enable m_addon_extender to use this extension."
    elseif not self.db.layerSwapAutoAccept then
        status = "Auto-accept is off. Group invites remain manual."
    else
        status = "Ready: any group invite within 10 seconds of a swap action is auto-accepted."
    end
    self.layerSwapStatus:SetText(status)
end

function mod:StartLayerSwapWindow()
    if not self.enabled or not self.db.layerSwapAutoAccept then return end
    self:CancelLayerSwapAccept()
    self.layerSwapAcceptUntil = GetTime() + 10
end

function mod:HookLayerSwap()
    if not self.layerSwapKeyHooked and type(LayerSwap_SwapKey) == "function" then
        hooksecurefunc("LayerSwap_SwapKey", function() self:StartLayerSwapWindow() end)
        self.layerSwapKeyHooked = true
    end
    local button = _G.LayerSwapPanelSwapButton
    if not self.layerSwapButtonHooked and button then
        button:HookScript("OnClick", function() self:StartLayerSwapWindow() end)
        self.layerSwapButtonHooked = true
    end
    -- LayerSwap builds its panel lazily. Stop watching once its button exists.
    if self.layerSwapKeyHooked and not self.layerSwapButtonHooked then
        self.layerSwapHookFrame:SetScript("OnUpdate", function()
            if _G.LayerSwapPanelSwapButton then self:HookLayerSwap() end
        end)
    else
        self.layerSwapHookFrame:SetScript("OnUpdate", nil)
    end
    self:RefreshLayerSwapConfig()
end

function mod:OnLayerSwapLoaded(_, name)
    if name == "LayerSwap" then self:HookLayerSwap() end
end

function mod:CancelLayerSwapAccept()
    self.layerSwapToken = nil
    self.layerSwapAccepting = nil
end

function mod:OnLayerSwapInvite()
    self:CancelLayerSwapAccept()
    if not self.db.layerSwapAutoAccept or not self.layerSwapAcceptUntil
        or GetTime() >= self.layerSwapAcceptUntil then return end
    local token = {}
    self.layerSwapToken = token
    -- Let LayerSwap finish filtering and Blizzard finish showing the popup,
    -- regardless of which addon receives PARTY_INVITE_REQUEST first.
    C_Timer.After(0, function()
        if self.layerSwapToken ~= token or not self.enabled or not self.db.layerSwapAutoAccept then return end
        if not self.layerSwapAcceptUntil or GetTime() >= self.layerSwapAcceptUntil then return end
        local dialog = StaticPopup_FindVisible("PARTY_INVITE")
        if not dialog then return end
        self.layerSwapAccepting = dialog
        local ok, err = pcall(AcceptGroup)
        if not ok then
            self.layerSwapAccepting = nil
            self:Print("LayerSwap auto-accept failed; accept manually: " .. tostring(err))
        end
        -- Do not hide on an API call alone: a blocked/failed accept must leave
        -- the manual invite available. GROUP_JOINED confirms success.
    end)
end

function mod:OnLayerSwapJoined()
    local dialog = self.layerSwapAccepting
    self:CancelLayerSwapAccept()
    self.layerSwapAcceptUntil = nil
    if dialog and StaticPopup_FindVisible("PARTY_INVITE") == dialog then
        -- Forever's popup declines on hide unless marked accepted.
        dialog.inviteAccepted = 1
        StaticPopup_Hide("PARTY_INVITE")
    end
end

function mod:OnEnable()
    self.active = true
    self.layerSwapHookFrame = self.layerSwapHookFrame or CreateFrame("Frame")
    self:HookLayerSwap()
    self:RegisterEvent("PARTY_INVITE_REQUEST", self.OnLayerSwapInvite)
    self:RegisterEvent("PARTY_INVITE_CANCEL", self.CancelLayerSwapAccept)
    self:RegisterEvent("GROUP_JOINED", self.OnLayerSwapJoined)
    self:RegisterEvent("ADDON_LOADED", self.OnLayerSwapLoaded)
end

function mod:OnDisable()
    self.active = false
    self:CancelLayerSwapAccept()
    self.layerSwapAcceptUntil = nil
    self.layerSwapHookFrame:SetScript("OnUpdate", nil)
    self:RefreshLayerSwapConfig()
end

function mod:BuildConfigUI(parent, offset)
    local tab = CreateFrame("Button", "m_utilsExtenderLayerSwapTab", parent, "UIPanelButtonTemplate")
    tab:SetPoint("TOPLEFT", 24, offset)
    tab:SetSize(180, 28)
    tab:SetText("Layer-swap")
    local page = CreateFrame("Frame", "m_utilsExtenderLayerSwap", parent)
    page:SetPoint("TOPLEFT", 0, offset - 38)
    page:SetSize(parent:GetWidth(), parent:GetHeight() + offset - 48)
    tab:SetScript("OnClick", function() page:Show(); tab:LockHighlight() end)
    tab:LockHighlight()

    local check = CreateFrame("CheckButton", "m_utilsExtenderLayerSwapAutoAccept", page, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", 24, 0)
    check:SetSize(36, 36)
    _G["m_utilsExtenderLayerSwapAutoAcceptText"]:SetText("Auto-accept invites for 10 seconds after a swap action")
    check:SetScript("OnClick", function(button)
        self.db.layerSwapAutoAccept = button:GetChecked() == true
        self:CancelLayerSwapAccept()
        self.layerSwapAcceptUntil = nil
        self:RefreshLayerSwapConfig()
    end)
    self.layerSwapCheck = check
    local status = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    status:SetPoint("TOPLEFT", 24, -48)
    status:SetWidth(page:GetWidth() - 48)
    status:SetJustifyH("LEFT")
    self.layerSwapStatus = status
    local help = page:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    help:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -16)
    help:SetWidth(page:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("Off by default. A LayerSwap swap key or button action opens a 10-second window. "
        .. "Any group invite during that window may be accepted, including unrelated invites. No LayerSwap patch is required.")
    page:SetScript("OnShow", function() self:RefreshLayerSwapConfig() end)
    self:RefreshLayerSwapConfig()
end
