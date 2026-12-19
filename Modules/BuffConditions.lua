local addon = _G.m_utils
if not addon then return end

-- A bounded Lua-expression subset: no loadstring, globals, loops, or user functions.
local conditions = {}
addon.BuffConditions = conditions

local signatures = {
    KnowsTrackedSpell = false, InCombat = false, InParty = false,
    HasBuff = "spell", WeaponEquipped = "string", ActiveSpec = "spec", ActionBarPage = "page",
    IfPetActive = false, IfWarlockImpActive = false, IfWarlockVoidWalkerActive = false,
    IfWarlockSuccubusActive = false, IfWarlockFelhunterActive = false,
}
local cache, cacheSize = {}, 0

local function Parse(text)
    if type(text) ~= "string" or #text > 4096 then error("Expression must be at most 4096 characters.", 0) end
    local tokens, pos = {}, 1
    while pos <= #text do
        local char = text:sub(pos, pos)
        if char:match("%s") then
            pos = pos + 1
        else
            local value, kind
            if char == '"' or char == "'" then
                local quote, parts, closed = char, {}, false
                pos = pos + 1
                while pos <= #text do
                    char = text:sub(pos, pos)
                    pos = pos + 1
                    if char == quote then closed = true; break end
                    if char == "\\" then
                        char = text:sub(pos, pos)
                        pos = pos + 1
                        local escapes = { n = "\n", r = "\r", t = "\t", ["\\"] = "\\", ['"'] = '"', ["'"] = "'" }
                        char = escapes[char]
                        if not char then error("Unsupported string escape.", 0) end
                    end
                    parts[#parts + 1] = char
                end
                if not closed then error("Unclosed string.", 0) end
                kind, value = "string", table.concat(parts)
            elseif char:match("%d") then
                value = text:match("^%d+", pos)
                pos, kind = pos + #value, "number"
                value = tonumber(value)
            elseif char:match("[%a_]") then
                value = text:match("^[%a_][%w_]*", pos)
                pos, kind = pos + #value, "word"
            elseif char == "(" or char == ")" then
                kind, value, pos = char, char, pos + 1
            else
                error("Unsupported character: " .. char, 0)
            end
            tokens[#tokens + 1] = { kind = kind, value = value }
            if #tokens > 256 then error("Expression is too complex (maximum 256 tokens).", 0) end
        end
    end
    local cursor, depth = 1, 0
    local function Take(value)
        local token = tokens[cursor]
        if token and token.kind ~= "string" and token.kind ~= "number" and token.value == value then
            cursor = cursor + 1
            return true
        end
        return false
    end
    local Expression, Unary
    Unary = function()
        depth = depth + 1
        if depth > 32 then error("Expression is nested too deeply.", 0) end
        local node
        if Take("not") then
            node = { op = "not", left = Unary() }
        elseif Take("(") then
            node = Expression()
            if not Take(")") then error("Expected ')'.", 0) end
        elseif Take("true") then
            node = { op = "literal", value = true }
        elseif Take("false") then
            node = { op = "literal", value = false }
        else
            local token = tokens[cursor]
            if not token or token.kind ~= "word" or signatures[token.value] == nil then
                error("Expected a condition helper, true, false, or parentheses.", 0)
            end
            cursor = cursor + 1
            node = { op = "call", name = token.value }
            if not Take("(") then error("Expected '(' after " .. node.name .. ".", 0) end
            local signature = signatures[node.name]
            if signature then
                local arg = tokens[cursor]
                if not arg or (arg.kind ~= "number" and arg.kind ~= "string") then
                    error("Expected a quoted name or numeric argument.", 0)
                end
                if signature == "string" and (arg.kind ~= "string" or arg.value == "") then
                    error("WeaponEquipped needs a non-empty quoted name.", 0)
                elseif signature == "spec" and (arg.kind ~= "number" or (arg.value ~= 1 and arg.value ~= 2)) then
                    error("ActiveSpec needs slot 1 or 2.", 0)
                elseif signature == "page" and (arg.kind ~= "number" or arg.value < 1) then
                    error("ActionBarPage needs a positive page number.", 0)
                elseif signature == "spell" and (arg.value == "" or (arg.kind == "number" and arg.value < 1)) then
                    error("HasBuff needs a spell name or positive spell ID.", 0)
                end
                node.arg = arg.value
                cursor = cursor + 1
            end
            if not Take(")") then error("Expected ')' after helper arguments.", 0) end
        end
        depth = depth - 1
        return node
    end
    local function And()
        local node = Unary()
        while Take("and") do node = { op = "and", left = node, right = Unary() } end
        return node
    end
    Expression = function()
        local node = And()
        while Take("or") do node = { op = "or", left = node, right = And() } end
        return node
    end
    Take("return")
    local tree = Expression()
    if tokens[cursor] then error("Unexpected token; use and, or, or not to combine conditions.", 0) end
    return tree
end

local function Compile(text)
    if type(text) == "string" and cache[text] then return cache[text] end
    local ok, tree = pcall(Parse, text)
    if not ok then return nil, tree end
    if cacheSize >= 64 then cache, cacheSize = {}, 0 end
    cache[text], cacheSize = tree, cacheSize + 1
    return tree
end

function conditions.Validate(text)
    local tree, err = Compile(text)
    return tree ~= nil, err
end

local function Evaluate(node, helpers)
    if node.op == "literal" then return node.value end
    if node.op == "not" then return not Evaluate(node.left, helpers) end
    if node.op == "and" then return Evaluate(node.left, helpers) and Evaluate(node.right, helpers) end
    if node.op == "or" then return Evaluate(node.left, helpers) or Evaluate(node.right, helpers) end
    return not not helpers[node.name](node.arg)
end

function conditions.Evaluate(text, helpers)
    local tree, err = Compile(text)
    if not tree then return false, err end
    local ok, result = pcall(Evaluate, tree, helpers)
    if not ok then return false, tostring(result) end
    return result
end
