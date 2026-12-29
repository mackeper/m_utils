local addon = _G.m_utils
if not addon then return end

local unpack = unpack or table.unpack
local GOLD, GRAY, PICKED = { 1, 0.82, 0 }, { 0.72, 0.76, 0.78 }, { 1, 0.90, 0.55 }

local function CreateLabel(button)
    local label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    button:SetFontString(label)
    return label
end

-- LockHighlight and UnlockHighlight mark the open or picked one, as on any button.
local function PaintSelection(button, paint)
    local lock, unlock = button.LockHighlight, button.UnlockHighlight
    function button:LockHighlight() lock(self); paint(true) end
    function button:UnlockHighlight() unlock(self); paint(false) end
    paint(false)
end

-- A tab that switches the page: plain text, the open one gold and underlined.
function addon:CreateTab(name, parent)
    local tab = CreateFrame("Button", name, parent)
    local label = CreateLabel(tab)
    label:SetPoint("CENTER")
    local hover = tab:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.07)
    local underline = tab:CreateTexture(nil, "ARTWORK")
    underline:SetPoint("BOTTOMLEFT")
    underline:SetPoint("BOTTOMRIGHT")
    underline:SetHeight(3)
    underline:SetColorTexture(unpack(GOLD))
    PaintSelection(tab, function(on)
        label:SetTextColor(unpack(on and GOLD or GRAY))
        if on then underline:Show() else underline:Hide() end
    end)
    return tab
end

-- The line a row of tabs stands on. Without a width it runs across the page.
function addon:PlaceTabLine(page, y, width)
    local line = page:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y)
    line:SetSize(width or page:GetWidth() - 32, 1)
    line:SetColorTexture(1, 1, 1, 0.18)
end

-- A tab below another row of tabs: a flat box, the open one red like the selected feature.
function addon:CreateSubTab(name, parent)
    local tab = CreateFrame("Button", name, parent)
    local label = CreateLabel(tab)
    label:SetPoint("CENTER")
    local hover = tab:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.07)
    local fill = tab:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    PaintSelection(tab, function(on)
        label:SetTextColor(unpack(on and PICKED or GRAY))
        if on then fill:SetColorTexture(0.55, 0.16, 0.08, 0.65) else fill:SetColorTexture(1, 1, 1, 0.06) end
    end)
    return tab
end

local function SetBox(frame)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
end

-- What a button does decides its look:
--   primary  what the page is for, such as Save: gold
--   action   anything else you can do: gray
--   danger   removes or resets something: red edge
--   choice   one of several, the picked one red like the selected feature
--   slot     holds an icon, the picked one with a gold edge
--   row      an entry in a list: no box, text on the left
local LOOKS = {
    primary = { fill = { 0.80, 0.58, 0.14 }, edge = { 1, 0.84, 0.42 }, text = { 0.10, 0.06, 0 } },
    action = { fill = { 0.19, 0.23, 0.25 }, edge = { 0.52, 0.60, 0.63 }, text = { 1, 1, 1 } },
    danger = { fill = { 0.17, 0.10, 0.10 }, edge = { 0.66, 0.25, 0.20 }, text = { 1, 0.62, 0.55 } },
    choice = { fill = { 0.10, 0.13, 0.14 }, edge = { 0.26, 0.31, 0.33 }, text = { 0.80, 0.83, 0.84 },
        pickedFill = { 0.45, 0.13, 0.07 }, pickedEdge = { 0.85, 0.50, 0.20 }, pickedText = PICKED },
    slot = { fill = { 0.03, 0.04, 0.05 }, edge = { 0.38, 0.44, 0.46 }, text = { 1, 1, 1 },
        pickedFill = { 0.30, 0.20, 0.03 }, pickedEdge = GOLD, pickedText = { 1, 1, 1 } },
    row = { text = { 0.92, 0.93, 0.93 }, pickedText = PICKED },
}

function addon:CreateButton(look, name, parent)
    local colors = LOOKS[look]
    local button = CreateFrame("Button", name, parent, "BackdropTemplate")
    local label = CreateLabel(button)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetPoint("TOPLEFT", 3, -3)
    hover:SetPoint("BOTTOMRIGHT", -3, 3)
    hover:SetColorTexture(1, 1, 1, 0.12)
    button:SetPushedTextOffset(1, -1)
    button:SetScript("OnEnable", function() button:SetAlpha(1) end)
    button:SetScript("OnDisable", function() button:SetAlpha(0.4) end)
    local fill
    if colors.fill then
        SetBox(button)
        label:SetPoint("CENTER")
    else
        label:SetPoint("LEFT", 10, 0)
        label:SetPoint("RIGHT", -10, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        fill = button:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        fill:SetColorTexture(0.55, 0.16, 0.08, 0.65)
    end
    if look == "primary" then label:SetShadowColor(0, 0, 0, 0) end -- dark text
    local function Paint(on)
        label:SetTextColor(unpack(on and colors.pickedText or colors.text))
        if fill then
            if on then fill:Show() else fill:Hide() end
        else
            button:SetBackdropColor(unpack(on and colors.pickedFill or colors.fill))
            button:SetBackdropBorderColor(unpack(on and colors.pickedEdge or colors.edge))
        end
    end
    if colors.pickedText then PaintSelection(button, Paint) else Paint(false) end
    return button
end

local function CreateIcon(button, size)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("LEFT", 8, 0)
    icon:SetSize(size, size)
    return icon
end

-- A dropdown with an icon, its name, what is chosen in it, and an arrow. Its list is a frame of CreateListRow entries;
-- opening one closes the others in the same group, and so does a click elsewhere.
function addon:CreateDropdown(name, parent, group)
    local dropdown = CreateFrame("Button", name, parent, "BackdropTemplate")
    SetBox(dropdown)
    dropdown:SetBackdropColor(0.09, 0.12, 0.13, 1)
    dropdown.icon = CreateIcon(dropdown, 18)
    dropdown.label = CreateLabel(dropdown)
    dropdown.label:SetPoint("LEFT", 34, 0)
    dropdown.choice = dropdown:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    dropdown.choice:SetPoint("RIGHT", -30, 0)
    local arrow = dropdown:CreateTexture(nil, "ARTWORK")
    arrow:SetPoint("RIGHT", -9, 0)
    arrow:SetSize(14, 14)
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow") -- points right
    local hover = dropdown:CreateTexture(nil, "HIGHLIGHT")
    hover:SetPoint("TOPLEFT", 3, -3)
    hover:SetPoint("BOTTOMRIGHT", -3, 3)
    hover:SetColorTexture(1, 1, 1, 0.07)

    local list = CreateFrame("Frame", name and name .. "List", addon.configDialogs, "BackdropTemplate")
    list:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, 2)
    SetBox(list)
    list:SetBackdropColor(0.05, 0.07, 0.08, 1)
    list:SetBackdropBorderColor(unpack(GOLD))
    list:EnableMouse(true)
    self:RegisterConfigDialog(list)
    dropdown.list = list
    group[#group + 1] = list

    local function Paint(open)
        arrow:SetRotation(open and math.pi / 2 or -math.pi / 2)
        if open then dropdown:SetBackdropBorderColor(unpack(GOLD))
        else dropdown:SetBackdropBorderColor(0.40, 0.47, 0.50) end
    end
    list:Hide()
    Paint(false)
    list:SetScript("OnShow", function() Paint(true) end)
    list:SetScript("OnHide", function() Paint(false) end)
    list:SetScript("OnEvent", function()
        if list:IsShown() and not list:IsMouseOver() and not dropdown:IsMouseOver() then list:Hide() end
    end)
    list:RegisterEvent("GLOBAL_MOUSE_DOWN")
    dropdown:SetScript("OnClick", function()
        local open = not list:IsShown()
        for _, other in ipairs(group) do other:Hide() end
        if open then list:Show() end
    end)
    return dropdown
end

-- Fills a list's scrolling content from a menu generator, which calls root:CreateButton(text, callback) for each entry and
-- may give the entry a tooltip with SetTooltip.
function addon:FillMenu(menu, dropdown, rowStep)
    local owner, width, count = self, menu.content:GetWidth(), 0
    local root = {}
    function root:CreateButton(text, callback)
        count = count + 1
        local button = menu.buttons[count]
        if not button then
            button = owner:CreateButton("row", nil, menu.content)
            button:SetPoint("TOPLEFT", 3, -3 - (count - 1) * rowStep)
            menu.buttons[count] = button
        end
        button:SetSize(width - 6, 26)
        button:SetText(text)
        button:SetScript("OnClick", function() menu:Hide(); callback() end)
        button:SetScript("OnEnter", nil)
        button:SetScript("OnLeave", nil)
        button:Show()
        local entry = {}
        function entry:SetTooltip(fill)
            button:SetScript("OnEnter", function()
                GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                fill(GameTooltip)
                GameTooltip:Show()
            end)
            button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return entry
    end
    dropdown.configMenu(dropdown, root)
    for i = count + 1, #menu.buttons do menu.buttons[i]:Hide() end
    menu.content:SetSize(width, math.max(1, count * rowStep + 6))
    menu.scroll:SetVerticalScroll(0)
end

-- A dropdown whose entries come from a menu generator each time it opens. Blizzard's own dropdowns must not be used:
-- opening one from an addon taints the Gamepad UI, which then blocks targeting and the action bars until a reload.
function addon:CreateMenuDropdown(name, parent, group, generator)
    local dropdown = self:CreateDropdown(name, parent, group)
    dropdown.icon:Hide()
    dropdown.label:ClearAllPoints()
    dropdown.label:SetPoint("LEFT", 10, 0)
    dropdown.label:SetPoint("RIGHT", -28, 0)
    dropdown.label:SetJustifyH("LEFT")
    dropdown.label:SetWordWrap(false)
    dropdown.configMenu = generator
    local list = dropdown.list
    list:SetClampedToScreen(true)
    list.buttons = {}
    list.scroll = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
    list.scroll:SetPoint("TOPLEFT", 6, -6)
    list.content = CreateFrame("Frame", nil, list.scroll)
    list.scroll:SetScrollChild(list.content)
    list:HookScript("OnShow", function()
        local width = math.max(dropdown:GetWidth(), 270)
        list.content:SetSize(width - 36, 1)
        self:FillMenu(list, dropdown, 26)
        local height = math.min(list.content:GetHeight(), 260)
        list.scroll:SetSize(width - 36, height)
        list:SetSize(width, height + 12)
    end)
    dropdown:HookScript("OnHide", function() list:Hide() end)
    return dropdown
end

function addon:CreateListRow(name, parent)
    local row = CreateFrame("Button", name, parent)
    row.icon = CreateIcon(row, 20)
    local label = CreateLabel(row)
    label:SetPoint("LEFT", 36, 0)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local fill = row:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.55, 0.16, 0.08, 0.65)
    function row:SetPicked(on)
        label:SetTextColor(unpack(on and PICKED or { 0.92, 0.93, 0.93 }))
        if on then fill:Show() else fill:Hide() end
    end
    row:SetPicked(false)
    return row
end
