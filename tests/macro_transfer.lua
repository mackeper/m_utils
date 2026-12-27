local test = ...
local globals = { "MAX_ACCOUNT_MACROS", "MAX_CHARACTER_MACROS", "GetMacroInfo", "GetNumMacros",
    "CreateMacro", "EditMacro", "InCombatLockdown" }
local saved = {}
for _, name in ipairs(globals) do saved[name] = _G[name] end

MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = 3, 2
local account, character = {}, {}
local combat, writes = false, 0
local function Slot(index)
    if index <= MAX_ACCOUNT_MACROS then return account, index end
    return character, index - MAX_ACCOUNT_MACROS
end
GetMacroInfo = function(index)
    local list, slot = Slot(index)
    local macro = list[slot]
    if macro then return macro.name, macro.icon, macro.body end
end
GetNumMacros = function() return #account, #character end
InCombatLockdown = function() return combat end
CreateMacro = function(name, icon, body, perCharacter)
    assert(not combat and (perCharacter == nil or perCharacter == true))
    local list = perCharacter and character or account
    assert(#list < (perCharacter and MAX_CHARACTER_MACROS or MAX_ACCOUNT_MACROS))
    list[#list + 1] = { name = name, icon = icon, body = body }
    writes = writes + 1
    return #list + (perCharacter and MAX_ACCOUNT_MACROS or 0)
end
EditMacro = function() error("Transfer should not edit existing custom macros.") end

local mod, addon = test.reload(nil)
addon:ToggleConfigUI()
local function Click(button) button.scripts.OnClick(button) end
local function Row(index) return _G["m_utilsMacroTransferRow" .. index] end
local function StatusContains(text)
    local actual = m_utilsMacroTransferStatus:GetText()
    assert(actual:find(text, 1, true), actual)
end
local shared = { name = "Café:|%", icon = 135100, body = "#showtooltip\n/say 100%: | \t\n" }
local personal = { name = shared.name, icon = 135101, body = "/sit\n/stand" }
account = { shared, { name = "Unchecked", icon = 134400, body = "/wave" } }
character = { personal }

Click(m_utilsMacroTransferTab)
assert(m_utilsMacroTransfer:IsVisible())
assert(not Row(1):GetChecked() and not Row(2):GetChecked() and not Row(3):GetChecked())
Click(m_utilsMacroTransferPrepare)
StatusContains("Check at least one")
Row(1):SetChecked(true)
Row(3):SetChecked(true)
Click(m_utilsMacroTransferPrepare)
local payload = m_utilsMacroTransferText:GetText()
assert(payload:find("m_utils macros v1", 1, true) and not payload:find("Unchecked", 1, true))

local function Paste(input)
    m_utilsMacroTransferText:SetText(input)
    m_utilsMacroTransferText.scripts.OnTextChanged(m_utilsMacroTransferText)
end
local function Preview(input)
    Paste(input)
    Click(m_utilsMacroTransferPrepare)
end

account, character = {}, {}
Click(m_utilsMacroTransferImport)
Preview(payload:gsub("\n", "\r\n") .. "\r\n")
assert(m_utilsMacroTransferApply:IsEnabled() and not Row(1):GetChecked() and not Row(2):GetChecked())
assert(Row(1).label:GetText():find("Account:", 1, true) and Row(2).label:GetText():find("Character:", 1, true))
Click(m_utilsMacroTransferApply)
assert(writes == 0)
Row(2):SetChecked(true)
combat = true
Click(m_utilsMacroTransferApply)
StatusContains("Cannot import macros in combat")
assert(writes == 0)
combat = false
Click(m_utilsMacroTransferApply)
assert(writes == 1 and #account == 0 and not Row(2):GetChecked())
assert(character[1].name == personal.name and character[1].icon == personal.icon
    and character[1].body == personal.body)

Row(1):SetChecked(true)
Paste(payload)
assert(not m_utilsMacroTransferApply:IsEnabled() and not Row(1):IsShown())
Click(m_utilsMacroTransferApply)
assert(writes == 1, "Imported a stale preview")
Preview(payload)
Row(1):SetChecked(true)
Row(2):SetChecked(true)
Click(m_utilsMacroTransferApply)
StatusContains("Imported 1. Skipped 1.")
assert(writes == 2 and #account == 1 and #character == 1)
assert(account[1].name == shared.name and account[1].icon == shared.icon and account[1].body == shared.body)

Preview("m_utils macros v1\naccount:135102:Café%3A%7C%25:/wave")
Row(1):SetChecked(true)
Click(m_utilsMacroTransferApply)
StatusContains("Imported 0. Skipped 1.")
assert(writes == 2 and account[1].body == shared.body and account[1].icon == shared.icon)

account[2], account[3] = { name = "Second" }, { name = "Third" }
Preview("m_utils macros v1\naccount:134400:No room:/sit\ncharacter:134400:Empty body:")
Row(1):SetChecked(true)
Row(2):SetChecked(true)
Click(m_utilsMacroTransferApply)
StatusContains("Imported 1. Skipped 1.")
assert(writes == 3 and character[2].body == "")

Preview(payload .. "\ncharacter:134400:Bad:%oops")
StatusContains("Invalid macro entry 3")
assert(not m_utilsMacroTransferApply:IsEnabled() and not Row(1):IsShown() and writes == 3)
Preview("not a macro export")
assert(not m_utilsMacroTransferApply:IsEnabled() and writes == 3)

character = { personal }
mod.FindBestConsumables = function() return { BestFood = { id = 42 } } end
EditMacro = function(index, name, icon, body)
    assert(index == MAX_ACCOUNT_MACROS + 2 and not name and not icon)
    character[2].body = body
    return index
end
Preview("m_utils macros v1\ncharacter:134400:BestFood:#showtooltip%0A# m_utils%3ABestFood%0A/use item%3A999")
Row(1):SetChecked(true)
Click(m_utilsMacroTransferApply)
assert(writes == 4 and character[2].body == "#showtooltip\n# m_utils:BestFood\n/use item:42")

for _, name in ipairs(globals) do _G[name] = saved[name] end
