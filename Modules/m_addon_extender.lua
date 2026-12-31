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

local stickCVar = "GamePadStickAxisButtons"

-- Whether Forever Controller Tweaks needs stick keys here: a ring or Healer mode on a button of the profile in use.
local function NeedsStickKeys()
    local tweaks = _G.ForeverControllerTweaks
    if not tweaks or not tweaks.Rings then return false end
    local ok, needed = pcall(function()
        local char = tweaks.Face.CharDB()
        local profile = tweaks.Profile.CurrentId()
        local found = false
        tweaks.Cells.EachCell(char and char.cells and profile and char.cells[profile], function(_, _, entry)
            found = found or entry.healer or entry.id:find("^ring:%d+$") ~= nil
        end)
        return found
    end)
    -- Leave the setting alone when that addon has changed and cannot be read.
    return not ok or needed
end

-- Forever Controller Tweaks turns stick keys on with a temporary value, which outlives a character switch. Blizzard's
-- spell wheels then close as soon as the stick is tilted, on characters where that addon never turns it off.
function mod:CleanStickKeys()
    -- Changing the setting drops that addon's controller layout, which it cannot apply again in combat.
    if not self.stickCleanupPending or not self.enabled or InCombatLockdown() then return end
    self.stickCleanupPending = nil
    if not C_CVar or not C_CVar.RemoveTempCVar or C_CVar.GetCVar(stickCVar) ~= "1" or NeedsStickKeys() then return end
    if not pcall(C_CVar.RemoveTempCVar, stickCVar) then return end
    local saved = C_CVar.GetCVar(stickCVar)
    -- Still on means the player or another addon saved it that way.
    if saved == nil or saved == "1" then return end
    -- The controller only notices a real write, so change the setting and put the saved value back.
    pcall(C_CVar.SetCVar, stickCVar, "1")
    pcall(C_CVar.SetCVar, stickCVar, saved)
    self:Print("Turned off a stick setting left on by another character, so Blizzard's spell wheels work.")
end

function mod:OnEnteringWorld(_, initialLogin, reloading)
    if not initialLogin and not reloading then return end
    self.stickCleanupPending = true
    -- Forever Controller Tweaks finds its character and profile during this event.
    C_Timer.After(0, function() self:CleanStickKeys() end)
end

function mod:OnEnable()
    self.active = true
    self.layerSwapHookFrame = self.layerSwapHookFrame or CreateFrame("Frame")
    self:HookLayerSwap()
    self:RegisterEvent("PARTY_INVITE_REQUEST", self.OnLayerSwapInvite)
    self:RegisterEvent("PARTY_INVITE_CANCEL", self.CancelLayerSwapAccept)
    self:RegisterEvent("GROUP_JOINED", self.OnLayerSwapJoined)
    self:RegisterEvent("ADDON_LOADED", self.OnLayerSwapLoaded)
    self:RegisterEvent("PLAYER_ENTERING_WORLD", self.OnEnteringWorld)
    self:RegisterEvent("PLAYER_REGEN_ENABLED", self.CleanStickKeys)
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
