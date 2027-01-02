local addon = _G.m_utils
if not addon then return end

-- Controller navigation for the settings frame. It finds the visible controls and moves between them by position, so
-- module pages need nothing special. The left pane previews each feature as you move;
-- A or right goes to its settings, and B comes back. Optional hints on a control:
--   configRow    region to highlight and to move by, instead of the control itself
--   configNext   function returning the control to go to after A
--   configBack   function returning the control to go to on B
--   configBackHint  names where B goes
--   configMove   function(direction) returning the control to go to, or the control itself to stay; nil moves by position
--   configEntry  function returning the control to go to when a move by position reaches this one
--   configFocus  function to run when the selection arrives
--   configStep   function(step) to run on L1/R1 instead of changing feature, returning the control to go to;
--                configStepHint names it
--   configClear  function to run on X (elsewhere X turns the feature on or off); configClearHint names it
--   configStick  function returning the control the right stick points at
--   configActivate  function to run on A instead of a click; configHint names it
--   configMenu   a dropdown's menu generator, shown as a list
--   configSkip   leave the control out
--   configNav    the control is in the left pane; configFeature there names the feature it selects
-- pad.capture, when set, gets every press first and returns true if it used it.
-- A visible frame with configDialog = true takes over until it closes; B closes it.
local pad = { active = false }
addon.ConfigPad = pad

local REPEAT_AFTER, REPEAT_EVERY = 0.35, 0.09
local FOOTER = "Changes save right away.  Controller: press the D-pad to start."
local kinds = { Button = true, CheckButton = true, Slider = true, EditBox = true }
local directions = { PADDUP = "up", PADDDOWN = "down", PADDLEFT = "left", PADDRIGHT = "right" }
local frame, nav, pane, glow, menu

local function Collect(root, found)
    for _, child in ipairs({ root:GetChildren() }) do
        if child:IsShown() then
            local kind = child:GetObjectType()
            if (kinds[kind] or child.configMenu) and not child.configSkip and child:IsEnabled() and child:GetLeft() then
                found[#found + 1] = child
            end
            if kind == "ScrollFrame" then
                -- Its other children are the scroll bar.
                local content = child:GetScrollChild()
                if content and content:IsShown() then
                    if kinds[content:GetObjectType()] and content:GetLeft() then found[#found + 1] = content end
                    Collect(content, found)
                end
            elseif not child.configMenu then
                Collect(child, found)
            end
        end
    end
    return found
end

-- The innermost open dialog.
local function FindDialog(root)
    local dialog
    for _, child in ipairs({ root:GetChildren() }) do
        if child:IsShown() then dialog = FindDialog(child) or child.configDialog and child or dialog end
    end
    return dialog
end

local function Controls()
    local dialog = FindDialog(frame)
    return Collect(dialog or pad.focus and not pad.focus.configNav and pane or nav, {}), dialog
end

local function Contains(controls, control)
    for _, other in ipairs(controls) do if other == control then return true end end
end

local function Nearest(from, direction, controls, sameRowOnly)
    local vertical = direction == "up" or direction == "down"
    local function Box(control)
        local region = vertical and control.configRow or control
        return region:GetLeft(), region:GetRight(), region:GetBottom(), region:GetTop()
    end
    local left, right, bottom, top = Box(from)
    local best, lowest
    for _, control in ipairs(controls) do
        if control ~= from then
            local l, r, b, t = Box(control)
            local x, y = (l + r - left - right) / 2, (b + t - bottom - top) / 2
            local ahead = direction == "up" and y or direction == "down" and -y or direction == "left" and -x or x
            local gap = vertical and math.max(0, l - right, left - r) or math.max(0, b - top, bottom - t)
            -- Left and right stay on the same row, unless there is nothing more on it.
            local sameRow = vertical or b < top and t > bottom
            if ahead > 4 and (sameRow or not sameRowOnly and gap < 20) then
                local score = ahead + gap * 2 + math.abs(vertical and x or y) * 0.15 + (sameRow and 0 or 5000)
                if not lowest or score < lowest then best, lowest = control, score end
            end
        end
    end
    return best
end

local function ScrollIntoView(control)
    local region = control.configRow or control
    local parent = control:GetParent()
    while parent and parent ~= frame do
        if parent:GetObjectType() == "ScrollFrame" and parent:GetScrollChild() ~= control then
            local scroll, top, bottom = parent:GetVerticalScroll(), region:GetTop(), region:GetBottom()
            if top > parent:GetTop() - 6 then scroll = scroll - (top - parent:GetTop() + 6)
            elseif bottom < parent:GetBottom() + 6 then scroll = scroll + parent:GetBottom() + 6 - bottom end
            parent:SetVerticalScroll(math.max(0, math.min(scroll, parent:GetVerticalScrollRange())))
        end
        parent = parent:GetParent()
    end
end

local function Tip(key, text) return "|cffffd100" .. key .. "|r " .. text end

-- The search box with something in it, so the right pane shows matches.
local function IsSearching(control) return control:GetObjectType() == "EditBox" and control:GetText() ~= "" end

local function Hints()
    local control = pad.focus
    if not pad.active or not control then return FOOTER end
    if pad.capture then return Tip("A/B", "Close") .. "     Any other button is used as your choice." end
    local tips = {}
    if control.configFeature then
        tips = { Tip("A", "Settings"), Tip("X", "Turn on or off"), Tip("B", "Close") }
    elseif control:GetObjectType() == "Slider" then
        tips = { Tip("Left/Right", "Change"), Tip("B", "Back") }
    else
        tips = { Tip("A", control.configHint or control:GetObjectType() == "EditBox" and "Type" or "Select") }
        if control.configClear then tips[#tips + 1] = Tip("X", control.configClearHint or "Empty this slot") end
        if control.configStick then tips[#tips + 1] = Tip("Right stick", "Point at a slot") end
        tips[#tips + 1] = Tip("B", control.configBackHint
            or control.configNav and not IsSearching(control) and "Close" or "Back")
    end
    tips[#tips + 1] = Tip("L1/R1", control.configStepHint or "Next feature")
    tips[#tips + 1] = Tip("L2/R2", "Scroll")
    return table.concat(tips, "     ")
end

local function Leave(control)
    if control.configRow then control.configRow:Hide() end
    if control:GetObjectType() == "EditBox" then control:ClearFocus() end
    local onLeave = control:GetScript("OnLeave")
    if onLeave then onLeave(control) end
end

function pad:Focus(control)
    local arrived = self.focus ~= control
    if self.focus and arrived then Leave(self.focus) end
    self.focus = control
    if not control then glow:Hide(); frame.footer:SetText(Hints()); return end
    local region = control.configRow or control
    glow:SetParent(control:GetParent())
    glow:SetFrameLevel(control:GetFrameLevel() + 5)
    glow:ClearAllPoints()
    -- Not wider than the control, because lists cut off anything outside them.
    glow:SetPoint("TOPLEFT", region, "TOPLEFT", 0, 0)
    glow:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", 0, 0)
    glow:Show()
    ScrollIntoView(control)
    if arrived and control.configFocus then control.configFocus() end
    -- The tooltip and the row highlight follow the selection as they follow the pointer.
    local onEnter = control:GetScript("OnEnter")
    if onEnter then onEnter(control) end
    frame.footer:SetText(Hints())
end

function pad:SetActive(active)
    if self.active == active then return end
    self.active = active
    self.cursorX, self.cursorY = GetCursorPosition()
    if active then self:Settle() else self.held = nil; self:Focus(nil) end
end

local function First(controls)
    local first
    for _, control in ipairs(controls) do
        if not first or control:GetTop() > first:GetTop() + 4
            or control:GetTop() > first:GetTop() - 4 and control:GetLeft() < first:GetLeft() then first = control end
    end
    return first
end

-- Keeps the selection on something visible after a page, list or dialog changed.
function pad:Settle()
    local controls, dialog = Controls()
    if dialog ~= self.dialog then
        if dialog and not self.dialog then self.opener = self.focus end
        self.dialog = dialog
    end
    if self.focus and Contains(controls, self.focus) then return self:Focus(self.focus) end
    if not dialog and self.opener then
        local opener = self.opener
        self.opener = nil
        if Contains(controls, opener) then return self:Focus(opener) end
    end
    self:Focus((dialog or self.focus) and First(controls) or addon:GetConfigHome())
end

function pad:EnterPane()
    local first = First(Collect(pane, {}))
    if first then self:Focus(first) end
end

function pad:OpenMenu(dropdown)
    if not menu then
        menu = CreateFrame("Frame", "m_utilsConfigMenu", frame, "BackdropTemplate")
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetSize(360, 330)
        menu:SetPoint("CENTER")
        menu:EnableMouse(true)
        menu:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        menu:SetBackdropColor(0.05, 0.08, 0.09, 1)
        menu.configDialog = true
        menu.scroll = CreateFrame("ScrollFrame", nil, menu, "UIPanelScrollFrameTemplate")
        menu.scroll:SetPoint("TOPLEFT", 14, -14)
        menu.scroll:SetSize(306, 302)
        menu.content = CreateFrame("Frame", nil, menu.scroll)
        menu.scroll:SetScrollChild(menu.content)
        menu.buttons = {}
    end
    menu.content:SetSize(306, 1)
    addon:FillMenu(menu, dropdown, 30)
    menu:Show()
end

function pad:Activate()
    local control = self.focus
    if control.configFeature then return self:EnterPane() end
    if control.configActivate then control.configActivate()
    elseif control.configMenu then self:OpenMenu(control)
    elseif control:GetObjectType() == "EditBox" then
        if control:HasFocus() then
            control:ClearFocus()
            if control.configNav and IsSearching(control) then return self:EnterPane() end
        else
            control:SetFocus()
        end
    elseif control:GetObjectType() ~= "Slider" then
        control:Click("LeftButton")
    end
    self:Settle()
    local target = control.configNext and control.configNext()
    if target and Contains((Controls()), target) then self:Focus(target) end
end

function pad:Back()
    local control = self.focus
    if control:GetObjectType() == "EditBox" and control:HasFocus() then return control:ClearFocus() end
    if self.dialog then
        self.dialog:Hide()
        return self:Settle()
    end
    local target = control.configBack and control.configBack()
    if target then return self:Focus(target) end
    if not control.configNav then return self:Focus(addon:GetConfigHome()) end
    if not IsSearching(control) then return frame:Hide() end
    control:SetText("")
    self:Focus(addon:GetConfigHome())
end

function pad:Move(direction)
    local control = self.focus
    if control:GetObjectType() == "Slider" and (direction == "left" or direction == "right") then
        local low, high = control:GetMinMaxValues()
        local step = control:GetValueStep()
        if high - low > 50 then step = math.max(step, 5) end
        control:SetValue(control:GetValue() + (direction == "left" and -step or step))
        return self:Focus(control)
    end
    local own = control.configMove and control.configMove(direction)
    if own then return self:Focus(own) end
    if control.configNav then
        if direction == "right" or direction == "down" and IsSearching(control) then return self:EnterPane() end
    end
    -- Left from the first control in a row leaves the settings.
    local leaving = direction == "left" and not control.configNav and not self.dialog
    local target = Nearest(control, direction, (Controls()), leaving)
    if target and target.configEntry then target = target.configEntry() end
    if target and target.configFeature then addon:SelectConfigFeature(target.configFeature) end
    if target then self:Focus(target)
    elseif leaving then self:Focus(addon:GetConfigHome()) end
end

-- Returns true if the press was used; anything else goes on to the game.
function pad:Press(button)
    local direction = directions[button]
    local step = button == "PADLSHOULDER" and -1 or button == "PADRSHOULDER" and 1
    if not self.active then
        -- Until the D-pad or a shoulder button is used, A keeps clicking whatever the game's cursor is on.
        if not direction and not step then return false end
        self:SetActive(true)
        if direction then return true end
    end
    if not self.focus then self:Settle() end
    if not self.focus then return false end
    if step then
        if self.dialog then return true end
        if self.focus.configStep then
            self:Focus(self.focus.configStep(step))
            return true
        end
        addon:StepConfigFeature(step)
        self:Focus(addon:GetConfigHome())
    elseif direction then
        self:Settle()
        self:Move(direction)
        self.held, self.repeatAt = button, GetTime() + REPEAT_AFTER
    elseif button == "PAD1" then
        self:Settle()
        self:Activate()
    elseif button == "PAD2" then
        self:Settle()
        self:Back()
    elseif button == "PAD3" then
        if self.focus.configClear then self.focus.configClear()
        elseif not self.dialog then
            local feature = addon:GetConfigHome().configFeature
            if feature then addon:ToggleConfigFeature(feature) end
        end
        self:Settle()
    elseif button == "PADLTRIGGER" or button == "PADRTRIGGER" then
        addon:ScrollConfigPage(button == "PADLTRIGGER" and -150 or 150)
    else
        return false
    end
    return true
end

function pad:Update()
    if not self.active then return end
    local x, y = GetCursorPosition()
    if math.abs(x - self.cursorX) + math.abs(y - self.cursorY) > 4 then return self:SetActive(false) end
    if self.held and GetTime() >= self.repeatAt then
        self.repeatAt = GetTime() + REPEAT_EVERY
        self:Move(directions[self.held])
    end
    local target = self.focus and self.focus.configStick and self.focus.configStick()
    if target and target ~= self.focus then self:Focus(target) end
end

function pad:Attach(owner, left, right)
    frame, nav, pane = owner, left, right
    frame.footer:SetText(FOOTER)
    glow = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    glow:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
    glow:SetBackdropBorderColor(1, 0.82, 0)
    glow:EnableMouse(false)
    glow:Hide()
    if not frame.EnableGamePadButton then return end
    frame:EnableGamePadButton(true)
    frame:SetScript("OnGamePadButtonDown", function(_, button)
        -- Whether a press also reaches the game can be changed only outside combat, so in combat they all do.
        if InCombatLockdown() then return true end
        local used = addon.ConfigShortcut:Capture(button, true)
            or self.capture and self.capture(button) or self:Press(button)
        frame:SetPropagateKeyboardInput(not used)
        return not used
    end)
    frame:SetScript("OnGamePadButtonUp", function(_, button)
        addon.ConfigShortcut:Capture(button, false)
        if button == self.held then self.held = nil end
    end)
    frame:SetScript("OnUpdate", function() self:Update() end)
    frame:SetScript("OnHide", function()
        if menu then menu:Hide() end
        self:SetActive(false)
        self.dialog, self.opener = nil, nil
    end)
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:SetScript("OnEvent", function()
        -- Combat lockdown starts after this event.
        self:SetActive(false)
        if not InCombatLockdown() then frame:SetPropagateKeyboardInput(true) end
    end)
end
