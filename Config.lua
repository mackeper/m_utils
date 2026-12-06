local addon = _G.m_utils
if not addon then return end

local frame
local rows = {}

local function SelectModule(name)
    for moduleName, row in pairs(rows) do
        if moduleName == name then
            row.page:Show()
            row.tab:LockHighlight()
        else
            row.page:Hide()
            row.tab:UnlockHighlight()
        end
    end
end

function addon:BuildConfigUI()
    if frame then return frame end

    local modules = self:GetModules()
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
    frame:SetBackdropColor(0.06, 0.06, 0.10, 0.95)
    frame:SetBackdropBorderColor(0.45, 0.45, 0.65)
    frame:Hide()

    table.insert(UISpecialFrames, "m_utilsConfigFrame")

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("m_utils")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() frame:Hide() end)

    for i, mod in ipairs(modules) do
        local tab = CreateFrame("Button", "m_utilsConfigTab" .. i, frame, "UIPanelButtonTemplate")
        tab:SetPoint("TOPLEFT", 18, -54 - (i - 1) * 42)
        tab:SetSize(150, 34)
        tab:SetText(mod.name)
        tab:SetScript("OnClick", function() SelectModule(mod.name) end)

        local page = CreateFrame("Frame", "m_utilsConfigPage" .. i, frame)
        page:SetPoint("TOPLEFT", 188, -54)
        page:SetSize(frame:GetWidth() - 210, frame:GetHeight() - 78)
        page:Hide()

        local heading = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        heading:SetPoint("TOPLEFT", 16, 0)
        heading:SetText(mod.name)

        local desc = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        desc:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -8)
        desc:SetWidth(page:GetWidth() - 50)
        desc:SetJustifyH("LEFT")
        desc:SetText(mod.description)

        local cbName = "m_utilsConfigCheck" .. i
        local check = CreateFrame("CheckButton", cbName, page, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -8)
        check:SetSize(36, 36)
        check:SetScript("OnClick", function(self)
            local ok, err = addon:SetModuleEnabled(mod.name, self:GetChecked())
            if not ok then addon.Print(err) end
            self:SetChecked(mod.enabled)
        end)
        _G[cbName .. "Text"]:SetText("Enable module")

        local status = page:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        status:SetPoint("TOPRIGHT", desc, "BOTTOMRIGHT", 0, -14)

        rows[mod.name] = { check = check, desc = desc, status = status, tab = tab, page = page }
        if mod.BuildConfigUI then
            local ok, err = pcall(mod.BuildConfigUI, mod, page, -106)
            if not ok then
                mod:Print("Config error: " .. tostring(err))
                local errorText = page:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
                errorText:SetPoint("TOPLEFT", 24, -106)
                errorText:SetWidth(page:GetWidth() - 50)
                errorText:SetJustifyH("LEFT")
                errorText:SetText("Unable to build module settings. See chat for details.")
            end
        end
    end

    if modules[1] then SelectModule(modules[1].name) end
    self:NotifyConfig()
    return frame
end

function addon:NotifyConfig()
    if not frame then return end
    for name, row in pairs(rows) do
        local mod = self:GetModule(name)
        local on = mod and mod.enabled or false
        row.check:SetChecked(on)
        if on then
            row.desc:SetTextColor(0.65, 1, 0.65)
            row.status:SetText("on")
            row.status:SetTextColor(0.55, 1, 0.55)
        else
            row.desc:SetTextColor(0.6, 0.6, 0.6)
            row.status:SetText("off")
            row.status:SetTextColor(0.8, 0.6, 0.6)
        end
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
