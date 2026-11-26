local addon = _G.m_utils
if not addon then return end

local mod = addon:RegisterModule({
    name = "m_frames",
    description = "Color the player and target health bars with class colors.",
    defaultEnabled = true,
})

local bars = {}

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
end

function mod:OnEnable()
    -- Core sets enabled after OnEnable returns and clears it after OnDisable.
    self.active = true
    for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "UNIT_CONNECTION",
        "UNIT_NAME_UPDATE", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }) do
        self:RegisterEvent(event, function(self) self:Refresh() end)
    end
    self:Refresh()
end

function mod:OnDisable()
    self.active = false
    self:Refresh()
end

function mod:BuildConfigUI(parent, offset)
    local player = CreateFrame("CheckButton", "m_utilsFramesPlayer", parent, "UICheckButtonTemplate")
    player:SetPoint("TOPLEFT", 18, offset)
    player:SetSize(36, 36)
    _G.m_utilsFramesPlayerText:SetText("Color player health bar")
    player:SetChecked(self.db.colorPlayer ~= false)
    player:SetScript("OnClick", function(check)
        self.db.colorPlayer = check:GetChecked() == true
        self:Refresh()
    end)

    local target = CreateFrame("CheckButton", "m_utilsFramesTarget", parent, "UICheckButtonTemplate")
    target:SetPoint("TOPLEFT", 18, offset - 42)
    target:SetSize(36, 36)
    _G.m_utilsFramesTargetText:SetText("Color target health bar")
    target:SetChecked(self.db.colorTarget ~= false)
    target:SetScript("OnClick", function(check)
        self.db.colorTarget = check:GetChecked() == true
        self:Refresh()
    end)

    local help = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    help:SetPoint("TOPLEFT", 24, offset - 90)
    help:SetWidth(parent:GetWidth() - 48)
    help:SetJustifyH("LEFT")
    help:SetText("Players use their class color. NPCs keep Blizzard's default health bar appearance. "
        .. "Changes save immediately and apply again after a reload.")
end
