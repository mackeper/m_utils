local test = ...
local saved = {}
local globals = { "UnitClass", "GetMacroInfo", "GetNumMacros", "CreateMacro", "EditMacro",
    "PickupMacro", "InCombatLockdown" }
for _, name in ipairs(globals) do
    saved[name] = _G[name]
end

local className, classToken
local character, writes, picked = {}, 0, nil
UnitClass = function(unit)
    assert(unit == "player")
    return className, classToken
end
GetMacroInfo = function(index)
    local macro = character[index - (MAX_ACCOUNT_MACROS or 120)]
    if macro then return macro.name, macro.icon, macro.body end
end
GetNumMacros = function() return 0, #character end
CreateMacro = function(name, icon, body, perCharacter)
    assert(perCharacter == true)
    character[#character + 1] = { name = name, icon = icon, body = body }
    writes = writes + 1
    return (MAX_ACCOUNT_MACROS or 120) + #character
end
EditMacro = function() error("Class presets must not edit existing macros") end
PickupMacro = function(index) picked = index end
InCombatLockdown = function() return false end

local cases = {
    { "Chasseur", "HUNTER", {
        { "Pet Care", "#showtooltip\n/cast [@pet,dead] Revive Pet; [nopet] Call Pet; Mend Pet" },
        { "Raptor Strike", "#showtooltip Raptor Strike\n/startattack\n/cast Mongoose Bite\n/cast Raptor Strike" },
        { "Arcane Shot", "#showtooltip\n/petattack [@pettarget,noexists]\n/startattack\n/cast Arcane Shot" },
        { "Aimed Shot", "#showtooltip\n/startattack\n/cast Aimed Shot" },
    } },
    { "Paladin", "PALADIN", {
        { "Protection", "#showtooltip\n/stopcasting\n/cast [@mouseover,help,nodead][help,nodead] Blessing of Protection; Divine Protection" },
        { "Buff self", "#showtooltip\n/castsequence [@player] reset=target/combat Blessing of Might, !Devotion Aura, Righteous Fury, nop" },
        { "Judgement", "#showtooltip Judgement\n/stopcasting\n/cast [@mouseover,harm,nodead][harm,nodead] Judgement" },
        { "Lay on Hands", "#showtooltip\n/stopcasting\n/cast [@mouseover,help,nodead][] Lay on Hands" },
        { "Seal", "#showtooltip\n/cast [mod:shift] Seal of the Crusader; [mod:ctrl] Seal of Fury; Seal of Righteousness" },
    } },
}

for _, class in ipairs(cases) do
    className, classToken = class[1], class[2]
    character, writes, picked = {}, 0, nil
    test.reload(nil)
    local category = m_utilsMacroPresetCategory8
    assert(category.parent == m_utilsMacroPresetCategories and category:GetText() == className .. "  v")
    assert(writes == 0 and picked == nil, "Loading created a class macro")
    local list = m_utilsMacroPresetList8
    assert(list.height == #class[3] * 24 + 8)
    for position, preset in ipairs(class[3]) do
        local entry = _G["m_utilsMacroPreset8_" .. position]
        assert(entry.parent == list and entry:GetText() == preset[1])
        category.scripts.OnClick()
        entry.scripts.OnClick()
        assert(m_utilsMacroName:GetText() == preset[1] and m_utilsMacroBody:GetText() == preset[2])
        assert(writes == position - 1, "Preview created a class macro")
        m_utilsMacroAddCharacter.scripts.OnClick()
        assert(writes == position and character[position].name == preset[1]
            and character[position].body == preset[2] and character[position].icon == 134400)
        assert(picked == (MAX_ACCOUNT_MACROS or 120) + position)
    end
end

className, classToken = "Warrior", "WARRIOR"
test.reload(nil)
assert(m_utilsMacroPresetCategory8.parent ~= m_utilsMacroPresetCategories,
    "An unsupported class received another class's presets")
for _, name in ipairs(globals) do _G[name] = saved[name] end
