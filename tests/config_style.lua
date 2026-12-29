-- Tabs show which one is open, and buttons which one is picked.
local addon = ...
for _, create in ipairs({ "CreateTab", "CreateSubTab" }) do
    local tab = addon[create](addon, nil, UIParent)
    local function Color() return table.concat(tab.fontString.textColor, " ") end
    local closed = Color()
    tab:LockHighlight()
    assert(tab.highlighted and Color() ~= closed, create .. " does not show the open tab")
    tab:UnlockHighlight()
    assert(not tab.highlighted and Color() == closed, create .. " still looks open")
end
for look, pickable in pairs({ primary = false, action = false, danger = false, choice = true, row = true }) do
    local button = addon:CreateButton(look, nil, UIParent)
    local function Color() return table.concat(button.fontString.textColor, " ") end
    local before = Color()
    button:LockHighlight()
    assert((Color() ~= before) == pickable, look .. " button shows its selection wrongly")
    button.scripts.OnDisable(button)
    assert(button.alpha < 1, look .. " button does not look disabled")
    button.scripts.OnEnable(button)
    assert(button.alpha == 1)
end
