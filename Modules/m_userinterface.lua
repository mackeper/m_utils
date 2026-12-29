local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_userinterface",
    description = "Class-colored health bars, an optional blue low-mana warning, and automatic /oom.",
    defaultEnabled = true,
})

local bars = {}

local function UpdateManaPulse(frame)
    local intensity = (mod.db.lowManaIntensity or 100) / 100
    frame.texture:SetAlpha(math.min(1, intensity * (0.35 + 0.55 * (1 - math.abs(frame.elapsed / 0.7 - 1)))))
end

function mod:UpdateManaWarning()
    local low, emoteLow, alpha = false, false, 1
    if self.active and (self.db.lowManaWarning == true or self.db.lowManaEmote == true)
        and UnitPowerType("player") == 0
        and not UnitIsDeadOrGhost("player") then
        local maximum = UnitPowerMax("player", 0)
        local current = UnitPower("player", 0)
        if issecretvalue and (issecretvalue(maximum) or issecretvalue(current)) then
            -- Let the client evaluate restricted mana and pass the result
            -- straight to opacity; Lua must not branch on that result.
            if UnitPowerPercent and C_CurveUtil and C_CurveUtil.CreateCurve then
                local threshold = self.db.lowManaThreshold or 20
                if self.manaCurveThreshold ~= threshold then
                    self.manaCurve = C_CurveUtil.CreateCurve()
                    self.manaCurve:SetType(Enum.LuaCurveType.Step)
                    self.manaCurve:AddPoint(0, 1)
                    self.manaCurve:AddPoint(threshold / 100, 0)
                    self.manaCurveThreshold = threshold
                end
                alpha = UnitPowerPercent("player", 0, false, self.manaCurve)
                low = true
            end
        else
            low = maximum > 0 and current / maximum * 100 < (self.db.lowManaThreshold or 20)
            emoteLow = low and self.db.lowManaEmote == true
        end
    end
    if emoteLow and not self.wasLowMana then
        local now = GetTime()
        if not self.lastManaEmote or now - self.lastManaEmote >= 30 then
            DoEmote("OOM")
            self.lastManaEmote = now
        end
    end
    self.wasLowMana = emoteLow
    if self.previewManaWarning then
        alpha = 1
    elseif not low or self.db.lowManaWarning ~= true then
        if self.manaWarning then self.manaWarning:Hide() end
        return
    end
    if not self.manaWarning then
        local frame = self:TrackFrame(CreateFrame("Frame", "m_utilsLowManaWarning", UIParent))
        frame:SetAllPoints(UIParent)
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
        frame:EnableMouse(false)
        local texture = frame:CreateTexture(nil, "BACKGROUND")
        texture:SetAllPoints(frame)
        texture:SetTexture("Interface\\FullScreenTextures\\LowHealth")
        texture:SetBlendMode("ADD")
        texture:SetDesaturated(true)
        texture:SetVertexColor(0, 0.35, 1)
        frame.texture = texture
        frame:SetScript("OnShow", function(self)
            self.elapsed = 0
            UpdateManaPulse(self)
        end)
        frame:SetScript("OnUpdate", function(self, elapsed)
            self.elapsed = (self.elapsed + elapsed) % 1.4
            UpdateManaPulse(self)
        end)
        frame:Hide()
        self.manaWarning = frame
    end
    self.manaWarning:SetAlpha(alpha)
    self.manaWarning:Show()
    UpdateManaPulse(self.manaWarning)
end

local function HealthBar(unit)
    local frame = _G[unit == "player" and "PlayerFrame" or "TargetFrame"]
    if not frame then return end
    if frame.healthbar or frame.HealthBar then return frame.healthbar or frame.HealthBar end
    local content = unit == "player" and frame.PlayerFrameContent or frame.TargetFrameContent
    local main = content and (content.PlayerFrameContentMain or content.TargetFrameContentMain)
    if main then
        local container = main.HealthBarsContainer
        local bar = container and container.HealthBar or main.HealthBar
        if bar then return bar end
    end
    if unit == "player" and PlayerFrame_GetHealthBar then return PlayerFrame_GetHealthBar() end
    return _G[unit == "player" and "PlayerFrameHealthBar" or "TargetFrameHealthBar"]
end

local function IsDesaturated(bar)
    if bar.IsStatusBarDesaturated then return bar:IsStatusBarDesaturated() end
    local texture = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    return texture and texture.IsDesaturated and texture:IsDesaturated() or false
end

local function ClassColor(unit)
    -- NPCs also have class tokens (often WARRIOR); never class-color them.
    if not UnitIsPlayer(unit) then return end
    if UnitIsConnected and not UnitIsConnected(unit) then return end
    local token = UnitClassBase and UnitClassBase(unit)
    if not token then
        local _, class = UnitClass(unit)
        token = class
    end
    if not token then return end
    return RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
        or C_ClassColor and C_ClassColor.GetClassColor(token)
end

local function Restore(state)
    if not state.painted then return end
    state.writing = true
    if state.bar.SetStatusBarDesaturated then
        state.bar:SetStatusBarDesaturated(state.desaturated)
    end
    state.bar:SetStatusBarColor(state.r, state.g, state.b, state.a)
    state.writing = false
    state.painted = false
end

function mod:UpdateBar(state)
    local option = state.unit == "player" and "colorPlayer" or "colorTarget"
    local color
    if self.active and self.db[option] ~= false and HealthBar(state.unit) == state.bar then
        color = ClassColor(state.bar.unit or state.unit)
    end
    if not color then
        Restore(state)
        return
    end
    if not state.painted then state.desaturated = IsDesaturated(state.bar) end
    state.writing = true
    if state.bar.SetStatusBarDesaturated then state.bar:SetStatusBarDesaturated(true) end
    state.bar:SetStatusBarColor(color.r, color.g, color.b, color.a or 1)
    state.writing = false
    state.painted = true
end

function mod:WatchBar(unit)
    local bar = HealthBar(unit)
    if not bar or bars[bar] then return end
    local r, g, b, a = bar:GetStatusBarColor()
    local state = { bar = bar, unit = unit, r = r, g = g, b = b, a = a or 1 }
    bars[bar] = state
    -- Observe actual color writes, not health updates: an updater can return
    -- without repainting. Ignore our own writes so class colors never become
    -- the saved default. Hooks remain passive when the module is disabled.
    hooksecurefunc(bar, "SetStatusBarColor", function(_, red, green, blue, alpha)
        if state.writing then return end
        state.r, state.g, state.b, state.a = red, green, blue, alpha or 1
        self:UpdateBar(state)
    end)
end

function mod:Refresh()
    if self.active then
        self:WatchBar("player")
        self:WatchBar("target")
    end
    for _, state in pairs(bars) do self:UpdateBar(state) end
    self:UpdateManaWarning()
end

function mod:OnEnable()
    -- Core sets enabled after OnEnable returns and clears it after OnDisable.
    self.active = true
    for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "UNIT_CONNECTION",
        "UNIT_NAME_UPDATE", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }) do
        self:RegisterEvent(event, function(self) self:Refresh() end)
    end
    for _, event in ipairs({ "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
        self:RegisterEvent(event, function(self, _, unit)
            if unit == "player" then self:UpdateManaWarning() end
        end)
    end
    for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
        self:RegisterEvent(event, function(self) self:UpdateManaWarning() end)
    end
    self:Refresh()
end

function mod:OnDisable()
    self.active = false
    self.previewManaWarning = nil
    self:Refresh()
end

function mod:BuildConfigUI(parent, offset)
    local player = CreateFrame("CheckButton", "m_utilsFramesPlayer", parent, "UICheckButtonTemplate")
    _G.m_utilsFramesPlayerText:SetText("Color your health bar")
    player:SetChecked(self.db.colorPlayer ~= false)
    player:SetScript("OnClick", function(check)
        self.db.colorPlayer = check:GetChecked() == true
        self:Refresh()
    end)

    offset = addon:PlaceConfigCheck(parent, offset, player, _G.m_utilsFramesPlayerText,
        "Players get their class color. NPCs keep Blizzard's default colors.")

    local target = CreateFrame("CheckButton", "m_utilsFramesTarget", parent, "UICheckButtonTemplate")
    _G.m_utilsFramesTargetText:SetText("Color your target's health bar")
    target:SetChecked(self.db.colorTarget ~= false)
    target:SetScript("OnClick", function(check)
        self.db.colorTarget = check:GetChecked() == true
        self:Refresh()
    end)

    offset = addon:PlaceConfigCheck(parent, offset, target, _G.m_utilsFramesTargetText,
        "Players get their class color. NPCs keep Blizzard's default colors.")

    local mana = CreateFrame("CheckButton", "m_utilsLowManaEnabled", parent, "UICheckButtonTemplate")
    _G.m_utilsLowManaEnabledText:SetText("Blue screen edge when mana is low")
    mana:SetChecked(self.db.lowManaWarning == true)
    mana:SetScript("OnClick", function(check)
        self.db.lowManaWarning = check:GetChecked() == true
        self:UpdateManaWarning()
    end)

    offset = addon:PlaceConfigCheck(parent, offset, mana, _G.m_utilsLowManaEnabledText,
        "A blue pulse around the screen while your mana is low.")

    local threshold = CreateFrame("Slider", "m_utilsLowManaThreshold", parent, "OptionsSliderTemplate")
    threshold:SetMinMaxValues(1, 100)
    threshold:SetValueStep(1)
    threshold:SetObeyStepOnDrag(true)
    _G.m_utilsLowManaThresholdLow:SetText("")
    _G.m_utilsLowManaThresholdHigh:SetText("")
    threshold:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        self.db.lowManaThreshold = value
        _G.m_utilsLowManaThresholdText:SetText("Low mana is below " .. value .. "%")
        self:UpdateManaWarning()
    end)
    threshold:SetValue(self.db.lowManaThreshold or 20)

    offset = addon:PlaceConfigSlider(parent, offset, threshold, _G.m_utilsLowManaThresholdText,
        "The blue screen edge and /oom both use this limit.")

    local intensity = CreateFrame("Slider", "m_utilsLowManaIntensity", parent, "OptionsSliderTemplate")
    intensity:SetMinMaxValues(0, 100)
    intensity:SetValueStep(1)
    intensity:SetObeyStepOnDrag(true)
    _G.m_utilsLowManaIntensityLow:SetText("")
    _G.m_utilsLowManaIntensityHigh:SetText("")
    intensity:SetScript("OnValueChanged", function(_, value)
        value = math.max(0, math.min(100, math.floor(value + 0.5)))
        self.db.lowManaIntensity = value * 2
        _G.m_utilsLowManaIntensityText:SetText("Blue intensity: " .. value .. "%")
        self:UpdateManaWarning()
    end)
    intensity:SetValue((self.db.lowManaIntensity or 100) / 2)
    intensity:SetScript("OnEnter", function()
        self.previewManaWarning = true
        self:UpdateManaWarning()
    end)
    local function StopPreview()
        self.previewManaWarning = nil
        self:UpdateManaWarning()
    end
    intensity:SetScript("OnLeave", StopPreview)
    intensity:SetScript("OnHide", StopPreview)

    offset = addon:PlaceConfigSlider(parent, offset, intensity, _G.m_utilsLowManaIntensityText,
        "How strong the blue edge is. It shows as a preview while you are on this setting.")

    local emote = CreateFrame("CheckButton", "m_utilsLowManaEmote", parent, "UICheckButtonTemplate")
    _G.m_utilsLowManaEmoteText:SetText("Say /oom when mana is low")
    emote:SetChecked(self.db.lowManaEmote == true)
    emote:SetScript("OnClick", function(check)
        self.db.lowManaEmote = check:GetChecked() == true
        self:UpdateManaWarning()
    end)
    addon:PlaceConfigCheck(parent, offset, emote, _G.m_utilsLowManaEmoteText,
        "Uses the /oom emote for you, at most once every 30 seconds.")
end
