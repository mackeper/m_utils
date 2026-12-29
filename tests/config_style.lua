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

-- A menu dropdown builds its list each time it opens, and closes with its page.
local page, chosen, entries = CreateFrame("Frame", nil, UIParent), nil, { "One", "Two", "Three" }
local dialogs = addon.configDialogs
addon.configDialogs = page
local dropdown = addon:CreateMenuDropdown(nil, page, {}, function(_, root)
    for _, name in ipairs(entries) do
        root:CreateButton(name, function() chosen = name end):SetTooltip(function(tooltip) tooltip:SetText(name) end)
    end
end)
addon.configDialogs = dialogs
local list = dropdown.list
dropdown:SetSize(300, 28)
dropdown.scripts.OnClick(dropdown)
assert(list:IsShown() and list.buttons[3]:IsShown() and list.buttons[3].text == "Three" and list.buttons[1].scripts.OnEnter)
list.buttons[2].scripts.OnClick(list.buttons[2])
assert(chosen == "Two" and not list:IsShown())
entries = { "Four" }
dropdown.scripts.OnClick(dropdown)
assert(list.buttons[1].text == "Four" and not list.buttons[2]:IsShown(), "The list kept old entries")
page:Hide()
assert(not list:IsShown(), "The list stayed open without its page")
entries = {}
for i = 1, 40 do entries[i] = "Entry " .. i end
page:Show()
dropdown.scripts.OnClick(dropdown)
assert(list.height < 300 and list.content.height > 1000, "A long list does not scroll")
page:Hide()

-- Blizzard menus and popups run the Gamepad UI's focus code. Driving them from here taints it, and the client then blocks
-- targeting and the action bars in m_utils' name until a reload.
for line in io.lines("m_utils.toc") do
    local path = line:match("^([^#].*%.lua)%s*$")
    if path then
        local file = assert(io.open((path:gsub("\\", "/"))))
        local source = file:read("a")
        file:close()
        for _, call in ipairs({ '"DropdownButton"', "DropdownTemplate", "SetupMenu", "MenuUtil", "UIDropDownMenu_",
            "StaticPopup_Show", "StaticPopup_Hide", "inviteAccepted" }) do
            assert(not source:find(call, 1, true), path .. " uses " .. call .. ", which taints the Gamepad UI")
        end
    end
end
