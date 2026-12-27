local test = ...
for _, name in ipairs({ "ActionRingCircle", "ActionRingOutline", "ActionRingGlow", "ActionRingArrow" }) do
    local file = assert(io.open("Textures/" .. name .. ".tga", "rb"))
    local data = file:read("*a")
    file:close()
    assert(#data == 18 + 64 * 64 * 4 and data:byte(3) == 2 and data:byte(17) == 32,
        "Missing or invalid RGBA ring texture")
    assert(data:byte(22) == 0, "Ring texture has opaque square corners")
end
local globals = { "C_ActionBar", "InCombatLockdown", "ClearOverrideBindings", "SetOverrideBindingClick",
    "IsAltKeyDown", "IsControlKeyDown", "IsShiftKeyDown" }
local saved = {}
for _, name in ipairs(globals) do saved[name] = _G[name] end
local combat, secure = false, false
local actions = { [2] = "spell", [5] = "item", [12] = "macro", [61] = "spell", [65] = "macro",
    [73] = "spell", [85] = "spell", [157] = "item", [168] = "macro", [169] = "spell", [180] = "macro" }
local executions = {}
C_ActionBar = {
    GetActionTexture = function(slot) return actions[slot] and ("icon-" .. slot) end,
}
InCombatLockdown = function() return combat end
IsAltKeyDown = function() return false end
IsControlKeyDown = function() return false end
IsShiftKeyDown = function() return false end
ClearOverrideBindings = function(frame)
    assert(not combat or secure, "Insecure binding write in combat")
    frame.bindings = {}
end
SetOverrideBindingClick = function(frame, _, key, target, button)
    assert(not combat or secure, "Insecure binding write in combat")
    assert(key)
    frame.bindings = frame.bindings or {}
    frame.bindings[key] = { target = target, button = button }
end

-- Execute the actual snippets in a minimal restricted environment. This checks
-- selection/binding logic, not the client's taint or hardware-event enforcement.
local function snippet(body, frame, button, down, control)
    assert(not body:find("function") and not body:find("[{}]"))
    local env = { HasAction = function(slot) return actions[slot] ~= nil end }
    return assert(load("return function(self, button, down, control)\n" .. body .. "\nend",
        "action ring snippet", "t", env))()(frame, button, down, control)
end

local function Attach(mod)
    local owner = mod.owner
    local function GuardAttributes(frame)
        local set = frame.SetAttribute
        frame.SetAttribute = function(self, ...)
            assert(not combat or secure, "Insecure action attribute write in combat")
            return set(self, ...)
        end
    end
    GuardAttributes(owner)
    GuardAttributes(mod.action)
    for _, button in ipairs(mod.mouseButtons) do
        GuardAttributes(button)
        for _, method in ipairs({ "SetPoint", "ClearAllPoints", "Show", "Hide" }) do
            local original = button[method]
            button[method] = function(self, ...)
                assert(not combat or secure, "Insecure mouse target " .. method .. " in combat")
                return original(self, ...)
            end
        end
    end
    owner.ClearBinding = function(self, key)
        assert(secure and key)
        self.bindings[key] = nil
    end
    owner.SetBindingClick = function(self, priority, key, target, button)
        SetOverrideBindingClick(self, priority, key, target, button)
    end
    owner.RunAttribute = function(self, name)
        return snippet(self:GetAttribute(name), self, nil, nil, owner)
    end
    owner.CallMethod = function(self, name)
        self[name](self)
    end
    local function click(position, buttonName)
        local target = mod.mouseButtons[position]
        if not target:IsShown() then return false end
        buttonName = buttonName or "LeftButton"
        local wrapper = target.secureWrap
        secure = true
        for _, down in ipairs({ true, false }) do
            local allow, message = snippet(wrapper.pre, target, buttonName, down, owner)
            if allow ~= false then
                if target:GetAttribute("type") == "action" then
                    executions[#executions + 1] = target:GetAttribute("action")
                end
                if message ~= nil then snippet(wrapper.post, target, buttonName, down, owner) end
            end
        end
        secure = false
        return true
    end
    local function press(key, down)
        if down == nil then down = true end
        local binding = owner.bindings[key]
        if not binding then return false end
        local target = type(binding.target) == "string" and _G[binding.target] or binding.target
        secure = true
        if target == owner then
            snippet(owner:GetAttribute("_onclick"), owner, binding.button, down, owner)
        else
            assert(target == mod.action)
            local wrapper = target.secureWrap
            assert(wrapper.script == "OnClick" and wrapper.header == owner)
            local allow, message = snippet(wrapper.pre, target, binding.button, down, owner)
            if allow ~= false then
                if target:GetAttribute("type") == "action" then
                    executions[#executions + 1] = target:GetAttribute("action")
                end
                if message ~= nil then snippet(wrapper.post, target, binding.button, down, owner) end
            end
        end
        secure = false
        if down then
            -- A physical press includes release. Cycle ignores it; confirm
            -- intentionally executes on release before restoring the key.
            local release = owner.bindings[key]
            if release then
                local releaseTarget = type(release.target) == "string" and _G[release.target] or release.target
                secure = true
                if releaseTarget == owner then
                    snippet(owner:GetAttribute("_onclick"), owner, release.button, false, owner)
                else
                    local wrapper = releaseTarget.secureWrap
                    local allow, message = snippet(wrapper.pre, releaseTarget, release.button, false, owner)
                    if allow ~= false then
                        if releaseTarget:GetAttribute("type") == "action" then
                            executions[#executions + 1] = releaseTarget:GetAttribute("action")
                        end
                        if message ~= nil then snippet(wrapper.post, releaseTarget, release.button, false, owner) end
                    end
                end
                secure = false
            end
        end
        return true
    end
    return press, click
end

local mod, addon = test.reload()
assert(mod.enabled and mod.requiresOutOfCombat and mod.owner and mod.display)
assert(mod.db.bar == 1 and mod.db.positionLocked and not mod.db.cycleKey and not mod.db.confirmKey)
assert(not mod.display:IsShown() and next(mod.owner.bindings) == nil)
assert(not mod:SetBar(0) and not mod:SetBar(9) and not mod:SetBar(1.5) and not mod:SetBar("1"))
assert(not mod:SetKey("other", "F1") and not mod:SetKey("cycleKey", "ESCAPE"))
assert(mod:SetKey("cycleKey", "F8"))
assert(mod.owner.bindings.F8, "Cycle-only configuration did not activate")
assert(not mod:SetKey("confirmKey", "F8"))
assert(mod:SetKey("confirmKey", "F9"))
local press, click = Attach(mod)
assert(mod.owner.bindings.F8 and not mod.owner.bindings.F9)
assert(not press("F9") and #executions == 0)
assert(press("F8") and mod.owner:GetAttribute("selected") == 2)
assert(mod.display:IsShown() and mod.owner.bindings.F9 and mod.owner.bindings.ESCAPE)
assert(mod.icons[2].texture.textureID == "icon-2")
for _, icon in ipairs(mod.icons) do
    assert(icon.template == nil, "Round slot retained a square backdrop")
    assert(icon.mask.isMask and icon.texture.mask == icon.mask, "Action icon is not circle-masked")
    assert(icon.mask.textureID == "Interface\\AddOns\\m_utils\\Textures\\ActionRingCircle")
    assert(icon.background.textureID == "Interface\\AddOns\\m_utils\\Textures\\ActionRingCircle")
    assert(icon.outline.textureID == "Interface\\AddOns\\m_utils\\Textures\\ActionRingOutline")
    assert(icon.width == 48 and icon.height == 48 and icon.glow.width == 57.6 and icon.glow.height == 57.6,
        "Icon and glow were not scaled")
end
assert(mod.display.width == 372 and mod.display.height == 372)
assert(mod.display.arrow.textureID == "Interface\\AddOns\\m_utils\\Textures\\ActionRingArrow")
assert(mod.display.arrow.width == 48 and mod.display.arrow.height == 48)
assert(mod.icons[2].glow.alpha == 0.65 and mod.icons[2].highlight.alpha == 0.12)
assert(mod.icons[1].glow.alpha == 0 and mod.icons[1].highlight.alpha == 0)
local iconX, iconY = mod.icons[2].point[4], mod.icons[2].point[5]
assert(math.abs(iconX + 67.2) < 0.001 and math.abs(iconY + 134.4 * math.sqrt(3) / 2) < 0.001)
assert(math.abs(mod.display.arrow.rotation + math.pi / 6) < 0.001)
assert(press("F8", false) and mod.owner:GetAttribute("selected") == 2, "Key-up cycled twice")
press("F8")
assert(mod.owner:GetAttribute("selected") == 5)
assert(mod.icons[5].glow.alpha == 0.65 and mod.icons[2].glow.alpha == 0,
    "Highlight did not follow selection")
assert(math.abs(mod.display.arrow.rotation + 4 * math.pi / 6) < 0.001
    and mod.icons[2].point[4] == iconX and mod.icons[2].point[5] == iconY,
    "Arrow did not move or icons moved during cycling")
press("F8")
assert(mod.owner:GetAttribute("selected") == 12)
press("F8")
assert(mod.owner:GetAttribute("selected") == 2, "Cycle did not wrap")
assert(math.abs(mod.display.arrow.rotation + math.pi / 6) < 0.001
    and mod.icons[2].point[4] == iconX and mod.icons[2].point[5] == iconY)
assert(mod.action:GetAttribute("useOnKeyDown") == false)
assert(snippet(mod.action.secureWrap.pre, mod.action, "LeftButton", true, mod.owner) == false,
    "Confirm did not wait for release")
press("F9")
assert(#executions == 1 and executions[1] == 2)
assert(not mod.owner:GetAttribute("open") and not mod.display:IsShown())
assert(not mod.owner.bindings.F9 and not mod.owner.bindings.ESCAPE and mod.owner.bindings.F8)
assert(not press("F9"), "Closed ring retained the confirm override")
press("F8")
press("ESCAPE")
assert(#executions == 1 and not mod.owner:GetAttribute("open"))

-- Live slot content changes are read by the secure handler, including in combat.
combat = true
test.fire("PLAYER_REGEN_DISABLED")
press("F8")
press("F8")
assert(mod.owner:GetAttribute("selected") == 5)
assert(math.abs(mod.display.arrow.rotation + 4 * math.pi / 6) < 0.001,
    "Combat cycle did not update the arrow")
press("F9")
assert(executions[2] == 5, "Combat confirm did not use the item slot")
assert(not mod.display:IsShown(), "Combat confirm did not close the display")
press("F8")
press("F8")
press("F8")
press("F9")
assert(executions[3] == 12, "Combat confirm did not use the macro slot")
assert(not mod:SetBar(6) and not mod:SetKey("cycleKey", "F7") and not mod:SetLocked(false))
local ok = addon:DisableModule("m_action_ring")
assert(not ok and mod.enabled and mod.owner.bindings.F8, "Combat disable left half-active controls")
press("F8")
actions[2] = nil
press("F9")
assert(#executions == 3 and not mod.owner:GetAttribute("open"), "Removed slot executed a stale action")
actions[5], actions[12] = nil, nil
press("F8")
assert(not mod.owner:GetAttribute("open") and not mod.owner.bindings.F9, "Empty bar opened")
combat = false
test.fire("PLAYER_REGEN_ENABLED")

-- A fixed bar uses absolute slots, independent of the current main-bar page.
assert(mod:SetBar(6))
press("F8")
assert(mod.owner:GetAttribute("selected") == 1 and mod.action:GetAttribute("action") == 61)
press("F8")
assert(mod.owner:GetAttribute("selected") == 5 and mod.action:GetAttribute("action") == 65)
press("F9")
assert(executions[4] == 65)
assert(mod:SetBar(2))
press("F8")
assert(not mod.owner:GetAttribute("open"))
assert(mod:SetBar(6))

-- Blizzard bars 7/8 are not the stance pages at slots 73/85. Check the
-- settings buttons, visual textures, first/last slots, and secure execution.
assert(#mod.barButtons == 8)
assert(mod.barButtons[7].text:find("157", 1, true) and mod.barButtons[8].text:find("180", 1, true))
for _, source in ipairs({ { bar = 7, first = 157, last = 168 }, { bar = 8, first = 169, last = 180 } }) do
    mod.barButtons[source.bar].scripts.OnClick()
    assert(mod.db.bar == source.bar and mod.barButtons[source.bar].highlighted)
    combat = true
    press("F8")
    assert(mod.owner:GetAttribute("selected") == 1 and mod.action:GetAttribute("action") == source.first)
    assert(mod.icons[1].texture.textureID == "icon-" .. source.first)
    press("F8")
    assert(mod.owner:GetAttribute("selected") == 12 and mod.action:GetAttribute("action") == source.last)
    press("F9")
    assert(executions[#executions] == source.last)
    combat = false
end
assert(mod:SetBar(6))

-- Every arrow direction and secure mouse target matches its fixed slot.
for i = 1, 12 do actions[12 + i] = "spell" end
assert(mod:SetBar(2))
local coordinates = {}
for i, icon in ipairs(mod.icons) do coordinates[i] = { icon.point[4], icon.point[5] } end
for i = 1, 12 do
    press("F8")
    assert(mod.owner:GetAttribute("selected") == i)
    assert(math.abs(mod.display.arrow.rotation + (i - 1) * math.pi / 6) < 0.001,
        "Arrow does not point at the selected slot")
    for slot, icon in ipairs(mod.icons) do
        local target = mod.mouseButtons[slot]
        assert(icon.point[4] == coordinates[slot][1] and icon.point[5] == coordinates[slot][2],
            "An icon moved during cycling")
        assert(math.abs(target.point[4] - icon.point[4]) < 0.001
            and math.abs(target.point[5] - icon.point[5]) < 0.001, "Mouse target moved off its icon")
    end
end
press("ESCAPE")
for slot = 1, 12 do
    local count = #executions
    press("F8")
    press("F8")
    assert(mod.owner:GetAttribute("selected") == 2)
    click(slot)
    assert(executions[count + 1] == 12 + slot and not mod.owner:GetAttribute("open"),
        "Mouse target used the wrong fixed slot")
end
for i = 1, 12 do actions[12 + i] = nil end
assert(mod:SetBar(6))

-- Mouse targets stay fixed alongside their icons.
local before = #executions
press("F8")
for position, button in ipairs(mod.mouseButtons) do
    assert(button:IsShown() and button.width == 48 and button.height == 48)
    assert(math.abs(button.point[4] - mod.icons[position].point[4]) < 0.001
        and math.abs(button.point[5] - mod.icons[position].point[5]) < 0.001,
        "Mouse target does not match its displayed action")
end
click(2)
assert(#executions == before and mod.owner:GetAttribute("open"), "Empty click used or closed the ring")
click(5, "RightButton")
assert(#executions == before and mod.owner:GetAttribute("open"), "Right-click used an action")
click(5)
assert(executions[before + 1] == 65 and not mod.owner:GetAttribute("open"))
for _, button in ipairs(mod.mouseButtons) do assert(not button:IsShown()) end
assert(not click(1), "Closed ring retained mouse targets")

combat = true
press("F8")
press("F8")
assert(mod.owner:GetAttribute("selected") == 5)
click(1)
assert(executions[before + 2] == 61 and not mod.owner:GetAttribute("open"),
    "Combat click did not use the displayed slot after cycling")
press("F8")
actions[61] = nil
click(1)
assert(#executions == before + 2 and mod.owner:GetAttribute("open"), "Removed mouse action executed")
press("ESCAPE")
actions[61] = "spell"
combat = false

-- Lock, preview, drag/save, and combat entry while moving/capturing.
assert(mod:SetLocked(false) and mod.display:IsShown() and mod.display.mouseEnabled)
press("F8")
assert(mod.owner:GetAttribute("open"))
mod.display.scripts.OnDragStart()
assert(mod.dragging and mod.display.moving and not mod.owner:GetAttribute("open") and not mod.owner.bindings.F8)
mod.display.centerX, mod.display.centerY = 1100, 620
mod.display.scripts.OnDragStop()
assert(mod.db.position.x == 140 and mod.db.position.y == 80)
assert(math.abs(mod.mouseButtons[1].point[4] - 140) < 0.001
    and math.abs(mod.mouseButtons[1].point[5] - (80 - 134.4)) < 0.001)
mod.display.scripts.OnDragStart()
mod.bindButtons.cycleKey.scripts.OnClick()
assert(mod.capturing == "cycleKey" and not mod.owner.bindings.F8)
combat = true
test.fire("PLAYER_REGEN_DISABLED")
assert(not mod.dragging and not mod.display.moving and not mod.capturing)
assert(not mod.bindButtons.cycleKey.keyboardEnabled and not mod.display:IsShown())
combat = false
test.fire("PLAYER_REGEN_ENABLED")
assert(mod.owner.bindings.F8 and mod.display:IsShown())
assert(math.abs(mod.mouseButtons[1].point[4] - mod.db.position.x) < 0.001
    and math.abs(mod.mouseButtons[1].point[5] - (mod.db.position.y - 134.4)) < 0.001)
assert(mod:SetLocked(true) and not mod.display:IsShown())
mod.display.scripts.OnDragStart()
assert(not mod.dragging)

-- Binding capture/cancel/clear, disable, and persistence.
mod.bindButtons.cycleKey.scripts.OnClick()
mod.bindButtons.cycleKey.scripts.OnKeyDown(nil, "LSHIFT")
assert(mod.capturing == "cycleKey")
mod.bindButtons.cycleKey.scripts.OnKeyDown(nil, "ESCAPE")
assert(mod.db.cycleKey == "F8" and not mod.capturing and mod.owner.bindings.F8)
mod.bindButtons.cycleKey.scripts.OnClick()
mod.bindButtons.cycleKey.scripts.OnKeyDown(nil, "F7")
assert(mod.db.cycleKey == "F7" and mod.owner.bindings.F7 and not mod.owner.bindings.F8)
press("F7")
assert(addon:DisableModule("m_action_ring"))
assert(not mod.display:IsShown() and next(mod.owner.bindings) == nil)
combat = true
assert(not addon:EnableModule("m_action_ring") and not mod.enabled)
combat = false
assert(addon:EnableModule("m_action_ring"))
assert(mod.owner.bindings.F7 and not mod.owner:GetAttribute("open"))
assert(mod:SetKey("confirmKey", nil) and mod.owner.bindings.F7)
before = #executions
press("F7")
assert(mod.owner:GetAttribute("open") and not mod.owner.bindings.F9 and mod.owner.bindings.ESCAPE)
click(5)
assert(executions[before + 1] == 65 and not mod.owner:GetAttribute("open"),
    "Mouse use requires a confirm key")
combat = true
press("F7")
assert(mod.owner:GetAttribute("open") and mod.owner.bindings.ESCAPE)
click(5)
assert(executions[before + 2] == 65 and not mod.owner:GetAttribute("open"),
    "Combat mouse use requires a confirm key")
combat = false
assert(mod:SetKey("confirmKey", "F9"))
local position = mod.db.position
mod.db.position = { x = 9999, y = -9999 }
local x, y = mod:DisplayPosition()
assert(x == 774 and y == -354, "Oversized ring was not clamped to the screen")
mod:PositionMouseButtons()
assert(math.abs(mod.mouseButtons[1].point[4] - x) < 0.001
    and math.abs(mod.mouseButtons[1].point[5] - (y - 134.4)) < 0.001)
assert(mod.db.position.x == 9999 and mod.db.position.y == -9999, "Clamping changed the saved position")
mod.db.position = position
mod:SyncControls()
local db = m_utilsDB
mod, addon = test.reload(db)
assert(mod.enabled and mod.db.bar == 6 and mod.db.cycleKey == "F7" and mod.db.confirmKey == "F9")
assert(mod.db.positionLocked and mod.display.point[4] == 140 and mod.display.point[5] == 80)
assert(mod.owner.bindings.F7 and not mod.display:IsShown())
assert(mod:SetBar(8))
mod, addon = test.reload(db)
assert(mod.db.bar == 8 and mod.owner:GetAttribute("offset") == 168,
    "Reload lost the extra bar source")
assert(addon:DisableModule("m_action_ring"))
mod, addon = test.reload(db)
assert(not mod.enabled and not mod.owner and mod.db.bar == 8)
mod, addon = test.reload()
assert(mod.db.bar == 1 and not mod.db.cycleKey and mod.db.position.x == 0)
for _, name in ipairs(globals) do _G[name] = saved[name] end
