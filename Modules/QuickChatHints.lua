local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- The controls shown in Quick Chat: button icons after controller input, key names after keyboard input.
local iconSize = 18
local gap = "     "
-- The client has an icon string for each button and label style, such as KEY_PAD1_SHP for a PlayStation cross.
-- An unknown controller gets lettered buttons.
local suffixes = { Letters = "_LTR", Shapes = "_SHP", Reverse = "_REV" }
local plainNames = {
    PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB",
    PADLTRIGGER = "LT", PADRTRIGGER = "RT", PADRSTICK = "RS", PADBACK = "View",
    PADDUP = "Up", PADDDOWN = "Down", PADDLEFT = "Left", PADDRIGHT = "Right",
}

local function Key(text)
    return "|cffffd100" .. text .. "|r"
end

local function LabelSuffix()
    local state = C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.GetDeviceMappedState()
    return suffixes[type(state) == "table" and state.labelStyle] or "_LTR"
end

function mod:GetPadIcon(button)
    for _, name in ipairs({ "KEY_" .. button .. LabelSuffix(), "KEY_" .. button }) do
        local atlas = type(_G[name]) == "string" and _G[name]:match("|A:([^:|]+)")
        if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
            return string.format("|A:%s:%d:%d|a", atlas, iconSize, iconSize)
        end
    end
    return Key(plainNames[button] or button)
end

-- The icon or key name for one control, in the way Quick Chat is being used now.
function mod:GetControlLabel(key, ...)
    if not self.padInput then return Key(key) end
    local icons = {}
    for i, button in ipairs({ ... }) do icons[i] = self:GetPadIcon(button) end
    return table.concat(icons, " ")
end

function mod:SetPadInput(pad)
    if (self.padInput or false) == pad then return end
    self.padInput = pad
    if self.display and self.display:IsShown() then self:RefreshHints() end
end

function mod:DetectPadInput()
    if InputUtil and type(InputUtil.IsGamepadUIEnabled) == "function" and InputUtil.IsGamepadUIEnabled() then
        self.padInput = true
    end
end

function mod:RefreshHints()
    local quests, chat = self.activeGrid == "quests", self.activeGrid == "chat"
    local function Hint(text, key, ...) return self:GetControlLabel(key, ...) .. " " .. text end
    local rows
    if quests then
        rows = {
            {
                Hint("Tab", "Q E", "PADLSHOULDER", "PADRSHOULDER"),
                Hint("Chat", "C", "PAD4"),
                Hint("Quest", "Up Down", "PADDUP", "PADDDOWN"),
                Hint("Sort", "Left Right", "PADDLEFT", "PADDRIGHT"),
                Hint("Group", "PgUp PgDn", "PADLTRIGGER", "PADRTRIGGER"),
                Hint("Scroll text", "Mouse wheel", "PADRSTICK"),
            },
            {
                Hint("Send link", "Enter", "PAD1"),
                Hint("Send with progress", "X", "PAD3"),
                Hint("Show on map", "M", "PADBACK"),
                Hint("Close", "Esc", "PAD2"),
            },
        }
    elseif chat then
        rows = {
            {
                Hint("Tab", "Q E", "PADLSHOULDER", "PADRSHOULDER"),
                Hint("Line", "Up Down", "PADDUP", "PADDDOWN"),
                Hint("Show", "Left Right", "PADDLEFT", "PADDRIGHT"),
                Hint("Link", "PgUp PgDn", "PADLTRIGGER", "PADRTRIGGER"),
                Hint("Scroll text", "Mouse wheel", "PADRSTICK"),
            },
            {
                Hint("Reply", "Enter", "PAD1"),
                Hint("Whisper", "C", "PAD4"),
                Hint("Invite", "X", "PAD3"),
                Hint("Waypoint", "M", "PADBACK"),
                Hint("Close", "Esc", "PAD2"),
            },
        }
    else
        local release = self.db.sendOnRelease ~= false and not (self.activeGrid == "messages" and self.channel == "CHANNEL")
        local aim = release and "Aim, release to use" or "Aim"
        rows = { { Hint("Tab", "Q E", "PADLSHOULDER", "PADRSHOULDER") }, {} }
        if self.activeGrid == "messages" then rows[1][2] = Hint("Chat", "C", "PAD4") end
        table.insert(rows[1], Hint("Page", "Left Right", "PADLTRIGGER", "PADRTRIGGER"))
        if self:HasHiddenEntries(self.activeGrid) then
            table.insert(rows[1], Hint(self.showHidden and "Hide hidden" or "Show hidden", "H", "PAD3"))
        end
        rows[2] = {
            self.padInput and Hint(aim, "", "PADRSTICK") or Hint("Select", "Up Down"),
            Hint("Use", "Enter", "PAD1"),
            Hint("Close", "Esc", "PAD2"),
        }
    end
    -- On the wheels this leaves room for the page buttons on both sides.
    self.hint:SetWidth((quests or chat) and 780 or 420)
    self.hint:SetText(table.concat(rows[1], gap) .. "\n" .. table.concat(rows[2], gap))
    self.previousGrid:SetText(self:GetControlLabel("Q", "PADLSHOULDER"))
    self.nextGrid:SetText(self:GetControlLabel("E", "PADRSHOULDER"))
    self.questSendLink:SetText(Hint("Send link", "Enter", "PAD1"))
    self.questSendProgress:SetText(Hint("Send link and progress", "X", "PAD3"))
    self.questMapButton:SetText(Hint("Show on map", "M", "PADBACK"))
    self.chatReplyButton:SetText(Hint("Reply", "Enter", "PAD1"))
    self.chatWhisperButton:SetText(Hint("Whisper", "C", "PAD4"))
    self.chatInviteButton:SetText(Hint("Invite", "X", "PAD3"))
    self.chatWaypointButton:SetText(Hint("Add waypoint", "M", "PADBACK"))
end
