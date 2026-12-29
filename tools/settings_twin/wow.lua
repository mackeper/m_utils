-- A small stand-in for the WoW client, so that the settings twin runs the addon's own Lua in a browser.
-- W is the page (page.html): it draws the frames, measures text and reports input through W.fire.
-- Targets Lua 5.3 (fengari); the client itself runs 5.1.
local W = W
unpack = table.unpack
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, tremove = table.insert, table.remove
strlenutf8 = function(s) return utf8.len(s) or #s end
time, date = os.time, os.date
debugstack = function() return "" end
issecretvalue = function() return false end
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local rawFormat = string.format
-- 5.1 truncates numbers for %d; 5.3 raises an error.
string.format = function(format, ...)
    local args, i = { ... }, 0
    for flag in format:gsub("%%%%", ""):gmatch("%%[%-+ #0]*%d*%.?%d*([%a])") do
        i = i + 1
        if (flag == "d" or flag == "i") and type(args[i]) == "number" then args[i] = math.floor(args[i]) end
    end
    return rawFormat(format, unpack(args, 1, select("#", ...)))
end
format = string.format

local function Number(value)
    return type(value) == "number" and (math.tointeger(value) or value) or value
end
local started = os.time()
GetTime = function() return W and W.now and Number(W:now()) or os.time() - started end

-- Frames ---------------------------------------------------------------------------------------------------------

local Region = {}
Region.__index = Region
local byID, count = {}, 0
local fonts = {
    GameFontNormal = { 12, "ffd100" }, GameFontNormalSmall = { 10, "ffd100" }, GameFontNormalLarge = { 16, "ffd100" },
    GameFontHighlight = { 12, "ffffff" }, GameFontHighlightSmall = { 10, "ffffff" }, GameFontHighlightLarge = { 16, "ffffff" },
    NumberFontNormal = { 12, "ffffff" }, ChatFontNormal = { 13, "ffffff" },
}
local inCombat = false

local function Set(self, key, value) W:set(self.twinID, key, value) end

local function New(kind, name, parent, template, layer)
    count = count + 1
    local region = setmetatable({ twinID = count, kind = kind, name = name, parent = parent, shown = true, scripts = {},
        events = {}, children = {}, level = 0, width = 0, height = 0, attributes = {}, points = 0 }, Region)
    byID[count] = region
    if name then _G[name] = region end
    if type(parent) == "table" and parent.children then
        parent.children[#parent.children + 1] = region
        region.level = parent.level + 1
    end
    W:create(count, kind, type(parent) == "table" and parent.twinID or 0, template or "", name or "", layer or "")
    return region
end

local function SafeCall(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then print("|cffff6666" .. tostring(err) .. "|r") end
end
local function Run(self, script, ...)
    local fn = self.scripts[script]
    if fn then SafeCall(fn, self, ...) end
end

function Region:IsVisible()
    local node = self
    while node do
        if not node.shown then return false end
        node = node.parent
    end
    return true
end
local function Notify(self, script)
    Run(self, script)
    for _, child in ipairs({ unpack(self.children) }) do if child.shown then Notify(child, script) end end
end
function Region:SetShown(shown)
    shown = shown and true or false
    if self.shown == shown then return end
    local visible = self:IsVisible()
    self.shown = shown
    Set(self, "shown", shown)
    if self:IsVisible() ~= visible then Notify(self, shown and "OnShow" or "OnHide") end
end
function Region:Show() self:SetShown(true) end
function Region:Hide() self:SetShown(false) end
function Region:IsShown() return self.shown end

function Region:SetSize(w, h) self:SetWidth(w); self:SetHeight(h) end
function Region:SetWidth(w) self.width = w; Set(self, "w", w) end
function Region:SetHeight(h) self.height = h; Set(self, "h", h) end
local function Measure(self, what) return Number(W:measure(self.twinID, what)) or 0 end
function Region:GetWidth() return self.width > 0 and self.width or Measure(self, "width") end
function Region:GetHeight() return self.height > 0 and self.height or Measure(self, "height") end
function Region:GetSize() return self:GetWidth(), self:GetHeight() end
function Region:GetStringWidth() return Measure(self, "width") end
function Region:GetStringHeight() return Measure(self, "height") end
function Region:GetLeft() return Measure(self, "left") end
function Region:GetTop() return Measure(self, "top") end
function Region:GetRight() return self:GetLeft() + self:GetWidth() end
function Region:GetBottom() return self:GetTop() - self:GetHeight() end
function Region:GetObjectType() return self.kind end
function Region:GetChildren()
    local frames = {}
    for _, child in ipairs(self.children) do
        if child.kind ~= "Texture" and child.kind ~= "FontString" and child.kind ~= "Mask" then frames[#frames + 1] = child end
    end
    return unpack(frames)
end
function Region:GetRegions()
    local regions = {}
    for _, child in ipairs(self.children) do
        if child.kind == "Texture" or child.kind == "FontString" then regions[#regions + 1] = child end
    end
    return unpack(regions)
end
function Region:GetCenter() return Measure(self, "cx"), Measure(self, "cy") end
function Region:ClearAllPoints() self.points = 0; W:clearPoints(self.twinID) end
function Region:SetPoint(point, a, b, c, d)
    local relative, relativePoint, x, y = self.parent, point, 0, 0
    if type(a) == "number" then x, y = a, b
    else
        if type(a) == "string" then relative = _G[a] elseif a then relative = a end
        if type(b) == "string" then relativePoint, x, y = b, c, d elseif b then x, y = b, c end
    end
    self.points = self.points + 1
    W:point(self.twinID, point, relative and relative.twinID or 0, relativePoint, x or 0, y or 0)
end
function Region:GetNumPoints() return self.points end
function Region:SetAllPoints(relative)
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", relative or self.parent, "TOPLEFT", 0, 0)
    self:SetPoint("BOTTOMRIGHT", relative or self.parent, "BOTTOMRIGHT", 0, 0)
end
function Region:SetParent(parent) self.parent = parent; Set(self, "parent", parent and parent.twinID or 0) end
function Region:GetParent() return self.parent end
function Region:GetName() return self.name end
function Region:SetScale(scale) self.scale = scale; Set(self, "scale", scale) end
function Region:GetScale() return self.scale or 1 end
function Region:GetEffectiveScale() return self.scale or 1 end
function Region:SetFrameLevel(level) self.level = level; Set(self, "level", level - (self.parent and self.parent.level or 0)) end
function Region:GetFrameLevel() return self.level end
function Region:SetFrameStrata(strata) Set(self, "strata", strata) end
function Region:SetAlpha(alpha) self.alpha = alpha; Set(self, "alpha", alpha) end
function Region:GetAlpha() return self.alpha or 1 end

function Region:SetScript(name, fn)
    self.scripts[name] = fn
    if name == "OnUpdate" then self.updating = fn and true or nil end
end
function Region:GetScript(name) return self.scripts[name] end
function Region:HookScript(name, fn)
    local previous = self.scripts[name]
    self:SetScript(name, previous and function(...) previous(...); fn(...) end or fn)
end
function Region:RegisterEvent(event) self.events[event] = true end
Region.RegisterUnitEvent = Region.RegisterEvent
function Region:UnregisterEvent(event) self.events[event] = nil end
function Region:UnregisterAllEvents() self.events = {} end
function Region:EnableMouse(on) Set(self, "mouse", on and true or false) end
function Region:EnableMouseWheel() end
function Region:RegisterForDrag(button) Set(self, "drag", button and true or false) end
function Region:StartMoving() W:move(self.twinID, true) end
function Region:StopMovingOrSizing() W:move(self.twinID, false) end
function Region:IsMouseOver() return W:over(self.twinID) end

function Region:CreateTexture(name, layer) return New("Texture", name, self, nil, layer) end
function Region:CreateMaskTexture() return New("Mask", nil, self) end
function Region:CreateFontString(name, layer, font)
    local text = New("FontString", name, self, nil, layer)
    text:SetFontObject(font or "GameFontNormal")
    return text
end

function Region:SetFontObject(font)
    font = fonts[font] or fonts.GameFontNormal
    self.fontSize = font[1]
    Set(self, "size", font[1])
    Set(self, "color", "#" .. font[2])
end
function Region:SetFont(_, size) self.fontSize = size; Set(self, "size", size); return true end
function Region:GetFont() return "Fonts\\FRIZQT__.TTF", self.fontSize or 12, "" end
Region.SetTextHeight = function(self, size) self:SetFont(nil, size) end
local function Hex(r, g, b, a) return rawFormat("rgba(%d,%d,%d,%.3f)", r * 255 // 1, g * 255 // 1, b * 255 // 1, a or 1) end
function Region:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a or 1 }; Set(self, "color", Hex(r, g, b, a)) end
function Region:GetTextColor() return unpack(self.textColor or { 1, 0.82, 0, 1 }) end
function Region:SetText(value)
    if type(value) == "number" then value = tostring(Number(value)) end
    value = value or ""
    if self.maxLetters and self.maxLetters > 0 and (utf8.len(value) or 0) > self.maxLetters then
        value = value:sub(1, utf8.offset(value, self.maxLetters + 1) - 1)
    end
    local changed = value ~= self.text
    self.text = value
    Set(self.label or self, "text", value)
    if self.kind == "EditBox" and changed then
        self.cursor = #value
        Run(self, "OnTextChanged", false)
    end
end
function Region:SetFormattedText(...) self:SetText(string.format(...)) end
function Region:GetText() return self.text or (self.kind == "EditBox" and "" or nil) end
function Region:SetShadowColor(_, _, _, a) Set(self, "shadow", (a or 1) > 0) end
function Region:SetJustifyH(value) Set(self, "justify", value) end
function Region:SetJustifyV(value) Set(self, "justifyV", value) end
function Region:SetWordWrap(value) Set(self, "wrap", value and true or false) end
function Region:SetMaxLines(value) Set(self, "lines", value) end
function Region:GetFontString()
    if not self.label then
        self.label = self:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        self.label:SetPoint("CENTER")
        if self.text then self.label:SetText(self.text) end
        Set(self, "ownLabel", true)
        Set(self, "text", "")
    end
    return self.label
end
function Region:SetFontString(label)
    self.label = label
    Set(self, "ownLabel", true)
    if self.text then label:SetText(self.text) end
end

local function Icon(path) Set(path[1], "texture", path[2]) end
function Region:SetTexture(path) self.texture = path; Icon({ self, path and tostring(Number(path)) or "" }) end
function Region:GetTexture() return self.texture end
function Region:SetAtlas(name) Set(self, "texture", "atlas:" .. name) end
function Region:SetColorTexture(r, g, b, a) Set(self, "fill", Hex(r, g, b, a)) end
function Region:SetVertexColor(r, g, b, a) Set(self, "tint", Hex(r, g, b, a)) end
function Region:SetRotation(radians) Set(self, "rotation", -radians) end
function Region:SetDesaturated(value) self.gray = value and true or false; Set(self, "gray", self.gray) end
function Region:IsDesaturated() return self.gray == true end
function Region:SetNormalTexture(path) Set(self, "texture", tostring(path)) end
function Region:SetBackdrop(info)
    Set(self, "backdrop", true)
    if not info.bgFile then self:SetBackdropColor(0, 0, 0, 0) end
end
function Region:SetBackdropColor(r, g, b, a) Set(self, "backdropColor", Hex(r, g, b, a)) end
function Region:SetBackdropBorderColor(r, g, b, a) Set(self, "borderColor", Hex(r, g, b, a)) end

function Region:RegisterForClicks(...) Set(self, "clicks", table.concat({ ... }, " ")) end
function Region:SetEnabled(on) self.disabled = not on; Set(self, "disabled", self.disabled) end
function Region:Enable() self:SetEnabled(true) end
function Region:Disable() self:SetEnabled(false) end
function Region:IsEnabled() return not self.disabled end
function Region:LockHighlight() Set(self, "locked", true) end
function Region:UnlockHighlight() Set(self, "locked", false) end
function Region:SetChecked(on) self.checked = on and true or false; Set(self, "checked", self.checked) end
function Region:GetChecked() return self.checked == true end
function Region:Click(button) Run(self, "OnClick", button or "LeftButton", false) end
function Region:SetHitRectInsets(...) Set(self, "hitRect", table.concat({ ... }, "px ")) end

function Region:SetMultiLine(on) Set(self, "multiline", on and true or false) end
function Region:SetAutoFocus() end
function Region:SetMaxLetters(n) self.maxLetters = n; Set(self, "maxLetters", n) end
function Region:SetMaxBytes() end
function Region:SetFocus() W:focus(self.twinID, true) end
function Region:ClearFocus() W:focus(self.twinID, false) end
function Region:HasFocus() return W:hasFocus(self.twinID) end
function Region:HighlightText() W:selectText(self.twinID) end
function Region:SetCursorPosition(n) self.cursor = n; Set(self, "caret", (self.text or ""):sub(1, n)) end
function Region:GetCursorPosition() return self.cursor or #(self.text or "") end

function Region:SetScrollChild(child) child.parent = self; self.scrollChild = child; Set(self, "scrollChild", child.twinID) end
function Region:GetScrollChild() return self.scrollChild end
function Region:GetVerticalScrollRange() return Number(W:scrollRange(self.twinID)) or 0 end
function Region:SetVerticalScroll(value) W:scroll(self.twinID, value) end
function Region:GetVerticalScroll() return Number(W:scrolled(self.twinID)) or 0 end

function Region:SetMinMaxValues(min, max) self.min, self.max = min, max; Set(self, "min", min); Set(self, "max", max) end
function Region:GetMinMaxValues() return self.min, self.max end
function Region:SetValueStep(step) self.step = step; Set(self, "step", step) end
function Region:SetObeyStepOnDrag() end
function Region:SetValue(value)
    value = Number(math.max(self.min or value, math.min(self.max or value, value)))
    if value == self.value then return end
    self.value = value
    Set(self, "value", value)
    Run(self, "OnValueChanged", value, false)
end
function Region:GetValue() return self.value or self.min or 0 end
function Region:SetStatusBarColor() end
function Region:GetStatusBarColor() return 0, 1, 0, 1 end

function Region:SetDefaultText(text) self.defaultText = text; if not self.text then self:SetText(text) end end
function Region:OverrideText(text) self:SetText(text) end
function Region:SetupMenu(generator) self.menu = generator end

function Region:SetAttribute(name, value) self.attributes[name] = value end
function Region:GetAttribute(name) return self.attributes[name] end
function Region:SetFrameRef(name, frame) self.attributes["ref-" .. name] = frame end
for _, name in ipairs({ "SetMovable", "SetClampedToScreen", "SetHighlightTexture", "SetTexCoord",
    "SetBlendMode", "SetDrawLayer", "AddMaskTexture", "RemoveMaskTexture", "WrapScript", "EnableKeyboard", "EnableGamePadButton",
    "EnableGamePadStick", "SetPropagateKeyboardInput", "SetPassThroughButtons", "SetNonSpaceWrap", "SetShadowOffset",
    "SetSpacing", "SetTextInsets", "SetToplevel", "SetUserPlaced", "SetIgnoreParentAlpha",
    "SetPushedTextOffset", "SetStatusBarDesaturated", "SetStatusBarTexture", "SetType" }) do Region[name] = function() end end

function CreateFrame(kind, name, parent, template)
    local frame = New(kind, name, parent, template)
    if template == "UICheckButtonTemplate" then
        frame:SetSize(32, 32)
        local text = frame:CreateFontString(name and name .. "Text", "ARTWORK", "GameFontNormalSmall")
        text:SetPoint("LEFT", frame, "RIGHT", 0, 1)
        Set(frame, "checkText", text.twinID)
    elseif template == "OptionsSliderTemplate" then
        for suffix, point in pairs({ Low = { "TOPLEFT", "BOTTOMLEFT" }, High = { "TOPRIGHT", "BOTTOMRIGHT" }, Text = { "BOTTOM", "TOP" } }) do
            local text = frame:CreateFontString(name and name .. suffix, "ARTWORK",
                suffix == "Text" and "GameFontHighlight" or "GameFontHighlightSmall")
            text:SetPoint(point[1], frame, point[2], 0, 2)
        end
    elseif template == "UIPanelCloseButton" then
        frame:SetSize(24, 24)
        frame:SetScript("OnClick", function(self) self.parent:Hide() end)
    elseif template == "BasicFrameTemplateWithInset" then
        frame.TitleText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        frame.TitleText:SetPoint("TOP", 0, -5)
        frame.CloseButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        frame.CloseButton:SetPoint("TOPRIGHT", 0, 0)
    end
    return frame
end

UIParent = New("Frame", "UIParent")
UIParent:SetSize(Number(W:screen("w")), Number(W:screen("h")))
Minimap = CreateFrame("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)
Minimap:SetPoint("TOPRIGHT", -16, -16)
SecureStateDriverManager = CreateFrame("Frame", nil, UIParent)
UISpecialFrames, SlashCmdList = {}, {}
print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    W:chat(table.concat(parts, " "))
end

GameTooltip = setmetatable({ lines = {} }, { __index = function() return function() end end })
function GameTooltip:SetOwner(owner) self.owner, self.lines = owner, {} end
function GameTooltip:IsOwned(owner) return self.owner == owner end
function GameTooltip:SetText(text, r, g, b) self.lines = { "|cffffd100" .. tostring(text) .. "|r" } end
function GameTooltip:AddLine(text, r, g, b)
    self.lines[#self.lines + 1] = rawFormat("|cff%02x%02x%02x%s|r", (r or 1) * 255 // 1, (g or 0.82) * 255 // 1, (b or 0) * 255 // 1, tostring(text))
end
function GameTooltip:Show() W:tooltip(self.owner and self.owner.twinID or 0, table.concat(self.lines, "\n")) end
function GameTooltip:Hide() self.owner = nil; W:tooltip(0, "") end

-- Sample character ------------------------------------------------------------------------------------------------

local spellList = {
    { 13165, "Aspect of the Hawk", "bird" }, { 5118, "Aspect of the Cheetah", "paw" }, { 13163, "Aspect of the Monkey", "paw" },
    { 1978, "Serpent Sting", "drop" }, { 3044, "Arcane Shot", "star" }, { 2643, "Multi-Shot", "arrow" },
    { 1130, "Hunter's Mark", "arrow" }, { 5384, "Feign Death", "skull" }, { 136, "Mend Pet", "heart" },
    { 883, "Call Pet", "paw" }, { 19506, "Trueshot Aura", "arrow" }, { 20043, "Aspect of the Wild", "leaf" },
    { 5116, "Concussive Shot", "arrow" }, { 1499, "Freezing Trap", "snow" }, { 7620, "Fishing", "fish" },
    { 1459, "Arcane Intellect", "star" }, { 1126, "Mark of the Wild", "leaf" }, { 1243, "Power Word: Fortitude", "shield" },
    { 19740, "Blessing of Might", "sword" }, { 19742, "Blessing of Wisdom", "star" }, { 6673, "Battle Shout", "sword" },
    { 14752, "Divine Spirit", "star" }, { 467, "Thorns", "leaf" }, { 2383, "Find Herbs", "leaf" }, { 2580, "Find Minerals", "gear" },
}
local known = 15
local spells, spellByName = {}, {}
for _, entry in ipairs(spellList) do
    spells[entry[1]] = { name = entry[2], iconID = "icon:" .. entry[3], spellID = entry[1], castTime = 0, minRange = 0, maxRange = 35 }
    spellByName[entry[2]:lower()] = spells[entry[1]]
end
local items = {
    [3928] = { "Superior Healing Potion", "potion", 0, 1, 35 }, [6149] = { "Greater Mana Potion", "potion", 0, 1, 31 },
    [4599] = { "Cured Ham Steak", "food", 0, 5, 35 }, [1708] = { "Sweet Nectar", "drop", 0, 5, 25 },
    [8545] = { "Heavy Mageweave Bandage", "heart", 0, 7, 0 }, [6948] = { "Hearthstone", "stone", 15, 0, 0 },
    [6256] = { "Fishing Pole", "fish", 2, 20, 0 }, [2291] = { "Kang the Decapitator", "sword", 2, 1, 44 },
}
local bag = { 6948, 3928, 6149, 4599, 1708, 8545, 6256, 2291 }
local function Item(id)
    if type(id) == "table" then id = bag[id.slot] end
    id = tonumber(id) or tonumber(tostring(id):match("item:(%d+)"))
    return items[id], id
end
local function Link(id) return items[id] and ("|cffffffff|Hitem:" .. id .. "|h[" .. items[id][1] .. "]|h|r") end
local macros = {
    { "Burst", "icon:sword", "#showtooltip Rapid Fire\n/cast Rapid Fire" },
    { "Pet attack", "icon:paw", "/petattack\n/cast Hunter's Mark" },
}
local accountMacros, characterMacros = macros, { { "Mount up", "icon:horse", "/use Brown Horse" } }
MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS, NUM_BAG_SLOTS, MAXEMOTEINDEX = 120, 18, 4, 0
local function MacroAt(index)
    index = Number(index)
    if type(index) ~= "number" then return end
    if index > MAX_ACCOUNT_MACROS then return characterMacros[index - MAX_ACCOUNT_MACROS], characterMacros, index - MAX_ACCOUNT_MACROS end
    return accountMacros[index], accountMacros, index
end
-- The client identifies icons by number, so give each path one.
local fileIDs, filePaths = {}, {}
local function FileID(path)
    if not fileIDs[path] then
        filePaths[#filePaths + 1] = path
        fileIDs[path] = 900000 + #filePaths
        W:file(fileIDs[path], path)
    end
    return fileIDs[path]
end
local function IconPath(icon)
    local path = filePaths[(tonumber(icon) or 0) - 900000] or tostring(icon or "INV_Misc_QuestionMark")
    return (path:match("^icon:") or path:match("\\")) and path or "Interface\\Icons\\" .. path
end
GetNumMacros = function() return #accountMacros, #characterMacros end
GetMacroInfo = function(index)
    local macro = MacroAt(index)
    if macro then return macro[1], FileID(macro[2]), macro[3] end
end
local function FireEvent(event, ...)
    for id = 1, count do
        local frame = byID[id]
        if frame.events[event] then Run(frame, "OnEvent", event, ...) end
    end
end
CreateMacro = function(name, icon, body, perCharacter)
    local list = perCharacter and characterMacros or accountMacros
    list[#list + 1] = { name, IconPath(icon), body or "" }
    FireEvent("UPDATE_MACROS")
    return #list + (perCharacter and MAX_ACCOUNT_MACROS or 0)
end
EditMacro = function(index, name, icon, body)
    local macro = MacroAt(index)
    if not macro then return end
    macro[1], macro[3] = name or macro[1], body or macro[3]
    if icon then macro[2] = IconPath(icon) end
    FireEvent("UPDATE_MACROS")
    return index
end

GetFileIDFromPath = function(path) return path end

-- What the pointer carries, as in the client: { kind, id, subtype, spellID }.
local cursor
local function Carry(kind, id, icon, a, b) cursor = { kind, id, a, b }; W:carry(icon or "", true) end
GetCursorInfo = function() if cursor then return unpack(cursor, 1, 4) end end
ClearCursor = function() cursor = nil; W:carry("", false) end
PickupMacro = function(index)
    local macro = MacroAt(index)
    if macro then Carry("macro", index, macro[2]) end
end
GetCursorPosition = function() return Number(W:pointer("x")), Number(W:pointer("y")) end

local function Quiet(known) return setmetatable(known, { __index = function() return function() end end }) end
C_Timer = { After = function(delay, fn) W:after(delay, function() SafeCall(fn) end) end }
C_Spell = Quiet({
    GetSpellInfo = function(id) return spells[Number(id)] or spellByName[tostring(id):lower()] end,
    GetSpellName = function(id) return spells[id] and spells[id].name end,
    GetSpellTexture = function(id) return spells[id] and spells[id].iconID end,
    GetSpellCooldown = function() return { startTime = 0, duration = 0, isEnabled = true } end,
    IsSpellUsable = function() return true, false end,
    PickupSpell = function(id) Carry("spell", 1, spells[id].iconID, "spell", id) end,
})
C_Item = Quiet({
    GetItemInfo = function(id)
        local item, itemID = Item(id)
        if item then return item[1], Link(itemID), 1, 40, item[5], "", "", 20, "", "icon:" .. item[2], 125, item[3], item[4], 0 end
    end,
    GetItemInfoInstant = function(id)
        local item, itemID = Item(id)
        if item then return itemID, "", "", "", "icon:" .. item[2], item[3], item[4] end
    end,
    GetItemIconByID = function(id) return items[id] and "icon:" .. items[id][2] end,
    GetItemNameByID = function(id) return items[id] and items[id][1] end,
    GetItemLink = function(location) local _, id = Item(location); return Link(id) end,
    GetItemID = function(location) local _, id = Item(location); return id end,
    GetItemGUID = function(location) return location.slot and "Item-" .. location.slot end,
    DoesItemExist = function(location) return location.bag == 0 and bag[location.slot] ~= nil end,
    IsBound = function() return true end, IsLocked = function() return false end,
    IsUsableItem = function() return true, false end, IsEquippableItem = function(id) return Item(id) and Item(id)[3] == 2 end,
    GetItemSpell = function(id) return id ~= 6256 and id ~= 2291 and "Use" or nil end,
    PickupItem = function(id) Carry("item", id, "icon:" .. items[id][2], Link(id)) end,
})
ItemLocation = {
    CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s } end,
    CreateFromEquipmentSlot = function() return {} end,
}
C_Container = Quiet({
    GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end,
    GetContainerItemID = function(b, s) return b == 0 and bag[s] or nil end,
    GetContainerItemInfo = function(b, s) return b == 0 and bag[s] and { itemID = bag[s], stackCount = 5, hyperlink = Link(bag[s]) } or nil end,
})
Enum = setmetatable({ SpellBookSpellBank = { Player = 0, Pet = 1 }, SpellBookItemType = { Spell = 1 } },
    { __index = function() return setmetatable({}, { __index = function() return 0 end }) end })
Constants = setmetatable({}, { __index = function() return {} end })
C_SpellBook = Quiet({
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = known, name = "Hunter" } end,
    GetSpellBookItemInfo = function(slot) return { spellID = spellList[slot][1], itemType = 1, name = spellList[slot][2] } end,
    IsSpellKnown = function(id) for i = 1, known do if spellList[i][1] == id then return true end end return false end,
})
IsSpellKnown, IsPlayerSpell = C_SpellBook.IsSpellKnown, C_SpellBook.IsSpellKnown
local quests = { { 21, "The Defias Brotherhood", "Defias Messenger slain: 0/1" }, { 24, "Mr. Smite's Orders", "Speak with Gryan Stoutmantle" } }
C_QuestLog = Quiet({
    GetNumQuestLogEntries = function() return #quests, #quests end,
    GetInfo = function(i) return quests[i] and { title = quests[i][2], level = quests[i][1], questID = i, isHeader = false } end,
    GetQuestObjectives = function(id) return { { text = quests[id][3], finished = false } } end,
})
GetQuestLink = function(id) return "|cffffd100[" .. quests[id][2] .. "]|r" end
GetQuestDifficultyColor = function() return { r = 1, g = 0.82, b = 0 } end
local cvars = {}
C_CVar = Quiet({ GetCVar = function(name) return cvars[name] or "0" end, SetCVar = function(name, value) cvars[name] = tostring(value) end })
GetCVar, SetCVar = C_CVar.GetCVar, C_CVar.SetCVar
C_ChatInfo = Quiet({
    SendChatMessage = function(text, channel, _, target) print("|cff888888[" .. (target or channel or "SAY") .. "]|r " .. text) end,
    PerformEmote = function(token) print("|cffff8040You /" .. token:lower() .. ".|r") end,
})
C_AddOns = Quiet({ GetNumAddOns = function() return 0 end })
C_Map = Quiet({ GetBestMapForUnit = function() return 1436 end, GetMapInfo = function() return { name = "Westfall", mapID = 1436 } end })
C_EventUtils = { IsEventValid = function() return true end }
C_CurveUtil = { CreateCurve = function() return Quiet({}) end }
C_ClassColor = { GetClassColor = function() return { r = 0.67, g = 0.83, b = 0.45, a = 1 } end }
RAID_CLASS_COLORS = { HUNTER = { r = 0.67, g = 0.83, b = 0.45 } }
for _, name in ipairs({ "C_UnitAuras", "C_NamePlate", "C_Secrets", "C_TooltipInfo", "C_Traits", "C_TaxiMap", "C_Minimap", "C_MountJournal",
    "C_ActionBar" }) do _G[name] = Quiet({}) end
C_NamePlate.GetNamePlates = function() return {} end
local rightStick
local padNames, padHeld = {}, {}
C_GamePad = Quiet({
    ButtonBindingToIndex = function(name)
        if not padNames[name] then padHeld[#padHeld + 1] = false; padNames[name] = #padHeld end
        return padNames[name] - 1
    end,
    GetDeviceMappedState = function() return { buttons = padHeld, sticks = { { x = 0, y = 0, len = 0 }, rightStick or { x = 0, y = 0, len = 0 } } } end,
    StickIndexToConfigName = function(index) return ({ [0] = "Left", "Right" })[index] end,
})

-- The controller bars: 28 slots a page, since the top bar's face buttons have none.
local padSlots = {}
GamepadActionBarBindingUtil = {
    GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID = function(page, unitSlot)
        return 200 + (page - 1) * 28 + (unitSlot > 8 and unitSlot - 4 or unitSlot)
    end,
}
PlaceAction = function(slot)
    local kind, id = GetCursorInfo()
    padSlots[slot] = kind and { kind, id } or nil
end
GetActionInfo = function(slot) if padSlots[slot] then return unpack(padSlots[slot]) end end
C_ActionBar.GetActionText = function(slot) return padSlots[slot] and (GetMacroInfo(padSlots[slot][2])) end
UnitName = function(unit) return unit == "player" and "Brackenwolf" or nil end
GetUnitName = UnitName
UnitClass = function(unit) if unit == "player" then return "Hunter", "HUNTER", 3 end end
UnitClassBase = function(unit) return unit == "player" and "HUNTER" or nil end
UnitExists = function(unit) return unit == "player" end
UnitIsPlayer, UnitIsConnected = UnitExists, UnitExists
UnitIsUnit = function(a, b) return a == b end
UnitGUID = function(unit) return unit == "player" and "Player-1-000001" or nil end
UnitLevel = function() return 44 end
UnitXP, UnitXPMax = function() return 38250 end, function() return 91300 end
UnitPower, UnitPowerMax, UnitPowerType = function() return 2400 end, function() return 3100 end, function() return 0, "MANA" end
UnitPowerPercent = function() return 77 end
UnitFactionGroup = function() return "Alliance", "Alliance" end
GetMoney = function() return 1284530 end
local professions = { { "Skinning", "icon:paw", 225, 300 }, { "Herbalism", "icon:leaf", 260, 300 }, { "Fishing", "icon:fish", 142, 225 },
    { "Cooking", "icon:food", 201, 225 } }
GetProfessions = function() return 1, 2, nil, 3, 4 end
GetProfessionInfo = function(i) local p = professions[i]; if p then return p[1], p[2], p[3], p[4], 0, 0, 0, 0 end end
GetRealZoneText = function() return "Westfall" end
InCombatLockdown = function() return inCombat end
UnitAffectingCombat = function() return inCombat end
IsUsingGamepad = function() return false end
ShowMacroFrame = function() print("The game opens its macro window here.") end
UNKNOWN, UNKNOWNOBJECT = "Unknown", "Unknown"
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
LOOT_ITEM_CREATED_SELF, LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %s.", "You create: %sx%d."
PlayerFrame, TargetFrame = CreateFrame("Frame", "PlayerFrame", UIParent), CreateFrame("Frame", "TargetFrame", UIParent)
hooksecurefunc = function() end
-- Unset on purpose (the addon checks for them): Auctionator, TSM_API, WorldMapFrame.
for _, name in ipairs({ "IsInGroup", "IsInRaid", "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown", "UnitIsDeadOrGhost", "UnitOnTaxi",
    "UnitCanAttack", "UnitThreatSituation", "UnitDetailedThreatSituation", "UnitThreatLeadSituation", "UnitThreatPercentageOfLead",
    "UnitChannelInfo", "UnitBuff", "GetInventoryItemID", "GetInventoryItemLink", "PickupInventoryItem", "EquipCursorItem", "GetPlayerFacing",
    "SetPortraitTexture", "SetOverrideBinding", "SetOverrideBindingClick", "ClearOverrideBindings", "RegisterStateDriver",
    "UnregisterStateDriver", "GetCurrentKeyBoardFocus", "StaticPopup_FindVisible", "StaticPopup_Hide", "AcceptGroup", "DoEmote",
    "GetTradeSkillLine", "GetCraftDisplaySkillLine", "IsFishingLoot", "GetRepairAllCost", "TaxiNodeName", "PlayerFrame_GetHealthBar" }) do
    _G[name] = function() end
end
for _, name in ipairs({ "GetNumPartyMembers", "GetNumRaidMembers", "GetNumLootItems", "GetNumTradeSkills", "GetNumCrafts", "NumTaxiNodes",
    "GetActionBarPage" }) do _G[name] = function() return 0 end end
GetActiveTalentGroup = function() return 1 end
GetActiveSpecGroup = GetActiveTalentGroup

-- Page bridge -------------------------------------------------------------------------------------------------------

local function Bridge(name, fn) W[name] = fn end

-- Input from the page. The addon's handlers run exactly as the client would call them.
Bridge("fire", function(_, id, script, a, b)
    local frame = byID[Number(id)]
    if script == "OnTextChanged" then frame.text, frame.cursor = a, #a; return Run(frame, script, true) end
    if script == "OnCursorChanged" then frame.cursor = #a; return Run(frame, script) end
    if script == "OnValueChanged" then return frame:SetValue(a) end
    if script == "OnClick" and frame.kind == "CheckButton" then frame:SetChecked(not frame.checked) end
    Run(frame, script, a, b)
end)
Bridge("tick", function(_, elapsed)
    for id = 1, count do
        local frame = byID[id]
        if frame.updating and frame:IsVisible() then Run(frame, "OnUpdate", elapsed) end
    end
end)
Bridge("openMenu", function(_, id)
    local frame, root = byID[Number(id)], {}
    function root:SetScrollMode() end
    function root:CreateButton(label, fn) W:menuItem(label, function() SafeCall(fn) end) end
    if frame.menu then SafeCall(frame.menu, frame, root) end
end)
Bridge("mouseDown", function() FireEvent("GLOBAL_MOUSE_DOWN") end)
Bridge("setCombat", function(_, on)
    inCombat = on
    FireEvent(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end)
Bridge("pickSample", function(_, kind, id)
    id = Number(id)
    if inCombat then return print("Actions cannot be picked up in combat.") end
    if kind == "spell" then C_Spell.PickupSpell(id) elseif kind == "item" then C_Item.PickupItem(id) else PickupMacro(id) end
end)
Bridge("drop", function() ClearCursor() end)
Bridge("holding", function() return cursor ~= nil end)
Bridge("pad", function(_, button, down)
    padHeld[C_GamePad.ButtonBindingToIndex(button) + 1] = down
    local script = down and "OnGamePadButtonDown" or "OnGamePadButtonUp"
    if m_utilsConfigFrame:IsShown() then Run(m_utilsConfigFrame, script, button) end
    Run(m_utilsShortcutListener, script, button)
end)
Bridge("stick", function(_, x, y) rightStick = { x = x, y = y, len = math.sqrt(x * x + y * y) } end)
Bridge("toggleSettings", function() m_utils:ToggleConfigUI() end)
Bridge("closeTop", function()
    for _, name in ipairs(UISpecialFrames) do if _G[name] and _G[name]:IsShown() then _G[name]:Hide() end end
end)

local function Write(value, seen)
    if type(value) == "table" then
        if seen[value] then return "nil" end
        seen[value] = true
        local parts = {}
        for k, v in pairs(value) do
            if (type(k) == "string" or type(k) == "number") and type(v) ~= "function" then
                parts[#parts + 1] = "[" .. rawFormat("%q", k) .. "]=" .. Write(v, seen)
            end
        end
        seen[value] = nil
        return "{" .. table.concat(parts, ",") .. "}"
    end
    if type(value) == "string" or type(value) == "number" then return rawFormat("%q", value) end
    return tostring(value)
end
Bridge("save", function() return Write({ db = m_utilsDB, account = accountMacros, character = characterMacros }, {}) end)

-- Starts the addon as a login does, then opens the settings.
function StartTwin(saved)
    local ok, state = pcall(function() return saved ~= "" and load("return " .. saved, "saved", "t", {})() or nil end)
    state = ok and type(state) == "table" and state or {}
    m_utilsDB = state.db or SampleSettings()
    accountMacros, characterMacros = state.account or accountMacros, state.character or characterMacros
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD" }) do FireEvent(event, "m_utils") end
    m_utils:ToggleConfigUI()
    for i = 1, known do W:sample("spell", spellList[i][1], spellList[i][2], "icon:" .. spellList[i][3]) end
    for _, id in ipairs(bag) do W:sample("item", id, items[id][1], "icon:" .. items[id][2]) end
    for i, macro in ipairs(accountMacros) do W:sample("macro", i, macro[1], macro[2]) end
end

function SampleSettings()
    return { version = 1, modules = {
        m_gamepad = {
            macroWheels = {
                { { type = "spell", id = 13165 }, { type = "spell", id = 1130 }, { type = "spell", id = 5384 },
                    [5] = { type = "spell", id = 136 }, [7] = { type = "item", id = 3928 }, [9] = { type = "macro", name = "Burst", body = macros[1][3] } },
                { { type = "item", id = 4599 }, { type = "item", id = 1708 }, { type = "item", id = 8545 } }, {}, {},
            },
            macroWheelNames = { [2] = "Food" },
        },
    } }
end
