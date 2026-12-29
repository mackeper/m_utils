local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_map_icon",
    description = "Open m_utils from the minimap. Drag the icon around the border to reposition it.",
    defaultEnabled = true,
})

-- The reload overlay is independent of the draggable button and hides in combat.
local cleanup = CreateFrame("Frame")
cleanup:SetScript("OnEvent", function() mod:SyncReloadButton() end)

function mod:ShowMinimapTooltip(frame)
    if self.dragging then return end
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    GameTooltip:SetText("m_utils")
    GameTooltip:AddLine("Left-click to open settings.")
    if self.db.rightClickActivity then GameTooltip:AddLine("Right-click to start an activity session.") end
    if self.db.shiftRightClickReload then GameTooltip:AddLine("Shift-right-click to reload UI (outside combat).") end
    GameTooltip:AddLine("Drag to move around the minimap border.")
    GameTooltip:Show()
end

function mod:SyncReloadButton()
    if not self.reloadButton and not self.db.shiftRightClickReload then return end
    if InCombatLockdown() then
        cleanup:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    cleanup:UnregisterEvent("PLAYER_REGEN_ENABLED")
    if not self.reloadButton then
        local button = CreateFrame("Button", "m_utilsMinimapReload", Minimap, "SecureActionButtonTemplate")
        button:SetSize(31, 31)
        button:SetFrameStrata("MEDIUM")
        button:SetFrameLevel(9)
        button:RegisterForClicks("RightButtonDown", "RightButtonUp")
        button:SetPassThroughButtons("LeftButton", "MiddleButton", "Button4", "Button5")
        button:SetAttribute("shift-type2", "macro")
        button:SetAttribute("shift-macrotext2", "/reload")
        button:HookScript("OnClick", function(_, mouseButton, down)
            if mouseButton == "RightButton" and not down and not IsShiftKeyDown() then
                self:StartMinimapActivity()
            end
        end)
        button:SetScript("OnEnter", function(frame) self:ShowMinimapTooltip(frame) end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        button:SetScript("OnHide", function()
            if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
        end)
        self.reloadButton = button
    end
    local angle = math.rad(self.db.angle or 225)
    self.reloadButton:ClearAllPoints()
    self.reloadButton:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(angle) * (Minimap:GetWidth() / 2 + 8),
        math.sin(angle) * (Minimap:GetHeight() / 2 + 8))
    local visibility = self.active and self.db.shiftRightClickReload and "[combat] hide; show" or "hide"
    if self.reloadVisibility ~= visibility then
        RegisterStateDriver(self.reloadButton, "visibility", visibility)
        self.reloadVisibility = visibility
    end
end

function mod:StartMinimapActivity()
    if not self.db.rightClickActivity then return end
    local professions = addon:GetModule("m_professions")
    if not professions or not professions:IsEnabled() then
        self:Print("Enable m_professions to start an activity session.")
        return
    end
    if professions.activitySession then
        self:Print("An activity session is already running or paused.")
        return
    end
    professions:StartActivitySession()
end

function mod:UpdatePosition()
    local angle = math.rad(self.db.angle or 225)
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(angle) * (Minimap:GetWidth() / 2 + 8),
        math.sin(angle) * (Minimap:GetHeight() / 2 + 8))
    self:SyncReloadButton()
end

function mod:UpdateDragPosition()
    local x, y = GetCursorPosition()
    local centerX, centerY = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local dx = (x / scale - centerX) / (Minimap:GetWidth() / 2 + 8)
    local dy = (y / scale - centerY) / (Minimap:GetHeight() / 2 + 8)
    if dx == 0 and dy == 0 then return end
    local atan2 = math.atan2 or math.atan
    self.db.angle = math.deg(atan2(dy, dx)) % 360
    self:UpdatePosition()
end

function mod:StopDragging()
    self.dragging = false
    self.button:SetScript("OnUpdate", nil)
end

function mod:OnEnable()
    self.active = true
    if self.db.rightClickActivity == nil then self.db.rightClickActivity = true end
    if self.db.shiftRightClickReload == nil then self.db.shiftRightClickReload = true end
    if not self.button then
        local button = self:TrackFrame(CreateFrame("Button", "m_utilsMinimapButton", Minimap))
        button:SetSize(31, 31)
        button:SetFrameStrata("MEDIUM")
        button:SetFrameLevel(8)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:RegisterForDrag("LeftButton")
        button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetSize(17, 17)
        icon:SetPoint("TOPLEFT", 7, -6)
        icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
        button.icon = icon
        local background = button:CreateTexture(nil, "BACKGROUND")
        background:SetSize(20, 20)
        background:SetPoint("TOPLEFT", 7, -5)
        background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
        local border = button:CreateTexture(nil, "OVERLAY")
        border:SetSize(53, 53)
        -- This texture includes transparent padding; centering the full image
        -- shifts its visible ring away from the icon.
        border:SetPoint("TOPLEFT", 0, 0)
        border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        button.border = border
        button:SetScript("OnMouseDown", function() self.suppressClick = false end)
        button:SetScript("OnClick", function(_, mouseButton)
            if self.suppressClick then self.suppressClick = false; return end
            if mouseButton == "RightButton" then
                if IsShiftKeyDown() then
                    if self.db.shiftRightClickReload and InCombatLockdown() then
                        self:Print("Reload the UI outside combat.")
                    end
                else
                    self:StartMinimapActivity()
                end
                return
            end
            addon:ToggleConfigUI()
        end)
        button:SetScript("OnDragStart", function()
            self.dragging, self.suppressClick = true, true
            GameTooltip:Hide()
            self:UpdateDragPosition()
            button:SetScript("OnUpdate", function() self:UpdateDragPosition() end)
        end)
        button:SetScript("OnDragStop", function()
            if self.dragging then self:UpdateDragPosition() end
            self:StopDragging()
        end)
        button:SetScript("OnEnter", function(frame) self:ShowMinimapTooltip(frame) end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        button:SetScript("OnHide", function()
            self:StopDragging()
            GameTooltip:Hide()
        end)
        self.button = button
    end
    self:UpdatePosition()
    self:RegisterEvent("UI_SCALE_CHANGED", self.UpdatePosition)
    self:RegisterEvent("DISPLAY_SIZE_CHANGED", self.UpdatePosition)
    self.button:Show()
end

function mod:OnDisable()
    self.active = false
    self:SyncReloadButton()
end

function mod:BuildConfigUI(parent, offset)
    for _, setting in ipairs({
        { "m_utilsMinimapRightClickActivity", "rightClickActivity", "Right-click starts an activity session",
            "Right-click the minimap icon to start an activity session." },
        { "m_utilsMinimapShiftRightClickReload", "shiftRightClickReload", "Shift-right-click reloads the UI",
            "Shift-right-click the minimap icon to reload the UI. Works outside combat." },
    }) do
        local check = CreateFrame("CheckButton", setting[1], parent, "UICheckButtonTemplate")
        local label = _G[setting[1] .. "Text"]
        label:SetText(setting[3])
        check:SetChecked(self.db[setting[2]] ~= false)
        check:SetScript("OnClick", function(button)
            self.db[setting[2]] = button:GetChecked() == true
            if setting[2] == "shiftRightClickReload" then self:SyncReloadButton() end
        end)
        offset = addon:PlaceConfigCheck(parent, offset, check, label, setting[4])
    end
end
