local conditions = ...
local calls = {}
local helpers = {
    KnowsTrackedSpell = function() return true end,
    InCombat = function() return false end,
    InParty = function() return true end,
    ActiveSpec = function(slot) return slot == 2 end,
    HasBuff = function(query) calls.buff = query; return query == 1459 or query == "King's Blessing" end,
    WeaponEquipped = function(name) calls.weapon = name; return name == "Quel'Serrar" end,
}
local function Matches(text, expected)
    local matches, err = conditions.Evaluate(text, helpers)
    assert(not err, err)
    assert(matches == expected, "Wrong result: " .. text)
end
Matches("KnowsTrackedSpell() and not InCombat() and InParty() and ActiveSpec(2)", true)
Matches("InCombat() and InParty()", false)
Matches("InCombat() or InParty() and ActiveSpec(2)", true)
Matches("(InCombat() or InParty()) and ActiveSpec(1)", false)
Matches("return true and not false", true)
Matches('HasBuff("King\\\'s Blessing") and WeaponEquipped("Quel\'Serrar")', true)
assert(calls.buff == "King's Blessing" and calls.weapon == "Quel'Serrar")
Matches("HasBuff(1459)", true)
helpers.InParty = function() error("should short circuit") end
Matches("true or InParty()", true)
Matches("false and InParty()", false)
local matched, runtimeError = conditions.Evaluate("InParty()", helpers)
assert(not matched and runtimeError:find("should short circuit", 1, true))

for _, text in ipairs({
    "", " ", "ActiveSpec()", "ActiveSpec(3)", 'ActiveSpec("1")', "ActiveSpec(1, 2)",
    "HasBuff()", "HasBuff(0)", 'HasBuff("")', "WeaponEquipped(1)", 'WeaponEquipped("")',
    "InCombat(1)", "true false", "InParty() and", '"true"', "Unknown()",
    "os.execute('x')", "_G", "loadstring('x')", "(function() while true do end end)()",
    "while true do end", "InCombat(); InParty()", "HasBuff(_G)", 'HasBuff("unclosed)',
    'HasBuff("\\z")', string.rep("(", 34) .. "true" .. string.rep(")", 34),
    string.rep("not ", 260) .. "true", string.rep(" ", 4097),
}) do
    local valid, err = conditions.Validate(text)
    assert(not valid and err, "Unsafe or invalid expression accepted: " .. text)
end
assert(conditions.Validate("false or true"), "An invalid expression poisoned the cache")
