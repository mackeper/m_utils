local addon = _G.m_utils
if not addon then return end

-- Two panes: every feature on the left with its switch, and the selected feature's settings on the right. The search box
-- above the features replaces the settings with a list of matches. ConfigPad.lua adds the controller.
local NAV_WIDTH, PANE_WIDTH, PANE_HEIGHT = 244, 748, 632
local HEADER_HEIGHT, MAX_RESULTS = 76, 16
-- The feature list runs from below the search box to the shortcut button.
local LIST_TOP, LIST_BOTTOM, HEADING_HEIGHT, MAX_ROW_STEP = 40, 602, 26, 36
local GROUPS = { "Controller", "Combat", "World", "Gold & skills", "Extras" }

-- What the player sees for each module, in list order. height is the room its settings need.
local FEATURES = {
    { "m_gamepad", "Controller", "Wheels & Quick Chat", "INV_Misc_Gear_01", 500 },
    { "m_macro", "Controller", "Macros", "INV_Misc_Note_01", 540 },
    { "m_auction", "Controller", "Auction house", "INV_Misc_Coin_02", 48 },
    { "m_buffs", "Combat", "Buff reminders", "Spell_Holy_WordFortitude", 500 },
    { "m_aggro", "Combat", "Threat", "Ability_Defend", 250 },
    { "m_userinterface", "Combat", "Health & mana", "INV_Potion_54", 330 },
    { "m_map_icon", "World", "Minimap button", "INV_Misc_Map_01", 116 },
    { "m_navigate", "World", "Waypoints", "Ability_Hunter_Pathfinding", 540 },
    { "m_flight", "World", "Flight timer", "Ability_Mount_Wyvern_01", 48 },
    { "m_professions", "Gold & skills", "Fishing & activity sessions", "Trade_Fishing", 470 },
    { "m_supplies", "Gold & skills", "Supplies", "INV_Misc_Bag_08", 520 },
    { "m_stats", "Gold & skills", "Hourly stats", "INV_Misc_Coin_01", 540 },
    { "m_addon_extender", "Extras", "LayerSwap", "Spell_Nature_TimeStop", 140 },
    { "m_taint", "Extras", "Error log", "INV_Misc_Spyglass_01", 48 },
}
local features = {}
for order, info in ipairs(FEATURES) do
    features[info[1]] = { order = order, group = info[2], title = info[3], icon = info[4], height = info[5] }
end

local frame, nav, search, content, scroll, header, about, results
local dialogs, settings = {}, {}
local rows, ordered = {}, {}
local selected

local function Status(mod)
    if not mod.enabled then return "Off" end
    return mod.GetConfigStatus and mod:GetConfigStatus() or "On"
end

local function Query()
    return ((search:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Shows the long explanation below the settings. A module calls it after changing its configHelp.
function addon:ShowConfigHelp()
    local row = rows[selected]
    if not row or Query() ~= "" then return end
    local text = row.mod.configHelp or ""
    about.text:SetText(text)
    about.title:SetText(text ~= "" and "Good to know" or "")
    local y = HEADER_HEIGHT + row.page:GetHeight()
    about.title:SetPoint("TOPLEFT", 16, -y - 8)
    local height = text ~= "" and 50 + (about.text.GetStringHeight and about.text:GetStringHeight() or 0) or 0
    content:SetSize(PANE_WIDTH, y + height)
end

local function MatchText(query, text)
    return type(text) == "string" and text:lower():find(query, 1, true) ~= nil
end

-- Every short text on a page, so labels need not be registered to be found.
local function CollectLabels(root, add)
    if not root.GetRegions then return end
    for _, region in ipairs({ root:GetRegions() }) do
        if region:GetObjectType() == "FontString" then
            local text = region:GetText()
            if type(text) == "string" and #text > 2 and #text <= 60 then add(text) end
        end
    end
    for _, child in ipairs({ root:GetChildren() }) do CollectLabels(child, add) end
end

local function FindSettings(query)
    local found = {}
    for _, row in ipairs(ordered) do
        local seen = {}
        local function Add(text)
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if seen[text] then return end
            seen[text] = true
            found[#found + 1] = { row = row, text = text }
        end
        if MatchText(query, row.title) or MatchText(query, row.mod.name) or MatchText(query, row.mod.description) then
            Add(row.title)
        end
        for _, control in ipairs(settings) do
            local info = control.configHelp
            local title = info.label and info.label:GetText() or info.title
            if control.configPage == row.page then
                seen[info.text] = true -- the explanation below the label
                if MatchText(query, title) or MatchText(query, info.text) then Add(title) end
            end
        end
        CollectLabels(row.page, function(text) if MatchText(query, text) then Add(text) end end)
        if #found == 0 or found[#found].row ~= row then
            if MatchText(query, row.mod.configHelp) then Add(row.title) end
        end
    end
    return found
end

local function ShowResults(query)
    local found = FindSettings(query)
    header.icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_02")
    header.title:SetText("Search results")
    header.text:SetText(#found == 0 and "No setting matches. Try another word."
        or #found > MAX_RESULTS and "The first " .. MAX_RESULTS .. " of " .. #found .. ". Type more to narrow it down."
        or "Choose one to open its settings.")
    header.status:SetText("")
    about.title:SetText("")
    about.text:SetText("")
    for i = 1, MAX_RESULTS do
        local button, match = results.buttons[i], found[i]
        if match then
            button.configResult = match.row.mod.name
            button.icon:SetTexture("Interface\\Icons\\" .. match.row.icon)
            button.label:SetText(match.text)
            button.feature:SetText(match.text ~= match.row.title and match.row.title or "")
            button:Show()
        else
            button:Hide()
        end
    end
    results:Show()
    content:SetSize(PANE_WIDTH, HEADER_HEIGHT + results:GetHeight())
end

local function Layout()
    for _, dialog in ipairs(dialogs) do dialog:Hide() end
    local query = Query()
    for _, row in ipairs(ordered) do
        local current = query == "" and row.mod.name == selected
        if current then row.page:Show(); row.tab:LockHighlight(); row.marker:Show()
        else row.page:Hide(); row.tab:UnlockHighlight(); row.marker:Hide() end
    end
    if query == "" then search.placeholder:Show() else search.placeholder:Hide() end
    scroll:SetVerticalScroll(0)
    if query ~= "" then return ShowResults(query) end
    results:Hide()
    local row = rows[selected]
    if not row then return end
    header.icon:SetTexture("Interface\\Icons\\" .. row.icon)
    header.title:SetText(row.title)
    header.text:SetText(row.mod.description)
    header.status:SetText(Status(row.mod))
    addon:ShowConfigHelp()
end

function addon:SelectConfigFeature(name)
    selected = name
    if search:GetText() ~= "" then search:SetText("") end
    search:ClearFocus()
    Layout()
end

function addon:StepConfigFeature(step)
    for i, row in ipairs(ordered) do
        if row.mod.name == selected then
            return self:SelectConfigFeature(ordered[(i - 1 + step) % #ordered + 1].mod.name)
        end
    end
end

-- Where the controller stands in the left pane: the search box while it holds text, otherwise the selected feature.
function addon:GetConfigHome()
    return Query() ~= "" and search or rows[selected].tab
end

-- Explains a control. Controls placed with PlaceConfigCheck or PlaceConfigSlider show the text below their label; others
-- show it as a tooltip. Call it after setting OnEnter.
function addon:SetConfigHelp(control, title, text)
    control.configHelp = { title = title, text = text }
    settings[#settings + 1] = control
    local parent = control:GetParent()
    while parent and not parent.configPage do parent = parent:GetParent() end
    control.configPage = parent
    if control.configRow then return end
    control:HookScript("OnEnter", function()
        GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    control:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A setting's row: label with its explanation left, control right. Returns the row's height.
local function PlaceRow(page, y, control, controlWidth, label, helpText)
    local width = page:GetWidth()
    local textWidth = width - controlWidth - 48
    -- Small text is at most 6.5 wide per character. Rows are placed before the game can measure it.
    local lines = helpText and math.ceil(#helpText * 6.5 / textWidth) or 0
    local height = lines > 0 and 36 + lines * 13 or 40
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
    label:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y - (lines > 0 and 9 or 13))
    label:SetJustifyH("LEFT")
    label:SetFontObject("GameFontHighlight")
    control.configRow = row
    control:HookScript("OnEnter", function() row:Show() end)
    control:HookScript("OnLeave", function() row:Hide() end)
    if helpText then
        local text = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        text:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y - 26)
        text:SetWidth(textWidth)
        text:SetJustifyH("LEFT")
        text:SetTextColor(0.68, 0.72, 0.74)
        text:SetText(helpText)
        addon:SetConfigHelp(control, label:GetText(), helpText)
        control.configHelp.label = label -- a slider's label holds its value
    end
    return height
end

function addon:PlaceConfigCheck(page, y, check, label, helpText)
    local height = PlaceRow(page, y, check, 28, label, helpText)
    local margin = (height - 28) / 2
    check:ClearAllPoints()
    check:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, y - margin)
    check:SetSize(28, 28)
    -- The whole row switches it.
    check:SetHitRectInsets(-(page:GetWidth() - 60), -8, -margin, -margin)
    return y - height
end

function addon:PlaceConfigSlider(page, y, slider, label, helpText)
    local height = PlaceRow(page, y, slider, 260, label, helpText)
    slider:ClearAllPoints()
    slider:SetPoint("TOPRIGHT", page, "TOPRIGHT", -20, y - (height - 16) / 2)
    slider:SetSize(260, 16)
    return y - height
end

function addon:PlaceConfigDropdown(page, y, dropdown, label, helpText)
    local height = PlaceRow(page, y, dropdown, 220, label, helpText)
    dropdown:ClearAllPoints()
    dropdown:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, y - (height - 28) / 2)
    dropdown:SetSize(220, 28)
    return y - height
end

function addon:ScrollConfigPage(distance)
    local range = math.max(0, content:GetHeight() - scroll:GetHeight())
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScroll() + distance, range)))
end

-- Dialogs and pop-up lists use addon.configDialogs as parent, because the settings pane would clip them. They close when
-- another feature opens, and take over the controller while open.
function addon:RegisterConfigDialog(dialog)
    dialog.configDialog = true
    dialogs[#dialogs + 1] = dialog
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
    local tab = CreateFrame("Button", "m_utilsConfigTab" .. index, nav)
    tab:SetSize(NAV_WIDTH, 34)
    tab.configFeature, tab.configNav = mod.name, true
    tab:SetScript("OnClick", function() addon:SelectConfigFeature(mod.name) end)
    tab:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.marker = tab:CreateTexture(nil, "BACKGROUND")
    row.marker:SetAllPoints()
    row.marker:SetColorTexture(0.55, 0.16, 0.08, 0.65)
    local icon = tab:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("LEFT", 6, 0)
    icon:SetSize(26, 26)
    icon:SetTexture("Interface\\Icons\\" .. row.icon)
    row.label = tab:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.label:SetPoint("LEFT", 40, 0)
    row.label:SetWidth(NAV_WIDTH - 76)
    row.label:SetJustifyH("LEFT")
    row.label:SetText(row.title)

    local check = CreateFrame("CheckButton", "m_utilsConfigCheck" .. index, tab, "UICheckButtonTemplate")
    check:SetPoint("RIGHT", -4, 0)
    check:SetSize(26, 26)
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
    page:SetSize(PANE_WIDTH, info.height or 60)
    page:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT)
    page.configPage = true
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
        text:SetWidth(PANE_WIDTH - 32)
        text:SetJustifyH("LEFT")
        text:SetText(message)
    end
end

local function BuildNav()
    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetPoint("TOPLEFT", 5, -5)
    background:SetSize(NAV_WIDTH + 18, 718)
    background:SetColorTexture(0, 0, 0, 0.35)
    nav = CreateFrame("Frame", "m_utilsConfigNav", frame)
    nav:SetPoint("TOPLEFT", 14, -44)
    nav:SetSize(NAV_WIDTH, PANE_HEIGHT)

    search = CreateFrame("EditBox", "m_utilsConfigSearch", nav, "InputBoxTemplate")
    search:SetPoint("TOPLEFT", 10, 0)
    search:SetSize(NAV_WIDTH - 14, 28)
    search:SetAutoFocus(false)
    search:SetText("")
    search.configNav, search.configHint = true, "Type"
    search.placeholder = search:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    search.placeholder:SetPoint("LEFT", 2, 0)
    search.placeholder:SetTextColor(0.55, 0.60, 0.62)
    search.placeholder:SetText("Search all settings")
    if addon.ConfigShortcut then
        addon.ConfigShortcut:CreateButton(nav, NAV_WIDTH):SetPoint("TOPLEFT", 0, -LIST_BOTTOM - 4)
    end
    search:SetScript("OnTextChanged", Layout)
    search:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    -- Escape first clears the search; again, it closes the window.
    search:SetScript("OnEscapePressed", function(box) box:SetText(""); box:ClearFocus() end)
end

local function BuildPane()
    scroll = CreateFrame("ScrollFrame", "m_utilsConfigScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 276, -44)
    scroll:SetSize(PANE_WIDTH, PANE_HEIGHT)
    content = CreateFrame("Frame", "m_utilsConfigPane", scroll)
    content:SetSize(PANE_WIDTH, 1)
    scroll:SetScrollChild(content)

    header = { icon = content:CreateTexture(nil, "ARTWORK") }
    header.icon:SetPoint("TOPLEFT", 16, -4)
    header.icon:SetSize(48, 48)
    header.title = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    header.title:SetPoint("TOPLEFT", 78, -6)
    header.title:SetWidth(PANE_WIDTH - 300)
    header.title:SetJustifyH("LEFT")
    header.text = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    header.text:SetPoint("TOPLEFT", 78, -30)
    header.text:SetWidth(PANE_WIDTH - 100)
    header.text:SetJustifyH("LEFT")
    header.text:SetTextColor(0.75, 0.80, 0.82)
    header.status = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    header.status:SetPoint("TOPRIGHT", -20, -10)
    header.status:SetWidth(200)
    header.status:SetJustifyH("RIGHT")
    local line = content:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT", 14, 8 - HEADER_HEIGHT)
    line:SetSize(PANE_WIDTH - 28, 1)
    line:SetColorTexture(1, 0.82, 0, 0.25)

    about = { title = content:CreateFontString(nil, "ARTWORK", "GameFontNormal") }
    about.text = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    about.text:SetPoint("TOPLEFT", about.title, "BOTTOMLEFT", 0, -8)
    about.text:SetWidth(PANE_WIDTH - 40)
    about.text:SetJustifyH("LEFT")
    about.text:SetTextColor(0.75, 0.80, 0.82)

    results = CreateFrame("Frame", "m_utilsConfigResults", content)
    results:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT)
    results:SetSize(PANE_WIDTH, MAX_RESULTS * 34)
    results:Hide()
    results.buttons = {}
    for i = 1, MAX_RESULTS do
        local button = CreateFrame("Button", nil, results)
        button:SetPoint("TOPLEFT", 10, -(i - 1) * 34)
        button:SetSize(PANE_WIDTH - 20, 32)
        button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        button.configHint = "Open"
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetPoint("LEFT", 6, 0)
        button.icon:SetSize(24, 24)
        button.label = button:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        button.label:SetPoint("LEFT", 40, 0)
        button.feature = button:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        button.feature:SetPoint("RIGHT", -10, 0)
        button:SetScript("OnClick", function() addon:SelectConfigFeature(button.configResult) end)
        results.buttons[i] = button
    end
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

    BuildNav()
    BuildPane()

    self.configDialogs = CreateFrame("Frame", nil, frame)
    self.configDialogs:SetSize(854, 650)
    self.configDialogs:SetPoint("CENTER")
    self.configDialogs:SetFrameStrata("DIALOG")
    self.configDialogs:SetFrameLevel(frame:GetFrameLevel() + 50)

    for i, mod in ipairs(self:GetModules()) do BuildRow(i, mod) end
    table.sort(ordered, function(a, b) return a.order < b.order end)

    local used, headings = {}, 0
    for _, row in ipairs(ordered) do
        if not used[row.group] then used[row.group], headings = true, headings + 1 end
    end
    local step = math.min(MAX_ROW_STEP,
        math.floor((LIST_BOTTOM - LIST_TOP - headings * HEADING_HEIGHT) / math.max(1, #ordered)))
    local y = LIST_TOP
    for _, name in ipairs(GROUPS) do
        local heading
        for _, row in ipairs(ordered) do
            if row.group == name then
                if not heading then
                    heading = nav:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                    heading:SetPoint("TOPLEFT", 6, -y - 8)
                    heading:SetText(name)
                    heading:SetTextColor(0.62, 0.68, 0.70)
                    y = y + HEADING_HEIGHT
                end
                row.tab:SetPoint("TOPLEFT", 0, -y)
                row.tab:SetHeight(step - 2)
                y = y + step
            end
        end
    end

    if self.ConfigPad then self.ConfigPad:Attach(frame, nav, content) end
    frame:HookScript("OnShow", function() self:NotifyConfig() end)
    if ordered[1] then self:SelectConfigFeature(ordered[1].mod.name) end
    self:NotifyConfig()
    return frame
end

function addon:NotifyConfig()
    if not frame then return end
    for _, row in ipairs(ordered) do
        local on = row.mod.enabled
        row.check:SetChecked(on)
        if row.mod.name == selected and Query() == "" then header.status:SetText(Status(row.mod)) end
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
