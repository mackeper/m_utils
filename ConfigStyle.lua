local addon = _G.m_utils
if not addon then return end

local unpack = unpack or table.unpack
local GOLD, GRAY, PICKED = { 1, 0.82, 0 }, { 0.72, 0.76, 0.78 }, { 1, 0.90, 0.55 }

local function CreateLabel(button)
    local label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    button:SetFontString(label)
    return label
end

-- LockHighlight and UnlockHighlight mark the open tab, as on any button.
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
    CreateLabel(dropdown):SetPoint("LEFT", 34, 0)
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
