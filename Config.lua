local addon = _G.m_utils
if not addon then return end

-- One list: group tabs on top, and one column of features that unfold in place. The panel on the right explains the
-- feature or setting under the pointer. ConfigPad.lua adds the controller.
local LIST_WIDTH, LIST_HEIGHT = 748, 594
local HEADER_HEIGHT, GAP = 44, 6
local GROUPS = { "Controller", "Combat", "World", "Gold & skills", "Extras" }

-- What the player sees for each module, in list order. height is the room its settings need when unfolded.
local FEATURES = {
    { "m_gamepad", "Controller", "Wheels & Quick Chat", "INV_Misc_Gear_01", 500 },
    { "m_macro", "Controller", "Macros", "INV_Misc_Note_01", 540 },
    { "m_buffs", "Combat", "Buff reminders", "Spell_Holy_WordFortitude", 500 },
    { "m_aggro", "Combat", "Threat", "Ability_Defend", 164 },
    { "m_userinterface", "Combat", "Health & mana", "INV_Potion_54", 254 },
    { "m_map_icon", "World", "Minimap button", "INV_Misc_Map_01", 92 },
    { "m_navigate", "World", "Waypoints", "Ability_Hunter_Pathfinding", 300 },
    { "m_flight", "World", "Flight timer", "Ability_Mount_Wyvern_01", 48 },
    { "m_professions", "Gold & skills", "Fishing & activity sessions", "Trade_Fishing", 470 },
    { "m_stats", "Gold & skills", "Hourly stats", "INV_Misc_Coin_01", 540 },
    { "m_addon_extender", "Extras", "LayerSwap", "Spell_Nature_TimeStop", 100 },
    { "m_taint", "Extras", "Error log", "INV_Misc_Spyglass_01", 48 },
}
local features = {}
for order, info in ipairs(FEATURES) do
    features[info[1]] = { order = order, group = info[2], title = info[3], icon = info[4], height = info[5] }
end

local frame, content, scroll, help
local dialogs = {}
local rows, ordered, groupTabs, groups = {}, {}, {}, {}
local group, expanded

local function Status(mod)
    if not mod.enabled then return "Off" end
    return mod.GetConfigStatus and mod:GetConfigStatus() or "On"
end

-- text defaults to the module's own help; title names the setting under the pointer, if any.
local function ShowHelp(row, title, text)
    if not row then return end
    help.icon:SetTexture("Interface\\Icons\\" .. row.icon)
    help.title:SetText(title or row.title)
    help.text:SetText(text or row.mod.description)
    help.details:SetText(not text and row.mod.configHelp or "")
    local height = 90
    for _, part in ipairs({ help.title, help.text, help.details }) do
        height = height + (part.GetStringHeight and part:GetStringHeight() or 0)
    end
    help.content:SetSize(help.content:GetWidth(), height)
    help.scroll:SetVerticalScroll(0)
end

local function Layout()
    for _, dialog in ipairs(dialogs) do dialog:Hide() end
    local y = 0
    for _, row in ipairs(ordered) do
        if row.group ~= group then
            row.tab:Hide()
            row.page:Hide()
        else
            row.y = y
            row.tab:SetPoint("TOPLEFT", 0, -y)
            row.tab:Show()
            y = y + HEADER_HEIGHT
            local open = row.mod.name == expanded
            row.arrow:SetTexture("Interface\\Buttons\\UI-" .. (open and "Minus" or "Plus") .. "Button-Up")
            if open then
                row.page:SetPoint("TOPLEFT", 0, -y)
                row.page:Show()
                y = y + row.page:GetHeight()
            else
                row.page:Hide()
            end
            y = y + GAP
        end
    end
    content:SetSize(LIST_WIDTH, math.max(1, y))
    for i, tab in ipairs(groupTabs) do
        if groups[i] == group then tab:LockHighlight() else tab:UnlockHighlight() end
    end
    -- An unfolded feature starts at the top of the list, so its settings are in view.
    local top = expanded and rows[expanded].y or 0
    scroll:SetVerticalScroll(math.max(0, math.min(top, y - LIST_HEIGHT)))
    ShowHelp(rows[expanded] or addon:GetConfigRow(1))
end

-- The nth feature of the current group.
function addon:GetConfigRow(index)
    for _, row in ipairs(ordered) do
        if row.group == group then
            index = index - 1
            if index == 0 then return row end
        end
    end
end

-- Unfolds a feature and shows its group. nil folds the current one.
function addon:SelectConfigFeature(name)
    expanded = name
    if name then group = rows[name].group end
    Layout()
end

function addon:SelectConfigGroup(name)
    group = name
    expanded = self:GetConfigRow(1).mod.name
    Layout()
end

function addon:StepConfigGroup(step)
    for i, name in ipairs(groups) do
        if name == group then return self:SelectConfigGroup(groups[(i - 1 + step) % #groups + 1]) end
    end
end

-- Shows text in the help panel while the pointer or the controller is on a control. Call it after setting OnEnter.
function addon:SetConfigHelp(control, title, text)
    control.configHelp = { title = title, text = text }
    control:HookScript("OnEnter", function() self:ShowConfigHelp(control) end)
    control:HookScript("OnLeave", function() self:ShowConfigHelp() end)
end

function addon:ShowConfigHelp(control)
    local info = control and control.configHelp
    ShowHelp(rows[expanded] or self:GetConfigRow(1), info and info.title, info and info.text)
end

-- A setting's row: label left, control right. Returns the y of the next row.
local function PlaceRow(page, y, height, control, label, helpText)
    local width = page:GetWidth()
    local row = page:CreateTexture(nil, "BACKGROUND")
    row:SetPoint("TOPLEFT", page, "TOPLEFT", 4, y)
    row:SetSize(width - 8, height)
    row:SetColorTexture(1, 0.82, 0, 0.10)
    row:Hide()
    local line = page:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", page, "TOPLEFT", 14, y - height)
    line:SetSize(width - 28, 1)
    line:SetColorTexture(1, 1, 1, 0.10)
    label:ClearAllPoints()
    label:SetPoint("LEFT", page, "TOPLEFT", 16, y - height / 2)
    label:SetJustifyH("LEFT")
    label:SetFontObject("GameFontHighlight")
    control.configRow = row
    control:HookScript("OnEnter", function() row:Show() end)
    control:HookScript("OnLeave", function() row:Hide() end)
    if helpText then addon:SetConfigHelp(control, label:GetText(), helpText) end
    return y - height
end

function addon:PlaceConfigCheck(page, y, check, label, helpText)
    check:ClearAllPoints()
    check:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, y - 4)
    check:SetSize(28, 28)
    -- The whole row switches it.
    check:SetHitRectInsets(-(page:GetWidth() - 60), -8, -3, -3)
    return PlaceRow(page, y, 36, check, label, helpText)
end

function addon:PlaceConfigSlider(page, y, slider, label, helpText)
    slider:ClearAllPoints()
    slider:SetPoint("TOPRIGHT", page, "TOPRIGHT", -20, y - 15)
    slider:SetSize(260, 16)
    return PlaceRow(page, y, 46, slider, label, helpText)
end

function addon:ScrollConfigHelp(distance)
    local range = math.max(0, help.content:GetHeight() - help.scroll:GetHeight())
    help.scroll:SetVerticalScroll(math.max(0, math.min(help.scroll:GetVerticalScroll() + distance, range)))
end

-- Dialogs and pop-up lists use addon.configDialogs as parent, because the list would clip them. They close when another
-- feature or tab opens, and take over the controller while open.
function addon:RegisterConfigDialog(dialog)
    dialog.configDialog = true
    dialogs[#dialogs + 1] = dialog
end

-- Dropdowns keep their menu here too, because the controller shows it as a list.
function addon:SetConfigMenu(dropdown, generator)
    dropdown.configMenu = generator
    dropdown:SetupMenu(generator)
end

local function SetEnabled(mod, enabled)
    local ok, err = addon:SetModuleEnabled(mod.name, enabled)
    if not ok then addon.Print(err) end
    addon:NotifyConfig()
end

function addon:ToggleConfigFeature(name)
    SetEnabled(rows[name].mod, not rows[name].mod.enabled)
end

local function BuildRow(index, mod)
    local info = features[mod.name] or {}
    local row = {
        mod = mod, title = info.title or mod.name, icon = info.icon or "INV_Misc_QuestionMark",
        group = info.group or GROUPS[#GROUPS], order = info.order or #FEATURES + index,
    }
    local tab = CreateFrame("Button", "m_utilsConfigTab" .. index, content)
    tab:SetSize(LIST_WIDTH, HEADER_HEIGHT)
    tab.configFeature = mod.name
    tab:SetScript("OnClick", function()
        addon:SelectConfigFeature(expanded ~= mod.name and mod.name or nil)
    end)
    local background = tab:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.16, 0.22, 0.24, 1)
    tab:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local icon = tab:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("LEFT", 8, 0)
    icon:SetSize(30, 30)
    icon:SetTexture("Interface\\Icons\\" .. row.icon)
    row.label = tab:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    row.label:SetPoint("LEFT", 48, 0)
    row.label:SetText(row.title)
    row.status = tab:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.status:SetPoint("RIGHT", -86, 0)
    row.arrow = tab:CreateTexture(nil, "ARTWORK")
    row.arrow:SetPoint("RIGHT", -56, 0)
    row.arrow:SetSize(18, 18)

    local check = CreateFrame("CheckButton", "m_utilsConfigCheck" .. index, tab, "UICheckButtonTemplate")
    check:SetPoint("RIGHT", -12, 0)
    check:SetSize(30, 30)
    -- On a controller, X on the feature does this.
    check.configSkip = true
    check:SetScript("OnClick", function(self)
        SetEnabled(mod, self:GetChecked())
        self:SetChecked(mod.enabled)
    end)
    check:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Turn " .. row.title .. (mod.enabled and " off" or " on"))
        GameTooltip:AddLine("Module: " .. mod.name, 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    check:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local page = CreateFrame("Frame", "m_utilsConfigPage" .. index, content)
    page:SetSize(LIST_WIDTH, info.height or 60)
    page:Hide()
    row.tab, row.check, row.page = tab, check, page
    rows[mod.name] = row
    ordered[#ordered + 1] = row

    local message
    if mod.BuildConfigUI then
        local ok, err = pcall(mod.BuildConfigUI, mod, page, -10)
        if not ok then
            mod:Print("Config error: " .. tostring(err))
            message = "Unable to build module settings. See chat for details."
        end
    else
        message = "Nothing to set up. Just turn it on or off."
    end
    if message then
        local text = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetPoint("TOPLEFT", 16, -16)
        text:SetWidth(LIST_WIDTH - 32)
        text:SetJustifyH("LEFT")
        text:SetText(message)
    end
end

local function BuildHelp()
    help = { scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate") }
    help.scroll:SetPoint("TOPLEFT", 806, -84)
    help.scroll:SetSize(216, LIST_HEIGHT)
    help.content = CreateFrame("Frame", nil, help.scroll)
    help.content:SetSize(216, 1)
    help.scroll:SetScrollChild(help.content)
    help.icon = help.content:CreateTexture(nil, "ARTWORK")
    help.icon:SetPoint("TOPLEFT", 0, 0)
    help.icon:SetSize(48, 48)
    local previous = help.icon
    for _, part in ipairs({
        { "title", "GameFontNormalLarge" }, { "text", "GameFontHighlight" }, { "details", "GameFontHighlightSmall" },
    }) do
        local text = help.content:CreateFontString(nil, "ARTWORK", part[2])
        text:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -12)
        text:SetWidth(212)
        text:SetJustifyH("LEFT")
        help[part[1]], previous = text, text
    end
    help.details:SetTextColor(0.75, 0.80, 0.82)
end

function addon:BuildConfigUI()
    if frame then return frame end

    frame = CreateFrame("Frame", "m_utilsConfigFrame", UIParent, "BackdropTemplate")
    frame:SetSize(1064, 728)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.05, 0.08, 0.09, 0.97)
    frame:SetBackdropBorderColor(0.45, 0.55, 0.58)
    frame:Hide()

    table.insert(UISpecialFrames, "m_utilsConfigFrame")

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 20, -16)
    title:SetText("m_utils")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() frame:Hide() end)

    frame.footer = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.footer:SetPoint("BOTTOMLEFT", 20, 18)

    scroll = CreateFrame("ScrollFrame", "m_utilsConfigScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 18, -84)
    scroll:SetSize(LIST_WIDTH, LIST_HEIGHT)
    content = CreateFrame("Frame", "m_utilsConfigList", scroll)
    content:SetSize(LIST_WIDTH, 1)
    scroll:SetScrollChild(content)
    BuildHelp()

    self.configDialogs = CreateFrame("Frame", nil, frame)
    self.configDialogs:SetSize(854, 650)
    self.configDialogs:SetPoint("CENTER")
    self.configDialogs:SetFrameStrata("DIALOG")
    self.configDialogs:SetFrameLevel(frame:GetFrameLevel() + 50)

    for i, mod in ipairs(self:GetModules()) do BuildRow(i, mod) end
    table.sort(ordered, function(a, b) return a.order < b.order end)

    for _, name in ipairs(GROUPS) do
        for _, row in ipairs(ordered) do
            if row.group == name then groups[#groups + 1] = name; break end
        end
    end
    for i, name in ipairs(groups) do
        local tab = CreateFrame("Button", "m_utilsConfigGroup" .. i, frame, "UIPanelButtonTemplate")
        tab:SetSize(140, 30)
        tab:SetPoint("TOPLEFT", (1064 - #groups * 148 + 8) / 2 + (i - 1) * 148, -42)
        tab:SetText(name)
        tab:SetScript("OnClick", function() self:SelectConfigGroup(name) end)
        groupTabs[i] = tab
    end

    if self.ConfigPad then self.ConfigPad:Attach(frame, content) end
    frame:HookScript("OnShow", function() self:NotifyConfig() end)
    if groups[1] then self:SelectConfigGroup(groups[1]) end
    self:NotifyConfig()
    return frame
end

function addon:NotifyConfig()
    if not frame then return end
    for _, row in ipairs(ordered) do
        local on = row.mod.enabled
        row.check:SetChecked(on)
        row.status:SetText(Status(row.mod))
        row.label:SetTextColor(on and 1 or 0.6, on and 0.82 or 0.6, on and 0 or 0.6)
        row.page:SetAlpha(on and 1 or 0.6)
    end
end

function addon:ToggleConfigUI()
    if not frame then
        self:BuildConfigUI()
    end
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end
