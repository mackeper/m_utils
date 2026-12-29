local addon = _G.m_utils
if not addon then return end

-- Opens the settings with a controller: hold some buttons, press the last one. It is not a key binding, because the
-- triggers are not modifier keys in the game's controller interface, so no binding can ask for them. A frame sees every
-- press instead and passes all but the shortcut on. Only outside combat, because passing on cannot be changed in it.
-- The keyboard has a normal binding, Open settings, in Bindings.xml.
local shortcut = {}
addon.ConfigShortcut = shortcut

BINDING_NAME_MUTILS_SETTINGS = "Open settings"

local DEFAULT = { "PADLTRIGGER", "PADRTRIGGER", "PADFORWARD" }
local NAMES = {
    PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLTRIGGER = "LT",
    PADRTRIGGER = "RT", PADLSTICK = "L3", PADRSTICK = "R3", PADFORWARD = "Menu", PADBACK = "View", PADSOCIAL = "Share",
    PADSYSTEM = "Home", PADDUP = "Up", PADDDOWN = "Down", PADDLEFT = "Left", PADDRIGHT = "Right",
    PADPADDLE1 = "Paddle 1", PADPADDLE2 = "Paddle 2", PADPADDLE3 = "Paddle 3", PADPADDLE4 = "Paddle 4",
}
-- Forever Controller Tweaks can make a shoulder or trigger send another button. The shortcut follows the one you hold.
local TWEAKS = { PADLSHOULDER = "L1", PADRSHOULDER = "R1", PADLTRIGGER = "L2", PADRTRIGGER = "R2" }

local function Outputs()
    local remap = _G.ForeverControllerTweaks and _G.ForeverControllerTweaks.Remap
    return remap and remap.Outputs and remap.Outputs() or {}
end

local function Sent(button) return Outputs()[TWEAKS[button]] or button end

local function Held(button)
    local outputs = Outputs()
    for physical, code in pairs(TWEAKS) do
        if outputs[code] == button then return physical end
    end
    return button
end

-- The buttons in order; the last one is the press.
function shortcut:Get()
    local saved = m_utilsDB and m_utilsDB.settingsShortcut
    return type(saved) == "table" and #saved > 1 and saved or DEFAULT
end

local function Describe(buttons)
    local names = {}
    for i, button in ipairs(buttons) do names[i] = NAMES[button] or button end
    return table.concat(names, " + ")
end

-- The label of the button the player holds, and whether a button is down, both from the button the game gets.
function shortcut.Name(button) return NAMES[Held(button)] or button end

function shortcut.IsDown(button)
    local state = C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.GetDeviceMappedState()
    local index = state and state.buttons and C_GamePad.ButtonBindingToIndex(button)
    return index and state.buttons[index + 1] or false
end

function shortcut:Matches(button)
    local buttons = self:Get()
    if button ~= Sent(buttons[#buttons]) then return false end
    for i = 1, #buttons - 1 do
        if not self.IsDown(Sent(buttons[i])) then return false end
    end
    return true
end

function shortcut:Refresh()
    if not self.button then return end
    local text = "Shortcut: " .. Describe(self:Get())
    if self.captured then
        text = #self.captured > 0 and Describe(self.captured) or "Hold the buttons, let go"
    end
    self.button:SetText(text)
end

function shortcut:StopCapture()
    self.captured = nil
    self:Refresh()
end

-- While the shortcut is being changed, every controller press goes here. Returns true if it was used.
function shortcut:Capture(button, down)
    local captured = self.captured
    if not captured then return false end
    button = Held(button)
    local known
    for _, other in ipairs(captured) do known = known or other == button end
    if down then
        if not known then captured[#captured + 1] = button end
        self:Refresh()
    elseif known then
        -- One button alone would be lost to the game, so it only cancels.
        if #captured > 1 then m_utilsDB.settingsShortcut = captured end
        self:StopCapture()
    end
    return true
end

function shortcut:CreateButton(parent, width)
    local button = addon:CreateButton("action", "m_utilsConfigShortcut", parent)
    button:SetSize(width, 26)
    button.configNav, button.configHint, button.configClearHint = true, "Change", "Default"
    button.configClear = function()
        m_utilsDB.settingsShortcut = nil
        self:StopCapture()
    end
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then return button.configClear() end
        self.captured = not self.captured and {} or nil
        self:Refresh()
    end)
    button:SetScript("OnHide", function() self:StopCapture() end)
    addon:SetConfigHelp(button, "Controller shortcut",
        "Opens and closes this window outside combat: hold the first buttons, then press the last. Click to change it, "
        .. "right-click for the default. For a keyboard key, bind Open settings in WoW's key bindings under m_utils.")
    self.button = button
    self:Refresh()
    return button
end

local listener = CreateFrame("Frame", "m_utilsShortcutListener", UIParent)
if not listener.EnableGamePadButton then return end
listener:EnableGamePadButton(true)
listener:SetPropagateKeyboardInput(true)
listener:SetScript("OnGamePadButtonDown", function(self, button)
    if InCombatLockdown() then return end
    local mine = not shortcut.captured and shortcut:Matches(button)
    self:SetPropagateKeyboardInput(not mine)
    if not mine then return end
    addon:ToggleConfigUI()
    -- Start with a selection, since a controller opened it.
    if m_utilsConfigFrame:IsShown() then addon.ConfigPad:SetActive(true) end
end)
listener:SetScript("OnGamePadButtonUp", function(self)
    if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end
end)
-- Combat lockdown starts after this event.
listener:RegisterEvent("PLAYER_REGEN_DISABLED")
listener:SetScript("OnEvent", function(self) if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end end)
