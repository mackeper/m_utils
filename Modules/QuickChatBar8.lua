local addon = _G.m_utils
local mod = addon and addon:GetModule("m_gamepad")
if not mod then return end

-- Frame names keep "Bar8" because existing key bindings and macros refer to them.
-- Every wheel keeps 12 actions; it shows the first 4 to 12 of them.
local legacyFirstSlot, maxSlots = 169, 12
local deadzone = 0.3
-- After use, the wheel blocks the camera until the stick is this close to center, for at most centerTimeout seconds.
local centered, centerTimeout = 0.2, 1
local stickCVar = "GamePadStickAxisButtons"
local openerName = "m_utilsBar8WheelOpen"
local actionName = "m_utilsBar8WheelConfirm"
-- Each wheel opens with its own mouse-button name on the same opener, so one secure frame serves them all.
-- The number of wheels is fixed because Bindings.xml lists their key bindings.
local wheels = {
    { button = "LeftButton", icon = "INV_Misc_Gear_01" },
    { button = "Wheel2", icon = "INV_Potion_54" },
    { button = "Wheel3", icon = "Ability_Mount_RidingHorse" },
    { button = "Wheel4", icon = "INV_Sword_04" },
    -- These fill themselves from the bags (QuestItemWheel.lua), so they have no settings and are not saved.
    { button = "QuestItems", icon = "INV_Misc_Bag_08", name = "Quest Item Wheel" },
    { button = "Items", icon = "INV_Misc_Bag_10", name = "Item Wheel" },
    -- Without an opener: L1/R1 on the wheels above goes to these when the bags hold more items.
    { name = "Item Wheel 2" },
    { name = "Item Wheel 3" },
}
local macroWheels, questWheel, itemWheel = 4, 5, 6
for i, wheel in ipairs(wheels) do
    wheel.name = wheel.name or i == 1 and "Macro Wheel" or "Macro Wheel " .. i
    if wheel.button then _G["BINDING_NAME_CLICK " .. openerName .. ":" .. wheel.button] = "Open " .. wheel.name end
end

-- L1/R1 switch within a row: the Macro Wheels, or the wheels that fill themselves. Returns its first and last wheel.
local function WheelRow(wheel)
    if wheel <= macroWheels then return 1, macroWheels end
    return questWheel, #wheels
end

function mod:GetMacroWheelName(wheel)
    return (self.db.macroWheelNames or {})[wheel] or wheels[wheel].name
end

function mod:GetMacroWheelActions(wheel)
    if wheel > macroWheels then return (self.bagWheels or {})[wheel] or {} end
    return (self.db.macroWheels or {})[wheel] or {}
end

function mod:GetMacroWheelSlots(wheel)
    if wheel > macroWheels then return self:NormalizeWheelSlots(math.max(4, #self:GetMacroWheelActions(wheel))) end
    return self:NormalizeWheelSlots((self.db.macroWheelSlots or {})[wheel])
end

function mod:SetMacroWheelSlots(wheel, slots)
    slots = self:NormalizeWheelSlots(slots)
    if InCombatLockdown() or slots == self:GetMacroWheelSlots(wheel) then return end
    self.db.macroWheelSlots = self.db.macroWheelSlots or {}
    self.db.macroWheelSlots[wheel] = slots
    self:ApplyMacroWheel()
end

-- Asks which controller button the wheel should be on.
function mod:AssignWheel(name, macro, pickup)
    if not self.enabled then self:Print("Enable m_gamepad first."); return end
    local ok, message = addon:AssignToButton(name, pickup, macro)
    if not ok then self:Print(message) end
end

function mod:PickupBar8Wheel(wheel)
    local info = wheels[wheel or 1]
    self:PickupWheelMacro(info.name, "/click " .. openerName .. " " .. info.button .. " 1", info.icon, info.name,
        info == wheels[1] and "m Bar 8 Wheel" or nil)
end

function mod:CreateBar8Drag(parent, offset)
    local drag
    for i = 1, itemWheel do
        local wheel = wheels[i]
        drag = CreateFrame("Button", "m_utilsBar8WheelDrag" .. (i == 1 and "" or i), parent)
        drag:SetSize(32, 32)
        drag:SetPoint("TOPLEFT", 226 + (i - 1) * 34, offset)
        local texture = drag:CreateTexture(nil, "ARTWORK")
        texture:SetAllPoints()
        texture:SetTexture("Interface\\Icons\\" .. wheel.icon)
        drag:RegisterForDrag("LeftButton")
        local function PickupMacroWheel() self:PickupBar8Wheel(i) end
        drag:SetScript("OnDragStart", PickupMacroWheel)
        drag:SetScript("OnClick", PickupMacroWheel)
        drag.configHint = "Put it on a button"
        drag.configActivate = function() self:AssignWheel(self:GetMacroWheelName(i), wheel.name, PickupMacroWheel) end
        drag:SetScript("OnEnter", function(icon)
            GameTooltip:SetOwner(icon, "ANCHOR_RIGHT")
            GameTooltip:SetText(self:GetMacroWheelName(i))
            GameTooltip:AddLine("Drag it to an action bar. With a controller, press A to put it on a button.",
                1, 1, 1, true)
            GameTooltip:Show()
        end)
        drag:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    label:SetPoint("LEFT", drag, "RIGHT", 8, 0)
    label:SetText("Drag to a bar")
end

-- Actions: self.db.macroWheels[wheel][1..12] = { type = "spell" | "item", id } or { type = "macro", name, body }.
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

-- Finds the items in the bags again. They stay as they are in combat, when the secure wheel is locked, and while one of
-- their wheels is open, so that no item moves under the stick.
function mod:RefreshBagWheels()
    local owner = self.bar8Owner
    if not owner or InCombatLockdown() then return end
    if owner:GetAttribute("open") and owner:GetAttribute("wheel") > macroWheels then return end
    local quest, shown = self:CollectQuestItems(), {}
    self.bagWheels = { [questWheel] = quest }
    for i = 1, math.min(maxSlots, #quest) do shown[quest[i].id] = true end
    -- Items on the Quest Item Wheel are one press away, so they take no slot here.
    local wheel, entries = itemWheel, {}
    for _, entry in ipairs(self:CollectUsableItems()) do
        if not shown[entry.id] then
            if #entries == maxSlots then wheel, entries = wheel + 1, {} end
            if wheel > #wheels then break end
            self.bagWheels[wheel] = entries
            entries[#entries + 1] = entry
        end
    end
    self:ApplyMacroWheel()
end

-- Writes the actions to the secure wheel. Protected, so it waits for the end of combat.
function mod:ApplyMacroWheel()
    local owner = self.bar8Owner
    if not owner or InCombatLockdown() then return end
    for wheel = 1, #wheels do
        local entries, slots = self:GetMacroWheelActions(wheel), self:GetMacroWheelSlots(wheel)
        owner:SetAttribute("slots" .. wheel, slots)
        for i = 1, maxSlots do
            local entry, kind, value = i <= slots and entries[i] or nil, nil, nil
            if i <= slots then
                local x, y = self:GetWheelPosition(i, slots)
                self.bar8Mouse[(wheel - 1) * maxSlots + i]:SetPoint("CENTER", UIParent, "CENTER", x, y)
            end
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
            owner:SetAttribute("kind" .. wheel .. "-" .. i, kind)
            owner:SetAttribute("value" .. wheel .. "-" .. i, value)
        end
    end
    owner:SetAttribute("release", self.db.sendOnRelease ~= false)
    if self.bar8Display then self.bar8Display:Refresh() end
    self:RefreshBar8Settings()
end

local function MakeWheels(first)
    local list = { first }
    for i = 2, macroWheels do list[i] = {} end
    return list
end

-- Copies Action Bar 8 to the first wheel once, from when the wheel mirrored it. The bar itself is left unchanged.
-- final: action slots are loaded, so an empty bar is really empty.
function mod:ImportBar8(final)
    if self.db.macroWheel then
        -- Saved when there was a single wheel.
        self.db.macroWheels, self.db.macroWheel = MakeWheels(self.db.macroWheel), nil
    end
    if self.db.macroWheels or type(GetActionInfo) ~= "function" then return end
    local entries = {}
    for i = 1, maxSlots do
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
    if final or next(entries) then self.db.macroWheels = MakeWheels(entries) end
end

function mod:SetMacroWheelSlot(wheel, slot, entry)
    self.db.macroWheels = self.db.macroWheels or MakeWheels({})
    self.db.macroWheels[wheel][slot] = entry
    self:ApplyMacroWheel()
    addon:NotifyConfig()
end

-- What the player can put on a wheel, for the list beside it.
local function KnownSpells()
    local byName, entries = {}, {}
    -- The spellbook lists the ranks of a spell in rising order, so the last one is the highest.
    for _, id in ipairs(addon.SpellSearch.SpellbookIDs()) do
        local name = addon.SpellSearch.SpellInfo(id)
        if name and not (C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(id)) then byName[name] = id end
    end
    for name, id in pairs(byName) do entries[#entries + 1] = { type = "spell", id = id, name = name } end
    return entries
end

local function SavedMacros()
    local accountCount, characterCount = GetNumMacros()
    local accountMax, entries = MAX_ACCOUNT_MACROS or 120, {}
    for i = 1, accountMax + characterCount do
        if i <= accountCount or i > accountMax then entries[#entries + 1] = MakeMacroEntry(i) end
    end
    return entries
end

local sources = {
    { name = "Spells", list = KnownSpells, empty = "No spells found." },
    { name = "Items", list = function() return mod:CollectUsableItems() end, empty = "No usable items in your bags." },
    { name = "Macros", list = SavedMacros, empty = "No macros yet." },
}

-- The slot a D-pad press goes to: the neighbor on the ring that lies most in that direction, clockwise if both do.
-- Without one it stays, so the D-pad never leaves the wheel.
local function RingNeighbor(slot, slots, direction)
    local function Along(index)
        local angle = (index - 1) * 2 * math.pi / slots
        if direction == "up" or direction == "down" then return math.cos(angle) * (direction == "up" and 1 or -1) end
        return math.sin(angle) * (direction == "right" and 1 or -1)
    end
    local clockwise, counter = slot % slots + 1, (slot - 2) % slots + 1
    local best = Along(counter) > Along(clockwise) + 0.01 and counter or clockwise
    return Along(best) > Along(slot) + 0.01 and best or slot
end

-- The action's name below its icon, on at most two lines.
local function CreateNameLabel(button, width)
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOP", button, "BOTTOM", 0, -1)
    label:SetWidth(width)
    label:SetJustifyH("CENTER")
    if label.SetMaxLines then label:SetMaxLines(2) end
    return label
end

local function ShowEntryTooltip(owner, entry)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if entry.type == "spell" then GameTooltip:SetSpellByID(entry.id)
    elseif entry.type == "item" then GameTooltip:SetItemByID(entry.id)
    else GameTooltip:SetText(entry.name) end
    GameTooltip:Show()
end

function mod:ShowWheelActions(source)
    local frame = self.bar8Settings
    self.wheelSource = source
    local entries = sources[source].list()
    table.sort(entries, function(a, b) return (a.name or "") < (b.name or "") end)
    for i, tab in ipairs(frame.sourceTabs) do
        if i == source then tab:LockHighlight() else tab:UnlockHighlight() end
    end
    for i, entry in ipairs(entries) do
        local button = frame.actions[i]
        if not button then
            button = CreateFrame("Button", nil, frame.actionContent)
            button:SetSize(38, 38)
            button:SetPoint("TOPLEFT", 14 + (i - 1) % 5 * 61, -4 - math.floor((i - 1) / 5) * 68)
            button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
            button.icon = button:CreateTexture(nil, "ARTWORK")
            button.icon:SetAllPoints()
            button.nameLabel = CreateNameLabel(button, 58)
            button:SetScript("OnClick", function(clicked)
                if InCombatLockdown() then return end
                local new = clicked.entry
                self:SetMacroWheelSlot(self.editWheel, self.editSlot, new.type == "macro"
                    and { type = "macro", name = new.name, body = new.body } or { type = new.type, id = new.id })
            end)
            button:SetScript("OnEnter", function(clicked) ShowEntryTooltip(clicked, clicked.entry) end)
            button:SetScript("OnLeave", function() GameTooltip:Hide() end)
            button.configNext, button.configBack, button.configHint = frame.EditedSlot, frame.EditedSlot, "Put it in the slot"
            button.configBackHint = "Wheel"
            if i % 5 == 1 then button.configMove = frame.LeftToWheel end
            frame.actions[i] = button
        end
        button.entry = entry
        button.icon:SetTexture(EntryIcon(entry))
        button.nameLabel:SetText(entry.name or "")
        button:Show()
    end
    for i = #entries + 1, #frame.actions do frame.actions[i]:Hide() end
    frame.actionEmpty:SetText(#entries == 0 and sources[source].empty or "")
    frame.actionContent:SetSize(312, math.max(1, math.ceil(#entries / 5) * 68 + 8))
    frame.actionScroll:SetVerticalScroll(0)
end

function mod:SelectWheelSlot(slot)
    self.editSlot = slot
    self:RefreshBar8Settings()
end

function mod:RefreshBar8Settings()
    local frame = self.bar8Settings
    if not frame then return end
    local locked, slots = InCombatLockdown(), self:GetMacroWheelSlots(self.editWheel)
    local entries, hidden = self:GetMacroWheelActions(self.editWheel), 0
    self.editSlot = math.min(self.editSlot, slots)
    frame.dial:SetTexture(self:GetWheelTexture("Background", slots))
    for i, button in ipairs(frame.buttons) do
        local entry = entries[i]
        if i <= slots then
            local angle = (i - 1) * 2 * math.pi / slots
            button:SetPoint("CENTER", frame.dial, "CENTER", math.sin(angle) * 143, math.cos(angle) * 143)
            button:Show()
        else
            button:Hide()
            if entry then hidden = hidden + 1 end
        end
        button.icon:SetTexture(EntryIcon(entry))
        button.nameLabel:SetText(entry and EntryName(entry) or "")
        button.icon:SetDesaturated(locked)
        if i == self.editSlot then button:LockHighlight() else button:UnlockHighlight() end
    end
    frame.status:SetText(locked and "The Macro Wheel cannot be edited in combat."
        or "Slot " .. self.editSlot .. ": choose an action below, or drag one onto the wheel."
            .. (hidden > 0 and " Add slots to get " .. hidden .. " hidden "
                .. (hidden == 1 and "action" or "actions") .. " back." or ""))
    frame.slotsSlider:SetValue(slots)
    frame.slotsSlider:SetEnabled(not locked)
    for i, tab in ipairs(self.bar8Settings.wheelTabs) do
        tab:SetText(self:GetMacroWheelName(i))
        if i == self.editWheel then tab:LockHighlight() else tab:UnlockHighlight() end
    end
end

function mod:SelectMacroWheel(wheel)
    self.bar8Settings.nameEdit:ClearFocus()
    self.editWheel = wheel
    self.bar8Settings.nameEdit:SetText((self.db.macroWheelNames or {})[wheel] or "")
    self:RefreshBar8Settings()
end

-- An empty name restores the default.
function mod:RenameMacroWheel(wheel, name)
    name = name:gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
    self.db.macroWheelNames = self.db.macroWheelNames or {}
    self.db.macroWheelNames[wheel] = name ~= "" and name or nil
    self:RefreshBar8Settings()
    if self.bar8Display then self.bar8Display:Refresh() end
end

function mod:CreateBar8Settings(parent, offset)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT", 24, offset - 78)
    frame:SetSize(700, 400)
    frame.buttons, frame.actions = {}, {}
    self.editWheel, self.editSlot, self.wheelSource = 1, 1, 1

    -- The wheel as it looks in use, with slot 1 at the top.
    local dial = frame:CreateTexture(nil, "BACKGROUND")
    dial:SetPoint("CENTER", frame, "TOPLEFT", 174, -216)
    dial:SetSize(366, 366)
    frame.dial = dial
    local function PointedSlot()
        local wedge = self:GetStickWedge(self:GetMacroWheelSlots(self.editWheel))
        return wedge and frame.buttons[wedge]
    end
    local function EditedSlot() return frame.buttons[self.editSlot] end
    frame.EditedSlot = EditedSlot
    -- For the controls right of the wheel.
    function frame.LeftToWheel(direction) return direction == "left" and EditedSlot() or nil end
    local function StepWheel(step)
        self:SelectMacroWheel((self.editWheel - 1 + step) % macroWheels + 1)
        return EditedSlot()
    end
    local function EmptySlot(slot)
        if not InCombatLockdown() then self:SetMacroWheelSlot(self.editWheel, slot, nil) end
    end

    for i = 1, maxSlots do
        local button = addon:CreateButton("slot", nil, frame)
        button:SetSize(40, 40)
        button.configHint = "Choose an action"
        button.configNext = function()
            local first = frame.actions[1]
            return first and first:IsShown() and first or frame.sourceTabs[self.wheelSource]
        end
        button.configBack = function() return frame.wheelTabs[self.editWheel] end
        button.configBackHint = "Wheel tabs"
        button.configMove = function(direction)
            return frame.buttons[RingNeighbor(i, self:GetMacroWheelSlots(self.editWheel), direction)]
        end
        button.configEntry = EditedSlot
        button.configFocus = function() self:SelectWheelSlot(i) end
        button.configStep, button.configStepHint = StepWheel, "Next wheel"
        button.configClear = function() EmptySlot(i) end
        button.configStick = PointedSlot
        button.wheelSlot = i
        button:RegisterForDrag("LeftButton")
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetPoint("CENTER")
        button.icon:SetSize(32, 32)
        local number = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        number:SetPoint("BOTTOMRIGHT", -3, 3)
        number:SetText(tostring(i))
        -- Wider names would run under the next slot.
        button.nameLabel = CreateNameLabel(button, 52)
        button:SetScript("OnDragStart", function(clicked)
            local entry = self:GetMacroWheelActions(self.editWheel)[clicked.wheelSlot]
            if InCombatLockdown() or not entry or GetCursorInfo() then return end
            PickupEntry(entry)
            self:SetMacroWheelSlot(self.editWheel, clicked.wheelSlot, nil)
        end)
        local function Place(clicked)
            self:SelectWheelSlot(clicked.wheelSlot)
            if InCombatLockdown() or not GetCursorInfo() then return end
            local entry = CursorEntry()
            if not entry then
                self:Print("The Macro Wheel accepts spells, items, mounts, and macros.")
                return
            end
            local previous = self:GetMacroWheelActions(self.editWheel)[clicked.wheelSlot]
            ClearCursor()
            self:SetMacroWheelSlot(self.editWheel, clicked.wheelSlot, entry)
            if previous then PickupEntry(previous) end
        end
        button:SetScript("OnReceiveDrag", Place)
        button:SetScript("OnClick", Place)
        button:SetScript("OnEnter", function(clicked)
            local entry = self:GetMacroWheelActions(self.editWheel)[clicked.wheelSlot]
            if entry then ShowEntryTooltip(clicked, entry) end
        end)
        button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        frame.buttons[i] = button
    end

    frame.wheelTabs = {}
    for i = 1, macroWheels do
        local tab = addon:CreateSubTab(nil, frame)
        tab:SetSize(168, 26)
        tab:SetPoint("TOPLEFT", (i - 1) * 176, 0)
        tab:SetScript("OnClick", function() self:SelectMacroWheel(i) end)
        tab.configNext, tab.configHint = EditedSlot, "Edit this wheel"
        frame.wheelTabs[i] = tab
    end
    local nameLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    nameLabel:SetPoint("TOPLEFT", 360, -44)
    nameLabel:SetText("Wheel name")
    local nameEdit = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    nameEdit:SetSize(125, 28)
    nameEdit:SetPoint("TOPLEFT", 440, -37)
    nameEdit:SetAutoFocus(false)
    if nameEdit.SetMaxLetters then nameEdit:SetMaxLetters(16) end
    nameEdit:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    nameEdit:SetScript("OnEscapePressed", function(box)
        box:SetText((self.db.macroWheelNames or {})[self.editWheel] or "")
        box:ClearFocus()
    end)
    nameEdit:SetScript("OnEditFocusLost", function(box) self:RenameMacroWheel(self.editWheel, box:GetText() or "") end)
    nameEdit:SetScript("OnHide", function(box) box:ClearFocus() end)
    nameEdit.configMove = frame.LeftToWheel
    frame.nameEdit = nameEdit
    nameEdit:SetText((self.db.macroWheelNames or {})[1] or "")

    frame.slotsSlider = self:CreateWheelSizeSlider("m_utilsMacroWheelSlots", frame,
        function(slots) self:SetMacroWheelSlots(self.editWheel, slots) end)
    frame.slotsSlider:SetPoint("TOPLEFT", 585, -51)
    frame.slotsSlider:SetSize(110, 16)
    addon:SetConfigHelp(frame.slotsSlider, "Slots on this wheel",
        "Each Macro Wheel has its own number. Actions in slots you remove are kept, and return when you add the slots again.")
    frame.status = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.status:SetPoint("TOPLEFT", 360, -78)
    frame.status:SetWidth(330)
    frame.status:SetJustifyH("LEFT")
    frame.sourceTabs = {}
    for i, source in ipairs(sources) do
        local tab = addon:CreateSubTab(nil, frame)
        tab:SetSize(100, 26)
        tab:SetPoint("TOPLEFT", 360 + (i - 1) * 106, -114)
        tab:SetText(source.name)
        tab:SetScript("OnClick", function() self:ShowWheelActions(i) end)
        if i == 1 then tab.configMove = frame.LeftToWheel end
        frame.sourceTabs[i] = tab
    end
    frame.actionScroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    frame.actionScroll:SetPoint("TOPLEFT", 360, -148)
    frame.actionScroll:SetSize(312, 206)
    frame.actionContent = CreateFrame("Frame", nil, frame.actionScroll)
    frame.actionContent:SetSize(312, 1)
    frame.actionScroll:SetScrollChild(frame.actionContent)
    frame.actionEmpty = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.actionEmpty:SetPoint("TOPLEFT", 366, -156)
    frame.emptyButton = addon:CreateButton("danger", nil, frame)
    frame.emptyButton:SetSize(150, 26)
    frame.emptyButton:SetPoint("TOPLEFT", 360, -364)
    frame.emptyButton:SetText("Empty this slot")
    frame.emptyButton.configMove = frame.LeftToWheel
    frame.emptyButton:SetScript("OnClick", function() EmptySlot(self.editSlot) end)

    frame:SetScript("OnShow", function()
        self:RefreshBar8Settings()
        self:ShowWheelActions(self.wheelSource)
    end)
    frame:SetScript("OnEvent", function() if frame:IsShown() then self:RefreshBar8Settings() end end)
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    -- Item names can arrive after the wheel is shown.
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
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
    local slots = self:GetAttribute("slots" .. self:GetAttribute("wheel"))
    local slot = math.floor(math.atan2(stick.x, stick.y) / (2 * math.pi) * slots + 0.5) %% slots + 1
    if slot == self:GetAttribute("stale") then return len end
    self:SetAttribute("stale", nil)
    if len >= 0.45 then self:SetAttribute("aimed", slot) end
    return len, slot
]]):format(tostring(deadzone))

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

local closeSnippet = ([[
    self:ClearBindings()
    self:SetAttribute("open", false)
    self:SetAttribute("keyboard-selected", 0)
    self:SetAttribute("aimed", nil)
    self:SetAttribute("stale", nil)
    self:SetAttribute("pressed", nil)
    UnregisterStateDriver(self:GetFrameRef("ticker"), "tick")
    -- Other addons share this timer (GamepadDoubleTap sets it once and counts its passes), so put back their value.
    local driver, was = self:GetFrameRef("driver"), self:GetAttribute("driver-was")
    if was and driver:GetAttribute("updatetime") == 0.05 then driver:SetAttribute("updatetime", was) end
    self:SetAttribute("driver-was", nil)
    for i = 1, %d do
        local mouse = self:GetFrameRef("mouse" .. i)
        mouse:SetAttribute("type", nil)
        mouse:Hide()
    end
    self:GetFrameRef("action"):SetAttribute("type", nil)
    self:CallMethod("DisplayChanged", ...)
]]):format(#wheels * maxSlots)

local controlSnippet = [[
    if not down or not self:GetAttribute("enabled") then return end
    local wheel = self:GetAttribute("opener-" .. button)
    if wheel then
        -- A wheel's own opener closes it; another wheel's opener replaces it.
        if self:GetAttribute("open") then
            self:RunAttribute("close")
            if wheel == self:GetAttribute("wheel") then return end
        end
        self:SetAttribute("wheel", wheel)
        self:SetAttribute("keyboard-selected", 0)
        self:SetAttribute("pressed", nil)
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
        self:SetBindingClick(true, "PADLSHOULDER", self, "WheelPrevious")
        self:SetBindingClick(true, "PADRSHOULDER", self, "WheelNext")
        self:SetBindingClick(true, "PAD2", self, "Cancel")
        self:SetBindingClick(true, "ESCAPE", self, "Cancel")
        self:SetBindingClick(true, "UP", self, "KeyPrevious")
        self:SetBindingClick(true, "DOWN", self, "KeyNext")
        self:SetBindingClick(true, "LEFT", self, "WheelPrevious")
        self:SetBindingClick(true, "RIGHT", self, "WheelNext")
        self:SetBindingClick(true, "ENTER", action, "Keyboard")
        -- Each wheel has 12 click targets of its own, already in place for its number of slots.
        for i = 1, self:GetAttribute("slots" .. wheel) do
            self:GetFrameRef("mouse" .. (wheel - 1) * 12 + i):Show()
        end
    elseif not self:GetAttribute("open") then
        return
    elseif button == "Cancel" then
        self:RunAttribute("close")
        return
    elseif button == "WheelPrevious" or button == "WheelNext" then
        -- To the next wheel with an action in the same row (WheelRow).
        local current = self:GetAttribute("wheel")
        local first, last = self:GetAttribute("first" .. current), self:GetAttribute("last" .. current)
        local count = last - first + 1
        local direction, target = button == "WheelNext" and 1 or -1, nil
        for step = 1, count - 1 do
            local candidate = (current - first + direction * step) % count + first
            for slot = 1, self:GetAttribute("slots" .. candidate) do
                if self:GetAttribute("kind" .. candidate .. "-" .. slot) then target = candidate; break end
            end
            if target then break end
        end
        if not target then return end
        for i = 1, 12 do
            local mouse = self:GetFrameRef("mouse" .. (current - 1) * 12 + i)
            mouse:SetAttribute("type", nil)
            mouse:Hide()
        end
        self:SetAttribute("wheel", target)
        self:SetAttribute("keyboard-selected", 0)
        self:SetAttribute("pressed", nil)
        self:SetAttribute("stale", nil)
        -- As on opening: letting go of a stick that is already tilted must not use an action of the new wheel.
        if self:GetAttribute("release") then
            local len, slot = self:RunAttribute("aim")
            self:SetAttribute("stale", slot)
        end
        self:SetAttribute("aimed", nil)
        for i = 1, self:GetAttribute("slots" .. target) do
            self:GetFrameRef("mouse" .. (target - 1) * 12 + i):Show()
        end
    elseif button == "KeyPrevious" or button == "KeyNext" then
        local direction = button == "KeyNext" and 1 or -1
        local selected = self:GetAttribute("keyboard-selected")
        if not selected or selected == 0 then
            selected = direction == 1 and 0 or 13
        end
        local found
        for step = 1, 12 do
            local slot = (selected - 1 + direction * step) % 12 + 1
            if self:GetAttribute("kind" .. self:GetAttribute("wheel") .. "-" .. slot) then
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
    local id = slot and control:GetAttribute("wheel") .. "-" .. slot
    local kind = id and control:GetAttribute("kind" .. id)
    if not kind then return false end
    self:SetAttribute(kind, control:GetAttribute("value" .. id))
    self:SetAttribute("type", kind)
    return nil, true
]]

local confirmSnippet = [[
    self:SetAttribute("type", nil)
    if not control:GetAttribute("open") then return false end
    local slot
    local aimed, pressed = control:GetAttribute("aimed"), control:GetAttribute("pressed")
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
        control:SetAttribute("pressed", button)
        return false
    else
        local len, pointed = control:RunAttribute("aim")
        local selected = control:GetAttribute("keyboard-selected") or 0
        control:SetAttribute("pressed", nil)
        if button == "Keyboard" then
            slot = selected
        else
            control:SetAttribute("aimed", nil)
            slot = pointed
        end
        -- With nothing selected, the Quest Item Wheel uses its nearest item. The key must also have been pressed here:
        -- the button that opened the wheel can be released here too.
        if control:GetAttribute("quick" .. control:GetAttribute("wheel")) and pressed == button
            and len < 0.3 and not aimed and selected == 0 then
            slot = 1
        end
    end
]] .. armSnippet

local mouseSnippet = [[
    if down or button ~= "LeftButton" or not control:GetAttribute("open") then return false end
    self:SetAttribute("type", nil)
    local slot = self:GetAttribute("position")
]] .. armSnippet

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function PreviewSlot(stick, slots)
    if not stick or stick.len < deadzone then return end
    local turns = atan2(stick.x, stick.y) / (2 * math.pi)
    return math.floor(turns * slots + 0.5) % slots + 1
end

local function GetRightStick(owner)
    local state = C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.GetDeviceMappedState()
    return state and state.sticks and state.sticks[owner:GetAttribute("right-stick-index")]
end

-- The wedge the right stick points at now on a wheel with that many slots, or nil near the center.
function mod:GetStickWedge(slots)
    return self.bar8Owner and PreviewSlot(GetRightStick(self.bar8Owner), slots)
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

-- The wheel that L1/R1 goes to, or nil; the same choice as in the secure click handler.
local function NeighborWheel(owner, direction)
    local current = owner:GetAttribute("wheel")
    local first, last = WheelRow(current)
    for step = 1, last - first do
        local wheel = (current - first + direction * step) % (last - first + 1) + first
        for slot = 1, owner:GetAttribute("slots" .. wheel) or 0 do
            if owner:GetAttribute("kind" .. wheel .. "-" .. slot) then return wheel end
        end
    end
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
    wheel:SetSize(440, 440)
    wheel:SetPoint("CENTER")
    local highlight = frame:CreateTexture(nil, "ARTWORK")
    highlight:SetSize(440, 440)
    highlight:SetPoint("CENTER", wheel, "CENTER")
    highlight:SetVertexColor(1, 0.72, 0.18, 0.9)
    highlight:Hide()
    local keyboardHighlight = frame:CreateTexture(nil, "ARTWORK")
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
    -- The wheels before and after this one, beside its name.
    local previous = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mod:EnlargeWheelText(previous)
    previous:SetPoint("TOPLEFT", 10, -26)
    local following = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mod:EnlargeWheelText(following)
    following:SetPoint("TOPRIGHT", -10, -26)

    local icons = {}
    for wedge = 1, maxSlots do
        local icon = frame:CreateTexture(nil, "OVERLAY")
        icon:SetSize(44, 44)
        icons[wedge] = icon
    end
    local status = mod:CreateWheelStatus(frame, icons, function(slot)
        local index = owner:GetAttribute("wheel")
        if slot > (owner:GetAttribute("slots" .. index) or maxSlots) then return end
        local key = index .. "-" .. slot
        return owner:GetAttribute("kind" .. key), owner:GetAttribute("value" .. key),
            mod:GetMacroWheelActions(index)[slot] ~= nil
    end)
    frame.status = status

    local previewSlot, previewKeyboardSlot, previewQuick, waited
    local slots = maxSlots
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
        local slot = owner:GetAttribute("aimed") or PreviewSlot(stick, slots)
        if slot == owner:GetAttribute("stale") then slot = nil end
        local keyboardSlot = owner:GetAttribute("keyboard-selected")
        local prefix = "kind" .. owner:GetAttribute("wheel") .. "-"
        if slot and not owner:GetAttribute(prefix .. slot) then slot = nil end
        if not keyboardSlot or not owner:GetAttribute(prefix .. keyboardSlot) then keyboardSlot = nil end
        local wheelIndex = owner:GetAttribute("wheel")
        local entries = mod:GetMacroWheelActions(wheelIndex)
        -- Matches when the secure side uses the nearest item.
        local quick = wheelIndex == questWheel and not owner:GetAttribute("aimed") and not keyboardSlot
            and (not stick or stick.len < deadzone)
        if slot == previewSlot and keyboardSlot == previewKeyboardSlot and quick == previewQuick then return end
        previewSlot, previewKeyboardSlot, previewQuick = slot, keyboardSlot, quick
        local function UpdateHighlight(texture, selected)
            if not selected then texture:Hide(); return end
            texture:SetRotation(-(selected - 1) * 2 * math.pi / slots)
            texture:Show()
        end
        UpdateHighlight(highlight, slot)
        UpdateHighlight(keyboardHighlight, keyboardSlot)
        local lines = {}
        local function Describe(input, selected)
            if not selected then return end
            local entry = entries[selected]
            lines[#lines + 1] = input .. ": " .. (entry and EntryName(entry) or "Slot " .. selected)
            if wheelIndex ~= questWheel or not entry then return end
            if entry.quest then lines[#lines + 1] = "|cffffd100" .. entry.quest .. "|r" end
            if entry.distance then lines[#lines + 1] = string.format("%d yd", math.floor(entry.distance + 0.5)) end
        end
        Describe("Stick", slot)
        Describe("Keyboard", keyboardSlot)
        if wheelIndex > macroWheels and #entries == 0 then
            lines[1] = wheelIndex == questWheel and "No usable quest items" or "No usable items"
        elseif quick then Describe(entries[1].distance and "Nearest" or "First", 1) end
        details:SetText(table.concat(lines, "\n"))
    end

    frame:SetScript("OnUpdate", RefreshPreview)
    frame.Refresh = function()
        title:SetText(mod:GetMacroWheelName(owner:GetAttribute("wheel")))
        local before, after = NeighborWheel(owner, -1), NeighborWheel(owner, 1)
        local pad = GetRightStick(owner) ~= nil
        previous:SetText(before and (pad and mod:GetPadIcon("PADLSHOULDER") or "|cffffd100Left|r")
            .. " " .. mod:GetMacroWheelName(before) or "")
        following:SetText(after and mod:GetMacroWheelName(after)
            .. " " .. (pad and mod:GetPadIcon("PADRSHOULDER") or "|cffffd100Right|r") or "")
        hint:SetText((owner:GetAttribute("release") and "Stick: select, release to use" or "Stick: select")
            .. "   Up / Down: select (blue = keyboard)\n"
            .. "A / R3 / Enter or click: use   B / Escape: close")
        -- Quest and item names are long; keep them inside the ring.
        details:SetWidth(owner:GetAttribute("wheel") > macroWheels and 200 or 0)
        slots = owner:GetAttribute("slots" .. owner:GetAttribute("wheel")) or maxSlots
        wheel:SetTexture(mod:GetWheelTexture("Background", slots))
        mod:SetWheelHighlight(highlight, slots)
        mod:SetWheelHighlight(keyboardHighlight, slots)
        for wedge, icon in ipairs(icons) do
            if wedge <= slots then
                local x, y = mod:GetWheelPosition(wedge, slots)
                icon:SetPoint("CENTER", frame, "CENTER", x, y)
                icon:SetTexture(EntryIcon(mod:GetMacroWheelActions(owner:GetAttribute("wheel"))[wedge]))
                icon:Show()
            else
                icon:Hide()
            end
        end
        status:Update()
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
        -- GetFrameRef works only in secure snippets, so the code outside them keeps its own references.
        self.bar8Action, self.bar8Mouse = action, {}
        owner:SetAttribute("wheel", 1)
        for i, wheel in ipairs(wheels) do
            if wheel.button then owner:SetAttribute("opener-" .. wheel.button, i) end
            local first, last = WheelRow(i)
            owner:SetAttribute("first" .. i, first)
            owner:SetAttribute("last" .. i, last)
        end
        owner:SetAttribute("quick" .. questWheel, true)
        -- Runs before the secure click that opens the wheel.
        owner:SetScript("PreClick", function(_, button, down)
            if down and self.enabled and (button == wheels[questWheel].button or button == wheels[itemWheel].button) then
                self:RefreshBagWheels()
            end
        end)
        local ticker = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        ticker:SetFrameRef("owner", owner)
        ticker:SetAttribute("_onstate-tick", tickSnippet)
        owner:SetFrameRef("ticker", ticker)
        self.bar8Ticker = ticker
        owner:SetFrameRef("driver", SecureStateDriverManager)
        owner:SetAttribute("aim", aimSnippet)
        owner:SetAttribute("close", closeSnippet)
        owner:SetAttribute("_onclick", controlSnippet)
        owner:WrapScript(action, "OnClick", confirmSnippet,
            [[control:RunAttribute("close", button ~= "Keyboard")]])
        for i = 1, #wheels * maxSlots do
            local button = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
            button:SetSize(48, 48)
            button:SetFrameStrata("DIALOG")
            button:SetFrameLevel(100)
            button:EnableMouse(true)
            button:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
            PrepareAction(button)
            button:SetAttribute("position", (i - 1) % maxSlots + 1)
            button:Hide()
            owner:SetFrameRef("mouse" .. i, button)
            self.bar8Mouse[i] = button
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
    self:RefreshBagWheels()
    for _, event in ipairs({ "GAME_PAD_ACTIVE_CHANGED", "GAME_PAD_CONFIGS_CHANGED", "PLAYER_REGEN_ENABLED" }) do
        self:RegisterEvent(event, function() RefreshStickIndex(owner) end)
    end
    self:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        self:ImportBar8(true)
        self:ApplyMacroWheel()
        self:RefreshBagWheels()
    end)
    -- This fires just before the client locks the secure wheel.
    self:RegisterEvent("PLAYER_REGEN_DISABLED", function() self:RefreshBagWheels() end)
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
    owner:SetAttribute("pressed", nil)
    ClearOverrideBindings(owner)
    -- "updatetime" is not reset here: plain Lua would taint every state driver. The next wheel close resets it.
    UnregisterStateDriver(self.bar8Ticker, "tick")
    self.bar8Action:SetAttribute("type", nil)
    owner:SetAttribute("keyboard-selected", 0)
    for _, mouse in ipairs(self.bar8Mouse) do
        mouse:SetAttribute("type", nil)
        mouse:Hide()
    end
    self.bar8Display:Hide()
    self:RestoreStickKeys()
end
