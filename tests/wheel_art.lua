local size, extent = 512, 440

local function LoadTexture(path)
    local file = assert(io.open(path, "rb"))
    local data = file:read("*a")
    file:close()
    assert(#data == 18 + size * size * 4, path .. " has the wrong size")
    assert(data:byte(3) == 2 and data:byte(13) == 0 and data:byte(14) == 2
        and data:byte(15) == 0 and data:byte(16) == 2 and data:byte(17) == 32
        and data:byte(18) == 40, path .. " is not a 512x512 top-origin RGBA TGA")
    return function(radius, angle)
        local x = math.floor((0.5 + radius * math.sin(angle) / extent) * size)
        local y = math.floor((0.5 - radius * math.cos(angle) / extent) * size)
        local index = 19 + (y * size + x) * 4
        local blue, green, red, alpha = data:byte(index, index + 3)
        return red, green, blue, alpha
    end
end

for _, slots in ipairs({ 4, 6, 8, 10, 12 }) do
    local suffix, half = slots == 12 and "" or slots, math.pi / slots
    local background = LoadTexture("Textures/WheelBackground" .. suffix .. ".tga")
    local highlight = LoadTexture("Textures/WheelHighlight" .. suffix .. ".tga")
    for slot = 1, slots do
        local angle = (slot - 1) * 2 * half
        local red, _, _, alpha = background(150, angle)
        local seamRed = background(150, angle + half)
        assert(alpha > 200 and red > seamRed + 10, slots .. "-slot wheel sector " .. slot .. " lacks a dark separator")
        local _, _, _, highlightAlpha = highlight(150, angle)
        if slot == 1 then
            assert(highlightAlpha > 40, "Highlight does not cover the top wedge")
        else
            assert(highlightAlpha == 0, "Highlight overlaps wedge " .. slot)
        end
    end
    local _, _, _, hubAlpha = highlight(60, 0)
    local _, _, _, outerAlpha = highlight(210, 0)
    assert(hubAlpha == 0 and outerAlpha == 0, "Highlight covers the wheel hub or outer border")
end
