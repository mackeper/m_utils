local addon = _G.m_utils
local mod = addon and addon:GetModule("m_auction")
if not mod then return end

-- Buying with a controller. The game's cursor stays in the search results, and the buttons it leaves free work the buy bar.
-- The cursor itself uses the D-pad, A, B and the right stick, and L2 and R2 go to the next window.
-- The game's cursor cannot step to a row in the results: its code stops at a list that an addon has refreshed, and choosing
-- or searching from here does that. So the D-pad is handled here whenever it leads to a row.
local REPEAT_AFTER, REPEAT_EVERY = 0.35, 0.1
local STEPS = { PADLSHOULDER = -1, PADRSHOULDER = 1 }
local DIRECTIONS = { PADDUP = { x = 0, y = 1 }, PADDDOWN = { x = 0, y = -1 }, PADDLEFT = { x = -1, y = 0 }, PADDRIGHT = { x = 1, y = 0 } }

function mod:UsesPad()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() and true or false
end

-- The row of one result, or the first row. The list reuses its rows, so it is looked up each time.
function mod:FindResultRow(key)
    local list = self.window.BrowseResultsFrame.ItemList
    local found
    if list and list.ScrollBox and list.ScrollBox.ForEachFrame then
        list.ScrollBox:ForEachFrame(function(row)
            if not found and row.rowData and (not key or self.KeyText(row.rowData.itemKey) == key) then found = row end
        end)
    end
    return found
end

-- The place in the results of the row that holds this button.
function mod:GetResultIndex(button)
    local list = self.window.BrowseResultsFrame
    while button and button ~= self.window do
        if button.rowData then
            for index, result in ipairs(list.browseResults or {}) do
                if result == button.rowData then return index end
            end
            return
        end
        button = button:GetParent()
    end
end

function mod:GoToResult(index)
    local list = self.window.BrowseResultsFrame
    local result = list.browseResults[index]
    if not result then return end
    list.ItemList:ScrollToEntryIndex(index)
    local row = self:FindResultRow(self.KeyText(result.itemKey))
    -- The cursor already knows the rows, and looking for all buttons again is too slow for a held button.
    if row then SmartNavigation:SetTargetButtonForFrame(self.window, row) end
end

-- Returns true if the press led to a row, or stays on the last one.
function mod:MoveWithPad(button)
    local list = self.window.BrowseResultsFrame
    local results = list.browseResults or {}
    if #results == 0 or not list:IsVisible() then return false end
    local direction, current = DIRECTIONS[button], SmartNavigation:GetCurrentButton()
    if not current or not current:IsVisible() then
        local row = self:FindResultRow()
        self:MoveCursor(row)
        return row ~= nil
    end
    local index = self:GetResultIndex(current)
    if index and direction.y ~= 0 then
        index = index - direction.y
        if index < 1 then return false end -- up to the column headers
        self:GoToResult(math.min(index, #results))
        return true
    end
    local target = SmartNavigation:GetButtonInfoInDirection(current, direction)
    if not target or target.scrollFrame ~= list.ItemList.ScrollBox then return false end
    SmartNavigation:SetTargetButtonForFrame(self.window, target.button)
    return true
end

-- After a search the cursor goes to the first result, unless you are typing again or went to another page.
function mod:GoToResults()
    if not self.toResults then return end
    self.toResults = nil
    if GetCurrentKeyBoardFocus() or self.window:GetDisplayMode() ~= AuctionHouseFrameDisplayMode.Buy then return end
    self:MoveCursor(self:FindResultRow())
end

-- One at a time, or in fives while the button is held. For gear it is always the next auction.
function mod:StepWithPad(direction, held)
    local buying = self.buying
    if not buying or not buying.offers then return end
    if held and buying.commodity then return self:StepAmount(direction) end
    self:SetAmount(buying.amount + direction)
end

local function HasText(box) return (box:GetText() or ""):find("%S") ~= nil end

function mod:GetSearchBox() return self.window.SearchBar and self.window.SearchBar.SearchBox end

-- Goes to the search box, or searches when you are already there and it holds text.
function mod:OpenSearch()
    local box = self:GetSearchBox()
    if not box then return end
    if (box:HasFocus() or SmartNavigation:GetCurrentButton() == box) and HasText(box) then
        box:ClearFocus()
        return self.window.SearchBar:StartSearch()
    end
    self:MoveCursor(box)
    box:SetFocus()
    box:HighlightText()
end

-- Returns true if the press was used; anything else goes on to the game.
function mod:PressPad(button)
    if not self:UsesPad() then return false end
    local typing = GetCurrentKeyBoardFocus()
    -- While you type only Y in a filled search box is used. An on-screen keyboard may need it to close.
    if typing and not (button == "PAD4" and typing == self:GetSearchBox() and HasText(typing)) then return false end
    -- Bags, menus and popups keep their own buttons.
    if not SmartNavigation or SmartNavigation:GetActiveFrame() ~= self.window then return false end
    if button == "PAD4" then
        self:OpenSearch()
        return true
    end
    if DIRECTIONS[button] then
        if not self:MoveWithPad(button) then return false end
        self.padHeld, self.padRepeatAt = button, GetTime() + REPEAT_AFTER
        return true
    end
    if not self.buying then return false end
    if STEPS[button] then
        self:StepWithPad(STEPS[button])
        self.padHeld, self.padRepeatAt = button, GetTime() + REPEAT_AFTER
    elseif button == "PAD3" then
        self:Buy()
    elseif button == "PADRSTICK" then
        self:OpenDetails()
    elseif button == "PAD2" and self.purchase and (self.purchase.phase == "asking" or self.purchase.phase == "quote") then
        self:DropPurchase("Nothing was bought.")
        self:DrawBuyBar()
    else
        return false
    end
    return true
end

local function Tip(key, text) return "|cffffd100" .. key .. "|r " .. text end

function mod:PadHints()
    local buying, phase = self.buying, self.purchase and self.purchase.phase
    if not buying then return Tip("A", "Choose") .. "     " .. Tip("Y", "Search") end
    if phase == "asking" then return Tip("X", "Confirm") .. "     " .. Tip("B", "Cancel") end
    return table.concat({ Tip("X", "Buy"), Tip("L1/R1", buying.commodity and "Amount (hold: faster)" or "Other auction"),
        Tip("Y", "Search"), Tip("R3", "Details") }, "     ")
end

-- The bar hears the buttons itself, so they do nothing special while it is hidden.
function mod:AttachPad(bar)
    if not bar.EnableGamePadButton then return end
    local function Start()
        -- These buttons replace going there with the cursor.
        if SmartNavigation_MarkFrameIgnored then SmartNavigation_MarkFrameIgnored(bar) end
        bar:SetPropagateKeyboardInput(true)
        bar:EnableGamePadButton(true)
    end
    -- In combat the bar could only hold every press back.
    if InCombatLockdown() then bar:RegisterEvent("PLAYER_REGEN_ENABLED") else Start() end
    bar:SetScript("OnGamePadButtonDown", function(_, button)
        -- Whether a press also reaches the game can be changed only outside combat.
        if InCombatLockdown() then return end
        bar:SetPropagateKeyboardInput(not self:PressPad(button))
    end)
    bar:SetScript("OnGamePadButtonUp", function(_, button)
        if button == self.padHeld then self.padHeld = nil end
        if not InCombatLockdown() then bar:SetPropagateKeyboardInput(true) end
    end)
    bar:SetScript("OnUpdate", function()
        if not self.padHeld or GetTime() < self.padRepeatAt then return end
        self.padRepeatAt = GetTime() + REPEAT_EVERY
        if STEPS[self.padHeld] then return self:StepWithPad(STEPS[self.padHeld], true) end
        -- Only along the results: holding left or right must not go on through the window.
        if DIRECTIONS[self.padHeld].y == 0 or not self:GetResultIndex(SmartNavigation:GetCurrentButton())
            or not self:MoveWithPad(self.padHeld) then self.padHeld = nil end
    end)
    bar:SetScript("OnHide", function() self.padHeld = nil end)
    bar:RegisterEvent("PLAYER_REGEN_DISABLED")
    bar:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            bar:UnregisterEvent(event)
            return Start()
        end
        -- Combat lockdown starts after this event.
        self.padHeld = nil
        if not InCombatLockdown() then bar:SetPropagateKeyboardInput(true) end
    end)
end
