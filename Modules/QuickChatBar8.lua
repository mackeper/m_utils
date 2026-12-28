local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- Frame names keep "Bar8" because existing key bindings and macros refer to them.
local legacyFirstSlot, slotsPerPage = 169, 12
local deadzone = 0.3
-- After use, the wheel blocks the camera until the stick is this close to center, for at most centerTimeout seconds.
local centered, centerTimeout = 0.2, 1
local stickCVar = "GamePadStickAxisButtons"
local openerName = "m_utilsBar8WheelOpen"
local actionName = "m_utilsBar8WheelConfirm"
local wheelName = "Macro Wheel"
local wheelIcon = "INV_Misc_Gear_01"
_G["BINDING_NAME_CLICK " .. openerName .. ":LeftButton"] = "Open Macro Wheel"

function mod:PickupBar8Wheel()
    self:PickupWheelMacro(wheelName, "/click " .. openerName .. " LeftButton 1", wheelIcon, wheelName, "m Bar 8 Wheel")
end

function mod:CreateBar8Drag(parent, offset)
    local drag = CreateFrame("Button", "m_utilsBar8WheelDrag", parent)
    drag:SetSize(32, 32)
    drag:SetPoint("TOPLEFT", 225, offset - 42)
    local texture = drag:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    texture:SetTexture("Interface\\Icons\\" .. wheelIcon)
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    label:SetPoint("LEFT", drag, "RIGHT", 8, 0)
    label:SetText(wheelName)
    drag:RegisterForDrag("LeftButton")
    local function PickupMacroWheel() self:PickupBar8Wheel() end
    drag:SetScript("OnDragStart", PickupMacroWheel)
    drag:SetScript("OnClick", PickupMacroWheel)
end

-- Actions: self.db.macroWheel[1..12] = { type = "spell" | "item", id } or { type = "macro", name, body }.
-- Macros are stored by name and body because their indices shift when other macros change.
local function FindMacro(entry)
    local accountCount, characterCount = GetNumMacros()
    local accountMax = MAX_ACCOUNT_MACROS or 120
    local byName, byBody
    for i = 1, accountMax + characterCount do
        if i <= accountCount or i > accountMax then
            local name, _, body = GetMacroInfo(i)
            if name == entry.name and body == entry.body then return i end
            if name == entry.name then byName = byName or i end
            if body and body ~= "" and body == entry.body then byBody = byBody or i end
        end
    end
    return byName or byBody
end

local function MakeMacroEntry(index)
    local name, _, body = GetMacroInfo(index)
    return name and { type = "macro", name = name, body = body } or nil
end

local function MountSpell(id)
    return C_MountJournal and C_MountJournal.GetMountInfoByID
        and select(2, C_MountJournal.GetMountInfoByID(id)) or nil
end

local function CursorEntry()
    local kind, id, _, spellID = GetCursorInfo()
    if kind == "spell" and spellID then return { type = "spell", id = spellID } end
    if kind == "item" and id then return { type = "item", id = id } end
    if kind == "macro" and id then return MakeMacroEntry(id) end
    if kind == "mount" and id then
        local spell = MountSpell(id)
        return spell and { type = "spell", id = spell } or nil
    end
end

local function EntryIcon(entry)
    if not entry then return end
    local icon
    if entry.type == "spell" then icon = C_Spell.GetSpellTexture(entry.id)
    elseif entry.type == "item" then icon = C_Item.GetItemIconByID(entry.id)
    else
        local index = FindMacro(entry)
        icon = index and select(2, GetMacroInfo(index))
    end
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function EntryName(entry)
    if entry.type == "spell" then return C_Spell.GetSpellName(entry.id) end
    if entry.type == "item" then return C_Item.GetItemNameByID(entry.id) end
    return entry.name
end

local function PickupEntry(entry)
    if entry.type == "spell" then C_Spell.PickupSpell(entry.id)
    elseif entry.type == "item" then C_Item.PickupItem(entry.id)
    else
        local index = FindMacro(entry)
        if index then PickupMacro(index) end
    end
end

-- Writes the saved actions to the secure wheel. Protected, so it waits for the end of combat.
function mod:ApplyMacroWheel()
    local owner = self.bar8Owner
    if not owner or InCombatLockdown() then return end
    local entries = self.db.macroWheel or {}
    for i = 1, slotsPerPage do
        local entry, kind, value = entries[i], nil, nil
        if entry and entry.type == "macro" then
            local index = FindMacro(entry)
            if index then
                -- Follow edits, so the entry still resolves after a later rename.
                local name, _, body = GetMacroInfo(index)
                entry.name, entry.body = name, body
                kind, value = "macro", index
            end
        elseif entry then
            kind, value = entry.type, entry.type == "item" and "item:" .. entry.id or entry.id
        end
        owner:SetAttribute("kind" .. i, kind)
        owner:SetAttribute("value" .. i, value)
    end
    owner:SetAttribute("release", self.db.sendOnRelease ~= false)
    if self.bar8Display then self.bar8Display:Refresh() end
    self:RefreshBar8Settings()
end

-- Copies Action Bar 8 once, from when the wheel mirrored it. The bar itself is left unchanged.
-- final: action slots are loaded, so an empty bar is really empty.
function mod:ImportBar8(final)
    if self.db.macroWheel or type(GetActionInfo) ~= "function" then return end
    local entries = {}
    for i = 1, slotsPerPage do
        local slot = legacyFirstSlot + i - 1
        local kind, id = GetActionInfo(slot)
        if kind == "spell" or kind == "item" then
            entries[i] = { type = kind, id = id }
        elseif kind == "summonmount" then
            local spell = MountSpell(id)
            entries[i] = spell and { type = "spell", id = spell } or nil
        elseif kind == "macro" then
            local name = C_ActionBar.GetActionText(slot)
            local index = name and FindMacro({ name = name })
            entries[i] = index and MakeMacroEntry(index) or name and { type = "macro", name = name } or nil
        end
    end
    if final or next(entries) then self.db.macroWheel = entries end
end

function mod:SetMacroWheelSlot(slot, entry)
    self.db.macroWheel = self.db.macroWheel or {}
    self.db.macroWheel[slot] = entry
    self:ApplyMacroWheel()
end

function mod:RefreshBar8Settings()
    if not self.bar8Settings then return end
    local locked = InCombatLockdown()
    self.bar8Settings.status:SetText(locked and "The Macro Wheel cannot be edited in combat."
        or "Drag spells, items, or macros here. Drag an action to move or remove it.")
    for i, button in ipairs(self.bar8Settings.buttons) do
        button.icon:SetTexture(EntryIcon((self.db.macroWheel or {})[i]))
        button.icon:SetDesaturated(locked)
    end
end

function mod:CreateBar8Settings(parent, offset)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT", 24, offset - 110)
    frame:SetSize(750, 200)
    frame.buttons = {}
    frame.status = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.status:SetPoint("TOPLEFT", 0, 0)
    frame.status:SetWidth(740)
    frame.status:SetJustifyH("LEFT")

    for i = 1, slotsPerPage do
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(44, 44)
        button:SetPoint("TOPLEFT", (i - 1) * 52, -32)
        button.wheelSlot = i
        button:RegisterForDrag("LeftButton")
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetPoint("CENTER")
        button.icon:SetSize(34, 34)
        local number = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        number:SetPoint("TOP", button, "BOTTOM", 0, -4)
        number:SetText(tostring(i))
        button:SetScript("OnDragStart", function(clicked)
            local entry = (self.db.macroWheel or {})[clicked.wheelSlot]
            if InCombatLockdown() or not entry or GetCursorInfo() then return end
            PickupEntry(entry)
            self:SetMacroWheelSlot(clicked.wheelSlot, nil)
        end)
        local function Place(clicked)
            if InCombatLockdown() or not GetCursorInfo() then return end
            local entry = CursorEntry()
            if not entry then
                self:Print("The Macro Wheel accepts spells, items, mounts, and macros.")
                return
            end
            local previous = (self.db.macroWheel or {})[clicked.wheelSlot]
            ClearCursor()
            self:SetMacroWheelSlot(clicked.wheelSlot, entry)
            if previous then PickupEntry(previous) end
        end
        button:SetScript("OnReceiveDrag", Place)
        button:SetScript("OnClick", Place)
        button:SetScript("OnEnter", function(clicked)
            local entry = (self.db.macroWheel or {})[clicked.wheelSlot]
            if not entry then return end
            GameTooltip:SetOwner(clicked, "ANCHOR_RIGHT")
            if entry.type == "spell" then GameTooltip:SetSpellByID(entry.id)
            elseif entry.type == "item" then GameTooltip:SetItemByID(entry.id)
            else GameTooltip:SetText(entry.name) end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        frame.buttons[i] = button
    end
    frame:SetScript("OnShow", function() self:RefreshBar8Settings() end)
    frame:SetScript("OnEvent", function() if frame:IsShown() then self:RefreshBar8Settings() end end)
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:Hide()
    self.bar8Settings = frame
end

-- Reads the right stick; returns its length and slot. "aimed" is the slot a stick release uses. It moves only while the
-- stick is well out, so the way back to center cannot change it. "stale" is the slot the stick already pointed at when
-- the wheel opened; it is ignored until the stick centers or points elsewhere.
local aimSnippet = ([[
    local state = GetGamePadState()
    local stick = state and state.sticks and state.sticks[self:GetAttribute("right-stick-index")]
    local len = stick and stick.len or 0
    if len < %s then
        self:SetAttribute("stale", nil)
        return len
    end
    local slot = math.floor(math.atan2(stick.x, stick.y) / (2 * math.pi) * %d + 0.5) %% %d + 1
    if slot == self:GetAttribute("stale") then return len end
    self:SetAttribute("stale", nil)
    if len >= 0.45 then self:SetAttribute("aimed", slot) end
    return len, slot
]]):format(tostring(deadzone), slotsPerPage, slotsPerPage)

-- Moving between two slots may send no key event, so while the wheel is open the state driver polls the stick: it sets
-- state-tick to 1 on each pass and this sets it back. Technique from ControllerForever's Healing Stick.
local tickSnippet = [[
    if newstate ~= 1 then return end
    self:SetAttribute("state-tick", 0)
    local owner = self:GetFrameRef("owner")
    if not owner:GetAttribute("open") then return end
    local len = owner:RunAttribute("aim")
    -- A release normally arrives before this. Two centered passes mean that it will not.
    local idle = len < 0.3 and (self:GetAttribute("idle") or 0) + 1 or 0
    self:SetAttribute("idle", idle)
    if idle >= 2 then owner:SetAttribute("aimed", nil) end
]]

local closeSnippet = [[
    self:ClearBindings()
    self:SetAttribute("open", false)
    self:SetAttribute("keyboard-selected", 0)
    self:SetAttribute("aimed", nil)
    self:SetAttribute("stale", nil)
    UnregisterStateDriver(self:GetFrameRef("ticker"), "tick")
    -- Other addons share this timer (GamepadDoubleTap sets it once and counts its passes), so put back their value.
    local driver, was = self:GetFrameRef("driver"), self:GetAttribute("driver-was")
    if was and driver:GetAttribute("updatetime") == 0.05 then driver:SetAttribute("updatetime", was) end
    self:SetAttribute("driver-was", nil)
    for i = 1, 12 do
        local mouse = self:GetFrameRef("mouse" .. i)
        mouse:SetAttribute("type", nil)
        mouse:Hide()
    end
    self:GetFrameRef("action"):SetAttribute("type", nil)
    self:CallMethod("DisplayChanged", ...)
]]

local controlSnippet = [[
    if not down or not self:GetAttribute("enabled") then return end
    if button == "LeftButton" then
        if self:GetAttribute("open") then
            self:RunAttribute("close")
            return
        end
        self:SetAttribute("keyboard-selected", 0)
        self:SetAttribute("open", true)
        local action = self:GetFrameRef("action")
        if self:GetAttribute("release") then
            local len, slot = self:RunAttribute("aim")
            self:SetAttribute("stale", slot)
            for _, key in ipairs(newtable("PADRSTICKUP", "PADRSTICKDOWN", "PADRSTICKLEFT", "PADRSTICKRIGHT")) do
                self:SetAttribute("held-" .. key, nil)
                self:SetBindingClick(true, key, action, key)
            end
            local ticker = self:GetFrameRef("ticker")
            ticker:SetAttribute("idle", 0)
            ticker:SetAttribute("state-tick", 0)
            RegisterStateDriver(ticker, "tick", "1")
            -- Only ever speed the shared timer up.
            local driver = self:GetFrameRef("driver")
            local rate = driver:GetAttribute("updatetime") or 0.2
            if rate > 0.05 then
                self:SetAttribute("driver-was", rate)
                driver:SetAttribute("updatetime", 0.05)
            end
        end
        self:SetAttribute("aimed", nil)
        self:SetBindingClick(true, "PAD1", action, "LeftButton")
        self:SetBindingClick(true, "PADRSTICK", action, "LeftButton")
        self:SetBindingClick(true, "PADLTRIGGER", self, "Noop")
        self:SetBindingClick(true, "PADRTRIGGER", self, "Noop")
        self:SetBindingClick(true, "PAD2", self, "Cancel")
        self:SetBindingClick(true, "ESCAPE", self, "Cancel")
        self:SetBindingClick(true, "UP", self, "KeyPrevious")
        self:SetBindingClick(true, "DOWN", self, "KeyNext")
        self:SetBindingClick(true, "LEFT", self, "Noop")
        self:SetBindingClick(true, "RIGHT", self, "Noop")
        self:SetBindingClick(true, "ENTER", action, "Keyboard")
        for i = 1, 12 do
            self:GetFrameRef("mouse" .. i):Show()
        end
    elseif not self:GetAttribute("open") then
        return
    elseif button == "Cancel" then
        self:RunAttribute("close")
        return
    elseif button == "KeyPrevious" or button == "KeyNext" then
        local direction = button == "KeyNext" and 1 or -1
        local selected = self:GetAttribute("keyboard-selected")
        if not selected or selected == 0 then
            selected = direction == 1 and 0 or 13
        end
        local found
        for step = 1, 12 do
            local slot = (selected - 1 + direction * step) % 12 + 1
            if self:GetAttribute("kind" .. slot) then
                self:SetAttribute("keyboard-selected", slot)
                found = true
                break
            end
        end
        if not found then self:SetAttribute("keyboard-selected", 0) end
    else
        return
    end
    self:CallMethod("DisplayChanged")
]]

-- Arms the clicked button with the action in "slot"; shared by the stick, keyboard and mouse.
local armSnippet = [[
    local kind = slot and control:GetAttribute("kind" .. slot)
    if not kind then return false end
    self:SetAttribute(kind, control:GetAttribute("value" .. slot))
    self:SetAttribute("type", kind)
    return nil, true
]]

local confirmSnippet = [[
    self:SetAttribute("type", nil)
    if not control:GetAttribute("open") then return false end
    local slot
    if button == "PADRSTICKUP" or button == "PADRSTICKDOWN" or button == "PADRSTICKLEFT" or button == "PADRSTICKRIGHT" then
        control:SetAttribute("held-" .. button, down and true or nil)
        local len = control:RunAttribute("aim")
        if down then return false end
        -- Rolling around the rim also releases keys. A key release can be lost, so the stick length decides first.
        if len >= 0.6 then
            for _, key in ipairs(newtable("PADRSTICKUP", "PADRSTICKDOWN", "PADRSTICKLEFT", "PADRSTICKRIGHT")) do
                if control:GetAttribute("held-" .. key) then return false end
            end
            if len >= 0.9 then return false end
        end
        slot = control:GetAttribute("aimed")
        control:SetAttribute("aimed", nil)
    elseif down then
        return false
    elseif button == "Keyboard" then
        slot = control:GetAttribute("keyboard-selected")
    else
        local len, pointed = control:RunAttribute("aim")
        control:SetAttribute("aimed", nil)
        slot = pointed
    end
]] .. armSnippet

local mouseSnippet = [[
    if down or button ~= "LeftButton" or not control:GetAttribute("open") then return false end
    self:SetAttribute("type", nil)
    local slot = self:GetAttribute("position")
]] .. armSnippet

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function PreviewSlot(stick)
    if not stick or stick.len < deadzone then return end
    local turns = atan2(stick.x, stick.y) / (2 * math.pi)
    return math.floor(turns * slotsPerPage + 0.5) % slotsPerPage + 1
end

local function GetRightStick(owner)
    local state = C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.GetDeviceMappedState()
    return state and state.sticks and state.sticks[owner:GetAttribute("right-stick-index")]
end

-- The wedge the right stick points at now, or nil near the center.
function mod:GetStickWedge()
    return self.bar8Owner and PreviewSlot(GetRightStick(self.bar8Owner))
end

-- The game sends stick directions as keys, which a secure stick release needs, only while this CVar is on. It is on only
-- while the wheel is up. The player's value is saved, so a reload with the wheel open still restores it.
function mod:EnableStickKeys()
    if self.db.sendOnRelease == false then return end
    local current = C_CVar.GetCVar(stickCVar)
    if current == nil or current == "1" then return end
    -- Changing the CVar drops the controller layout that Forever Controller Tweaks applied, and it cannot apply it
    -- again in combat. A and R3 still work then.
    local remap = _G.ForeverControllerTweaks and _G.ForeverControllerTweaks.Remap
    if InCombatLockdown() and remap and remap.Outputs and remap.Outputs() then return end
    if self.db.stickAxisSaved == nil then self.db.stickAxisSaved = current end
    pcall(C_CVar.SetCVar, stickCVar, "1")
end

function mod:RestoreStickKeys()
    local saved = self.db.stickAxisSaved
    if saved == nil or self.bar8Display and self.bar8Display:IsShown() then return end
    pcall(C_CVar.SetCVar, stickCVar, saved)
    if C_CVar.GetCVar(stickCVar) == saved then self.db.stickAxisSaved = nil end
end

local function RefreshStickIndex(owner)
    if InCombatLockdown() then return end
    local rawIndex, cameraIndex
    if C_GamePad and C_GamePad.StickIndexToConfigName then
        local index = 0
        while true do
            local name = C_GamePad.StickIndexToConfigName(index)
            if not name then break end
            if name == "Right" or name == "RightStick" then rawIndex = index + 1 end
            if name == "Camera" then cameraIndex = index + 1 end
            index = index + 1
        end
    end
    owner:SetAttribute("right-stick-index", rawIndex or cameraIndex)
end

local function CreateDisplay(owner)
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(560, 650)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:Hide()
    mod:CreateWheelStickReceiver(frame, function() return true end)
    frame:HookScript("OnShow", function() mod:EnableStickKeys() end)
    -- Next frame, after the click that closed the wheel has finished.
    frame:HookScript("OnHide", function() C_Timer.After(0, function() mod:RestoreStickKeys() end) end)

    local wheel = frame:CreateTexture(nil, "BACKGROUND")
    wheel:SetTexture("Interface\\AddOns\\m_utils\\Textures\\WheelBackground")
    wheel:SetSize(440, 440)
    wheel:SetPoint("CENTER")
    local highlight = frame:CreateTexture(nil, "ARTWORK")
    highlight:SetTexture("Interface\\AddOns\\m_utils\\Textures\\WheelHighlight",
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    highlight:SetSize(440, 440)
    highlight:SetPoint("CENTER", wheel, "CENTER")
    highlight:SetVertexColor(1, 0.72, 0.18, 0.9)
    highlight:Hide()
    local keyboardHighlight = frame:CreateTexture(nil, "ARTWORK")
    keyboardHighlight:SetTexture("Interface\\AddOns\\m_utils\\Textures\\WheelHighlight",
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    keyboardHighlight:SetSize(440, 440)
    keyboardHighlight:SetPoint("CENTER", wheel, "CENTER")
    keyboardHighlight:SetVertexColor(0.4, 0.7, 1, 0.9)
    keyboardHighlight:Hide()

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    mod:EnlargeWheelText(title)
    title:SetPoint("TOP", 0, -24)
    local details = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mod:EnlargeWheelText(details)
    details:SetPoint("CENTER")
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mod:EnlargeWheelText(hint)
    hint:SetPoint("BOTTOM", 0, 25)

    local icons = {}
    for wedge = 1, slotsPerPage do
        local icon = frame:CreateTexture(nil, "OVERLAY")
        local x, y = mod:GetWheelPosition(wedge)
        icon:SetPoint("CENTER", frame, "CENTER", x, y)
        icon:SetSize(44, 44)
        icons[wedge] = icon
    end

    local previewSlot, previewKeyboardSlot, waited
    local function RefreshPreview(_, elapsed)
        local stick = GetRightStick(owner)
        if not owner:GetAttribute("open") then
            -- The action is complete, but the visible wheel still blocks camera input.
            waited = (waited or 0) + (elapsed or 0)
            if not stick or stick.len <= centered or waited >= centerTimeout then frame:Hide() end
            return
        end
        waited = 0
        -- Show what a release would use; before the secure side has aimed, what the stick points at.
        local slot = owner:GetAttribute("aimed") or PreviewSlot(stick)
        if slot == owner:GetAttribute("stale") then slot = nil end
        local keyboardSlot = owner:GetAttribute("keyboard-selected")
        if slot and not owner:GetAttribute("kind" .. slot) then slot = nil end
        if not keyboardSlot or not owner:GetAttribute("kind" .. keyboardSlot) then keyboardSlot = nil end
        if slot == previewSlot and keyboardSlot == previewKeyboardSlot then return end
        previewSlot, previewKeyboardSlot = slot, keyboardSlot
        local function UpdateHighlight(texture, selected)
            if not selected then texture:Hide(); return end
            texture:SetRotation(-(selected - 1) * 2 * math.pi / slotsPerPage)
            texture:Show()
        end
        UpdateHighlight(highlight, slot)
        UpdateHighlight(keyboardHighlight, keyboardSlot)
        local lines = {}
        local function Describe(input, selected)
            if not selected then return end
            local entry = (mod.db.macroWheel or {})[selected]
            lines[#lines + 1] = input .. ": " .. (entry and EntryName(entry) or "Slot " .. selected)
        end
        Describe("Stick", slot)
        Describe("Keyboard", keyboardSlot)
        details:SetText(table.concat(lines, "\n"))
    end

    frame:SetScript("OnUpdate", RefreshPreview)
    frame.Refresh = function()
        title:SetText(wheelName)
        hint:SetText((owner:GetAttribute("release") and "Stick: select, release to use" or "Stick: select")
            .. "   Up / Down: select (blue = keyboard)\n"
            .. "A / R3 / Enter or click: use   B / Escape: close")
        for wedge, icon in ipairs(icons) do
            icon:SetTexture(EntryIcon((mod.db.macroWheel or {})[wedge]))
        end
        previewSlot, previewKeyboardSlot = false, false
        RefreshPreview()
    end
    frame.WaitForCenter = function() hint:SetText("Release the right stick") end
    return frame
end

function mod:EnableBar8Prototype()
    if not self.bar8Owner then
        local owner = CreateFrame("Button", openerName, UIParent, "SecureHandlerClickTemplate")
        local action = CreateFrame("Button", actionName, UIParent, "SecureActionButtonTemplate")
        for _, button in ipairs({ owner, action }) do
            button:SetSize(1, 1)
            button:SetPoint("CENTER")
            button:EnableMouse(false)
            button:RegisterForClicks("AnyDown", "AnyUp")
        end
        local function PrepareAction(button)
            button:SetAttribute("useOnKeyDown", false)
            -- Action slots honor self-cast, focus-cast and mouseover-cast by themselves; other types have to ask.
            button:SetAttribute("checkselfcast", true)
            button:SetAttribute("checkfocuscast", true)
            button:SetAttribute("checkmouseovercast", true)
        end
        PrepareAction(action)
        owner:SetFrameRef("action", action)
        local ticker = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        ticker:SetFrameRef("owner", owner)
        ticker:SetAttribute("_onstate-tick", tickSnippet)
        owner:SetFrameRef("ticker", ticker)
        owner:SetFrameRef("driver", SecureStateDriverManager)
        owner:SetAttribute("aim", aimSnippet)
        owner:SetAttribute("close", closeSnippet)
        owner:SetAttribute("_onclick", controlSnippet)
        owner:WrapScript(action, "OnClick", confirmSnippet,
            [[control:RunAttribute("close", button ~= "Keyboard")]])
        for i = 1, slotsPerPage do
            local button = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
            local x, y = self:GetWheelPosition(i)
            button:SetSize(48, 48)
            button:SetPoint("CENTER", UIParent, "CENTER", x, y)
            button:SetFrameStrata("DIALOG")
            button:SetFrameLevel(100)
            button:EnableMouse(true)
            button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
            PrepareAction(button)
            button:SetAttribute("position", i)
            button:Hide()
            owner:SetFrameRef("mouse" .. i, button)
            owner:WrapScript(button, "OnClick", mouseSnippet, [[control:RunAttribute("close")]])
        end
        local frame = CreateDisplay(owner)
        self.bar8Owner, self.bar8Display = owner, frame
        owner.DisplayChanged = function(_, confirmed)
            if owner:GetAttribute("open") then
                self.display:Hide()
                frame:Refresh()
                frame:Show()
            elseif confirmed then
                local stick = GetRightStick(owner)
                if stick and stick.len > centered then frame:WaitForCenter()
                else frame:Hide() end
            else
                frame:Hide()
            end
        end
    end
    local owner = self.bar8Owner
    owner:SetAttribute("enabled", true)
    self:RestoreStickKeys()
    self:ImportBar8(false)
    RefreshStickIndex(owner)
    self:ApplyMacroWheel()
    for _, event in ipairs({ "GAME_PAD_ACTIVE_CHANGED", "GAME_PAD_CONFIGS_CHANGED", "PLAYER_REGEN_ENABLED" }) do
        self:RegisterEvent(event, function() RefreshStickIndex(owner) end)
    end
    self:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        self:ImportBar8(true)
        self:ApplyMacroWheel()
    end)
    for _, event in ipairs({ "UPDATE_MACROS", "PLAYER_REGEN_ENABLED" }) do
        self:RegisterEvent(event, function() self:ApplyMacroWheel() end)
    end
end

function mod:DisableBar8Prototype()
    local owner = self.bar8Owner
    if not owner then return end
    owner:SetAttribute("enabled", false)
    owner:SetAttribute("open", false)
    owner:SetAttribute("aimed", nil)
    owner:SetAttribute("stale", nil)
    ClearOverrideBindings(owner)
    -- "updatetime" is not reset here: plain Lua would taint every state driver. The next wheel close resets it.
    UnregisterStateDriver(owner:GetFrameRef("ticker"), "tick")
    owner:GetFrameRef("action"):SetAttribute("type", nil)
    owner:SetAttribute("keyboard-selected", 0)
    for i = 1, slotsPerPage do
        local mouse = owner:GetFrameRef("mouse" .. i)
        mouse:SetAttribute("type", nil)
        mouse:Hide()
    end
    self.bar8Display:Hide()
    self:RestoreStickKeys()
end
