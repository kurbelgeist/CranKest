-- Vector-stroke lettering -- the way vector-era arcade text was drawn, mixed
-- case by design. Each glyph is a list of strokes in a unit cell (x 0..w,
-- y 0 top .. 1 baseline); Logo.draw scales and walks them, optionally
-- revealing partway for the trace-on animation. All strokes original.

local pd <const> = playdate
local gfx <const> = pd.graphics

Logo = {}

local GLYPHS = {
    C = { w = 0.85, strokes = {
        { { 0.78, 0.14 }, { 0.55, 0.00 }, { 0.22, 0.04 }, { 0.05, 0.28 },
          { 0.05, 0.72 }, { 0.22, 0.96 }, { 0.55, 1.00 }, { 0.78, 0.86 } },
    } },
    G = { w = 0.85, strokes = {
        { { 0.78, 0.14 }, { 0.55, 0.00 }, { 0.22, 0.04 }, { 0.05, 0.28 },
          { 0.05, 0.72 }, { 0.22, 0.96 }, { 0.55, 1.00 }, { 0.78, 0.90 },
          { 0.78, 0.56 }, { 0.48, 0.56 } },
    } },
    K = { w = 0.72, strokes = {
        { { 0.10, 0.00 }, { 0.10, 1.00 } },
        { { 0.66, 0.00 }, { 0.10, 0.55 } },
        { { 0.32, 0.43 }, { 0.70, 1.00 } },
    } },
    O = { w = 0.85, strokes = {
        { { 0.42, 0.00 }, { 0.16, 0.06 }, { 0.04, 0.30 }, { 0.04, 0.70 },
          { 0.16, 0.94 }, { 0.42, 1.00 }, { 0.68, 0.94 }, { 0.80, 0.70 },
          { 0.80, 0.30 }, { 0.68, 0.06 }, { 0.42, 0.00 } },
    } },
    a = { w = 0.62, strokes = {
        { { 0.55, 0.35 }, { 0.55, 1.00 } },
        { { 0.55, 0.50 }, { 0.35, 0.35 }, { 0.14, 0.42 }, { 0.06, 0.62 },
          { 0.14, 0.90 }, { 0.35, 1.00 }, { 0.55, 0.88 } },
    } },
    e = { w = 0.60, strokes = {
        { { 0.06, 0.68 }, { 0.54, 0.68 }, { 0.54, 0.50 }, { 0.40, 0.35 },
          { 0.18, 0.35 }, { 0.06, 0.50 }, { 0.06, 0.85 }, { 0.18, 1.00 },
          { 0.52, 1.00 } },
    } },
    m = { w = 0.80, strokes = {
        { { 0.08, 1.00 }, { 0.08, 0.35 } },
        { { 0.08, 0.52 }, { 0.22, 0.35 }, { 0.36, 0.42 }, { 0.40, 0.60 },
          { 0.40, 1.00 } },
        { { 0.40, 0.52 }, { 0.54, 0.35 }, { 0.68, 0.42 }, { 0.72, 0.60 },
          { 0.72, 1.00 } },
    } },
    n = { w = 0.60, strokes = {
        { { 0.08, 1.00 }, { 0.08, 0.35 } },
        { { 0.08, 0.52 }, { 0.28, 0.35 }, { 0.46, 0.40 }, { 0.52, 0.60 },
          { 0.52, 1.00 } },
    } },
    r = { w = 0.52, strokes = {
        { { 0.10, 0.35 }, { 0.10, 1.00 } },
        { { 0.10, 0.58 }, { 0.26, 0.38 }, { 0.48, 0.35 } },
    } },
    s = { w = 0.56, strokes = {
        { { 0.50, 0.42 }, { 0.32, 0.35 }, { 0.12, 0.40 }, { 0.08, 0.54 },
          { 0.18, 0.64 }, { 0.40, 0.70 }, { 0.50, 0.82 }, { 0.45, 0.95 },
          { 0.22, 1.00 }, { 0.05, 0.93 } },
    } },
    t = { w = 0.50, strokes = {
        { { 0.26, 0.10 }, { 0.26, 0.85 }, { 0.35, 1.00 }, { 0.48, 1.00 } },
        { { 0.06, 0.35 }, { 0.46, 0.35 } },
    } },
    v = { w = 0.58, strokes = {
        { { 0.05, 0.35 }, { 0.29, 1.00 }, { 0.53, 0.35 } },
    } },
    [" "] = { w = 0.40, strokes = {} },
}

local KERN = 0.10

-- Per-text caches (total stroke length, advance width), so draw allocates
-- nothing per frame.
local cache = {}

local function measure(text)
    local m = cache[text]
    if m then return m end
    local len, width = 0, 0
    for i = 1, #text do
        local g = GLYPHS[text:sub(i, i)]
        if g then
            width += g.w + KERN
            for _, stroke in ipairs(g.strokes) do
                for k = 1, #stroke - 1 do
                    local dx = stroke[k + 1][1] - stroke[k][1]
                    local dy = stroke[k + 1][2] - stroke[k][2]
                    len += math.sqrt(dx * dx + dy * dy)
                end
            end
        end
    end
    m = { len = len, width = width - KERN }
    cache[text] = m
    return m
end

--- Draw a string of authored glyphs centred at cx with its top at y.
--- @param text string using only authored glyphs
--- @param cx number
--- @param y number
--- @param scale number pixels per glyph unit (glyph height = scale)
--- @param progress number|nil 0..1 stroke reveal; nil/1 = complete
function Logo.draw(text, cx, y, scale, progress)
    local m = measure(text)
    local x = cx - m.width * scale / 2
    local budget = (progress or 1) * m.len

    for i = 1, #text do
        local g = GLYPHS[text:sub(i, i)]
        if g then
            for _, stroke in ipairs(g.strokes) do
                for k = 1, #stroke - 1 do
                    local x1 = x + stroke[k][1] * scale
                    local y1 = y + stroke[k][2] * scale
                    local x2 = x + stroke[k + 1][1] * scale
                    local y2 = y + stroke[k + 1][2] * scale
                    local dx = stroke[k + 1][1] - stroke[k][1]
                    local dy = stroke[k + 1][2] - stroke[k][2]
                    local seg = math.sqrt(dx * dx + dy * dy)

                    if budget >= seg then
                        gfx.drawLine(x1, y1, x2, y2)
                        budget -= seg
                    elseif budget > 0 then
                        local t = budget / seg
                        gfx.drawLine(x1, y1, x1 + (x2 - x1) * t, y1 + (y2 - y1) * t)
                        budget = 0
                    end
                end
            end
            x += (g.w + KERN) * scale
        end
    end
end
