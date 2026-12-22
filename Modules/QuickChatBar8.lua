local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

local firstSlot, lastSlot, slotsPerPage = 169, 180, 8
local deadzone = 0.3
local openerName = "m_utilsBar8WheelOpen"
local actionName = "m_utilsBar8WheelConfirm"
local wheelName = "Macro Wheel"
local wheelIcon = "INV_Misc_Gear_01"
_G["BINDING_NAME_CLICK " .. openerName .. ":LeftButton"] = "Open Macro Wheel"

function mod:PickupBar8Wheel()
    self:PickupWheelMacro(wheelName, "/click " .. openerName .. " LeftButton 1", wheelIcon, wheelName, "m Bar 8 Wheel")
end

function mod:CreateBar8Drag(parent, offset)
    local drag = CreateFrame("Button", "m_utilsBar8WheelDrag", parent)
    drag:SetSize(32, 32)
    drag:SetPoint("TOPLEFT", 225, offset - 42)
    local texture = drag:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    texture:SetTexture("Interface\\Icons\\" .. wheelIcon)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    label:SetPoint("LEFT", drag, "RIGHT", 8, 0)
    label:SetText(wheelName)
    drag:RegisterForDrag("LeftButton")
    local function PickupMacroWheel() self:PickupBar8Wheel() end
    drag:SetScript("OnDragStart", PickupMacroWheel)
    drag:SetScript("OnClick", PickupMacroWheel)
end

function mod:RefreshBar8Settings()
    if not self.bar8Settings then return end
    local locked = InCombatLockdown()
    self.bar8Settings.status:SetText(locked and "Action Bar 8 cannot be edited in combat."
        or "Drag spells, items, or macros here. Drag an action to move or remove it.")
    for _, button in ipairs(self.bar8Settings.buttons) do
        local texture = C_ActionBar and C_ActionBar.GetActionTexture
            and C_ActionBar.GetActionTexture(button.actionSlot)
        button.icon:SetTexture(texture)
        button.icon:SetDesaturated(locked)
    end
end

function mod:CreateBar8Settings(parent, offset)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT", 24, offset - 110)
    frame:SetSize(750, 200)
    frame.buttons = {}
    frame.status = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.status:SetPoint("TOPLEFT", 0, 0)
    frame.status:SetWidth(740)
    frame.status:SetJustifyH("LEFT")

    for i = 1, lastSlot - firstSlot + 1 do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(44, 44)
        button:SetPoint("TOPLEFT", (i - 1) * 52, -32)
        button.actionSlot = firstSlot + i - 1
        button:RegisterForDrag("LeftButton")
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetPoint("CENTER")
        button.icon:SetSize(34, 34)
        local number = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        number:SetPoint("TOP", button, "BOTTOM", 0, -4)
        number:SetText(tostring(i))
        button:SetScript("OnDragStart", function(clicked)
            if InCombatLockdown() or type(PickupAction) ~= "function" then return end
            PickupAction(clicked.actionSlot)
            self:RefreshBar8Settings()
        end)
        local function Place(clicked)
            if InCombatLockdown() or type(PlaceAction) ~= "function"
                or type(GetCursorInfo) ~= "function" or not GetCursorInfo() then return end
            PlaceAction(clicked.actionSlot)
            self:RefreshBar8Settings()
        end
        button:SetScript("OnReceiveDrag", Place)
        button:SetScript("OnClick", Place)
        button:SetScript("OnEnter", function(clicked)
            if GameTooltip and type(HasAction) == "function" and HasAction(clicked.actionSlot) then
                GameTooltip:SetOwner(clicked, "ANCHOR_RIGHT")
                GameTooltip:SetAction(clicked.actionSlot)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        frame.buttons[i] = button
    end
    frame:SetScript("OnShow", function() self:RefreshBar8Settings() end)
    frame:SetScript("OnEvent", function() if frame:IsShown() then self:RefreshBar8Settings() end end)
    frame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:Hide()
    self.bar8Settings = frame
end

local closeSnippet = [[
    self:ClearBindings()
    self:SetAttribute("open", false)
    local action = self:GetFrameRef("action")
    action:SetAttribute("type", nil)
    action:SetAttribute("action", nil)
    self:CallMethod("DisplayChanged", ...)
]]

local controlSnippet = [[
    if not down or not self:GetAttribute("enabled") then return end
    if button == "LeftButton" then
        if self:GetAttribute("open") then
            self:RunAttribute("close")
            return
        end
        self:SetAttribute("page", 0)
        self:SetAttribute("open", true)
        local action = self:GetFrameRef("action")
        self:SetBindingClick(true, "PAD1", action, "LeftButton")
        self:SetBindingClick(true, "PADRSTICK", action, "LeftButton")
        self:SetBindingClick(true, "PADLTRIGGER", self, "Previous")
        self:SetBindingClick(true, "PADRTRIGGER", self, "Next")
        self:SetBindingClick(true, "PAD2", self, "Cancel")
        self:SetBindingClick(true, "ESCAPE", self, "Cancel")
    elseif not self:GetAttribute("open") then
        return
    elseif button == "Cancel" then
        self:RunAttribute("close")
        return
    elseif button == "Previous" then
        self:SetAttribute("page", 0)
    elseif button == "Next" then
        self:SetAttribute("page", 1)
    else
        return
    end
    self:CallMethod("DisplayChanged")
]]

local confirmSnippet = ([[
    if down then return false end
    self:SetAttribute("type", nil)
    if not control:GetAttribute("open") then return false end
    local state = GetGamePadState()
    local stick = state and state.sticks and state.sticks[control:GetAttribute("right-stick-index")]
    if not stick or stick.len < %s then return false end
    local turns = math.atan2(stick.x, stick.y) / (2 * math.pi)
    local wedge = math.floor(turns * %d + 0.5) %% %d
    local slot = %d + control:GetAttribute("page") * %d + wedge
    if slot > %d or not HasAction(slot) then return false end
    self:SetAttribute("action", slot)
    self:SetAttribute("type", "action")
    return nil, true
]]):format(tostring(deadzone), slotsPerPage, slotsPerPage, firstSlot, slotsPerPage, lastSlot)

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function PreviewSlot(stick, page)
    if not stick or stick.len < deadzone then return end
    local turns = atan2(stick.x, stick.y) / (2 * math.pi)
    local wedge = math.floor(turns * slotsPerPage + 0.5) % slotsPerPage
    return firstSlot + page * slotsPerPage + wedge
end

local function RefreshStickIndex(owner)
    if InCombatLockdown() then return end
    local rawIndex, cameraIndex
    if C_GamePad and C_GamePad.StickIndexToConfigName then
        local index = 0
        while true do
            local name = C_GamePad.StickIndexToConfigName(index)
            if not name then break end
            if name == "Right" or name == "RightStick" then rawIndex = index + 1 end
            if name == "Camera" then cameraIndex = index + 1 end
            index = index + 1
        end
    end
    owner:SetAttribute("right-stick-index", rawIndex or cameraIndex)
end

local function CreateDisplay(owner)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(560, 650)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:Hide()
    mod:CreateWheelStickReceiver(frame, function() return true end)

    local wheel = frame:CreateTexture(nil, "BACKGROUND")
    wheel:SetAtlas("gamepad-radial-menu-wheelbg", true)
    wheel:SetPoint("CENTER")
    local highlight = frame:CreateTexture(nil, "ARTWORK")
    highlight:SetAtlas("gamepad-radial-menu-selected", true)
    highlight:Hide()

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    mod:EnlargeWheelText(title)
    title:SetPoint("TOP", 0, -24)
    local details = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mod:EnlargeWheelText(details)
    details:SetPoint("CENTER")
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mod:EnlargeWheelText(hint)
    hint:SetPoint("BOTTOM", 0, 25)

    local icons = {}
    for wedge = 1, slotsPerPage do
        local icon = frame:CreateTexture(nil, "OVERLAY")
        local x, y = mod:GetWheelPosition(wedge)
        icon:SetPoint("CENTER", frame, "CENTER", x, y)
        icon:SetSize(44, 44)
        icons[wedge] = icon
    end

    local previewSlot
    local function RefreshPreview()
        local state = C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.GetDeviceMappedState()
        local stick = state and state.sticks and state.sticks[owner:GetAttribute("right-stick-index")]
        if not owner:GetAttribute("open") then
            -- The action is complete, but the visible wheel still blocks camera input.
            if not stick or stick.len == 0 then frame:Hide() end
            return
        end
        local page = owner:GetAttribute("page")
        local slot = PreviewSlot(stick, page)
        if slot and (slot > lastSlot or not C_ActionBar.GetActionTexture(slot)) then slot = nil end
        if slot == previewSlot then return end
        previewSlot = slot
        if not slot then
            highlight:Hide()
            details:SetText("")
            return
        end
        local wedge = slot - firstSlot - page * slotsPerPage + 1
        local x, y = mod:GetWheelPosition(wedge)
        highlight:ClearAllPoints()
        highlight:SetPoint("CENTER", wheel, "CENTER", x, y)
        highlight:SetRotation(-math.pi - (wedge - 1) * 2 * math.pi / slotsPerPage)
        highlight:Show()
        details:SetText("Slot " .. (slot - firstSlot + 1))
    end

    frame:SetScript("OnUpdate", RefreshPreview)
    frame.Refresh = function()
        local page = owner:GetAttribute("page")
        title:SetText(wheelName .. "  ·  Page " .. (page + 1) .. " / 2")
        hint:SetText("Right stick: select   LT / RT: page   A / R3: use   B: close")
        for wedge, icon in ipairs(icons) do
            local slot = firstSlot + page * slotsPerPage + wedge - 1
            icon:SetTexture(slot <= lastSlot and C_ActionBar.GetActionTexture(slot) or nil)
        end
        RefreshPreview()
    end
    frame.WaitForCenter = function() hint:SetText("Release the right stick") end
    return frame
end

function mod:EnableBar8Prototype()
    if not self.bar8Owner then
        local owner = CreateFrame("Button", openerName, UIParent, "SecureHandlerClickTemplate")
        local action = CreateFrame("Button", actionName, UIParent, "SecureActionButtonTemplate")
        for _, button in ipairs({ owner, action }) do
            button:SetSize(1, 1)
            button:SetPoint("CENTER")
            button:EnableMouse(false)
            button:RegisterForClicks("AnyDown", "AnyUp")
        end
        action:SetAttribute("useOnKeyDown", false)
        owner:SetFrameRef("action", action)
        owner:SetAttribute("close", closeSnippet)
        owner:SetAttribute("_onclick", controlSnippet)
        owner:WrapScript(action, "OnClick", confirmSnippet, [[control:RunAttribute("close", true)]])
        local frame = CreateDisplay(owner)
        self.bar8Owner, self.bar8Display = owner, frame
        owner.DisplayChanged = function(_, confirmed)
            if owner:GetAttribute("open") then
                self.display:Hide()
                frame:Refresh()
                frame:Show()
            elseif confirmed then
                frame:WaitForCenter()
            else
                frame:Hide()
            end
        end
    end
    local owner = self.bar8Owner
    owner:SetAttribute("enabled", true)
    RefreshStickIndex(owner)
    for _, event in ipairs({ "GAME_PAD_ACTIVE_CHANGED", "GAME_PAD_CONFIGS_CHANGED", "PLAYER_REGEN_ENABLED" }) do
        self:RegisterEvent(event, function() RefreshStickIndex(owner) end)
    end
    self:RegisterEvent("ACTIONBAR_SLOT_CHANGED", function()
        if owner:GetAttribute("open") then self.bar8Display:Refresh() end
    end)
end

function mod:DisableBar8Prototype()
    local owner = self.bar8Owner
    if not owner then return end
    owner:SetAttribute("enabled", false)
    owner:SetAttribute("open", false)
    ClearOverrideBindings(owner)
    local action = owner:GetFrameRef("action")
    action:SetAttribute("type", nil)
    action:SetAttribute("action", nil)
    self.bar8Display:Hide()
end
