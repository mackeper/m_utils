local addon = _G.m_utils
if not addon then return end
local mod = addon:GetModule("m_macro")

local header = "m_utils macros v1"

local function EncodeField(text)
    return (text:gsub("[%%:|%c]", function(char)
        return ("%%%02X"):format(char:byte())
    end))
end

local function DecodeField(text)
    if text:gsub("%%%x%x", ""):find("%%") then return nil end
    return (text:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end))
end

local function EncodeMacros(macros)
    local lines = { header }
    for _, macro in ipairs(macros) do
        lines[#lines + 1] = table.concat({
            macro.scope, tostring(macro.icon or 134400), EncodeField(macro.name), EncodeField(macro.body),
        }, ":")
    end
    return table.concat(lines, "\n")
end

local function DecodeMacros(text)
    local limit = (MAX_ACCOUNT_MACROS or 120) + (MAX_CHARACTER_MACROS or 18)
    -- Each record fits in 1024 bytes even with all fields escaped.
    if #text > #header + 2 + limit * 1024 then return nil, "Macro export is too large." end
    text = text:gsub("\r\n", "\n")
    local first, records = text:match("^([^\n]*)\n(.*)$")
    if first ~= header then return nil, "Paste text from the m_macro Export tab." end
    if records:sub(-1) ~= "\n" then records = records .. "\n" end

    local macros = {}
    for line in records:gmatch("([^\n]*)\n") do
        if #macros >= limit then return nil, "Macro export has too many entries." end
        local scope, iconText, nameText, bodyText = line:match("^([a-z]+):(%d+):([^:]*):([^:]*)$")
        if scope ~= "account" and scope ~= "character" then
            return nil, "Invalid macro entry " .. (#macros + 1) .. "."
        end
        local icon = tonumber(iconText)
        local name, body = DecodeField(nameText), DecodeField(bodyText)
        local validLength, length = pcall(strlenutf8 or string.len, name or "")
        if not name or not validLength or length < 1 or length > 16 or #name > 64 or name:find("%c")
            or not body or #body > 255 or body:find("%z") or not icon or icon < 1 or icon > 4294967295 then
            return nil, "Invalid macro entry " .. (#macros + 1) .. "."
        end
        macros[#macros + 1] = { scope = scope, icon = icon, name = name, body = body }
    end
    return macros
end

function mod:BuildMacroTransferUI(page, offset)
    local width, height = page:GetWidth() - 48, page:GetHeight() + offset - 16
    local listWidth, listHeight = 290, height - 144
    local textLeft, textWidth = listWidth + 40, width - listWidth - 64
    local panel = CreateFrame("Frame", "m_utilsMacroTransfer", page)
    panel:SetPoint("TOPLEFT", 24, offset)
    panel:SetSize(width, height)

    local function Button(suffix, text, x, y, buttonWidth)
        local button = CreateFrame("Button", "m_utilsMacroTransfer" .. suffix, panel, "UIPanelButtonTemplate")
        button:SetPoint("TOPLEFT", x, y)
        button:SetSize(buttonWidth, 24)
        button:SetText(text)
        return button
    end

    local function SubTab(suffix, x)
        local tab = addon:CreateSubTab("m_utilsMacroTransfer" .. suffix, panel)
        tab:SetPoint("TOPLEFT", x, 0)
        tab:SetSize(110, 24)
        tab:SetText(suffix)
        return tab
    end
    local export, import = SubTab("Export", 0), SubTab("Import", 118)
    local prepare = Button("Prepare", "Generate export text", textLeft, -height + 62, 180)
    local apply = Button("Apply", "Import checked macros", textLeft + 188, -height + 62, 180)

    local instructions = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    instructions:SetPoint("TOPLEFT", 0, -36)
    instructions:SetWidth(width)
    instructions:SetJustifyH("LEFT")
    local status = panel:CreateFontString("m_utilsMacroTransferStatus", "ARTWORK", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", 0, -height + 28)
    status:SetWidth(width)
    status:SetJustifyH("LEFT")
    local listLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    listLabel:SetPoint("TOPLEFT", 0, -58)
    listLabel:SetText("Macros")
    local textLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    textLabel:SetPoint("TOPLEFT", textLeft, -58)

    local list = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    list:SetPoint("TOPLEFT", 0, -78)
    list:SetSize(listWidth, listHeight)
    local content = CreateFrame("Frame", nil, list)
    content:SetSize(listWidth, listHeight)
    list:SetScrollChild(content)

    local textScroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    textScroll:SetPoint("TOPLEFT", textLeft, -78)
    textScroll:SetSize(textWidth, listHeight)
    local background = panel:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(textScroll)
    background:SetColorTexture(0, 0, 0, 0.35)
    local text = CreateFrame("EditBox", "m_utilsMacroTransferText", textScroll)
    text:SetMultiLine(true)
    text:SetAutoFocus(false)
    text:SetFontObject("GameFontHighlightSmall")
    text:SetSize(textWidth, listHeight)
    text:SetMaxBytes(#header + 2 + ((MAX_ACCOUNT_MACROS or 120) + (MAX_CHARACTER_MACROS or 18)) * 1024 + 1)
    text:SetScript("OnEscapePressed", function() text:ClearFocus() end)
    textScroll:SetScrollChild(text)

    local mode, previewText
    local rows, macros = {}, {}
    local function Render(entries)
        macros = entries
        for i, macro in ipairs(macros) do
            local row = rows[i]
            if not row then
                row = CreateFrame("CheckButton", "m_utilsMacroTransferRow" .. i, content, "UICheckButtonTemplate")
                row:SetPoint("TOPLEFT", 0, -(i - 1) * 26)
                row:SetSize(24, 24)
                row:SetHitRectInsets(0, 24 - listWidth, 0, 0)
                row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                row.label:SetPoint("LEFT", row, "RIGHT", 2, 0)
                row:SetScript("OnEnter", function(button)
                    local entry = button.macro
                    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
                    GameTooltip:SetText(button.label:GetText())
                    GameTooltip:AddLine(entry.body:gsub("|", "||"), 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                rows[i] = row
            end
            local scope = macro.scope == "account" and "Account" or "Character"
            row.macro = macro
            row.label:SetText(("|T%d:16:16|t %s: %s"):format(
                macro.icon or 134400, scope, (macro.name:gsub("|", "||"))))
            row:SetChecked(false)
            row:Show()
        end
        for i = #macros + 1, #rows do rows[i]:Hide() end
        content:SetSize(listWidth, math.max(listHeight, #macros * 26))
        list:SetVerticalScroll(0)
    end

    local function CheckedMacros()
        local selected = {}
        for i, macro in ipairs(macros) do
            if rows[i]:GetChecked() then selected[#selected + 1] = macro end
        end
        return selected
    end

    local function SelectMode(selected)
        mode, previewText = selected, nil
        text:ClearFocus()
        text:SetText("")
        textScroll:SetVerticalScroll(0)
        if mode == "export" then
            export:LockHighlight()
            import:UnlockHighlight()
            apply:Hide()
            prepare:SetText("Generate export text")
            textLabel:SetText("Export text")
            instructions:SetText("Check the macros to export. Hover over a row to preview its body.")
            local existing = self:GetExistingMacros()
            Render(existing)
            status:SetText(#existing == 0 and "No installed macros." or "")
        else
            import:LockHighlight()
            export:UnlockHighlight()
            apply:Show()
            apply:SetEnabled(false)
            prepare:SetText("Preview import")
            textLabel:SetText("Paste export text here")
            instructions:SetText("Paste export text, then preview it. Check the macros to import and hover to inspect their bodies.")
            Render({})
            status:SetText("")
        end
    end

    export:SetScript("OnClick", function() SelectMode("export") end)
    import:SetScript("OnClick", function() SelectMode("import") end)
    text:SetScript("OnTextChanged", function()
        if previewText and text:GetText() ~= previewText then
            previewText = nil
            apply:SetEnabled(false)
            Render({})
            status:SetText("Text changed. Preview it again before importing.")
        end
    end)
    prepare:SetScript("OnClick", function()
        if mode == "export" then
            local selected = CheckedMacros()
            if #selected == 0 then
                text:SetText("")
                status:SetText("Check at least one macro to export.")
                return
            end
            text:SetText(EncodeMacros(selected))
            text:SetFocus()
            text:HighlightText()
            status:SetText(("%d macros ready to copy. Press Ctrl+C."):format(#selected))
        else
            local source = text:GetText()
            local decoded, message = DecodeMacros(source)
            previewText = decoded and source or nil
            apply:SetEnabled(decoded ~= nil)
            Render(decoded or {})
            status:SetText(message or ("%d macros in preview. Check the ones to import."):format(#macros))
        end
    end)
    apply:SetScript("OnClick", function()
        if mode ~= "import" or not previewText or text:GetText() ~= previewText then return end
        local selected = CheckedMacros()
        if #selected == 0 then
            status:SetText("Check at least one macro to import.")
            return
        end
        local added, failures = self:ImportMacros(selected)
        if not added then
            status:SetText(failures)
            return
        end
        for i, macro in ipairs(macros) do
            if added[macro] then rows[i]:SetChecked(false) end
        end
        for _, message in ipairs(failures) do self:Print((message:gsub("|", "||"))) end
        local summary = ("Imported %d. Skipped %d."):format(#selected - #failures, #failures)
        status:SetText(#failures > 0 and summary .. " See chat for details." or summary)
    end)
    panel:SetScript("OnShow", function()
        if mode ~= "import" then SelectMode("export") end
    end)
    panel:SetScript("OnHide", function()
        text:ClearFocus()
        GameTooltip:Hide()
    end)
    panel:Hide()
    return panel
end
