local addon = _G.m_utils
if not addon then return end

-- Puts a macro on a controller button without the mouse: the settings ask for the button it should be on. Used by the
-- wheels, Quick Chat and the macros.
-- The game's controller bars have a slot for each D-pad and face button, alone or with LT, RT or both held. The
-- macro goes into that slot on the page shown, exactly as if it was dropped there.
local CORE_CONTEXT = Enum and Enum.BindingContext and Enum.BindingContext.GamepadModeInGameCore or 9
-- Places in a bar, for when the game's bindings cannot be read.
local PLACES = { PADDLEFT = 1, PADDUP = 2, PADDRIGHT = 3, PADDDOWN = 4, PAD3 = 5, PAD4 = 6, PAD2 = 7, PAD1 = 8 }
local FACE = { PAD1 = "FB", PAD2 = "FR", PAD3 = "FL", PAD4 = "FT" }
local DPAD = { PADDUP = "DU", PADDDOWN = "DD", PADDLEFT = "DL", PADDRIGHT = "DR" }
local HELP = "Hold LT, RT or both, then press a D-pad or face button. The D-pad also works alone.\n\nA or B alone closes this."

local dialog, choice, replacing, finished, opener

-- The bar the held triggers show: 1 without any, 2 for left, 3 for right, 4 for both. Then its name, such as "LT + ".
local function HeldBar()
    local shortcut = addon.ConfigShortcut
    local left, right = shortcut.IsDown("PADLTRIGGER"), shortcut.IsDown("PADRTRIGGER")
    return 1 + (left and 1 or 0) + (right and 2 or 0),
        (left and shortcut.Name("PADLTRIGGER") .. " + " or "") .. (right and shortcut.Name("PADRTRIGGER") .. " + " or "")
end

local function GetPage()
    local unit, util = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit, GamepadActionBarBindingUtil
    local ok, page = pcall(function() return unit:GetCurrentPage() end)
    if not ok or type(page) ~= "number" then return 1 end
    -- Vehicles and the like have a page of their own.
    if util.IsStandardGamepadPageNum and not util.IsStandardGamepadPageNum(page) then return 1 end
    return page
end

local function GetSlot(button, bar, page)
    local ok, action = pcall(GetBindingAction, button, nil, CORE_CONTEXT)
    local place = tonumber((ok and action or ""):match("^GAMEPADACTIONBUTTON(%d)$")) or PLACES[button]
    local constants = Constants and Constants.GamepadActionBarConstants
    local perBar = constants and constants.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR or 8
    local found, slot = pcall(GamepadActionBarBindingUtil.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID,
        page, (bar - 1) * perBar + place)
    return found and type(slot) == "number" and slot or nil
end

-- What the slot holds: nil when empty, otherwise its name.
local function GetActionName(slot)
    local kind, id = GetActionInfo(slot)
    if not kind then return end
    local name
    if kind == "spell" then name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    elseif kind == "item" then name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    else name = C_ActionBar and C_ActionBar.GetActionText and C_ActionBar.GetActionText(slot) end
    return name and name ~= "" and name or "another action"
end

-- Forever Controller Tweaks can run an action of its own instead of the slot's.
local function GetTweaksAction(button, bar, page)
    local face = _G.ForeverControllerTweaks and _G.ForeverControllerTweaks.Face
    if not face or not face.CellEntry then return end
    local ok, entry = pcall(face.CellEntry, FACE[button] or DPAD[button], ("TLRB"):sub(bar, bar), page)
    return ok and type(entry) == "table" and not entry.native and (entry.name or "an action") or nil
end

local function Say(text)
    dialog.message:SetText(text)
end

local function Place(button)
    local bar, prefix = HeldBar()
    local combo = prefix .. addon.ConfigShortcut.Name(button)
    if bar == 1 and FACE[button] then
        replacing = nil
        return Say("The game uses " .. combo .. " itself. Hold LT, RT or both with it.")
    end
    local page = GetPage()
    local slot = GetSlot(button, bar, page)
    if not slot then return Say("The game has no action slot for " .. combo .. ".") end
    local tweak = GetTweaksAction(button, bar, page)
    if tweak then
        replacing = nil
        return Say(combo .. " runs " .. tweak .. " from Controller Tweaks. Clear it there first, or press another button.")
    end
    local current = GetActionName(slot)
    if current and current ~= choice.macro and replacing ~= slot then
        replacing = slot
        return Say(combo .. " has " .. current .. ". Press it again to replace it, or press another button.")
    end
    replacing = nil
    ClearCursor()
    local problem = choice.pickup()
    if GetCursorInfo() ~= "macro" then
        return Say(problem or "The macro could not be picked up. See the chat for details.")
    end
    PlaceAction(slot)
    -- The slot's previous action is on the cursor now.
    ClearCursor()
    if GetActionInfo(slot) ~= "macro" then return Say("The game did not accept it on " .. combo .. ".") end
    finished = true
    Say("|cff40ff40" .. choice.name .. " is on " .. combo .. ".|r"
        .. (page > 1 and " It is on page " .. page .. " of the bars." or "") .. "\n\nPress any button to close.")
end

-- Every controller press while the dialog is open comes here first.
local function Capture(button)
    if finished then dialog:Hide()
    elseif (button == "PAD1" or button == "PAD2") and HeldBar() == 1 then dialog:Hide()
    elseif PLACES[button] then Place(button) end
    return true
end

local function BuildDialog()
    dialog = CreateFrame("Frame", "m_utilsButtonAssign", addon.configDialogs, "BackdropTemplate")
    dialog:SetPoint("CENTER")
    dialog:SetSize(430, 190)
    dialog:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    dialog:SetBackdropColor(0.05, 0.08, 0.09, 1)
    dialog:EnableMouse(true)
    dialog:Hide()
    addon:RegisterConfigDialog(dialog)
    dialog.title = dialog:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    dialog.title:SetPoint("TOP", 0, -16)
    dialog.held = dialog:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    dialog.held:SetPoint("TOP", 0, -46)
    dialog.message = dialog:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    dialog.message:SetPoint("TOP", 0, -72)
    dialog.message:SetWidth(390)
    local close = addon:CreateButton("action", "m_utilsButtonAssignClose", dialog)
    close:SetPoint("BOTTOM", 0, 14)
    close:SetSize(110, 26)
    close:SetText("Close")
    close:SetScript("OnClick", function() dialog:Hide() end)
    dialog:SetScript("OnUpdate", function()
        local _, prefix = HeldBar()
        dialog.held:SetText(finished and "" or prefix .. "...")
    end)
    dialog:SetScript("OnHide", function()
        addon.ConfigPad.capture = nil
        dialog:Hide() -- also when the settings close around it
        -- Back to where it was opened, which may be in another dialog.
        local pad, control = addon.ConfigPad, opener
        opener = nil
        if pad.active and control and control:IsVisible() then pad:Focus(control) end
    end)
    dialog:SetScript("OnEvent", function() dialog:Hide() end)
    dialog:RegisterEvent("PLAYER_REGEN_DISABLED")
end

-- Asks for the button. name is what the player sees; pickup puts the macro on the cursor, or returns why it could not.
-- macro, if given, is the macro's name: a slot that already has it is not asked about.
-- Returns true, or nil and a message when it cannot be done now.
function addon:AssignToButton(name, pickup, macro)
    if InCombatLockdown() then return nil, "Assign " .. name .. " outside combat." end
    if not GamepadActionBarBindingUtil then
        return nil, "The game's controller interface is off, so there are no controller buttons to assign."
    end
    if not dialog then BuildDialog() end
    choice, replacing, finished = { name = name, macro = macro, pickup = pickup }, nil, false
    opener = self.ConfigPad.focus
    dialog.title:SetText("Put " .. name .. " on a button")
    dialog.held:SetText("...")
    Say(HELP)
    dialog:Show()
    self.ConfigPad.capture = Capture
    return true
end
