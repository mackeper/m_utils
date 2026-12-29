-- Tabs show which one is open.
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
