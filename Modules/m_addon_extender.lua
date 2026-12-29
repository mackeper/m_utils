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
        status = "Ready: swap actions auto-accept invites for 10 seconds."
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
        if not StaticPopup_FindVisible("PARTY_INVITE") then return end
        local ok, err = pcall(AcceptGroup)
        if not ok then self:Print("LayerSwap auto-accept failed; accept manually: " .. tostring(err)) end
        -- Never change or hide the popup, even after joining: its close handler runs the Gamepad UI's focus code, which
        -- would taint it. The popup stays until the player closes it or it times out.
    end)
end

function mod:OnLayerSwapJoined()
    self:CancelLayerSwapAccept()
    self.layerSwapAcceptUntil = nil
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
    local check = CreateFrame("CheckButton", "m_utilsExtenderLayerSwapAutoAccept", parent, "UICheckButtonTemplate")
    local label = _G.m_utilsExtenderLayerSwapAutoAcceptText
    label:SetText("Accept invites while swapping layers")
    check:SetScript("OnClick", function(button)
        self.db.layerSwapAutoAccept = button:GetChecked() == true
        self:CancelLayerSwapAccept()
        self.layerSwapAcceptUntil = nil
        self:RefreshLayerSwapConfig()
    end)
    self.layerSwapCheck = check
    offset = addon:PlaceConfigCheck(parent, offset, check, label,
        "For the LayerSwap addon. Swap actions accept any invite within 10 seconds, including unrelated invites. "
        .. "LayerSwap's own controls may also stop a search or leave a group. The invite window may stay open after you join; you can close it. Off by default.")
    local status = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", 16, offset - 10)
    status:SetWidth(parent:GetWidth() - 32)
    status:SetJustifyH("LEFT")
    self.layerSwapStatus = status
    parent:HookScript("OnShow", function() self:RefreshLayerSwapConfig() end)
    self:RefreshLayerSwapConfig()
end
