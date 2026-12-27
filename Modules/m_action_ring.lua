local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_action_ring",
    description = "Cycle a fixed action bar in a ring, then click an action or confirm the selected action.",
    defaultEnabled = true,
    requiresOutOfCombat = true,
})

-- Only these secure snippets choose/execute actions. The movable display below
-- is deliberately unprotected and cannot write back a selected action.
local closeSnippet = [[
    local key = self:GetAttribute("confirm-key")
    if key then self:ClearBinding(key) end
    self:ClearBinding("ESCAPE")
    for i = 1, 12 do
        self:GetFrameRef("mouse" .. i):Hide()
    end
    self:SetAttribute("open", false)
    self:SetAttribute("selected", 0)
    local action = self:GetFrameRef("action")
    action:SetAttribute("type", nil)
    action:SetAttribute("action", nil)
    self:CallMethod("DisplayChanged")
]]

local cycleSnippet = [[
    if not down then return end
    if button == "Cancel" then
        self:RunAttribute("close")
        return
    end
    local offset = self:GetAttribute("offset")
    local selected = self:GetAttribute("open") and self:GetAttribute("selected") or 0
    local found
    for step = 1, 12 do
        local index = (selected + step - 1) % 12 + 1
        if HasAction(offset + index) then
            found = index
            break
        end
    end
    if not found then
        self:RunAttribute("close")
        return
    end
    self:SetAttribute("selected", found)
    self:GetFrameRef("action"):SetAttribute("action", offset + found)
    self:SetAttribute("open", true)
    local key = self:GetAttribute("confirm-key")
    if key then self:SetBindingClick(true, key, self:GetFrameRef("action"), "LeftButton") end
    self:SetBindingClick(true, "ESCAPE", self, "Cancel")
    for i = 1, 12 do
        self:GetFrameRef("mouse" .. i):Show()
    end
    self:CallMethod("DisplayChanged")
]]

local confirmSnippet = [[
    if down then return false end
    local selected = control:GetAttribute("selected")
    if not control:GetAttribute("open") or not selected or selected == 0 then return false end
    local slot = control:GetAttribute("offset") + selected
    if HasAction(slot) then
        self:SetAttribute("type", "action")
        self:SetAttribute("action", slot)
    else
        self:SetAttribute("type", nil)
    end
    return nil, true
]]

local mouseSnippet = [[
    if down or button ~= "LeftButton" or not control:GetAttribute("open") then return false end
    local slot = control:GetAttribute("offset") + self:GetAttribute("position")
    if not HasAction(slot) then return false end
    self:SetAttribute("type", "action")
    self:SetAttribute("action", slot)
    return nil, true
]]

local modifiers = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
local radius = 112 * 1.2
-- Preserve the original six source pages. Blizzard's visible bars 7/8 use
-- pages 14/15; pages 7/8 are reserved for stance actions.
local barOffsets = { 0, 12, 24, 36, 48, 60, 156, 168 }

function mod:InitSettings()
    if not self.db.bar then self.db.bar = 1 end
    if self.db.positionLocked == nil then self.db.positionLocked = true end
    self.db.position = self.db.position or { x = 0, y = 0 }
end

function mod:CanConfigure()
    if InCombatLockdown() then
        self:Print("Change action ring settings outside combat.")
        return false
    end
    return true
end

function mod:CreateControls()
    if self.owner then return end
    self.owner = CreateFrame("Button", "m_utilsActionRingCycle", UIParent, "SecureHandlerClickTemplate")
    self.owner:SetSize(1, 1)
    self.owner:SetPoint("CENTER")
    self.owner:EnableMouse(false)
    self.owner:RegisterForClicks("AnyDown", "AnyUp")
    self.action = CreateFrame("Button", "m_utilsActionRingConfirm", UIParent, "SecureActionButtonTemplate")
    self.action:SetSize(1, 1)
    self.action:SetPoint("CENTER")
    self.action:EnableMouse(false)
    self.action:RegisterForClicks("AnyDown", "AnyUp")
    -- Keep the confirm override until release so the original key-up action
    -- cannot fire after the ring closes.
    self.action:SetAttribute("useOnKeyDown", false)
    self.owner:SetFrameRef("action", self.action)
    self.owner:SetAttribute("close", closeSnippet)
    self.owner:SetAttribute("_onclick", cycleSnippet)
    self.owner:WrapScript(self.action, "OnClick", confirmSnippet, [[
        control:RunAttribute("close")
    ]])
    self.mouseButtons = {}
    for i = 1, 12 do
        local button = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
        button:SetSize(48, 48)
        button:SetFrameStrata("DIALOG")
        button:SetFrameLevel(100)
        button:EnableMouse(true)
        button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
        button:SetAttribute("useOnKeyDown", false)
        button:SetAttribute("position", i)
        button:Hide()
        self.owner:SetFrameRef("mouse" .. i, button)
        self.owner:WrapScript(button, "OnClick", mouseSnippet, [[
            control:RunAttribute("close")
        ]])
        self.mouseButtons[i] = button
    end
    self.owner.DisplayChanged = function() self:RefreshDisplay() end
end

function mod:DisplayPosition()
    local x, y = self.db.position.x, self.db.position.y
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if width > 0 and height > 0 then
        local maxX, maxY = math.max(0, width / 2 - 186), math.max(0, height / 2 - 186)
        x, y = math.max(-maxX, math.min(maxX, x)), math.max(-maxY, math.min(maxY, y))
    end
    return x, y
end

function mod:PositionMouseButtons()
    local x, y = self:DisplayPosition()
    -- Protected targets stay fixed and map directly to their displayed slots.
    for i, button in ipairs(self.mouseButtons) do
        local angle = -math.pi / 2 - (i - 1) * math.pi / 6
        button:ClearAllPoints()
        button:SetPoint("CENTER", UIParent, "CENTER",
            x + radius * math.cos(angle), y + radius * math.sin(angle))
    end
end

function mod:CreateDisplay()
    if self.display then return end
    local ring = self:TrackFrame(CreateFrame("Frame", "m_utilsActionRing", UIParent))
    self.display = ring
    ring:SetSize(372, 372)
    ring:SetFrameStrata("DIALOG")
    ring:SetMovable(true)
    ring:SetClampedToScreen(true)
    ring:EnableMouse(true)
    ring:RegisterForDrag("LeftButton")
    ring:SetScript("OnDragStart", function()
        if not self.db.positionLocked and not InCombatLockdown() then
            self.dragging = true
            self:SyncControls()
            ring:StartMoving()
        end
    end)
    ring:SetScript("OnDragStop", function() self:StopMoving() end)
    ring:SetScript("OnHide", function() self:StopMoving() end)
    ring.title = ring:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ring.title:SetPoint("CENTER", 0, 62)
    ring.title:SetWidth(204)
    ring.help = ring:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ring.help:SetPoint("CENTER", 0, -62)
    ring.help:SetWidth(204)
    for _, text in ipairs({ ring.title, ring.help }) do
        local font, size, flags = text:GetFont()
        if font and size then text:SetFont(font, size * 1.2, flags) end
    end
    ring.arrow = ring:CreateTexture(nil, "OVERLAY")
    ring.arrow:SetTexture("Interface\\AddOns\\m_utils\\Textures\\ActionRingArrow")
    ring.arrow:SetPoint("CENTER")
    ring.arrow:SetSize(48, 48)
    ring.arrow:SetVertexColor(1, 0.75, 0.15)
    self.icons = {}
    for i = 1, 12 do
        local icon = CreateFrame("Frame", nil, ring)
        icon:SetSize(48, 48)
        icon.glow = icon:CreateTexture(nil, "BACKGROUND")
        icon.glow:SetTexture("Interface\\AddOns\\m_utils\\Textures\\ActionRingGlow")
        icon.glow:SetPoint("CENTER")
        icon.glow:SetSize(57.6, 57.6)
        icon.glow:SetVertexColor(1, 0.75, 0.15)
        icon.background = icon:CreateTexture(nil, "BORDER")
        icon.background:SetTexture("Interface\\AddOns\\m_utils\\Textures\\ActionRingCircle")
        icon.background:SetAllPoints()
        icon.background:SetVertexColor(0.06, 0.06, 0.08, 0.9)
        icon.texture = icon:CreateTexture(nil, "ARTWORK")
        icon.texture:SetPoint("CENTER")
        icon.texture:SetSize(40.8, 40.8)
        icon.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        icon.mask = icon:CreateMaskTexture()
        icon.mask:SetTexture("Interface\\AddOns\\m_utils\\Textures\\ActionRingCircle", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        icon.mask:SetAllPoints(icon.texture)
        icon.texture:AddMaskTexture(icon.mask)
        icon.highlight = icon:CreateTexture(nil, "OVERLAY")
        icon.highlight:SetTexture("Interface\\AddOns\\m_utils\\Textures\\ActionRingCircle")
        icon.highlight:SetPoint("CENTER")
        icon.highlight:SetSize(40.8, 40.8)
        icon.highlight:SetVertexColor(1, 0.8, 0.2)
        icon.outline = icon:CreateTexture(nil, "OVERLAY")
        icon.outline:SetTexture("Interface\\AddOns\\m_utils\\Textures\\ActionRingOutline")
        icon.outline:SetAllPoints()
        icon.label = icon:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        icon.label:SetPoint("BOTTOM", 0, 1.2)
        local font, size, flags = icon.label:GetFont()
        if font and size then icon.label:SetFont(font, size * 1.2, flags) end
        icon.label:SetText(i)
        self.icons[i] = icon
    end
    self:LayoutIcons()
    local elapsed = 0
    ring:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 0.1 then
            elapsed = 0
            self:RefreshDisplay()
        end
    end)
    ring:Hide()
end

function mod:StopMoving()
    if not self.dragging then return end
    self.display:StopMovingOrSizing()
    self.dragging = false
    local x, y = self.display:GetCenter()
    local cx, cy = UIParent:GetCenter()
    self.db.position = { x = x - cx, y = y - cy }
    self.display:ClearAllPoints()
    self.display:SetPoint("CENTER", UIParent, "CENTER", x - cx, y - cy)
    if not InCombatLockdown() then self:SyncControls() end
end

function mod:LayoutIcons()
    for i, icon in ipairs(self.icons) do
        local angle = -math.pi / 2 - (i - 1) * math.pi / 6
        icon:ClearAllPoints()
        icon:SetPoint("CENTER", self.display, "CENTER", radius * math.cos(angle), radius * math.sin(angle))
    end
end

function mod:RefreshDisplay()
    if not self.display then return end
    local open = self.owner and self.owner:GetAttribute("open")
    local preview = not self.db.positionLocked and not InCombatLockdown()
    self.display:EnableMouse(preview)
    if not self.active or (not open and not preview) then
        self.display:Hide()
        return
    end
    local selected = open and self.owner:GetAttribute("selected") or 1
    self.display.arrow:SetRotation(-(selected - 1) * math.pi / 6)
    local offset = barOffsets[self.db.bar]
    for i, icon in ipairs(self.icons) do
        local slot = offset + i
        local texture = C_ActionBar.GetActionTexture(slot)
        icon.texture:SetTexture(texture)
        local isSelected = i == selected
        icon.glow:SetAlpha(isSelected and 0.65 or 0)
        icon.highlight:SetAlpha(isSelected and 0.12 or 0)
        if isSelected then
            icon.outline:SetVertexColor(1, 0.8, 0.2)
        else
            icon.outline:SetVertexColor(0.4, 0.4, 0.45)
        end
    end
    self.display.title:SetText("Action Ring\nBar " .. self.db.bar .. " · Slot " .. selected)
    self.display.help:SetText(open and ((self.db.cycleKey or "") .. ": cycle\n"
        .. (self.db.confirmKey and (self.db.confirmKey .. " or click: use\n") or "Click: use\n") .. "Escape: cancel")
        or "Position preview\nDrag to move\nLock in settings")
    self.display:Show()
end

function mod:SyncControls()
    if not self.owner then return end
    self:PositionMouseButtons()
    ClearOverrideBindings(self.owner)
    self.owner:SetAttribute("open", false)
    self.owner:SetAttribute("selected", 0)
    self.owner:SetAttribute("offset", barOffsets[self.db.bar])
    self.owner:SetAttribute("confirm-key", self.db.confirmKey)
    self.action:SetAttribute("type", nil)
    self.action:SetAttribute("action", nil)
    for _, button in ipairs(self.mouseButtons) do button:Hide() end
    if self.active and not self.capturing and not self.dragging and self.db.cycleKey then
        SetOverrideBindingClick(self.owner, true, self.db.cycleKey, "m_utilsActionRingCycle", "Cycle")
    end
    self:RefreshDisplay()
end

function mod:RefreshSettings()
    if not self.bindButtons then return end
    for field, button in pairs(self.bindButtons) do
        button:SetText(self.capturing == field and "Press a key (Escape cancels)" or (self.db[field] or "Click to bind"))
    end
    for i, button in ipairs(self.barButtons) do
        if self.db.bar == i then button:LockHighlight() else button:UnlockHighlight() end
    end
    self.lockButton:SetChecked(self.db.positionLocked)
end

function mod:StopCapture()
    self.capturing = nil
    if self.bindButtons then
        for _, button in pairs(self.bindButtons) do button:EnableKeyboard(false) end
    end
    if not InCombatLockdown() then self:SyncControls() end
    self:RefreshSettings()
end

function mod:SetKey(field, key)
    if not self:CanConfigure() then return false end
    if field ~= "cycleKey" and field ~= "confirmKey" then return false end
    local other = field == "cycleKey" and "confirmKey" or "cycleKey"
    if key and (key == "ESCAPE" or key == self.db[other]) then
        self:Print("Choose different cycle and confirm keys; Escape is reserved for cancel.")
        return false
    end
    self.db[field] = key
    self:StopCapture()
    return true
end

function mod:SetBar(bar)
    if not self:CanConfigure() then return false end
    if type(bar) ~= "number" or not barOffsets[bar] then return false end
    self.db.bar = bar
    self:SyncControls()
    self:RefreshSettings()
    return true
end

function mod:SetLocked(locked)
    if not self:CanConfigure() then return false end
    self:StopMoving()
    self.db.positionLocked = locked == true
    self:RefreshDisplay()
    self:RefreshSettings()
    return true
end

function mod:OnEnable()
    self:InitSettings()
    self.active = true
    self:CreateControls()
    self:CreateDisplay()
    self.display:ClearAllPoints()
    local x, y = self:DisplayPosition()
    self.display:SetPoint("CENTER", UIParent, "CENTER", x, y)
    self:RegisterEvent("PLAYER_REGEN_DISABLED", function(self)
        self:StopMoving()
        self:StopCapture()
        self:RefreshDisplay()
    end)
    self:RegisterEvent("PLAYER_REGEN_ENABLED", function(self) self:SyncControls() end)
    self:SyncControls()
    self:RefreshSettings()
end

function mod:OnDisable()
    self.active = false
    self:StopCapture()
    self:StopMoving()
    self:SyncControls()
end

function mod:BuildConfigUI(parent, offset)
    self:InitSettings()
    self.barButtons, self.bindButtons = {}, {}
    local title = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 24, offset)
    title:SetText("Fixed source bar")
    for i = 1, #barOffsets do
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(245, 28)
        button:SetPoint("TOPLEFT", 24 + ((i - 1) % 3) * 260, offset - 26 - math.floor((i - 1) / 3) * 34)
        button:SetText(string.format("Bar %d · slots %d–%d", i, barOffsets[i] + 1, barOffsets[i] + 12))
        button:SetScript("OnClick", function() self:SetBar(i) end)
        self.barButtons[i] = button
    end
    for i, definition in ipairs({ { "cycleKey", "Open / cycle" }, { "confirmKey", "Confirm / use" } }) do
        local field = definition[1]
        local y = offset - 144 - (i - 1) * 42
        local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        label:SetPoint("TOPLEFT", 24, y - 7)
        label:SetText(definition[2])
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT", 170, y)
        button:SetSize(300, 28)
        button:EnableKeyboard(false)
        button:SetScript("OnClick", function()
            if not self:CanConfigure() then return end
            self:StopCapture()
            self.capturing = field
            self:SyncControls()
            button:EnableKeyboard(true)
            button:SetPropagateKeyboardInput(false)
            self:RefreshSettings()
        end)
        button:SetScript("OnKeyDown", function(_, key)
            if self.capturing ~= field then return end
            if key == "ESCAPE" or InCombatLockdown() then self:StopCapture(); return end
            if modifiers[key] then return end
            key = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
                .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
            self:SetKey(field, key)
        end)
        button:SetScript("OnHide", function() if self.capturing == field then self:StopCapture() end end)
        self.bindButtons[field] = button
        local clear = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        clear:SetPoint("TOPLEFT", 480, y)
        clear:SetSize(90, 28)
        clear:SetText("Clear key")
        clear:SetScript("OnClick", function() self:SetKey(field, nil) end)
    end
    local lock = CreateFrame("CheckButton", "m_utilsActionRingLock", parent, "UICheckButtonTemplate")
    lock:SetPoint("TOPLEFT", 18, offset - 236)
    lock:SetSize(36, 36)
    _G["m_utilsActionRingLockText"]:SetText("Lock ring position")
    lock:SetScript("OnClick", function()
        self:SetLocked(lock:GetChecked())
        self:RefreshSettings()
    end)
    self.lockButton = lock
    local help = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", 24, offset - 288)
    help:SetWidth(parent:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("Assign an open / cycle key to activate the ring; the confirm key is optional. "
        .. "Cycle overrides its normal binding while enabled. Confirm and Escape are borrowed only while open. "
        .. "Closing restores their bindings. Avoid keys borrowed by other addons.\n\n"
        .. "Cycle points the arrow at each action, skipping empty slots. Click an action or release Confirm to use it and close the ring. "
        .. "Normal action restrictions apply; Escape cancels.\n\n"
        .. "Sources 1–6 retain the original fixed slot pages. Sources 7/8 mirror Blizzard action bars 7/8, not stance pages. "
        .. "Slot ranges are shown above. The source never follows stance or page changes.\n\n"
        .. "Unlock for a draggable position preview. Settings save per character. "
        .. "Configure, move, enable or disable outside combat; cycling and confirming remain available in combat.")
    self:RefreshSettings()
end
