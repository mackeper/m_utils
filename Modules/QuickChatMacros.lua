local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

local combatSnippet = [[
    if newstate == "combat" then
        self:ClearBindings()
        for i = 1, 8 do
            self:GetFrameRef("action" .. i):Hide()
        end
    end
]]

local function Limits(scope)
    local accountLimit = MAX_ACCOUNT_MACROS or 120
    if scope == "account" then return 1, accountLimit end
    if scope == "character" then return accountLimit + 1, accountLimit + (MAX_CHARACTER_MACROS or 18) end
end

local function SameMacro(snapshot, name, icon, body)
    return name == snapshot.name and icon == snapshot.icon and (body or "") == snapshot.body
end

function mod:InitMacroGrid()
    if type(self.db.macros) ~= "table" then self.db.macros = {} end
end

function mod:ListAvailableMacros()
    local result = {}
    for _, scope in ipairs({ "account", "character" }) do
        local first, last = Limits(scope)
        for index = first, last do
            local name, icon, body = GetMacroInfo(index)
            if name then
                result[#result + 1] = {
                    index = index, scope = scope, name = name, icon = icon, body = body or "",
                }
            end
        end
    end
    return result
end

function mod:ResolveMacro(snapshot)
    if type(snapshot) ~= "table" or type(snapshot.name) ~= "string" or type(snapshot.body) ~= "string" then return nil end
    local first, last = Limits(snapshot.scope)
    if not first then return nil end
    local found
    for index = first, last do
        local name, icon, body = GetMacroInfo(index)
        if SameMacro(snapshot, name, icon, body) then
            if found then return nil end
            found = index
        end
    end
    return found
end

local function ValidSnapshot(self, snapshot)
    if InCombatLockdown() or type(snapshot) ~= "table" or type(snapshot.index) ~= "number" then return false end
    local first, last = Limits(snapshot.scope)
    if not first or snapshot.index < first or snapshot.index > last or snapshot.index % 1 ~= 0 then return false end
    local name, icon, body = GetMacroInfo(snapshot.index)
    return name ~= nil and type(snapshot.name) == "string" and type(snapshot.body) == "string"
        and SameMacro(snapshot, name, icon, body) and self:ResolveMacro(snapshot) == snapshot.index
end

local function CopySnapshot(snapshot)
    return { scope = snapshot.scope, name = snapshot.name, icon = snapshot.icon, body = snapshot.body }
end

function mod:AddMacro(snapshot)
    if not ValidSnapshot(self, snapshot) then return false end
    table.insert(self.db.macros, CopySnapshot(snapshot))
    if self.editorGrid == "macros" then self.editIndex = #self.db.macros end
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:UpdateMacro(index, snapshot)
    if type(index) ~= "number" or index % 1 ~= 0 or not self.db.macros[index]
        or not ValidSnapshot(self, snapshot) then return false end
    self.db.macros[index] = CopySnapshot(snapshot)
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:RemoveMacro(index)
    if InCombatLockdown() or type(index) ~= "number" or index % 1 ~= 0 or not self.db.macros[index] then return false end
    table.remove(self.db.macros, index)
    self:RefreshSelection()
    self:RefreshPresetEditor()
    return true
end

function mod:CreateMacroControls()
    if self.macroOwner or InCombatLockdown() then return end
    self.macroOwner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    self.macroActions = {}
    for i = 1, #self.buttons do
        local action = CreateFrame("Button", "m_utilsQuickChatMacroAction" .. i, UIParent, "SecureActionButtonTemplate")
        action:SetSize(128, 36)
        -- Match the wheel without anchoring protected frames to the picker.
        local x, y = self:GetWheelPosition(i)
        action:SetPoint("CENTER", UIParent, "CENTER", x, y - 10)
        action:SetFrameStrata("DIALOG")
        action:SetFrameLevel(self.display:GetFrameLevel() + 10)
        action:EnableMouse(true)
        action:RegisterForClicks("AnyDown", "AnyUp")
        action:SetAttribute("useOnKeyDown", false)
        action:Hide()
        action:HookScript("PostClick", function(_, _, down)
            if not down and self.display:IsShown() and self.activeGrid == "macros" then self.display:Hide() end
        end)
        self.macroActions[i] = action
        self.macroOwner:SetFrameRef("action" .. i, action)
    end
    self.macroAction = self.macroActions[1]
    self.macroOwner:SetAttribute("_onstate-combat", combatSnippet)
    RegisterStateDriver(self.macroOwner, "combat", "[combat] combat; safe")
end

function mod:SyncMacroControls()
    self.macroReady = false
    if InCombatLockdown() then return end
    if not self.macroOwner and self.macroActive and not self.macroCombat and self.enabled
        and self.display:IsShown() and self.activeGrid == "macros" then
        self:CreateMacroControls()
    end
    if not self.macroOwner then return end
    ClearOverrideBindings(self.macroOwner)
    for _, action in ipairs(self.macroActions) do
        action:Hide()
        action:SetAttribute("type", nil)
        action:SetAttribute("macro", nil)
    end
    if not self.macroActive or self.macroCombat or not self.enabled or not self.display:IsShown()
        or self.activeGrid ~= "macros" then return end
    for i, action in ipairs(self.macroActions) do
        local entryIndex = self.firstRow * 8 + i
        local index = self:ResolveMacro(self.db.macros[entryIndex])
        if index then
            action:SetAttribute("type", "macro")
            action:SetAttribute("macro", index)
            action:Show()
        end
        if entryIndex == self.selected then
            self.macroAction = action
            if index then
                SetOverrideBindingClick(self.macroOwner, true, "PAD1", "m_utilsQuickChatMacroAction" .. i, "LeftButton")
                SetOverrideBindingClick(self.macroOwner, true, "PADRSTICK", "m_utilsQuickChatMacroAction" .. i, "LeftButton")
                self.macroIndex = index
                self.macroReady = true
            end
        end
    end
end
