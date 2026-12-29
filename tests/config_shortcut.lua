-- The controller shortcut that opens the settings.
local addon = ...
local shortcut, listener, button = addon.ConfigShortcut, m_utilsShortcutListener, m_utilsConfigShortcut
local savedGamePad, savedCombat, savedPad = C_GamePad, InCombatLockdown, addon.ConfigPad
local order = { "PADLTRIGGER", "PADRTRIGGER", "PADFORWARD", "PADBACK", "PADLSHOULDER", "PADPADDLE1" }
local held, activated = {}, 0
C_GamePad = {
    ButtonBindingToIndex = function(name)
        for i, other in ipairs(order) do if other == name then return i - 1 end end
    end,
    GetDeviceMappedState = function()
        local buttons = {}
        for i, name in ipairs(order) do buttons[i] = held[name] == true end
        return { buttons = buttons }
    end,
}
addon.ConfigPad = { SetActive = function(_, active) if active then activated = activated + 1 end end }

-- Holds the first buttons and presses the last. Returns true if the game did not get that press.
local function Press(...)
    local buttons = { ... }
    held = {}
    for _, name in ipairs(buttons) do held[name] = true end
    listener.scripts.OnGamePadButtonDown(listener, buttons[#buttons])
    local used = not listener.propagateKeyboard
    listener.scripts.OnGamePadButtonUp(listener, buttons[#buttons])
    assert(listener.propagateKeyboard, "The game stopped getting presses")
    return used
end

local ok, err = pcall(function()
    m_utilsDB.settingsShortcut = nil
    shortcut:Refresh()
    assert(button.text == "Shortcut: LT + RT + Menu", button.text)
    assert(not Press("PADFORWARD") and not Press("PADLTRIGGER", "PADFORWARD") and not Press("PADLTRIGGER", "PADRTRIGGER"),
        "Part of the shortcut was taken from the game")
    assert(not m_utilsConfigFrame:IsShown())
    assert(Press("PADLTRIGGER", "PADRTRIGGER", "PADFORWARD") and m_utilsConfigFrame:IsShown() and activated == 1)
    assert(Press("PADRTRIGGER", "PADLTRIGGER", "PADFORWARD") and not m_utilsConfigFrame:IsShown())

    -- Combat passes everything on.
    InCombatLockdown = function() return true end
    assert(not Press("PADLTRIGGER", "PADRTRIGGER", "PADFORWARD") and not m_utilsConfigFrame:IsShown())
    InCombatLockdown = savedCombat

    -- Changing it: the buttons in the order they were pressed. One button alone cancels.
    button.scripts.OnClick(button, "LeftButton")
    assert(not shortcut:Capture("PAD1", false) or shortcut.captured, "Letting go of A ended the change")
    assert(shortcut:Capture("PAD2", true) and shortcut:Capture("PAD2", false))
    assert(not shortcut.captured and not m_utilsDB.settingsShortcut)
    button.scripts.OnClick(button, "LeftButton")
    shortcut:Capture("PADLSHOULDER", true)
    shortcut:Capture("PADBACK", true)
    assert(not Press("PADLTRIGGER", "PADRTRIGGER", "PADFORWARD"), "The old shortcut worked while it was being changed")
    shortcut:Capture("PADBACK", false)
    assert(not shortcut:Capture("PADLSHOULDER", false))
    assert(button.text == "Shortcut: LB + View" and #m_utilsDB.settingsShortcut == 2)
    assert(not Press("PADLTRIGGER", "PADRTRIGGER", "PADFORWARD"))
    assert(Press("PADLSHOULDER", "PADBACK") and m_utilsConfigFrame:IsShown())
    assert(Press("PADLSHOULDER", "PADBACK") and not m_utilsConfigFrame:IsShown())
    button.scripts.OnClick(button, "RightButton")
    assert(button.text == "Shortcut: LT + RT + Menu")

    -- Forever Controller Tweaks makes the triggers send other buttons; the shortcut stays on the triggers.
    ForeverControllerTweaks = { Remap = { Outputs = function() return { L2 = "PADPADDLE1", L1 = "PADLTRIGGER" } end } }
    assert(Press("PADPADDLE1", "PADRTRIGGER", "PADFORWARD"))
    assert(not Press("PADLTRIGGER", "PADRTRIGGER", "PADFORWARD"))
    button.scripts.OnClick(button, "LeftButton")
    shortcut:Capture("PADPADDLE1", true)
    shortcut:Capture("PADBACK", true)
    shortcut:Capture("PADBACK", false)
    assert(button.text == "Shortcut: LT + View", button.text)
end)
ForeverControllerTweaks = nil
C_GamePad, InCombatLockdown, addon.ConfigPad = savedGamePad, savedCombat, savedPad
m_utilsDB.settingsShortcut = nil
shortcut:Refresh()
m_utilsConfigFrame:Hide()
assert(ok, err)
