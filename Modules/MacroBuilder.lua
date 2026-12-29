local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_macro")

-- Canonical gameplay commands for Classic Era, not chat/emotes or Lua/console
-- execution. Arguments (spell/item names, slot numbers, etc.) stay editable.
local groups = {
    { name = "Spells and items", kind = "command", blocks = {
        "#showtooltip", "#show", "/cast", "/castsequence", "/castrandom", "/use", "/userandom",
        "/stopcasting", "/stopspelltarget", "/cancelaura", "/cancelform", "/stopmacro", "/cqs",
    } },
    { name = "Attacking and targeting", kind = "command", blocks = {
        "/startattack", "/stopattack", "/target", "/targetexact", "/cleartarget",
        "/targetlasttarget", "/targetlastenemy", "/targetlastfriend", "/targetenemy",
        "/targetenemyplayer", "/targetfriend", "/targetfriendplayer", "/targetparty", "/targetraid", "/assist",
    } },
    { name = "Pet commands", kind = "command", blocks = {
        "/petattack", "/petattack [@pettarget,noexists]", "/petfollow", "/petstay", "/petpassive", "/petdefensive", "/petaggressive",
        "/petautocaston", "/petautocastoff", "/petautocasttoggle", "/petdismiss",
    } },
    { name = "Equipment, action bars, and movement", kind = "command", blocks = {
        "/equip", "/equipslot", "/changeactionbar", "/swapactionbar", "/click",
        "/dismount", "/follow", "/ping", "/sit", "/stand",
    } },
    { name = "Target conditions", kind = "condition", blocks = {
        "[@target]", "[@mouseover]", "[@player]", "[@pet]", "[@targettarget]", "[@cursor]",
        "[@party1]", "[@party2]", "[@party3]", "[@party4]",
    } },
    { name = "Conditions", kind = "condition", blocks = {
        "[help]", "[harm]", "[exists]", "[noexists]", "[dead]", "[nodead]", "[combat]", "[nocombat]",
        "[mod:shift]", "[mod:ctrl]", "[mod:alt]", "[nomod]", "[btn:1]", "[btn:2]",
        "[stance:1]", "[nostance]", "[stealth]", "[nostealth]", "[channeling]", "[nochanneling]",
        "[mounted]", "[nomounted]", "[swimming]", "[noswimming]",
        "[pet]", "[nopet]", "[group:party]", "[group:raid]", "[nogroup]",
        "[equipped:Shields]", "[equipped:Two-Hand]", "[indoors]", "[outdoors]",
    } },
    { name = "Sequence and fallback syntax", kind = "text", blocks = {
        "reset=target", "reset=combat", "reset=target/combat", "reset=5", ",", ";", "[]", "!",
    } },
}

local descriptions = {
    ["#showtooltip"] = "Shows the spell/item tooltip and icon. Leave the name empty to infer it from the macro.\nExample: #showtooltip Holy Light",
    ["#show"] = "Chooses the macro's spell/item icon without requesting its full tooltip.\nExample: #show Holy Light",
    ["/cast"] = "Casts the named spell, subject to normal targeting, cooldown, and resource rules.\nExample: /cast Holy Light",
    ["/castsequence"] = "Advances through a spell/item list, one successful step per press. An unusable step can stop progress; it is not a one-click rotation.\nExample: /castsequence reset=target Seal of Righteousness, Judgement",
    ["/castrandom"] = "Chooses from a comma-separated spell list. Does not intelligently select an available spell or bypass cooldowns.\nExample: /castrandom Spell One, Spell Two",
    ["/use"] = "Uses an item by name or an equipment slot number.\nExample: /use 13 (top trinket slot)",
    ["/userandom"] = "Chooses from a comma-separated item list. Does not select the best usable item.\nExample: /userandom Item One, Item Two",
    ["/stopcasting"] = "Stops your current cast or channel. Often placed before an urgent spell.",
    ["/stopspelltarget"] = "Cancels a pending spell-targeting cursor without casting it.",
    ["/cancelaura"] = "Removes a named buff that you are allowed to cancel.\nExample: /cancelaura Blessing of Protection",
    ["/cancelform"] = "Leaves your current shapeshift form when it can be canceled.",
    ["/stopmacro"] = "Stops processing the remaining macro lines when its conditions match.\nExample: /stopmacro [dead]",
    ["/cqs"] = "Cancels a spell queued to cast next. Unlike /stopcasting, this does not stop the spell already being cast.",
    ["/startattack"] = "Starts your melee auto-attack against the selected enemy. Does not cast a spell.",
    ["/stopattack"] = "Stops your auto-attack.",
    ["/target"] = "Selects a unit by name; partial name matches may be accepted.\nExample: /target Hogger",
    ["/targetexact"] = "Selects a unit using its exact name rather than a partial match.\nExample: /targetexact Hogger",
    ["/cleartarget"] = "Clears your current target.",
    ["/targetlasttarget"] = "Returns to your previous target.",
    ["/targetlastenemy"] = "Selects your last enemy target.",
    ["/targetlastfriend"] = "Selects your last friendly target.",
    ["/targetenemy"] = "Cycles through nearby enemy targets, like Tab targeting.",
    ["/targetenemyplayer"] = "Cycles through nearby enemy player targets rather than enemy NPCs.",
    ["/targetfriend"] = "Cycles through nearby friendly targets.",
    ["/targetfriendplayer"] = "Cycles through nearby friendly player targets.",
    ["/targetparty"] = "Cycles through party-member targets.",
    ["/targetraid"] = "Cycles through raid-member targets.",
    ["/assist"] = "Targets the target of the named unit, or your current target if no name is given.\nExample: /assist Tankname",
    ["/petattack"] = "Orders your pet to attack the target. Requires an active pet and a valid enemy.",
    ["/petattack [@pettarget,noexists]"] = "Orders your pet to attack only when it has no target.",
    ["/petfollow"] = "Orders your pet to return and follow you.",
    ["/petstay"] = "Orders your pet to stay at its current position.",
    ["/petpassive"] = "Sets your pet to passive so it does not automatically retaliate.",
    ["/petdefensive"] = "Sets your pet to defensive so it retaliates when you or the pet are attacked.",
    ["/petaggressive"] = "Sets your pet to aggressive so it can attack nearby enemies automatically. Use carefully.",
    ["/petautocaston"] = "Enables autocasting for a named pet ability that supports it.\nExample: /petautocaston Firebolt",
    ["/petautocastoff"] = "Disables autocasting for a named pet ability.\nExample: /petautocastoff Firebolt",
    ["/petautocasttoggle"] = "Toggles autocasting for a named pet ability.\nExample: /petautocasttoggle Firebolt",
    ["/petdismiss"] = "Dismisses your current pet. You may need to call or summon it again afterward.",
    ["/equip"] = "Equips a named item using normal WoW rules. Can bind an unbound item; this is NOT a bound-only Best-equipment macro.\nExample: /equip Item Name",
    ["/equipslot"] = "Equips a named item into a numbered equipment slot (16 = main hand, 17 = off hand). Can bind unbound items.\nExample: /equipslot 16 Item Name",
    ["/changeactionbar"] = "Switches your main action bar to the specified page.\nExample: /changeactionbar 2",
    ["/swapactionbar"] = "Toggles your main action bar between two specified pages.\nExample: /swapactionbar 1 2",
    ["/click"] = "Clicks a named UI button, subject to WoW's protected-action and macro restrictions.\nExample: /click ActionButton1",
    ["/dismount"] = "Dismounts you. Does not choose or summon a mount.",
    ["/follow"] = "Follows a named player, or your current target if no name is given.\nExample: /follow Playername",
    ["/ping"] = "Sends a gameplay ping, subject to the client's ping rules.\nExample: /ping [@target,exists] Ping",
    ["/sit"] = "Makes your character sit down.",
    ["/stand"] = "Makes your character stand up.",
    ["[@target]"] = "Directs the action at your current target without changing it.",
    ["[@mouseover]"] = "Directs the action at the unit under your mouse, including supported unit frames, without changing your target.",
    ["[@player]"] = "Directs the action at yourself.",
    ["[@pet]"] = "Directs the action at your own pet; this does not order the pet to cast.",
    ["[@targettarget]"] = "Directs the action at your current target's target.",
    ["[@cursor]"] = "Places a ground-targeted spell at the cursor position without a separate targeting click. Does not select the unit under the cursor.",
    ["[@party1]"] = "Directs the action at the first other party member. Party numbering does not include you.",
    ["[@party2]"] = "Directs the action at the second other party member. Party numbering does not include you.",
    ["[@party3]"] = "Directs the action at the third other party member. Party numbering does not include you.",
    ["[@party4]"] = "Directs the action at the fourth other party member. Party numbering does not include you.",
    ["[help]"] = "Matches when the selected unit is friendly and can be assisted. Does not check health or spell range.",
    ["[harm]"] = "Matches when the selected unit is an enemy you can attack. Does not check spell range.",
    ["[exists]"] = "Matches when the selected unit exists.",
    ["[noexists]"] = "Matches when the selected unit does not exist.",
    ["[dead]"] = "Matches when the selected unit is dead.",
    ["[nodead]"] = "Matches when the selected unit is not dead. Combine with exists, help, or harm when a real unit is required.",
    ["[combat]"] = "Matches while you are in combat.",
    ["[nocombat]"] = "Matches while you are out of combat.",
    ["[mod:shift]"] = "Matches while Shift is held when pressing the macro. A conflicting keybind can intercept the key first.",
    ["[mod:ctrl]"] = "Matches while Ctrl is held when pressing the macro. A conflicting keybind can intercept the key first.",
    ["[mod:alt]"] = "Matches while Alt is held when pressing the macro. A conflicting keybind can intercept the key first.",
    ["[nomod]"] = "Matches when none of Shift, Ctrl, or Alt is held.",
    ["[btn:1]"] = "Matches a left-click activation. Normal action-bar key activation generally uses button 1.",
    ["[btn:2]"] = "Matches a right-click activation.",
    ["[stance:1]"] = "Matches stance or shapeshift form number 1. Edit the number for your class; it is not a spell ID.",
    ["[nostance]"] = "Matches when you are not in a stance or shapeshift form.",
    ["[stealth]"] = "Matches while you are stealthed.",
    ["[nostealth]"] = "Matches while you are not stealthed.",
    ["[channeling]"] = "Matches while you are channeling a spell. Add a spell name after a colon to check a particular channel.",
    ["[nochanneling]"] = "Matches while you are not channeling a spell. Useful for avoiding an interrupted channel.",
    ["[mounted]"] = "Matches while you are mounted.",
    ["[nomounted]"] = "Matches while you are not mounted.",
    ["[swimming]"] = "Matches while you are swimming.",
    ["[noswimming]"] = "Matches while you are not swimming.",
    ["[pet]"] = "Matches when you have an active pet. Unlike [@pet], this checks a condition rather than selecting the pet as a target.",
    ["[nopet]"] = "Matches when you do not have an active pet.",
    ["[group:party]"] = "Matches while you are in a party.",
    ["[group:raid]"] = "Matches while you are in a raid.",
    ["[nogroup]"] = "Matches while you are not in a party or raid.",
    ["[equipped:Shields]"] = "Matches when you have a shield equipped. Checks equipped gear, not items in your bags.",
    ["[equipped:Two-Hand]"] = "Matches when you have a two-handed weapon equipped. Checks equipped gear, not items in your bags.",
    ["[indoors]"] = "Matches when the game considers your location indoors.",
    ["[outdoors]"] = "Matches when the game considers your location outdoors.",
    ["reset=target"] = "For /castsequence: returns to the first step when you change targets. Put reset=... before the spell list.",
    ["reset=combat"] = "For /castsequence: returns to the first step when you leave combat. Put reset=... before the spell list.",
    ["reset=target/combat"] = "For /castsequence: resets when you change targets OR leave combat. Slashes combine reset triggers.",
    ["reset=5"] = "For /castsequence: resets after 5 seconds of inactivity (not pressing the macro), not 5 seconds after the first cast. Edit the number as needed.",
    [","] = "Separates steps in a sequence/list, or AND conditions inside one bracket group.\nExample: /castsequence Spell One, Spell Two",
    [";"] = "Separates conditional alternatives. WoW uses the first matching alternative, not a spell chosen by availability.\nExample: /cast [help] Holy Light; Judgement",
    ["[]"] = "Adds an always-matching fallback condition group using normal targeting. Adjacent bracket groups are alternatives (OR).\nExample: /cast [@mouseover,help,nodead] [] Holy Light",
    ["!"] = "Goes directly before a toggleable spell's name to prevent repeated presses from toggling it off. Does not bypass cooldowns.\nExample: /cast !Auto Shot",
}

local function Append(text, block, kind)
    if kind == "command" then
        return text:gsub("%s+$", "") .. (text:find("%S") and "\n" or "") .. block .. " "
    end
    if kind == "condition" then
        local start, conditions = text:match("()%[([^%[%]]*)%][ \t]*$")
        if start then
            local value = (conditions ~= "" and conditions .. "," or "") .. block:sub(2, -2)
            return text:sub(1, start - 1) .. "[" .. value .. "] "
        end
        return text .. (text ~= "" and not text:match("%s$") and " " or "") .. block .. " "
    end
    if block == "," or block == ";" then return text:gsub("%s+$", "") .. block .. " " end
    if block == "!" then return text .. block end
    return text .. (text ~= "" and not text:match("%s$") and " " or "") .. block .. " "
end

function mod:BuildMacroBuilderUI(page, offset)
    local width = page:GetWidth() - 30
    local height = page:GetHeight() + offset - 10
    local builder = CreateFrame("Frame", "m_utilsMacroBuilder", page)
    builder:SetPoint("TOPLEFT", 0, offset)
    builder:SetSize(width, height)
    local function Label(name, text, y)
        local label = builder:CreateFontString(name, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", 24, y)
        label:SetWidth(width - 48)
        label:SetJustifyH("LEFT")
        label:SetText(text)
        return label
    end
    local categoryHeight = math.ceil(#groups / 2) * 40 + 34
    local categories = CreateFrame("Frame", "m_utilsMacroBuilderCategories", builder)
    categories:SetPoint("TOPLEFT", 24, -62)
    categories:SetSize(width - 48, categoryHeight - 34)
    Label(nil, "Name (up to 16 characters)", -categoryHeight - 40)
    local name = CreateFrame("EditBox", "m_utilsMacroBuilderName", builder, "InputBoxTemplate")
    name:SetPoint("TOPLEFT", 28, -categoryHeight - 58)
    name:SetSize(width - 52, 24)
    name:SetAutoFocus(false)
    name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    Label(nil, "Macro body", -categoryHeight - 94)
    local counter = builder:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    counter:SetPoint("TOPRIGHT", -24, -categoryHeight - 94)
    local scroll = CreateFrame("ScrollFrame", "m_utilsMacroBuilderBodyScroll", builder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 28, -categoryHeight - 112)
    scroll:SetSize(width - 72, height - categoryHeight - 188)
    local body = CreateFrame("EditBox", "m_utilsMacroBuilderBody", scroll)
    body:SetMultiLine(true)
    body:SetAutoFocus(false)
    body:SetFontObject("GameFontHighlightSmall")
    body:SetSize(scroll:GetWidth(), scroll:GetHeight())
    body:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(body)
    local function UpdateCount()
        local count = #body:GetText()
        counter:SetText(count .. "/255 bytes")
        counter:SetTextColor(count > 255 and 1 or 0.8, count > 255 and 0.2 or 0.8, count > 255 and 0.2 or 0.8)
    end
    body:SetScript("OnTextChanged", UpdateCount)
    local status = Label(nil, "Draft only. Commands obey normal WoW rules; one click cannot bypass the global cooldown.", -height + 30)
    local statusText = status:GetText()
    local mode, revision, selected, creation = "creating", 0
    local picker, save, cancel, grid, gridToggle
    local addButtons = {}
    local function SetStatus(text)
        statusText = text
        local notice = selected and (self:GetManagedConsumableMacroKind(selected.body)
            or self:GetManagedEquipmentMacroKind(selected.body))
        local scope = selected and (selected.index <= (MAX_ACCOUNT_MACROS or 120) and "Account" or "Character")
        status:SetText((scope and ("Editing " .. scope .. " macro. ") or "")
            .. (notice and "Managed macro: its body updates automatically. " or "") .. text)
    end
    local function SetMode(value)
        mode = value
        if value == "creating" then picker:Show(); gridToggle:Show()
        else picker:Hide(); gridToggle:Hide(); grid:Hide() end
        for _, button in ipairs(addButtons) do
            if value == "creating" then button:Show() else button:Hide() end
        end
        if value == "creating" then save:Hide(); cancel:Hide()
        else
            save:Show(); cancel:Show()
            save:SetEnabled(value == "editing")
        end
    end
    local function ExitEdit(message)
        selected = nil
        name:SetText(creation.name)
        body:SetText(creation.body)
        UpdateCount()
        SetMode("creating")
        SetStatus(message or creation.status)
        creation = nil
    end
    local function MarkStale()
        SetMode("stale")
        SetStatus("Macro changed. Cancel and select it again.")
    end
    builder:RegisterEvent("UPDATE_MACROS")
    builder:SetScript("OnEvent", function(_, event)
        if event ~= "UPDATE_MACROS" then return end
        revision = revision + 1
        if mode == "editing" then MarkStale() end
    end)
    picker = CreateFrame("DropdownButton", "m_utilsMacroBuilderExisting", builder, "WowStyle1DropdownTemplate")
    picker:SetPoint("TOPLEFT", 24, -22)
    picker:SetSize(width - 152, 28)
    picker:SetDefaultText("Edit Existing")
    local function IsCurrent(snapshot, capturedRevision)
        if revision ~= capturedRevision then
            SetStatus("Macro list changed. Reopen Edit Existing.")
            return false
        end
        local liveName, liveIcon, liveBody = GetMacroInfo(snapshot.index)
        if liveName ~= snapshot.name or liveIcon ~= snapshot.icon or (liveBody or "") ~= snapshot.body then
            SetStatus("Macro list changed. Reopen Edit Existing.")
            return false
        end
        return true
    end
    local function SelectExisting(snapshot, capturedRevision)
        if mode ~= "creating" or not IsCurrent(snapshot, capturedRevision) then return end
        local accountLimit = MAX_ACCOUNT_MACROS or 120
        local slot = snapshot.index <= accountLimit and snapshot.index or snapshot.index - accountLimit
        creation = { name = name:GetText(), body = body:GetText(), status = statusText }
        selected = snapshot
        name:SetText(snapshot.name)
        body:SetText(snapshot.body)
        UpdateCount()
        SetMode("editing")
        SetStatus("Slot " .. slot .. ".")
    end
    addon:SetConfigMenu(picker, function(_, root)
        root:SetScrollMode(260)
        local capturedRevision = revision
        local macros = self:GetExistingMacros()
        for _, snapshot in ipairs(macros) do
            local label = "|T" .. tostring(snapshot.icon or 134400) .. ":16:16|t " .. snapshot.label
            root:CreateButton(label, function() SelectExisting(snapshot, capturedRevision) end)
        end
        if #macros == 0 then root:CreateButton("No existing macros.", function() end) end
    end)
    gridToggle = addon:CreateButton("action", "m_utilsMacroBuilderGridToggle", builder)
    gridToggle:SetPoint("TOPRIGHT", -24, -24)
    gridToggle:SetSize(96, 24)
    gridToggle:SetText("Icon grid")
    grid = CreateFrame("Frame", "m_utilsMacroBuilderGrid", builder, "BasicFrameTemplateWithInset")
    grid:SetPoint("TOPLEFT", 24, -54)
    grid:SetSize(width - 48, math.min(300, height - 90))
    grid:SetFrameLevel(builder:GetFrameLevel() + 10)
    local gridTitle = grid:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    gridTitle:SetPoint("TOPLEFT", 14, -8)
    gridTitle:SetText("Select an existing macro")
    local closeGrid = addon:CreateButton("action", nil, grid)
    closeGrid:SetPoint("TOPRIGHT", -8, -5)
    closeGrid:SetSize(54, 22)
    closeGrid:SetText("Close")
    closeGrid:SetScript("OnClick", function() grid:Hide() end)
    local gridScroll = CreateFrame("ScrollFrame", nil, grid, "UIPanelScrollFrameTemplate")
    gridScroll:SetPoint("TOPLEFT", 12, -32)
    gridScroll:SetSize(width - 92, math.min(300, height - 90) - 44)
    local gridContent = CreateFrame("Frame", nil, gridScroll)
    gridContent:SetSize(gridScroll:GetWidth(), gridScroll:GetHeight())
    gridScroll:SetScrollChild(gridContent)
    local emptyGrid = gridContent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    emptyGrid:SetPoint("TOPLEFT", 4, -4)
    emptyGrid:SetText("No existing macros.")
    local gridButtons = {}
    addon:RegisterConfigDialog(grid)
    gridToggle:SetScript("OnClick", function()
        if mode ~= "creating" then return end
        if grid:IsShown() then grid:Hide(); return end
        local macros, capturedRevision = self:GetExistingMacros(), revision
        local columns = math.max(1, math.floor(gridScroll:GetWidth() / 44))
        for i, button in ipairs(gridButtons) do button:Hide() end
        for i, snapshot in ipairs(macros) do
            local button = gridButtons[i]
            if not button then
                button = CreateFrame("Button", "m_utilsMacroBuilderGridSlot" .. i, gridContent)
                button:SetSize(36, 36)
                button:RegisterForDrag("LeftButton")
                button.icon = button:CreateTexture(nil, "ARTWORK")
                button.icon:SetAllPoints()
                button.nameLabel = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                button.nameLabel:SetPoint("BOTTOM", 0, 1)
                button.nameLabel:SetWidth(34)
                button.nameLabel:SetJustifyH("CENTER")
                button.nameLabel:SetWordWrap(false)
                button.configHint, button.configClearHint = "Edit", "Put it on a button"
                button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
                button:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(self.macroLabel)
                    GameTooltip:AddLine("Drag to an action bar; click to edit. With a controller, X puts it on a button.",
                        1, 1, 1, true)
                    GameTooltip:Show()
                end)
                button:SetScript("OnLeave", function() GameTooltip:Hide() end)
                gridButtons[i] = button
            end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", (i - 1) % columns * 44, -math.floor((i - 1) / columns) * 44)
            button.icon:SetTexture(snapshot.icon or 134400)
            button.nameLabel:SetText(snapshot.name)
            button.macroLabel = snapshot.label
            button:SetScript("OnClick", function() SelectExisting(snapshot, capturedRevision) end)
            local function CanPickUp()
                if mode ~= "creating" or not grid:IsVisible() then return end
                if not self.enabled then SetStatus("Enable m_macro first."); return end
                if InCombatLockdown() then SetStatus("Cannot pick up macros in combat. Try again afterward."); return end
                return IsCurrent(snapshot, capturedRevision)
            end
            button:SetScript("OnDragStart", function()
                if CanPickUp() then PickupMacro(snapshot.index) end
            end)
            button.configClear = function()
                if not CanPickUp() then return end
                local ok, message = addon:AssignToButton(snapshot.name, function()
                    if not CanPickUp() then return "The macro list changed. Close this and open the icon grid again." end
                    PickupMacro(snapshot.index)
                end)
                if not ok then SetStatus(message) end
            end
            button:Show()
        end
        if #macros == 0 then emptyGrid:Show() else emptyGrid:Hide() end
        gridContent:SetSize(gridScroll:GetWidth(), math.max(gridScroll:GetHeight(), math.ceil(#macros / columns) * 44))
        gridScroll:SetVerticalScroll(0)
        grid:Show()
    end)
    grid:Hide()
    local dropdownWidth = (categories:GetWidth() - 12) / 2
    local categoryDropdowns = {}
    local pendingDropdown, pendingCursor, lastCursor
    body:SetScript("OnEditFocusGained", function(self)
        pendingDropdown, pendingCursor = nil, nil
        lastCursor = self:GetCursorPosition()
    end)
    body:SetScript("OnCursorChanged", function(self)
        if self:HasFocus() then lastCursor = self:GetCursorPosition() end
    end)
    body:SetScript("OnEditFocusLost", function(self)
        pendingDropdown, pendingCursor = nil, nil
        for _, dropdown in ipairs(categoryDropdowns) do
            if dropdown:IsMouseOver() then
                pendingDropdown = dropdown
                pendingCursor = lastCursor or self:GetCursorPosition()
                break
            end
        end
        lastCursor = nil
    end)
    for index, group in ipairs(groups) do
        local dropdown = CreateFrame("DropdownButton", "m_utilsMacroBuilderCategory" .. index,
            categories, "WowStyle1DropdownTemplate")
        categoryDropdowns[index] = dropdown
        dropdown:SetPoint("TOPLEFT", (index - 1) % 2 * (dropdownWidth + 12), -math.floor((index - 1) / 2) * 40)
        dropdown:SetSize(dropdownWidth, 28)
        dropdown:SetDefaultText(group.name)
        dropdown:HookScript("OnLeave", function()
            if pendingDropdown == dropdown then pendingDropdown, pendingCursor = nil, nil end
        end)
        addon:SetConfigMenu(dropdown, function(_, root)
            root:SetScrollMode(260)
            local cursor = pendingDropdown == dropdown and pendingCursor or nil
            pendingDropdown, pendingCursor = nil, nil
            if cursor == nil and body:HasFocus() then cursor = body:GetCursorPosition() end
            for _, block in ipairs(group.blocks) do
                local entry = root:CreateButton(block, function()
                    local original = body:GetText()
                    local prefix = cursor and original:sub(1, cursor) or original
                    local suffix = cursor and original:sub(cursor + 1) or ""
                    local inserted
                    if cursor and suffix ~= "" and group.kind == "command" then
                        inserted = prefix .. (prefix ~= "" and not prefix:match("\n$") and "\n" or "") .. block .. " "
                        if not suffix:match("^\n") then inserted = inserted .. "\n" end
                    else
                        inserted = Append(prefix, block, group.kind)
                    end
                    local text = inserted .. suffix
                    if #text > 255 then
                        SetStatus("That block would exceed 255 bytes. Edit the body before appending more.")
                        return
                    end
                    body:SetText(text)
                    body:SetCursorPosition(#inserted)
                    body:SetFocus()
                    UpdateCount()
                    SetStatus((block == "/equip" or block == "/equipslot")
                        and "Manual equipment commands can bind items. Only predefined Best equipment macros enforce bound-only selection."
                        or "Inserted " .. block .. ". Edit arguments in the body before adding the macro.")
                end)
                entry:SetTooltip(function(tooltip)
                    tooltip:SetText(block)
                    tooltip:AddLine(descriptions[block], 1, 1, 1, true)
                    tooltip:AddLine(group.kind == "command" and "Select to insert on a new line."
                        or group.kind == "condition" and "Select to insert inline. Consecutive conditions combine with AND."
                        or "Select to insert inline. Edit arguments in the macro body.", 0.7, 0.7, 0.7, true)
                end)
            end
        end)
    end
    local addWidth = (width - 64) / 2
    for i, scope in ipairs({ "account", "character" }) do
        local button = addon:CreateButton("primary", "m_utilsMacroBuilderAdd" .. (i == 1 and "Account" or "Character"), builder)
        button:SetPoint("TOPLEFT", 28 + (i - 1) * (addWidth + 12), -height + 64)
        button:SetSize(addWidth, 24)
        button:SetText("Add to " .. scope)
        addButtons[i] = button
        local function Add(add)
            if mode ~= "creating" then return end
            local _, message = add(self, scope, name:GetText(), body:GetText())
            SetStatus(message)
            self:Print(message)
        end
        button:SetScript("OnClick", function() Add(self.AddMacroToCursor) end)
        button.configHint = "Add and put on a button"
        button.configActivate = function() Add(self.AddMacroToButton) end
    end
    save = addon:CreateButton("primary", "m_utilsMacroBuilderSave", builder)
    save:SetPoint("TOPLEFT", 28, -height + 64)
    save:SetSize(addWidth, 24)
    save:SetText("Save Changes")
    save:SetScript("OnClick", function()
        if mode ~= "editing" then return end
        local before = revision
        SetMode("saving")
        local _, message, outcome = self:SaveExistingMacro(selected, name:GetText(), body:GetText())
        if outcome == "saved" or outcome == "unchanged" then
            ExitEdit(message)
            self:Print(message)
        elseif outcome == "stale" or outcome == "unverified" then
            SetMode("stale")
            SetStatus(message)
        elseif revision ~= before then
            MarkStale()
        else
            SetMode("editing")
            SetStatus(message)
        end
    end)
    cancel = addon:CreateButton("action", "m_utilsMacroBuilderCancel", builder)
    cancel:SetPoint("TOPLEFT", 28 + addWidth + 12, -height + 64)
    cancel:SetSize(addWidth, 24)
    cancel:SetText("Cancel")
    cancel:SetScript("OnClick", function()
        if mode == "editing" or mode == "stale" then ExitEdit() end
    end)
    SetMode("creating")
    name:SetText("")
    body:SetText("")
    UpdateCount()
    return builder
end
