-- Level shapes and progression.
--
-- Every shape has exactly 16 lanes: closed shapes as 16 vertices with lane i
-- spanning vertices i and (i % 16)+1, open shapes as 17 vertices with no wrap.
-- The uniform lane count is the single most valuable simplification in the
-- game -- every formula and enemy budget is shape-independent.
--
-- Shapes are authored as corner polylines in a unit box (y positive = down)
-- and resampled into evenly spaced vertices along the path, so a triangle and
-- a staircase cost the same one line of authoring as a circle.

Levels = {}

--- Resample a corner polyline into n evenly spaced vertices along its length.
--- @param corners table array of {x, y} corners
--- @param closed boolean whether the path wraps
--- @return table 16 verts (closed) or 17 (open)
local function path_verts(corners, closed)
    local pts = {}
    for i = 1, #corners do pts[i] = corners[i] end
    if closed then pts[#pts + 1] = corners[1] end

    local total = 0
    local seg = {}
    for i = 1, #pts - 1 do
        local dx = pts[i + 1][1] - pts[i][1]
        local dy = pts[i + 1][2] - pts[i][2]
        seg[i] = math.sqrt(dx * dx + dy * dy)
        total += seg[i]
    end

    local n = closed and N_LANES or (N_LANES + 1)
    local step = total / (closed and n or (n - 1))
    local out = {}
    local i, along = 1, 0
    for k = 0, n - 1 do
        local target = k * step
        while i < #seg and along + seg[i] < target - 1e-9 do
            along += seg[i]
            i += 1
        end
        local t = seg[i] > 0 and (target - along) / seg[i] or 0
        out[#out + 1] = {
            pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t,
            pts[i][2] + (pts[i + 1][2] - pts[i][2]) * t,
        }
    end
    return out
end

--- Radial generator: radius as a function of vertex angle.
local function radial_verts(radius_fn)
    local v = {}
    for k = 0, 15 do
        local a = k * (2 * math.pi / 16) - math.pi / 2
        local r = radius_fn(a, k)
        v[#v + 1] = { math.cos(a) * r, math.sin(a) * r }
    end
    return v
end

-- The sixteen tube shapes, in play order: gentle convex forms first, open
-- shapes appearing from slot 5, the meanest concave forms late in the cycle.
SHAPES = {
    { name = "circle", closed = true, vp = { x = 0, y = 0.08 },
      verts = radial_verts(function() return 1.0 end) },
    { name = "square", closed = true, vp = { x = 0, y = 0 },
      verts = path_verts({ { -1, -0.75 }, { 1, -0.75 }, { 1, 0.75 }, { -1, 0.75 } }, true) },
    { name = "diamond", closed = true, vp = { x = 0, y = 0.05 },
      verts = path_verts({ { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }, true) },
    { name = "hex", closed = true, vp = { x = 0, y = 0 },
      verts = path_verts({ { -0.5, -0.85 }, { 0.5, -0.85 }, { 1, 0 },
                           { 0.5, 0.85 }, { -0.5, 0.85 }, { -1, 0 } }, true) },
    { name = "vee", closed = false, vp = { x = 0, y = -0.15 },
      verts = path_verts({ { -1, -0.58 }, { 0, 0.72 }, { 1, -0.58 } }, false) },
    { name = "triangle", closed = true, vp = { x = 0, y = 0.12 },
      verts = path_verts({ { 0, -1 }, { 0.95, 0.75 }, { -0.95, 0.75 } }, true) },
    { name = "line", closed = false, vp = { x = 0, y = 0.55 },
      verts = path_verts({ { -1, -0.35 }, { 1, -0.35 } }, false) },
    { name = "star", closed = true, vp = { x = 0, y = 0.05 },
      verts = radial_verts(function(_, k) return (k % 2 == 0) and 1.0 or 0.60 end) },
    { name = "u", closed = false, vp = { x = 0, y = -0.3 },
      verts = path_verts({ { -1, -0.7 }, { -0.9, 0.55 }, { 0.9, 0.55 }, { 1, -0.7 } }, false) },
    { name = "penta", closed = true, vp = { x = 0, y = 0.05 },
      verts = path_verts({ { 0, -1 }, { 0.95, -0.2 }, { 0.6, 0.85 },
                           { -0.6, 0.85 }, { -0.95, -0.2 } }, true) },
    { name = "steps", closed = false, vp = { x = -0.2, y = -0.25 },
      verts = path_verts({ { -1, -0.6 }, { -0.45, -0.6 }, { -0.45, 0.05 },
                           { 0.2, 0.05 }, { 0.2, 0.65 }, { 1, 0.65 } }, false) },
    { name = "peanut", closed = true, vp = { x = 0, y = 0 },
      verts = radial_verts(function(a) return 1.0 - 0.42 * math.sin(a) * math.sin(a) end) },
    { name = "w", closed = false, vp = { x = 0, y = -0.35 },
      verts = path_verts({ { -1, -0.5 }, { -0.5, 0.55 }, { 0, -0.15 },
                           { 0.5, 0.55 }, { 1, -0.5 } }, false) },
    { name = "clover", closed = true, vp = { x = 0, y = 0 },
      verts = radial_verts(function(_, k) return (k % 4 == 2) and 0.52 or 1.0 end) },
    { name = "spiral", closed = false, vp = { x = 0.25, y = 0.1 },
      verts = path_verts({ { -1, -0.75 }, { 0.9, -0.75 }, { 0.9, 0.45 },
                           { -0.3, 0.45 }, { -0.3, -0.1 } }, false) },
    { name = "gear", closed = true, vp = { x = 0, y = 0.05 },
      verts = radial_verts(function(_, k) return (k % 2 == 0) and 1.0 or 0.80 end) },
}

--- Full description of a level. Called once per level transition, never per
--- frame. Slot picks the shape; loop escalates; formulas are monotone in
--- level and clamped, sibling-style.
--- Authentic unlock gates: flippers L1, tankers L3, spikers L4, fuseballs
--- L11, pulsars L17.
--- @param level number 1-based
--- @return table
function Levels.spec(level)
    local slot = 1 + (level - 1) % #SHAPES
    local loop = (level - 1) // #SHAPES

    return {
        level = level,
        slot = slot,
        loop = loop,
        shape = SHAPES[slot],
        multiplier = math.min(1 + loop, 8),

        climb_speed = 0.0028 + 0.00035 * math.min(level, 24),
        flip_speed = 0.045 + 0.004 * math.min(level, 20),
        rim_pause = math.max(38 - level, 12),
        shot_freq = 0.002 + 0.0004 * math.min(level, 20),
        spawn_interval = math.max(90 - level * 3, 35),
        spike_tip_min = 1 - (0.55 + 0.02 * math.min(level, 15)),
        -- Mid-tube lane-change harassment arrives once the player has learned
        -- to read the rim game.
        flips_in_tube = level >= 9,

        n_flippers = 6 + math.min(level, 10),
        n_tankers = level >= 3 and (2 + level // 4) or 0,
        n_spikers = level >= 4 and math.min(2 + level // 5, 5) or 0,
        n_fuseballs = level >= 11 and math.min(1 + (level - 11) // 4, 3) or 0,
        n_pulsars = level >= 17 and math.min(1 + (level - 17) // 4, 4) or 0,
    }
end
