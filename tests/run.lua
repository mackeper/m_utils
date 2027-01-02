-- Run from the addon directory: lua tests/run.lua
local output = print
local messages, frames = {}, {}
print = function(message) messages[#messages + 1] = tostring(message) end
SlashCmdList = {}
UISpecialFrames = {}
UIParent = { GetCenter = function() return 960, 540 end, GetEffectiveScale = function() return 1 end,
    GetWidth = function() return 1920 end, GetHeight = function() return 1080 end, GetParent = function() end }
GetMacroInfo = function() end
InCombatLockdown = function() return false end
ClearOverrideBindings = function(frame) frame.bindings = {} end
SetOverrideBindingClick = function(frame, _, key, target, button)
    frame.bindings = frame.bindings or {}
    frame.bindings[key] = { target = target, button = button }
end
RegisterStateDriver = function(frame, state, condition)
    if state == "visibility" then
        frame.visibilityCondition = condition
        if condition == "hide" then frame:Hide() else frame:Show() end
    end
end

UnregisterStateDriver = function() end
C_Timer = { After = function(_, fn) fn() end }
GetTime = function() return 0 end
local cvars = { GamePadStickAxisButtons = "0" }
C_CVar = {
    GetCVar = function(name) return cvars[name] end,
    SetCVar = function(name, value) cvars[name] = value end,
}

local Frame = {}
Frame.__index = Frame
function Frame:RegisterEvent(event) self.events[event] = true end
function Frame:UnregisterEvent(event) self.events[event] = nil end
function Frame:UnregisterAllEvents() self.events = {} end
function Frame:SetScript(script, fn) self.scripts[script] = fn end
local function SetShown(frame, shown)
    if frame.shown == shown then return end
    local visibility = {}
    for _, existing in ipairs(frames) do visibility[existing] = existing:IsVisible() end
    frame.shown = shown
    for _, existing in ipairs(frames) do
        local visible = existing:IsVisible()
        if visible ~= visibility[existing] then
            local callback = existing.scripts[visible and "OnShow" or "OnHide"]
            if callback then callback(existing) end
        end
    end
end
function Frame:Show() SetShown(self, true) end
function Frame:Hide() SetShown(self, false) end
function Frame:IsShown() return self.shown end
function Frame:IsVisible()
    return self.shown and (not self.parent or not self.parent.IsVisible or self.parent:IsVisible())
end
function Frame:GetParent() return self.parent end
function Frame:SetChecked(value) self.checked = value end
function Frame:GetChecked() return self.checked end
function Frame:SetEnabled(enabled) self.enabled = enabled end
function Frame:IsEnabled() return self.enabled ~= false end
function Frame:LockHighlight() self.highlighted = true end
function Frame:UnlockHighlight() self.highlighted = false end
function Frame:SetText(value) self.text = value end
function Frame:SetFormattedText(format, ...)
    self.text, self.formattedWith = string.format(format, ...), format
end
function Frame:GetText() return self.text end
function Frame:SetFocus() self.focused = true end
-- The client fires OnEditFocusLost only when the frame actually had focus.
function Frame:ClearFocus()
    local hadFocus = self.focused == true
    self.focused = false
    if hadFocus and self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
end
function Frame:HasFocus() return self.focused == true end
function Frame:IsMouseOver() return self.mouseOver == true end
function Frame:SetCursorPosition(position) self.cursorPosition = position end
function Frame:GetCursorPosition() return self.cursorPosition or 0 end
function Frame:SetAttribute(name, value)
    self.attributes = self.attributes or {}
    self.attributes[name] = value
end
function Frame:HookScript(name, handler)
    local previous = self.scripts[name]
    self.scripts[name] = function(...)
        if previous then previous(...) end
        handler(...)
    end
end
function Frame:SetPassThroughButtons(...) self.passThroughButtons = { ... } end
function Frame:GetAttribute(name) return self.attributes and self.attributes[name] end
function Frame:SetFrameRef(name, frame)
    self.frameRefs = self.frameRefs or {}
    self.frameRefs[name] = frame
end
-- In the client this works only inside secure snippets, which the tests load under their own chunk names.
function Frame:GetFrameRef(name)
    assert(not debug.getinfo(2, "S").source:find("Modules/", 1, true), "GetFrameRef was called outside a secure snippet")
    return self.frameRefs[name]
end
function Frame:WrapScript(frame, script, pre, post)
    frame.secureWrap = { header = self, script = script, pre = pre, post = post }
end
function Frame:EnableKeyboard(enabled) self.keyboardEnabled = enabled end
function Frame:EnableGamePadButton(enabled) self.gamepadButtonEnabled = enabled end
function Frame:EnableGamePadStick(enabled) self.gamepadStickEnabled = enabled end
function Frame:SetPropagateKeyboardInput(enabled) self.propagateKeyboard = enabled end
function Frame:SetTexture(value) self.textureID = value end
function Frame:SetColorTexture(...) self.colorTexture = { ... } end
function Frame:SetAtlas(value, useAtlasSize) self.atlas, self.useAtlasSize = value, useAtlasSize end
function Frame:SetRotation(value) self.rotation = value end
function Frame:SetFontString(value) self.fontString = value end
function Frame:SetDesaturated(value) self.desaturated = value end
function Frame:SetAlpha(value) self.alpha = value end
function Frame:SetBlendMode(value) self.blendMode = value end
function Frame:SetStatusBarColor(r, g, b, a) self.statusBarColor = { r, g, b, a } end
function Frame:GetStatusBarColor()
    local c = self.statusBarColor or { 0, 1, 0, 1 }
    return c[1], c[2], c[3], c[4] or 1
end
function Frame:SetStatusBarDesaturated(value) self.statusBarDesaturated = value end
function Frame:IsStatusBarDesaturated() return self.statusBarDesaturated == true end
function Frame:EnableMouse(value) self.mouseEnabled = value end
function Frame:SetScrollChild(child) self.child = child end
function Frame:SetVerticalScroll(value) self.verticalScroll = value end
function Frame:GetVerticalScroll() return self.verticalScroll or 0 end
function Frame:CreateTexture()
    return setmetatable({}, Frame)
end
function Frame:CreateMaskTexture()
    local mask = self:CreateTexture()
    mask.isMask = true
    return mask
end
function Frame:AddMaskTexture(mask) self.mask = mask end
function Frame:SetVertexColor(...) self.vertexColor = { ... } end
function Frame:SetTexCoord(...) self.texCoord = { ... } end
function Frame:SetPoint(...) self.point = { ... } end
function Frame:SetSize(w, h) self.width, self.height = w, h end
function Frame:SetHeight(h) self.height = h end
function Frame:SetWidth(w) self.width = w end
function Frame:GetWidth() return self.width or 0 end
function Frame:GetHeight() return self.height or 0 end
function Frame:GetFrameLevel() return self.frameLevel or 0 end
function Frame:SetFrameLevel(level) self.frameLevel = level end
function Frame:SetScale(value) self.scale = value end
function Frame:GetEffectiveScale() return self.scale or 1 end
function Frame:GetCenter() return self.centerX or 960, self.centerY or 420 end
function Frame:StartMoving() self.moving = true end
function Frame:StopMovingOrSizing() self.moving = false end
function Frame:SetMovable(value) self.movable = value end
function Frame:SetClampedToScreen(value) self.clamped = value end
function Frame:SetMinMaxValues(min, max) self.min, self.max = min, max end
function Frame:SetValueStep(value) self.step = value end
function Frame:SetObeyStepOnDrag(value) self.obeyStep = value end
function Frame:SetValue(value)
    self.value = math.max(self.min, math.min(self.max, value))
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, self.value) end
end
function Frame:SetJustifyH(value) self.justify = value end
function Frame:SetTextHeight(value) self.textHeight = value end
GetRealZoneText = function() return "Elwynn Forest" end
function Frame:GetLeft() end
function Frame:GetBottom() end
function Frame:GetFont() return self.fontFile or "Fonts\\FRIZQT__.TTF", self.textHeight or 12, self.fontFlags or "" end
function Frame:SetFont(file, size, flags) self.fontFile, self.textHeight, self.fontFlags = file, size, flags end
function Frame:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a } end
function Frame:CreateFontString(name)
    local font = setmetatable({}, Frame)
    self.fonts[#self.fonts + 1] = font
    if name then _G[name] = font end
    return font
end
local function noop() end
for _, name in ipairs({ "RegisterForDrag", "SetBackdropColor",
    "SetBackdropBorderColor", "SetAllPoints", "ClearAllPoints",
    "SetMultiLine", "SetAutoFocus", "SetFontObject", "SetFrameStrata", "SetWordWrap",
    "RegisterForClicks", "SetHighlightTexture", "SetHitRectInsets", "SetMaxBytes",
    "HighlightText", "SetBackdrop", "SetPushedTextOffset", "SetShadowColor", "EnableMouseWheel", "Clear",
    "SetNumeric", "SetMaxLetters", "SetDrawBling", "SetDrawEdge", "SetSwipeColor", "SetHideCountdownNumbers", "SetCooldown" }) do
    Frame[name] = noop
end

function CreateFrame(kind, name, parent, template)
    local frame = setmetatable({
        events = {}, scripts = {}, fonts = {}, shown = true,
        template = template, parent = parent,
    }, Frame)
    if template == "BackdropTemplate" then frame.SetBackdrop = noop end
    if name then _G[name] = frame end
    if name == "PlayerFrame" then
        frame.healthbar = CreateFrame("Frame", "PlayerFrameHealthBar", frame)
        frame.healthbar.unit = "player"
    elseif name == "TargetFrame" then
        frame.healthbar = CreateFrame("Frame", "TargetFrameHealthBar", frame)
        frame.healthbar.unit = "target"
        frame.CheckFaction = function() end
    end
    if template == "UICheckButtonTemplate" and name then
        _G[name .. "Text"] = setmetatable({}, Frame)
    end
    if template == "OptionsSliderTemplate" and name then
        for _, suffix in ipairs({ "Low", "High", "Text" }) do
            _G[name .. suffix] = setmetatable({}, Frame)
        end
    end
    frames[#frames + 1] = frame
    return frame
end

SecureStateDriverManager = CreateFrame("Frame", "SecureStateDriverManager")
Minimap = CreateFrame("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)

local function fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end

local spells = {
    [1459] = { name = "Arcane Intellect", iconID = 135932 },
    [21562] = { name = "Prayer of Fortitude", iconID = 135941 },
}
local buffs = {}
local partyAuras = {}
local partyNames = {
    party1 = "Party One", party2 = "Party Two", party3 = "Party Three", party4 = "Party Four",
}
local knownSpells = true
IsSpellKnown = function(id) return knownSpells == true or (type(knownSpells) == "table" and knownSpells[id] == true) end
C_EventUtils = { IsEventValid = function(event) return event ~= "TRADE_SKILL_UPDATE" end }
C_Spell = { GetSpellInfo = function(id) return spells[id] end }
C_UnitAuras = {
    GetBuffDataByIndex = function(unit, index)
        assert(unit == "player" or unit:match("^party[1-4]$"), "Unexpected unit: " .. tostring(unit))
        if unit == "player" then return buffs[index] end
        return partyAuras[unit] and partyAuras[unit][index]
    end,
}
UnitExists = function(unit) return unit == "player" or partyAuras[unit] ~= nil end
UnitName = function(unit) return partyNames[unit] or unit end
GameTooltip = {
    SetOwner = noop, SetSpellByID = noop, SetText = noop, AddLine = noop, Show = noop, Hide = noop,
    IsOwned = function() return false end,
}

local unitClasses = { player = { "Warrior", "WARRIOR" } }
local npcUnits = {}
RAID_CLASS_COLORS = {
    WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
    MAGE = { r = 0.40, g = 0.60, b = 1.00 },
    PRIEST = { r = 1.00, g = 1.00, b = 1.00 },
}
C_ClassColor = {
    GetClassColor = function(token)
        local color = RAID_CLASS_COLORS[token]
        if color then return { r = color.r, g = color.g, b = color.b, a = 1 } end
    end,
}
UnitClass = function(unit)
    local entry = unitClasses[unit]
    if entry then return entry[1], entry[2] end
end
UnitClassBase = function(unit)
    local entry = unitClasses[unit]
    return entry and entry[2]
end
UnitIsPlayer = function(unit) return unitClasses[unit] ~= nil and not npcUnits[unit] end
-- Model the client's color write and its early returns, not a sampled screen
-- color (texture shading is applied by the renderer, not SetStatusBarColor).
UnitFrameHealthBar_Update = function(bar, unit)
    if bar.lockValues or bar.lockColor or bar.unit ~= unit then return end
    if UnitIsConnected and not UnitIsConnected(unit) then
        bar:SetStatusBarColor(0.5, 0.5, 0.5)
    else
        bar:SetStatusBarColor(0, 1, 0)
    end
end
local secureHooks = {}
function hooksecurefunc(ownerOrName, nameOrFn, callback)
    local owner, name, fn
    if type(ownerOrName) == "string" then
        owner, name, fn = _G, ownerOrName, nameOrFn
    else
        owner, name, fn = ownerOrName, nameOrFn, callback
    end
    if type(owner[name]) ~= "function" then return end
    local ownerHooks = secureHooks[owner]
    if not ownerHooks then ownerHooks = {}; secureHooks[owner] = ownerHooks end
    local state = ownerHooks[name]
    if not state then
        state = { original = owner[name], callbacks = {} }
        ownerHooks[name] = state
        owner[name] = function(...)
            local args, count = { ... }, select("#", ...)
            state.original(table.unpack(args, 1, count))
            for _, cb in ipairs(state.callbacks) do cb(table.unpack(args, 1, count)) end
        end
    end
    table.insert(state.callbacks, fn)
end
local function hookCount(ownerOrName, name)
    local owner, key
    if name then owner, key = ownerOrName, name else owner, key = _G, ownerOrName end
    local state = secureHooks[owner] and secureHooks[owner][key]
    return state and #state.callbacks or 0
end

PlayerFrame = CreateFrame("Frame", "PlayerFrame", UIParent)
TargetFrame = CreateFrame("Frame", "TargetFrame", UIParent)

local function load(path) assert(loadfile(path))("m_utils") end
local function lastMessageContains(text)
    assert(messages[#messages]:find(text, 1, true), messages[#messages])
end
local function commandKey(command)
    for key in pairs(SlashCmdList) do
        if _G["SLASH_" .. key .. "1"] == "/" .. command then return key end
    end
    error("Command not registered: " .. command)
end

load("Core.lua")
load("ConfigStyle.lua")
load("Lib/SpellSearch.lua")
load("ConfigPad.lua")
load("ConfigShortcut.lua")
load("Config.lua")
load("Modules/ExampleFeature.lua")
load("Modules/BuffConditions.lua")
load("Modules/BuffPresets.lua")
load("Modules/m_buffs.lua")
local addon = m_utils
assert(loadfile("tests/conditions.lua"))(addon.BuffConditions)
local example = addon:GetModule("Example")
local defaults = addon:RegisterModule({ name = "Default", defaultEnabled = true })
local brokenConfig = addon:RegisterModule({ name = "BrokenConfig" })
function brokenConfig:BuildConfigUI()
    error("Expected config failure")
end
local healthyConfigBuilt = false
local healthyConfig = addon:RegisterModule({ name = "HealthyConfig" })
function healthyConfig:BuildConfigUI()
    healthyConfigBuilt = true
end
assert(m_utilsDB == nil and example.db == nil, "DB initialized before SavedVariables")
assert(not addon:EnableModule("Example"), "Enabled before settings loaded")

-- Simulate the client loading SavedVariables after all addon files execute.
m_utilsDB = { version = 1, modules = {
    Example = { enabled = true, custom = 42 }, m_buffs = { enabled = false },
} }
fire("ADDON_LOADED", "OtherAddon")
assert(example.db == nil)
fire("ADDON_LOADED", "m_utils")
assert(example.db == m_utilsDB.modules.Example)
assert(example.db.custom == 42 and defaults.db.enabled)
fire("PLAYER_LOGIN")
assert(example.enabled and defaults.enabled)
assert(m_utilsConfigFrame.template == "BackdropTemplate")
assert(not m_utilsConfigFrame:IsShown())
assert(healthyConfigBuilt, "Broken config prevented later module settings from building")
assert(m_utilsConfigPage4.fonts[1].text == "Unable to build module settings. See chat for details.")
local configErrorReported = false
for _, message in ipairs(messages) do
    if message:find("Expected config failure", 1, true) then configErrorReported = true end
end
assert(configErrorReported, "Config failure was not reported")
assert(addon:BuildConfigUI() == m_utilsConfigFrame)
assert(m_utilsConfigFrame.width == 1064 and m_utilsConfigFrame.height == 728)
-- Every feature is in the left pane; modules without a group of their own go under Extras with their plain names.
assert(m_utilsConfigTab2.fonts[1].text == "Buff reminders" and m_utilsConfigTab1.fonts[1].text == "Example")
for i = 1, 4 do
    assert(_G["m_utilsConfigTab" .. i].parent == m_utilsConfigNav and m_utilsConfigTab2:IsShown())
    assert(_G["m_utilsConfigPage" .. i].parent == m_utilsConfigPane)
    assert(_G["m_utilsConfigCheck" .. i].parent == _G["m_utilsConfigTab" .. i])
end
assert(m_utilsConfigScroll.child == m_utilsConfigPane)
assert(m_utilsConfigTab2.highlighted and m_utilsConfigPage2:IsShown(), "The first feature is not selected")
assert(m_utilsConfigTab2.point[3] > m_utilsConfigTab1.point[3], "Combat is not above Extras")
-- One feature's settings show at a time; clicking it again keeps them.
m_utilsConfigTab3.scripts.OnClick()
assert(m_utilsConfigPage3:IsShown() and not m_utilsConfigPage2:IsShown() and not m_utilsConfigTab2.highlighted)
m_utilsConfigTab3.scripts.OnClick()
assert(m_utilsConfigPage3:IsShown() and addon:GetConfigHome() == m_utilsConfigTab3)
m_utilsConfigTab2.scripts.OnClick()
addon:StepConfigFeature(-1)
assert(not m_utilsConfigPage2:IsShown(), "L1 did not wrap around")
addon:StepConfigFeature(1)
assert(m_utilsConfigPage2:IsShown())

fire("PLAYER_LEVEL_UP", 12)
lastMessageContains("You reached level 12!")
local exampleKey = commandKey("example")
SlashCmdList[exampleKey]("hello")
lastMessageContains("You said: hello")

example:RegisterSlashCommand("second", function(self, msg)
    assert(self == example and msg == "test")
    self:Print("Second command")
end)
local secondKey = commandKey("second")
assert(secondKey ~= exampleKey)
SlashCmdList[secondKey]("test")
lastMessageContains("Second command")

local tracked = example:TrackFrame(CreateFrame("Frame"))
SlashCmdList.MUTILS("disable eXaMpLe")
assert(not example.enabled and not m_utilsDB.modules.Example.enabled)
assert(next(example._handlers) == nil)
assert(not tracked:IsShown())
local count = #messages
fire("PLAYER_LEVEL_UP", 13)
assert(#messages == count, "Disabled module still receives events")
SlashCmdList[exampleKey]("ignored")
lastMessageContains("is disabled")

SlashCmdList.MUTILS("toggle Example")
assert(example.enabled and m_utilsDB.modules.Example.enabled)
assert(not tracked:IsShown(), "Core restored a frame without the module requesting it")
assert(commandKey("example") == exampleKey, "Re-enable allocated a new slash key")
SlashCmdList.MUTILS("toggle DoesNotExist")
lastMessageContains("Unknown module: DoesNotExist")

local visibility = addon:RegisterModule({ name = "Visibility" })
function visibility:OnEnable()
    if not self.display then
        self.display = self:TrackFrame(CreateFrame("Frame"))
    elseif self.shouldShow then
        self.display:Show()
    else
        self.display:Hide()
    end
end
assert(addon:EnableModule(visibility, true))
assert(visibility.display:IsShown())
assert(addon:DisableModule(visibility, true))
assert(not visibility.display:IsShown())
assert(addon:EnableModule(visibility, true))
assert(not visibility.display:IsShown(), "Core overrode OnEnable visibility")
assert(addon:DisableModule(visibility, true))
visibility.shouldShow = true
assert(addon:EnableModule(visibility, true))
assert(visibility.display:IsShown(), "Module could not show its frame on re-enable")

-- Modules registered after DB initialization must bind to the loaded DB too.
local brokenFrame
local broken = addon:RegisterModule({
    name = "Broken",
    OnEnable = function(self)
        brokenFrame = self:TrackFrame(CreateFrame("Frame"))
        self:RegisterEvent("TEST", function() end)
        error("Expected failure")
    end,
})
SlashCmdList.MUTILS("enable Broken")
lastMessageContains("OnEnable failed")
assert(not broken.enabled and not broken.db.enabled)
assert(not brokenFrame:IsShown() and next(broken._handlers) == nil)

SlashCmdList.MUTILS("")
assert(m_utilsConfigFrame:IsShown())
local check = m_utilsConfigCheck1
check:SetChecked(false)
check.scripts.OnClick(check)
assert(not example.enabled and not check:GetChecked())
check:SetChecked(true)
check.scripts.OnClick(check)
assert(example.enabled and check:GetChecked())

local missing = addon:GetModule("m_buffs")
assert(not missing.enabled)
local sizeSlider = m_utilsBuffSizeSlider
local lockButton = m_utilsBuffLockButton
assert(lockButton.parent == m_utilsConfigPage2 and lockButton.text == "Lock position")
lockButton.scripts.OnClick()
assert(missing.db.positionLocked and lockButton.text == "Unlock position")
assert(not missing.enabled and not missing.display, "Locking enabled the reminder module")
lockButton.scripts.OnClick()
assert(not missing.db.positionLocked and lockButton.text == "Lock position")
assert(sizeSlider.parent == m_utilsConfigPage2 and sizeSlider.min == 16 and sizeSlider.max == 96)
assert(sizeSlider.step == 1 and sizeSlider.obeyStep)
sizeSlider:SetValue(48)
assert(missing.db.iconSize == 48 and not missing.enabled and not missing.display)
sizeSlider:SetValue(36)
local function buffCheck(id)
    for _, frame in ipairs(frames) do
        if frame.template == "UICheckButtonTemplate" and frame.spellID == id and frame:IsShown() then
            return frame
        end
    end
end
local function selectBuff(id, checked)
    local row = assert(buffCheck(id), "Buff checkbox missing: " .. id)
    row:SetChecked(checked)
    row.scripts.OnClick(row)
end
local function groupCheck(index)
    for _, frame in ipairs(frames) do
        if frame.template == "UICheckButtonTemplate" and frame.groupIndex == index and frame:IsShown() then
            return frame
        end
    end
end
addon:SelectConfigFeature("m_buffs")
buffs = {
    { name = "Arcane Intellect", icon = 135932, spellId = 1459 },
    { name = "Prayer of Fortitude", icon = 135941, spellId = 21562 },
    { name = "Arcane Intellect", icon = 135932, spellId = 1459 },
}
fire("UNIT_AURA", "target")
assert(not buffCheck(1459), "Another unit refreshed the buff list")
fire("UNIT_AURA", "player")
assert(buffCheck(1459).label.text == "Arcane Intellect")
assert(buffCheck(1459).icon.textureID == 135932)
assert(buffCheck(1459).parent.parent.parent == m_utilsConfigPage2)
assert(not buffCheck(1459):GetChecked())
selectBuff(1459, true)
selectBuff(21562, true)
selectBuff(1459, true)
assert(#missing.db.buffs == 2, "Duplicate spell IDs were not removed")
assert(buffCheck(1459):GetChecked() and buffCheck(21562):GetChecked())
assert(not missing.enabled, "Selecting buffs enabled the reminder module")
addon:SelectConfigFeature("Example")
addon:SelectConfigFeature("m_buffs")
assert(buffCheck(1459):GetChecked(), "Tab switching discarded selections")
addon:SelectConfigFeature("Example")
buffs = {}
fire("UNIT_AURA", "player")
assert(buffCheck(1459).label.text == "Arcane Intellect", "Hidden settings refreshed unexpectedly")
addon:SelectConfigFeature("m_buffs")
assert(buffCheck(1459).label.text == "Arcane Intellect (missing)", "Showing settings did not refresh buffs")
buffs = {}
fire("UNIT_AURA", "player")
assert(buffCheck(1459).label.text == "Arcane Intellect (missing)")
assert(buffCheck(1459):GetChecked(), "An expired buff lost its selection")
assert(addon:EnableModule("m_buffs"))
assert(missing.display:IsShown() and #missing.icons == 2)
assert(missing.icons[1].spellID == 1459)
assert(missing.icons[1].texture.textureID == 135932)
assert(missing.display.movable and missing.display.clamped)
local firstIcon = missing.icons[1]
firstIcon.scripts.OnDragStart(firstIcon)
assert(missing.display.moving and missing.dragging)
missing.display.centerX, missing.display.centerY = 1100, 620
firstIcon.scripts.OnDragStop(firstIcon)
assert(not missing.display.moving and not missing.dragging)
assert(missing.db.position.x == 140 and missing.db.position.y == 80)
assert(missing.display.point[4] == 140 and missing.display.point[5] == 80)
firstIcon.scripts.OnDragStart(firstIcon)
lockButton.scripts.OnClick()
assert(missing.db.positionLocked and not missing.display.movable)
assert(not missing.dragging and not missing.display.moving, "Locking did not stop an active drag")
firstIcon.scripts.OnDragStart(firstIcon)
assert(not missing.dragging and not missing.display.moving, "Locked reminders could be dragged")
firstIcon.scripts.OnDragStop(firstIcon)
assert(missing.db.position.x == 140 and missing.db.position.y == 80)
sizeSlider:SetValue(38)
assert(missing.db.iconSize == 38)
assert(firstIcon.width == 38 and missing.icons[2].width == 38)
-- The second icon's center is 42 + 19 from the left, in the icon's own scale.
assert(missing.icons[2].point[4] * missing.icons[2].scale == 61 and missing.display.width == 80)
sizeSlider:SetValue(200)
assert(missing.db.iconSize == 96 and firstIcon.width == 96)
sizeSlider:SetValue(0)
assert(missing.db.iconSize == 16 and firstIcon.width == 16)
sizeSlider:SetValue(36)
assert(missing.db.iconSize == 36)
lockButton.scripts.OnClick()
assert(not missing.db.positionLocked and missing.display.movable)
buffs = { { name = "Arcane Intellect", spellId = 1459 } }
fire("UNIT_AURA", "target")
assert(missing.icons[1].spellID == 1459, "Another unit triggered an update")
fire("UNIT_AURA", "player")
assert(missing.icons[1].spellID == 21562 and not missing.icons[2]:IsShown())
buffs[2] = { name = "Prayer of Fortitude", spellId = 21562 }
firstIcon.scripts.OnDragStart(firstIcon)
fire("UNIT_AURA", "player")
assert(not missing.display:IsShown())
assert(not missing.dragging and not missing.display.moving, "Hidden reminders kept moving")
assert(addon:DisableModule("m_buffs"))
buffs = {}
fire("UNIT_AURA", "player")
assert(not missing.display:IsShown())
assert(addon:EnableModule("m_buffs"))
assert(missing.display:IsShown() and missing.icons[2]:IsShown())
assert(missing.display.point[4] == 140 and missing.display.point[5] == 80)
assert(missing.icons[2].width == 36, "Re-enable lost the saved size")
assert(addon:DisableModule("m_buffs"))
assert(not missing.display:IsShown())
assert(addon:EnableModule("m_buffs"))
assert(missing.display:IsShown(), "Re-enable did not show missing buffs")

-- Defaults are independent, editable tracking rules.
local originalSelections = missing.db.buffs
local groupedSpells = {
    { 19740, "Blessing of Might" }, { 19742, "Blessing of Wisdom" },
    { 25916, "Greater Blessing of Might" }, { 465, "Devotion Aura" },
    { 7294, "Retribution Aura" }, { 10293, "Devotion Aura" },
    { 687, "Demon Skin" }, { 706, "Demon Armor" }, { 11735, "Demon Armor" },
}
for _, spell in ipairs(groupedSpells) do
    spells[spell[1]] = { name = spell[2], iconID = spell[1] }
end
missing.db.buffs = {}
buffs = {
    { name = "Blessing of Might", spellId = 19740 },
    { name = "Demon Skin", spellId = 687 },
}
fire("UNIT_AURA", "player")
assert(buffCheck(19740).label.text == "Blessing of Might")
assert(#missing:GetGroups() == 3 and not missing:GetGroups()[1].tracked)
for _, group in ipairs(missing:GetGroups()) do group.tracked = true end
missing:UpdateBuffs()
assert(missing.icons[1].spellID == 465 and not missing.icons[2]:IsShown())
missing:GetGroups()[2].tracked = false
missing:UpdateBuffs()
assert(not missing.display:IsShown(), "Active grouped buffs were reported missing")
missing:GetGroups()[2].tracked = true
buffs = {}
fire("UNIT_AURA", "player")
assert(missing.icons[1].spellID == 19740 and missing.icons[2].spellID == 465)
assert(missing.icons[3].spellID == 687 and #missing.icons == 3)
assert(missing.icons[1].groupName == "Paladin blessings")
buffs = {
    { name = "Greater Blessing of Might", spellId = 25916 },
    { name = "Demon Armor", spellId = 11735 },
    { name = "Devotion Aura", spellId = 10293 },
}
fire("UNIT_AURA", "player")
assert(not missing.display:IsShown(), "Unselected ranks or greater blessings did not satisfy groups")
local rankGroup = assert(missing:SaveGroup(nil, "Armor ranks", "706, 11735", true))
assert(#missing:GetGroups()[rankGroup].ids == 1, "Saving retained duplicate ranks")
assert(missing:GetGroups()[rankGroup].ids[1] == 706)
assert(not missing.display:IsShown(), "A different rank did not satisfy a single-member group")
missing:SetBuffTracked(706, true)
assert(missing.display:IsShown() and missing.icons[1].spellID == 706,
    "Rank-independent groups changed individual spell tracking")
missing:SetBuffTracked(706, false)
missing:DeleteGroup(rankGroup)
assert(not missing.display:IsShown())
table.remove(buffs, 1)
fire("UNIT_AURA", "player")
assert(missing.display:IsShown() and missing.icons[1].spellID == 19740)
assert(not missing.icons[2]:IsShown(), "One missing group affected other groups")
assert(missing:SaveGroup(1, "My blessings", "19742, 19742 25916", true) == 1)
assert(#missing:GetGroups()[1].ids == 2, "Duplicate group members were retained")
assert(missing.icons[1].spellID == 19742, "Editing did not update the group immediately")
assert(not missing:SaveGroup(1, " ", "19740", true))
assert(not missing:SaveGroup(1, "Bad", "19740, nope", true))
assert(not missing:SaveGroup(1, "Bad", "0", true))
assert(not missing:SaveGroup(1, "Bad", "1.5", true))
assert(not missing:SaveGroup(1, "Bad", "", true))
assert(missing:GetGroups()[1].name == "My blessings", "Invalid edits changed saved data")
-- Individual tracking is exact even when that spell belongs to a group.
missing:SetBuffTracked(687, true)
assert(missing.icons[1].spellID == 687 and missing.icons[2].spellID == 19742)
missing:SetBuffTracked(687, false)
assert(addon:DisableModule("m_buffs"))
assert(missing:SaveGroup(1, "My blessings", "19742 25916", false))
assert(addon:EnableModule("m_buffs"))
assert(not missing.display:IsShown(), "Removed group remained tracked after re-enable")
for _, group in ipairs(missing:GetGroups()) do group.tracked = false end
-- The editor supports creation, navigation, edits, deletion, and validation.
assert(#missing:SearchSpells("") == 0)
assert(#missing:SearchSpells("  bLeSsInG  ") == 3)
assert(#missing:SearchSpells("blessing.*") == 0, "Search interpreted patterns")
assert(missing:SearchSpells("25916")[1].id == 25916)
assert(#missing:SearchSpells("Demon Armor") == 1, "Search returned one result per rank")
spells[999] = { name = "Test Ward", iconID = 999 }
GetNumSpellTabs = function() return 1 end
GetSpellTabInfo = function() return "General", nil, 5, 2 end
GetSpellBookItemInfo = function(slot, bank)
    assert(bank == "spell" and (slot == 6 or slot == 7))
    return slot == 6 and "SPELL" or "FUTURESPELL", 999
end
assert(#missing:SearchSpells("ward") == 1, "Spellbook search failed or returned duplicates")
GetNumSpellTabs, GetSpellTabInfo, GetSpellBookItemInfo = nil, nil, nil
Enum = { SpellBookSpellBank = { Player = 0 } }
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 2, numSpellBookItems = 1 } end,
    GetSpellBookItemInfo = function(slot, bank)
        assert(slot == 3 and bank == 0)
        return { spellID = 999 }
    end,
}
assert(missing:SearchSpells("ward")[1].id == 999)
C_SpellBook = nil
local spellLookup = C_Spell.GetSpellInfo
C_Spell.GetSpellInfo = function(id)
    if id == "Test Ward" then return { name = "Test Ward", iconID = 999, spellID = 999 } end
    return spellLookup(id)
end
assert(missing:SearchSpells("Test Ward")[1].id == 999, "Exact name lookup failed")
C_Spell.GetSpellInfo = spellLookup
local modernSpells = C_Spell
C_Spell = nil
GetSpellInfo = function(value)
    if value == "Test Ward" then return "Test Ward", "", 999, 0, 0, 0, 999 end
    local spell = spells[value]
    if spell then return spell.name, "", spell.iconID, 0, 0, 0, value end
end
assert(missing:SearchSpells("Test Ward")[1].id == 999, "Legacy exact name lookup failed")
C_Spell, GetSpellInfo = modernSpells, nil
local searchBuffs = buffs
buffs = { { spellId = 1001, name = "Borrowed Ward", icon = 1001 } }
assert(missing:SearchSpells("borrowed")[1].id == 1001, "Active buff search required a known spell")
buffs = searchBuffs
m_utilsBuffGroupsButton.scripts.OnClick()
assert(m_utilsBuffGroupEditor:IsVisible())
assert(m_utilsBuffGroupName:GetText() == "My blessings")
assert(m_utilsBuffGroupEditor.width == 854 and m_utilsBuffGroupEditor.height == 650)
assert(m_utilsBuffGroupTabsScroll.child == m_utilsBuffGroupTabs)
assert(m_utilsBuffGroupTab1.text == "My blessings" and m_utilsBuffGroupTab1.highlighted)
assert(m_utilsBuffGroupTab2:IsShown() and not m_utilsBuffGroupTab2.highlighted)
local function memberIcons()
    local result = {}
    for _, frame in ipairs(frames) do
        if frame.parent == m_utilsBuffGroupMembers and frame.memberIndex and frame:IsShown() then
            result[frame.memberIndex] = frame
        end
    end
    return result
end
assert(#memberIcons() == 2 and memberIcons()[1].spellID == 19742)
assert(memberIcons()[1].texture.textureID == 19742)
m_utilsBuffGroupNew.scripts.OnClick()
assert(#memberIcons() == 0, "New group retained old icons")
assert(not m_utilsBuffGroupTab1.highlighted, "New group left an existing tab selected")
m_utilsBuffGroupName:SetText("Custom")
GetNumSpellTabs = function() return 1 end
GetSpellTabInfo = function() return "Spells", nil, 0, 2 end
GetSpellBookItemInfo = function(slot) return "SPELL", slot == 1 and 1459 or 21562 end
m_utilsBuffGroupFindSpells.scripts.OnClick()
assert(m_utilsBuffSpellSearch:IsVisible())
local function searchSpell(query, id)
    m_utilsBuffSpellQuery:SetText(query)
    m_utilsBuffSpellQuery.scripts.OnTextChanged()
    for _, frame in ipairs(frames) do
        if frame.spellID == id and frame.spellName and frame:IsVisible() then return frame end
    end
    error("Search result missing: " .. id)
end
local intellectResult = searchSpell("intellect", 1459)
intellectResult.scripts.OnClick(intellectResult)
intellectResult.scripts.OnClick(intellectResult)
assert(#memberIcons() == 1 and memberIcons()[1].spellID == 1459, "Search added a duplicate")
local fortitudeResult = searchSpell("fortitude", 21562)
fortitudeResult.scripts.OnClick(fortitudeResult)
assert(#memberIcons() == 2 and memberIcons()[2].spellID == 21562)
assert(#missing:GetGroups() == 3, "Search saved a group before Save was clicked")
m_utilsBuffSpellSearchClose.scripts.OnClick()
assert(not m_utilsBuffSpellSearch:IsShown())
m_utilsBuffGroupTracked:SetChecked(true)
m_utilsBuffGroupSave.scripts.OnClick()
assert(#missing:GetGroups() == 4 and missing:GetGroups()[4].tracked)
assert(missing:GetGroups()[4].name == "Custom")
assert(groupCheck(4) and groupCheck(4):GetChecked())
assert(groupCheck(4).label.text == "Custom [Group] (missing)")
assert(groupCheck(4).icon.textureID == 135932)
groupCheck(4).scripts.OnEnter(groupCheck(4))
groupCheck(4).scripts.OnLeave()
assert(m_utilsBuffGroupTab4.text == "Custom" and m_utilsBuffGroupTab4.highlighted)
local firstMember = memberIcons()[1]
firstMember.scripts.OnClick(firstMember)
assert(#memberIcons() == 1 and memberIcons()[1].spellID == 21562)
assert(#missing:GetGroups()[4].ids == 2, "Removing an icon saved before Save was clicked")
m_utilsBuffGroupSave.scripts.OnClick()
assert(#missing:GetGroups()[4].ids == 1 and missing:GetGroups()[4].ids[1] == 21562)
-- Add the removed alternative back through search.
m_utilsBuffGroupFindSpells.scripts.OnClick()
local restored = searchSpell("1459", 1459)
restored.scripts.OnClick(restored)
m_utilsBuffSpellSearchClose.scripts.OnClick()
GetNumSpellTabs, GetSpellTabInfo, GetSpellBookItemInfo = nil, nil, nil
m_utilsBuffGroupSave.scripts.OnClick()
assert(missing.icons[1].groupName == "Custom")
buffs = { { name = "Arcane Intellect", spellId = 1459 } }
fire("UNIT_AURA", "player")
assert(not missing.display:IsShown(), "Custom group ignored its alternative")
assert(groupCheck(4).label.text == "Custom [Group]", "Active alternative left group marked missing")
m_utilsBuffGroupName:SetText("Renamed")
m_utilsBuffGroupSave.scripts.OnClick()
assert(missing:GetGroups()[4].name == "Renamed")
assert(groupCheck(4).label.text == "Renamed [Group]", "Rename did not refresh the main list")
local mainGroup = groupCheck(4)
mainGroup:SetChecked(false)
mainGroup.scripts.OnClick(mainGroup)
assert(not missing:GetGroups()[4].tracked and not groupCheck(4),
    "Main-page checkbox did not stop group tracking")
m_utilsBuffGroupSave.scripts.OnClick()
assert(missing:GetGroups()[4].tracked and groupCheck(4), "Re-enabled group did not return to main list")
assert(m_utilsBuffGroupTab4.text == "Renamed")
m_utilsBuffGroupTab3.scripts.OnClick(m_utilsBuffGroupTab3)
assert(m_utilsBuffGroupName:GetText() == "Warlock armor")
assert(m_utilsBuffGroupTab3.highlighted and not m_utilsBuffGroupTab4.highlighted)
assert(#memberIcons() == 6, "Switching groups did not collapse duplicate ranks")
assert(memberIcons()[2].texture.textureID == 134400, "Unknown spell did not use a fallback icon")
memberIcons()[2].scripts.OnEnter(memberIcons()[2])
memberIcons()[2].scripts.OnLeave()
m_utilsBuffGroupFindSpells.scripts.OnClick()
local armorRank = searchSpell("11735", 11735)
armorRank.scripts.OnClick(armorRank)
m_utilsBuffSpellSearchClose.scripts.OnClick()
assert(#memberIcons() == 6, "Adding another rank duplicated a member icon")
m_utilsBuffGroupTab4.scripts.OnClick(m_utilsBuffGroupTab4)
assert(m_utilsBuffGroupName:GetText() == "Renamed")
assert(#memberIcons() == 2, "Switching to a smaller group left stale icons")
m_utilsBuffGroupDelete.scripts.OnClick()
assert(#missing:GetGroups() == 3)
assert(not groupCheck(4), "Deleted group remained on the main page")
assert(m_utilsBuffGroupTab4.preset and m_utilsBuffGroupTab4.text ~= "Renamed" and m_utilsBuffGroupTab3.highlighted)
-- The sidebar scrolls to distant selections and reindexes after middle deletion.
local groupsBeforeSidebarTest = missing.db.groups
local manyGroups = {}
for i, group in ipairs(groupsBeforeSidebarTest) do manyGroups[i] = group end
for i = 1, 20 do
    manyGroups[#manyGroups + 1] = { name = "Extra " .. i, ids = { 1459 }, tracked = false }
end
missing.db.groups = manyGroups
m_utilsBuffGroupNew.scripts.OnClick()
assert(m_utilsBuffGroupTabs.height > m_utilsBuffGroupTabsScroll.height)
m_utilsBuffGroupTab23.scripts.OnClick(m_utilsBuffGroupTab23)
assert(m_utilsBuffGroupName:GetText() == "Extra 20" and m_utilsBuffGroupTab23.highlighted)
assert(m_utilsBuffGroupTabsScroll:GetVerticalScroll() > 0, "Distant selection was not scrolled into view")
m_utilsBuffGroupTab1.scripts.OnClick(m_utilsBuffGroupTab1)
assert(m_utilsBuffGroupTabsScroll:GetVerticalScroll() == 0)
m_utilsBuffGroupTab2.scripts.OnClick(m_utilsBuffGroupTab2)
m_utilsBuffGroupDelete.scripts.OnClick()
assert(m_utilsBuffGroupTab2.text == "Warlock armor" and m_utilsBuffGroupTab2.highlighted)
assert(m_utilsBuffGroupTab22.text == "Extra 20" and m_utilsBuffGroupTab23.preset)
missing.db.groups = groupsBeforeSidebarTest
m_utilsBuffGroupNew.scripts.OnClick()
assert(m_utilsBuffGroupTab4.preset and not m_utilsBuffGroupTab23:IsShown())
m_utilsBuffGroupTab3.scripts.OnClick(m_utilsBuffGroupTab3)
m_utilsBuffGroupClose.scripts.OnClick()
assert(not m_utilsBuffGroupEditor:IsShown())
missing:DeleteGroup(3)
assert(#missing:GetGroups() == 2, "Deleted default group was restored")
local savedGroups = missing.db.groups
missing.db.groups = {}
assert(#missing:GetGroups() == 0, "Deleting every group reseeded defaults")
missing.db.groups = savedGroups
-- Old selections migrate once; presets are copied rather than shared.
local migration = { db = { buffs = { 19740, 19742, 1459 } } }
local migrated = missing.GetGroups(migration)
assert(migrated[1].tracked and not migrated[2].tracked)
assert(#migration.db.buffs == 1 and migration.db.buffs[1] == 1459)
assert(migrated[1].name == "Paladin blessings" and #migrated == 3)
migrated[1].name = "Changed"
assert(missing.GetGroups({ db = {} })[1].name == "Paladin blessings")
missing.db.buffs = originalSelections

-- The legacy Classic API returns the aura spell ID as the tenth result.
C_UnitAuras = nil
UnitBuff = function(unit, index)
    if index == 1 then
        return "Arcane Intellect", 135932, 0, nil, 1800, 1800, "player", false, false, 1459
    end
end
fire("PLAYER_ENTERING_WORLD")
assert(missing.icons[1].spellID == 21562 and not missing.icons[2]:IsShown())

-- Missing selections stay editable, and unchecking updates reminders immediately.
assert(buffCheck(21562).label.text == "Prayer of Fortitude (missing)")
selectBuff(21562, false)
assert(#missing.db.buffs == 1 and not missing.display:IsShown())
assert(not buffCheck(21562), "Untracked missing buff remained in the list")
selectBuff(1459, false)
assert(#missing.db.buffs == 0 and not missing.display:IsShown())
assert(buffCheck(1459) and not buffCheck(1459):GetChecked(), "Active buff disappeared when unchecked")

-- Newly gained buffs appear automatically with the legacy API too.
UnitBuff = function(unit, index)
    if index == 1 then
        return "Prayer of Fortitude", 135941, 0, nil, 1800, 1800, "player", false, false, 21562
    end
end
fire("UNIT_AURA", "player")
assert(buffCheck(21562).icon.textureID == 135941)
selectBuff(21562, true)
assert(missing.db.buffs[1] == 21562)
sizeSlider:SetValue(48)
lockButton.scripts.OnClick()
assert(missing.db.positionLocked)
assert(addon:DisableModule("m_buffs"))
assert(missing:SaveGroup(2, "Either caster buff", "1459 21562", true))
assert(not missing.enabled and not missing.display:IsShown(),
    "Editing a group while disabled enabled reminders")
assert(groupCheck(2) and groupCheck(2).label.text == "Either caster buff [Group]")
local disabledGroup = groupCheck(2)
disabledGroup:SetChecked(false)
disabledGroup.scripts.OnClick(disabledGroup)
assert(not groupCheck(2) and not missing.enabled, "Untracking a group enabled the disabled module")
missing:SetGroupTracked(2, true)
assert(loadfile("tests/buff_conditions.lua"))({
    mod = missing, addon = addon, fire = fire, buffCheck = buffCheck, groupCheck = groupCheck,
    setKnown = function(value) knownSpells = value end,
})
assert(loadfile("tests/buff_restrictions.lua"))({
    mod = missing, addon = addon, fire = fire, partyAuras = partyAuras,
})
assert(loadfile("tests/buff_party.lua"))({
    mod = missing, addon = addon, fire = fire, buffCheck = buffCheck, partyAuras = partyAuras,
})
assert(loadfile("tests/buff_ending.lua"))({
    mod = missing, addon = addon, fire = fire, partyAuras = partyAuras,
})
assert(loadfile("tests/buff_presets.lua"))({
    mod = missing, addon = addon, fire = fire, spells = spells, frames = function() return frames end,
})
assert(loadfile("tests/buff_procs.lua"))({
    mod = missing, addon = addon, fire = fire,
})

-- Simulate a reload while preserving the SavedVariables table.
frames = {}
load("Core.lua")
load("ConfigStyle.lua")
load("Lib/SpellSearch.lua")
load("Modules/ExampleFeature.lua")
load("Modules/BuffConditions.lua")
load("Modules/BuffPresets.lua")
load("Modules/m_buffs.lua")
fire("ADDON_LOADED", "m_utils")
fire("PLAYER_LOGIN")
assert(m_utils:GetModule("Example").enabled)
assert(m_utils:GetModule("Example").db.custom == 42)
assert(m_utils:GetModule("m_buffs").db.buffs[1] == 21562)
local reloadedBuffs = m_utils:GetModule("m_buffs")
assert(#reloadedBuffs:GetGroups() == 2, "Reload restored a deleted default")
assert(reloadedBuffs:GetGroups()[1].name == "My blessings")
assert(#reloadedBuffs:GetGroups()[1].ids == 2 and not reloadedBuffs:GetGroups()[1].tracked)
assert(reloadedBuffs:GetGroups()[2].name == "Either caster buff" and reloadedBuffs:GetGroups()[2].tracked)
assert(reloadedBuffs:GetGroups()[2].conditions.expression == "ActiveSpec(1)")
assert(reloadedBuffs:GetConditionSettings(21562).expression:find("ActiveSpec(1)", 1, true))
assert(reloadedBuffs.db.party.buffs[1] == 19740, "Reload lost party tracking")
local partyGroupFound = false
local importedPresetFound = false
for _, group in ipairs(reloadedBuffs:GetGroups(true)) do
    if group.name == "Party blessings" then partyGroupFound = true end
    if group.name == "Imported intellect" then
        importedPresetFound = not group.tracked and #group.ids == 2
            and group.ids[1] == 1459 and group.ids[2] == 23028
    end
end
assert(partyGroupFound, "Reload lost party groups")
assert(importedPresetFound, "Reload lost the untracked imported preset")
assert(reloadedBuffs.db.partyPosition.x == 140 and reloadedBuffs.db.partyPosition.y == 160,
    "Reload lost the party panel position")
assert(reloadedBuffs.db.position.x == 140 and reloadedBuffs.db.position.y == 80)
assert(reloadedBuffs.db.iconSize == 48)
assert(reloadedBuffs.db.positionLocked)
assert(m_utils:EnableModule("m_buffs"))
assert(not reloadedBuffs.display.movable, "Reload lost the position lock")
assert(reloadedBuffs.display.point[4] == 140 and reloadedBuffs.display.point[5] == 80)
UnitBuff = function() end
fire("UNIT_AURA", "player")
assert(reloadedBuffs.icons[1].width == 48)
assert(reloadedBuffs.icons[2].groupName == "Either caster buff" and reloadedBuffs.icons[2]:IsShown())
reloadedBuffs.icons[1].scripts.OnDragStart(reloadedBuffs.icons[1])
assert(not reloadedBuffs.dragging and not reloadedBuffs.display.moving)
assert(m_utils:DisableModule("Example"))
frames = {}
load("Core.lua")
load("ConfigStyle.lua")
load("Modules/ExampleFeature.lua")
fire("ADDON_LOADED", "m_utils")
fire("PLAYER_LOGIN")
assert(not m_utils:GetModule("Example").enabled)

-- The production manifest loads only real features, not the example template.
frames = {}
SlashCmdList = {}
UISpecialFrames = {}
local perCharacterVariables, accountVariables = false, false
for line in io.lines("m_utils.toc") do
    if line:match("^## SavedVariablesPerCharacter:%s*m_utilsDB%s*$") then perCharacterVariables = true end
    if line:match("^## SavedVariables:%s*m_utilsFlightDB%s*$") then accountVariables = true end
    local path = line:match("^%s*(.-%.lua)%s*$")
    if path then load(path) end
end
assert(perCharacterVariables and accountVariables, "Character settings or shared flight data are not declared")
assert(#m_utils:GetModules() == 14 and m_utils:GetModule("m_buffs") and m_utils:GetModule("m_map_icon")
    and m_utils:GetModule("m_aggro") and m_utils:GetModule("m_stats") and m_utils:GetModule("m_userinterface")
    and m_utils:GetModule("m_flight") and m_utils:GetModule("m_macro") and m_utils:GetModule("m_professions")
    and m_utils:GetModule("m_navigate") and m_utils:GetModule("m_addon_extender")
    and m_utils:GetModule("m_gamepad") and m_utils:GetModule("m_taint")
    and m_utils:GetModule("m_supplies") and m_utils:GetModule("m_auction"))
assert(not m_utils:GetModule("Example"), "Example template loaded in production")
-- These behavior tests explicitly exercise saved opt-outs; defaults are
-- checked separately below without activating APIs before their mocks exist.
for _, name in ipairs({ "m_aggro", "m_stats", "m_flight", "m_professions", "m_supplies" }) do
    m_utilsDB.modules[name] = m_utilsDB.modules[name] or { enabled = false }
end
-- Seed the client color before the module first paints the bars.
m_utilsDB.modules.m_frames = { enabled = true, colorPlayer = true, colorTarget = true }
local oldFramesSettings = m_utilsDB.modules.m_frames
PlayerFrame.healthbar:SetStatusBarColor(0, 1, 0, 1)
TargetFrame.healthbar:SetStatusBarColor(0, 1, 0, 1)
fire("ADDON_LOADED", "m_utils")
fire("PLAYER_LOGIN")
assert(m_utilsConfigTab1.fonts[1].text == "Buff reminders")
assert(m_utilsConfigCheck1:GetChecked() == m_utils:GetModule("m_buffs").enabled)
assert(m_utilsConfigTab2.fonts[1].text == "Minimap button")
assert(m_utilsConfigTab3.fonts[1].text == "Threat")
assert(m_utilsConfigTab4.fonts[1].text == "Hourly stats")
assert(m_utilsConfigTab5.fonts[1].text == "Health & mana")
assert(m_utils:GetModule("m_userinterface").db == oldFramesSettings and not m_utilsDB.modules.m_frames,
    "Renaming the UI module lost existing frame settings")
assert(m_utilsConfigTab6.fonts[1].text == "Flight timer")
assert(m_utilsConfigTab7.fonts[1].text == "Macros")
assert(m_utilsConfigTab8.fonts[1].text == "Fishing & activity sessions")
assert(m_utilsConfigTab9.fonts[1].text == "Waypoints")
assert(m_utilsConfigTab10.fonts[1].text == "LayerSwap")
assert(m_utilsConfigTab11.fonts[1].text == "Wheels & Quick Chat")
assert(m_utilsConfigTab12.fonts[1].text == "Error log")
assert(m_utilsConfigTab13.fonts[1].text == "Supplies")
assert(m_utilsConfigTab14.fonts[1].text == "Auction house")
assert(loadfile("tests/taint.lua"))({
    addon = m_utils, mod = m_utils:GetModule("m_taint"), fire = fire,
    commandKey = commandKey, lastMessageContains = lastMessageContains,
})
assert(loadfile("tests/auction.lua"))({
    addon = m_utils, mod = m_utils:GetModule("m_auction"), fire = fire,
    commandKey = commandKey, lastMessageContains = lastMessageContains,
})
assert(loadfile("tests/wheel_art.lua"))()
assert(loadfile("tests/gamepad.lua"))({ mod = m_utils:GetModule("m_gamepad"), addon = m_utils })
assert(loadfile("tests/gamepad_bar8.lua"))(m_utils:GetModule("m_gamepad"), m_utils)
assert(loadfile("tests/quest_item_wheel.lua"))(m_utils:GetModule("m_gamepad"))
assert(loadfile("tests/gamepad_bar8_visual.lua"))(m_utils:GetModule("m_gamepad"), m_utils)
assert(loadfile("tests/wheel_status.lua"))(m_utils:GetModule("m_gamepad"), m_utils, fire)
assert(loadfile("tests/button_assign.lua"))(m_utils:GetModule("m_gamepad"), m_utils)
assert(loadfile("tests/quickchat_keyboard.lua"))(m_utils:GetModule("m_gamepad"), m_utils)
assert(loadfile("tests/quickchat_log.lua"))(m_utils:GetModule("m_gamepad"), m_utils)
assert(loadfile("tests/addon_extender.lua"))({
    addon = m_utils, mod = m_utils:GetModule("m_addon_extender"), fire = fire,
})
assert(loadfile("tests/config_pad.lua"))()
assert(loadfile("tests/config_shortcut.lua"))(m_utils)
assert(loadfile("tests/config_style.lua"))(m_utils)
assert(loadfile("tests/config_layout.lua"))({ addon = m_utils, frames = frames })
assert(loadfile("tests/frames.lua"))({
    mod = m_utils:GetModule("m_userinterface"), addon = m_utils, fire = fire,
    setClass = function(unit, name, token)
        npcUnits[unit] = nil
        unitClasses[unit] = name and { name, token } or nil
    end,
    setNPC = function(unit)
        npcUnits[unit] = true
        unitClasses[unit] = { "Warrior", "WARRIOR" }
    end,
    hookCount = hookCount,
})
assert(loadfile("tests/aggro.lua"))({ mod = m_utils:GetModule("m_aggro"), addon = m_utils, fire = fire })
local mapIcon = m_utils:GetModule("m_map_icon")
assert(mapIcon.enabled and mapIcon.db.enabled, "Map icon was not enabled by default")
assert(mapIcon.button == m_utilsMinimapButton and mapIcon.button.parent == Minimap)
assert(mapIcon.button:IsShown())
assert(not m_utilsConfigFrame:IsShown())
mapIcon.button.scripts.OnClick()
assert(m_utilsConfigFrame:IsShown(), "Map icon did not open settings")
mapIcon.button.scripts.OnClick()
assert(not m_utilsConfigFrame:IsShown(), "Map icon did not behave like /mutils")
mapIcon.button.scripts.OnEnter(mapIcon.button)
mapIcon.button.scripts.OnLeave()
assert(loadfile("tests/map_icon.lua"))({ mod = mapIcon, addon = m_utils, fire = fire })
assert(m_utils:DisableModule("m_map_icon"))
assert(not mapIcon.button:IsShown())
local originalMapButton = mapIcon.button
assert(m_utils:EnableModule("m_map_icon"))
assert(mapIcon.button == originalMapButton and mapIcon.button:IsShown(), "Re-enable did not reuse the map icon")
assert(m_utils:DisableModule("m_map_icon"))
for key in pairs(SlashCmdList) do
    assert(_G["SLASH_" .. key .. "1"] ~= "/example", "Example command registered in production")
end

-- The minimap module's disabled state persists across reloads.
-- Saved settings from its previous name migrate without resetting the angle.
m_utilsDB.modules["Map icon"] = m_utilsDB.modules.m_map_icon
m_utilsDB.modules.m_map_icon = nil
frames = {}
load("Core.lua")
load("ConfigStyle.lua")
load("Config.lua")
load("Modules/m_map_icon.lua")
load("Modules/m_aggro.lua")
fire("ADDON_LOADED", "m_utils")
fire("PLAYER_LOGIN")
assert(not m_utils:GetModule("m_map_icon").enabled and not m_utils:GetModule("m_map_icon").button)
assert(m_utilsDB.modules["Map icon"] == nil)
assert(m_utils:EnableModule("m_map_icon"))
assert(m_utils:GetModule("m_map_icon").button:IsShown())
assert(m_utils:GetModule("m_map_icon").db.angle == mapIcon.db.angle, "Reload lost the saved minimap angle")
assert(m_utils:GetModule("m_map_icon").db.shiftRightClickReload == true
    and m_utils:GetModule("m_map_icon").reloadButton:GetAttribute("shift-macrotext2") == "/reload",
    "Reload lost the opted-in minimap reload action")
assert(math.abs(m_utils:GetModule("m_map_icon").button.point[4] - originalMapButton.point[4]) < 0.00001)
assert(math.abs(m_utils:GetModule("m_map_icon").button.point[5] - originalMapButton.point[5]) < 0.00001)
assert(m_utils:GetModule("m_aggro").enabled and not m_utils:GetModule("m_aggro").display:IsShown())
assert(m_utils:GetModule("m_aggro").db.includeSelf == false and not m_utilsAggroIncludeSelf:GetChecked())
assert(m_utils:GetModule("m_aggro").db.showPortraits == false and not m_utilsAggroShowPortraits:GetChecked())
assert(m_utils:GetModule("m_aggro").db.highlightOthers == false and not m_utilsAggroHighlightOthers:GetChecked())
assert(m_utils:GetModule("m_aggro").db.showThreat == false and not m_utilsAggroShowThreat:GetChecked(),
    "Reload lost the disabled nameplate-threat setting")
m_utilsAggroShowPortraits:SetChecked(true)
m_utilsAggroShowPortraits.scripts.OnClick(m_utilsAggroShowPortraits)
m_utilsAggroIncludeSelf:SetChecked(true)
m_utilsAggroIncludeSelf.scripts.OnClick(m_utilsAggroIncludeSelf)
assert(m_utils:GetModule("m_aggro").display:IsShown())
assert(m_utils:GetModule("m_aggro").db.position.x == 140 and m_utils:GetModule("m_aggro").db.position.y == 160)
assert(m_utils:GetModule("m_aggro").display.point[4] == 140 and m_utils:GetModule("m_aggro").display.point[5] == 160)

-- Simulate WoW loading a different character's SavedVariables, then returning.
do
    local firstCharacterDB = m_utilsDB
    local firstAngle = firstCharacterDB.modules.m_map_icon.angle
    frames, m_utilsDB = {}, nil
    load("Core.lua")
    load("ConfigStyle.lua")
    load("Config.lua")
    load("Modules/m_map_icon.lua")
    load("Modules/m_aggro.lua")
    load("Modules/m_stats.lua")
    fire("ADDON_LOADED", "m_utils")
    fire("PLAYER_LOGIN")
    assert(m_utilsDB ~= firstCharacterDB)
    assert(m_utils:GetModule("m_map_icon").db.angle == nil, "New character inherited another character's position")
    assert(m_utils:GetModule("m_map_icon").db.rightClickActivity == true
        and m_utils:GetModule("m_map_icon").db.shiftRightClickReload == true,
        "New character did not receive the default minimap bindings")
    assert(m_utils:GetModule("m_aggro").enabled, "New character did not enable aggro tracking by default")
    assert(m_utils:GetModule("m_aggro").db.showPortraits == nil and m_utils:GetModule("m_aggro").db.highlightOthers == nil)
    assert(not m_utilsAggroIncludeSelf:GetChecked() and not m_utilsAggroShowPortraits:GetChecked()
        and not m_utilsAggroHighlightOthers:GetChecked() and m_utilsAggroShowThreat:GetChecked(),
        "New character did not use threat-only aggro defaults")
    local aggro = m_utils:GetModule("m_aggro")
    local plate = C_NamePlate.GetNamePlateForUnit("nameplate1")
    assert(not aggro.display:IsShown() and next(aggro.markers) == nil,
        "Default aggro settings showed the portrait panel or party warnings")
    assert(aggro.threatMarkers[plate] and aggro.threatMarkers[plate]:IsShown(),
        "Default aggro settings did not show nameplate threat")
    m_utils:GetModule("m_map_icon").db.angle = 123
    m_utils:GetModule("m_aggro").db.includeSelf = false
    assert(firstCharacterDB.modules.m_map_icon.angle == firstAngle)
    assert(firstCharacterDB.modules.m_aggro.includeSelf == true)
    frames, m_utilsDB = {}, firstCharacterDB
    load("Core.lua")
    load("ConfigStyle.lua")
    load("Config.lua")
    load("Modules/m_map_icon.lua")
    load("Modules/m_aggro.lua")
    load("Modules/m_stats.lua")
    fire("ADDON_LOADED", "m_utils")
    fire("PLAYER_LOGIN")
    assert(m_utils:GetModule("m_map_icon").db.angle == firstAngle)
    assert(m_utils:GetModule("m_aggro").enabled and m_utils:GetModule("m_aggro").db.includeSelf == true)
end

assert(loadfile("tests/stats.lua"))({ mod = m_utils:GetModule("m_stats"), addon = m_utils, fire = fire })

load("Modules/FlightTimes.lua")
load("Modules/m_flight.lua")
assert(loadfile("tests/flight.lua"))({
    mod = m_utils:GetModule("m_flight"), addon = m_utils, fire = fire, hookCount = hookCount,
    reload = function(db)
        frames, m_utilsDB = {}, db
        load("Core.lua")
        load("ConfigStyle.lua")
        load("Config.lua")
        load("Modules/FlightTimes.lua")
        load("Modules/m_flight.lua")
        fire("ADDON_LOADED", "m_utils")
        fire("PLAYER_LOGIN")
        return m_utils:GetModule("m_flight"), m_utils
    end,
})

local function presetMenu(index)
    local category = assert(_G["m_utilsMacroPresetCategory" .. index], "Missing preset category")
    local root = { entries = {} }
    for position = 1, 20 do
        local button = _G["m_utilsMacroPreset" .. index .. "_" .. position]
        if not button then break end
        local entry = { text = button:GetText(), button = button }
        entry.callback = function()
            if not button.parent:IsShown() then category.scripts.OnClick() end
            button.scripts.OnClick()
        end
        entry.tooltip = function(tooltip)
            local previous = GameTooltip
            GameTooltip = tooltip
            tooltip.SetOwner, tooltip.Show = function() end, function() end
            button.scripts.OnEnter(button)
            GameTooltip = previous
        end
        root.entries[#root.entries + 1] = entry
    end
    return root, category
end

local function selectPreset(name)
    for index = 1, 7 do
        local menu = presetMenu(index)
        for _, entry in ipairs(menu.entries) do
            if entry.text == name then return entry.callback() end
        end
    end
    error("Missing preset " .. name)
end

local function reloadMacros(db)
    frames, m_utilsDB = {}, db
    load("Core.lua")
    load("ConfigStyle.lua")
    load("Lib/SpellSearch.lua")
    load("Config.lua")
    load("Modules/m_macro.lua")
    load("Modules/MacroBuilder.lua")
    load("Modules/MacroTransfer.lua")
    load("Modules/MacroConsumables.lua")
    load("Modules/MacroEquipment.lua")
    fire("ADDON_LOADED", "m_utils")
    fire("PLAYER_LOGIN")
    return m_utils:GetModule("m_macro"), m_utils
end
local macros, macroAddon = reloadMacros(nil)
assert(loadfile("tests/macros.lua"))({
    mod = macros, addon = macroAddon, reload = reloadMacros,
    lastMessageContains = lastMessageContains, frames = function() return frames end,
    selectPreset = selectPreset, presetMenu = presetMenu, fire = fire,
})
assert(loadfile("tests/macro_classes.lua"))({ reload = reloadMacros })
assert(loadfile("tests/macro_transfer.lua"))({ reload = reloadMacros })
assert(loadfile("tests/macro_consumables.lua"))({
    reload = reloadMacros, fire = fire, lastMessageContains = lastMessageContains,
    selectPreset = selectPreset,
})
assert(loadfile("tests/macro_equipment.lua"))({
    reload = reloadMacros, fire = fire, lastMessageContains = lastMessageContains,
    selectPreset = selectPreset,
})
local function reloadProfessions(db)
    frames, m_utilsDB = {}, db or { version = 1, modules = { m_professions = { enabled = false } } }
    load("Core.lua")
    load("ConfigStyle.lua")
    load("Config.lua")
    load("Modules/m_professions.lua")
    load("Modules/FishingRod.lua")
    load("Modules/ActivitySession.lua")
    load("Modules/ActivityTracking.lua")
    load("Modules/ActivityHistory.lua")
    fire("ADDON_LOADED", "m_utils")
    fire("PLAYER_LOGIN")
    return m_utils:GetModule("m_professions"), m_utils
end
assert(loadfile("tests/professions.lua"))({ fire = fire, reload = reloadProfessions })
assert(loadfile("tests/fishing_rod.lua"))({ fire = fire, reload = reloadProfessions })
assert(loadfile("tests/activity_session.lua"))({ fire = fire, reload = reloadProfessions })
assert(loadfile("tests/activity_history.lua"))({ fire = fire, reload = reloadProfessions })
assert(loadfile("tests/activity_prices.lua"))({ fire = fire, reload = reloadProfessions })
local function reloadNavigate(db)
    frames, m_utilsDB = {}, db or { version = 1, modules = {} }
    load("Core.lua")
    load("ConfigStyle.lua")
    load("Config.lua")
    load("Modules/m_navigate.lua")
    load("Modules/WaypointBeam.lua")
    fire("ADDON_LOADED", "m_utils")
    fire("PLAYER_LOGIN")
    return m_utils:GetModule("m_navigate"), m_utils
end
local navigate, navigateAddon = reloadNavigate()
assert(loadfile("tests/navigate.lua"))({
    mod = navigate, addon = navigateAddon, reload = reloadNavigate,
    command = function(input) SlashCmdList[commandKey("way")](input) end,
    lastMessageContains = lastMessageContains,
})
local function reloadSupplies(db)
    frames, m_utilsDB = {}, db or { version = 1, modules = {} }
    for _, path in ipairs({ "Core.lua", "ConfigStyle.lua", "Config.lua", "Modules/m_supplies.lua",
        "Modules/SuppliesOpener.lua" }) do load(path) end
    fire("ADDON_LOADED", "m_utils")
    fire("PLAYER_LOGIN")
    return m_utils:GetModule("m_supplies"), m_utils
end
assert(loadfile("tests/supplies.lua"))({ fire = fire, reload = reloadSupplies, messages = messages })

-- Diagnostics are opt-in. Explicit saved settings override module defaults.
frames, m_utilsDB = {}, nil
for line in io.lines("m_utils.toc") do
    local path = line:match("^%s*(.-%.lua)%s*$")
    if path then load(path) end
end
fire("ADDON_LOADED", "m_utils")
for _, mod in ipairs(m_utils:GetModules()) do
    local expected = mod.name ~= "m_taint"
    assert(mod.defaultEnabled == expected and mod.db.enabled == expected, mod.name .. " has the wrong default")
    mod.db.enabled = not expected
end
frames = {}
for line in io.lines("m_utils.toc") do
    local path = line:match("^%s*(.-%.lua)%s*$")
    if path then load(path) end
end
fire("ADDON_LOADED", "m_utils")
for _, mod in ipairs(m_utils:GetModules()) do
    assert(mod.db.enabled == (mod.name == "m_taint"), mod.name .. " lost its saved setting")
end

print = output
print("PASS: persistence, lifecycle, callbacks, commands, config, buffs, party buffs, presets, Blizzard discovery, conditions, minimap icon, party aggro, stats, frames, flight timer, macros, macro builder, best food/drink/potions, bound equipment, one-button fishing, activity sessions/history, navigation waypoints, supplies, and LayerSwap auto-accept")
