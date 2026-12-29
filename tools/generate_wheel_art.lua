-- Run from the addon root: lua tools/generate_wheel_art.lua
-- Generate original wheel textures for each number of slots, without external dependencies.
local size, extent, samples = 512, 440, 2
local pi = math.pi
local half -- half the angle of one wedge

local function clamp(value)
    return math.max(0, math.min(255, math.floor(value + 0.5)))
end

local function background(x, y)
    local r = math.sqrt(x * x + y * y)
    local angle = math.atan(x, -y)
    local sector = (angle + half) % (2 * half) - half
    local seam = math.abs(math.abs(sector) - half) * r
    local light = 0.5 + 0.5 * math.max(-1, math.min(1, (-x - y) / 260))

    if r > 210 then return 0, 0, 0, 0 end
    if r > 205 then return 16, 11, 7, 210 end
    if r > 202 then return 119 + 30 * light, 83 + 22 * light, 40 + 12 * light, 255 end
    if r > 198 then return 63 + 24 * light, 42 + 17 * light, 22 + 9 * light, 255 end
    if r > 195 then return 151 + 26 * light, 105 + 20 * light, 48 + 12 * light, 255 end
    if r > 92 then
        local shade = 1 - 0.17 * (r - 92) / 103
        local grain = 2.2 * math.sin(x * 0.16 + math.sin(y * 0.09))
        local rr, gg, bb = (51 + 12 * light) * shade + grain,
            (36 + 8 * light) * shade + grain, (23 + 5 * light) * shade + grain
        if seam < 1.2 then return 16, 11, 7, 248 end
        if seam < 2.4 then return 100 + 12 * light, 67 + 10 * light, 31 + 5 * light, 248 end
        return rr, gg, bb, 232
    end
    if r > 88 then return 127 + 25 * light, 88 + 18 * light, 39 + 9 * light, 255 end
    if r > 84 then return 36, 25, 15, 255 end
    if r > 81 then return 115 + 20 * light, 78 + 15 * light, 35 + 7 * light, 255 end
    return 19 + 5 * light, 15 + 4 * light, 11 + 2 * light, 238
end

local function highlight(x, y)
    local r = math.sqrt(x * x + y * y)
    local angle = math.abs(math.atan(x, -y))
    if r < 93 or r > 194 or angle > half - 0.008 then return 0, 0, 0, 0 end
    local edge = math.min(r - 93, 194 - r, (half - 0.008 - angle) * r)
    local alpha = edge < 2.5 and 165 or 65 + 35 * (r - 93) / 101
    return 255, 255, 255, alpha
end

local function writeTexture(path, pixel)
    local file = assert(io.open(path, "wb"))
    file:write(string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        size % 256, math.floor(size / 256), size % 256, math.floor(size / 256), 32, 40))
    for py = 0, size - 1 do
        local row = {}
        for px = 0, size - 1 do
            local red, green, blue, alpha = 0, 0, 0, 0
            for sy = 0, samples - 1 do
                for sx = 0, samples - 1 do
                    local x = ((px + (sx + 0.5) / samples) / size - 0.5) * extent
                    local y = ((py + (sy + 0.5) / samples) / size - 0.5) * extent
                    local r, g, b, a = pixel(x, y)
                    red, green, blue, alpha = red + r * a, green + g * a, blue + b * a, alpha + a
                end
            end
            if alpha > 0 then
                red, green, blue = red / alpha, green / alpha, blue / alpha
            end
            row[#row + 1] = string.char(clamp(blue), clamp(green), clamp(red), clamp(alpha / (samples * samples)))
        end
        file:write(table.concat(row))
    end
    file:close()
end

for _, count in ipairs({ 4, 6, 8, 10, 12 }) do
    half = pi / count
    local suffix = count == 12 and "" or count
    writeTexture("Textures/WheelBackground" .. suffix .. ".tga", background)
    writeTexture("Textures/WheelHighlight" .. suffix .. ".tga", highlight)
end
