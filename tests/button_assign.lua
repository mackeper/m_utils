-- Putting a wheel or a macro on a controller button from the settings.
local mod, addon = ...
local names = { "C_GamePad", "GamepadActionBarBindingUtil", "GamepadMainActionBarFrame", "GetBindingAction", "GetActionInfo",
    "PlaceAction", "ClearCursor", "GetCursorInfo", "C_ActionBar", "InCombatLockdown", "ForeverControllerTweaks",
    "GetMacroInfo", "GetNumMacros", "CreateMacro", "EditMacro", "PickupMacro" }
local saved = {}
for i, name in ipairs(names) do saved[i] = _G[name] end
local macros = addon:GetModule("m_macro")
local savedEnabled, savedPad, savedMacros = mod.enabled, addon.ConfigPad, macros.enabled
local order = { "PADLTRIGGER", "PADRTRIGGER" }
local held, slots, cursor, page, combat, picked = {}, {}, nil, 1, false, 0

local ok, err = xpcall(function()
    addon.ConfigPad = {}
    addon:BuildConfigUI():Show()
    mod.enabled = true
    C_GamePad = {
        ButtonBindingToIndex = function(name) for i, other in ipairs(order) do if other == name then return i - 1 end end end,
        GetDeviceMappedState = function() return { buttons = { held.L or false, held.R or false } } end,
    }
    GamepadActionBarBindingUtil = {
        GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID = function(onPage, unitSlot) return onPage * 100 + unitSlot end,
        IsStandardGamepadPageNum = function(number) return number <= 3 end,
    }
    GamepadMainActionBarFrame = { PageUnit = { GetCurrentPage = function() return page end } }
    GetBindingAction = function(key) return key == "PAD3" and "GAMEPADACTIONBUTTON5" or "" end
    GetActionInfo = function(slot) if slots[slot] then return slots[slot].kind, 1 end end
    C_ActionBar = { GetActionText = function(slot) return slots[slot] and slots[slot].name end }
    GetCursorInfo = function() return cursor and cursor.kind end
    ClearCursor = function() cursor = nil end
    PlaceAction = function(slot) slots[slot], cursor = cursor, slots[slot] end
    InCombatLockdown = function() return combat end
    ForeverControllerTweaks = nil

    local function Pickup() picked, cursor = picked + 1, { kind = "macro", name = "Macro Wheel 2" } end
    local function Press(button, left, right)
        held.L, held.R = left, right
        assert(addon.ConfigPad.capture(button), "A press got past the dialog")
    end
    local function Open() mod:AssignWheel("Food", "Macro Wheel 2", Pickup) end
    local function Says(text)
        local message = m_utilsButtonAssign.message:GetText()
        assert(message:find(text, 1, true), message)
    end

    -- Each trigger shows another bar.
    for _, case in ipairs({ { "PAD3", true, false, 113, "LT + X" }, { "PAD1", false, true, 124, "RT + A" },
        { "PADDUP", true, true, 126, "LT + RT + Up" }, { "PADDLEFT", false, false, 101, "Left" } }) do
        Open()
        Press("PADLTRIGGER", true)
        Press(case[1], case[2], case[3])
        assert(slots[case[4]] and slots[case[4]].name == "Macro Wheel 2" and not cursor, "Wrong slot for " .. case[5])
        Says("Food is on " .. case[5] .. ".")
        Press("PAD1")
        assert(not m_utilsButtonAssign:IsShown() and not addon.ConfigPad.capture, "The dialog kept the controller")
    end

    -- The game keeps the face buttons without a trigger; A or B alone cancels.
    Open()
    picked = 0
    Press("PAD4")
    Says("The game uses Y itself")
    Press("PAD2")
    assert(picked == 0 and not m_utilsButtonAssign:IsShown())
    Open()
    Press("PAD1")
    assert(picked == 0 and not m_utilsButtonAssign:IsShown())

    -- A used slot needs a second press, on the page shown.
    page = 2
    slots[213] = { kind = "macro", name = "Burst" }
    Open()
    Press("PAD3", true)
    Says("LT + X has Burst")
    Press("PADDUP")
    assert(slots[202].name == "Macro Wheel 2" and slots[213].name == "Burst")
    Says("page 2")
    Press("PAD1")
    Open()
    Press("PAD3", true)
    assert(slots[213].name == "Burst", "Asked in an earlier dialog, but replaced without asking again")
    Press("PAD3", true)
    assert(slots[213].name == "Macro Wheel 2" and not cursor, "The old action was left on the cursor")
    Press("PAD1")

    -- A vehicle page is not one to store on.
    page = 5
    Open()
    Press("PADDRIGHT")
    assert(slots[103])
    Press("PAD1")

    -- Controller Tweaks runs its own action instead of the slot's.
    ForeverControllerTweaks = { Face = { CellEntry = function(code, layer, onPage)
        assert(onPage == 1)
        return code == "FL" and layer == "R" and { name = "Ring 1" } or nil
    end } }
    Open()
    Press("PAD3", false, true)
    Says("Ring 1")
    assert(not slots[121])
    m_utilsButtonAssign:Hide()
    assert(not addon.ConfigPad.capture)

    -- So does closing the settings, and it does not come back with them.
    Open()
    m_utilsConfigFrame:Hide()
    assert(not addon.ConfigPad.capture)
    m_utilsConfigFrame:Show()
    assert(not m_utilsButtonAssign:IsShown())

    -- Combat closes it and keeps it closed.
    Open()
    m_utilsButtonAssign.scripts.OnEvent()
    assert(not m_utilsButtonAssign:IsShown())
    combat = true
    Open()
    assert(not m_utilsButtonAssign:IsShown())
    combat = false

    -- Macros: A on an Add button saves the macro and asks for its button. The list is sorted by name.
    macros.enabled = true
    local list = { { "Zeta", 1, "/zeta" } }
    GetMacroInfo = function(i) if list[i] then return list[i][1], list[i][2], list[i][3] end end
    GetNumMacros = function() return #list, 0 end
    CreateMacro = function(name, icon, body)
        list[#list + 1] = { name, icon, body }
        table.sort(list, function(a, b) return a[1] < b[1] end)
        for i, macro in ipairs(list) do if macro[1] == name then return i end end
    end
    EditMacro = function(i) return i end
    PickupMacro = function(i) cursor = { kind = "macro", name = list[i][1] } end
    slots = {}
    m_utilsMacroName:SetText("Mount")
    m_utilsMacroBody:SetText("/use Horse")
    m_utilsMacroAddAccount.configActivate()
    assert(#list == 2 and m_utilsButtonAssign:IsShown() and not cursor, "The macro went on the cursor")
    CreateMacro("Attack", 1, "/startattack")
    Press("PAD4", true)
    Says("Mount is on LT + Y.")
    assert(slots[114].name == "Mount", "A macro that moved in the list was mixed up")
    Press("PAD1")

    -- Closing keeps the macro; a refused one opens nothing; a deleted one places nothing.
    m_utilsMacroAddAccount.configActivate()
    Press("PAD2")
    assert(#list == 3 and not m_utilsButtonAssign:IsShown())
    m_utilsMacroName:SetText("")
    m_utilsMacroAddAccount.configActivate()
    assert(not m_utilsButtonAssign:IsShown())
    m_utilsMacroBuilderName:SetText("Built")
    m_utilsMacroBuilderBody:SetText("/dance")
    m_utilsMacroBuilderAddAccount.configActivate()
    assert(#list == 4 and m_utilsButtonAssign:IsShown())
    table.remove(list, 2)
    Press("PADDUP", true)
    Says("Built is no longer in your account macros.")
    assert(not slots[110])
    m_utilsButtonAssign:Hide()

    -- X on an icon in the grid.
    addon:SelectConfigFeature("m_macro")
    m_utilsMacroBuilderTab.scripts.OnClick()
    if m_utilsMacroBuilderGrid:IsShown() then m_utilsMacroBuilderGrid:Hide() end
    m_utilsMacroBuilderGridToggle.scripts.OnClick()
    m_utilsMacroBuilderGridSlot1.configClear()
    Press("PADDUP", true)
    Says("Attack is on LT + Up.")
    assert(slots[110].name == "Attack")
    Press("PAD1")
    m_utilsMacroBuilderGridSlot1.configClear()
    list[1] = { "Other", 1, "/other" }
    Press("PADDDOWN", true)
    Says("The macro list changed.")
    assert(not slots[112] and not cursor)
    m_utilsButtonAssign:Hide()
    m_utilsMacroBuilderGrid:Hide()

    -- Closing goes back to the control it was opened from.
    local control, focused = { IsVisible = function() return true end }, nil
    addon.ConfigPad = { active = true, focus = control, Focus = function(_, target) focused = target end }
    Open()
    Press("PAD2")
    assert(focused == control and not addon.ConfigPad.capture)

    -- Without the game's controller interface the macro is still saved.
    GamepadActionBarBindingUtil = nil
    m_utilsMacroName:SetText("Kept")
    m_utilsMacroAddAccount.configActivate()
    assert(#list == 4 and not m_utilsButtonAssign:IsShown())
end, debug.traceback)
if m_utilsButtonAssign then m_utilsButtonAssign:Hide() end
m_utilsConfigFrame:Hide()
for i, name in ipairs(names) do _G[name] = saved[i] end
mod.enabled, addon.ConfigPad, macros.enabled = savedEnabled, savedPad, savedMacros
assert(ok, err)
