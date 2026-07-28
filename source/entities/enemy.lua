-- One kind-driven enemy class. The kinds genuinely differ in behaviour, so
-- each row of ENEMY_KINDS names its update method and this file holds one
-- self-contained state machine per kind; the shared plumbing (lane, depth,
-- cull contract, flash, points) stays common and the collision loop stays
-- monomorphic.
--
-- Enemies never touch the Game's arrays. Splits, shots and spikes are
-- expressed as flags/returns the controller drains -- except spikes, which
-- are per-lane state on the shared Tube world object, written directly.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Enemy").extends()

local FLASH_FRAMES <const> = 3

--- @param kind table a row from ENEMY_KINDS
--- @param lane number 1..16
--- @param spec table current level spec
function Enemy:init(kind, lane, spec)
    Enemy.super.init(self)
    self.kind = kind
    self.lane = lane
    self.depth = 1.0
    self.spec = spec
    self.speed = spec.climb_speed * kind.climb_mul

    self.state = "climb"
    self.flip_t = 0
    self.flip_dir = 0
    self.target_lane = lane
    self.pause = 0
    self.flip_wait = 90 + math.random(0, 120)

    self.flash = 0
    self.dead = false
    self.wants_shot = false

    -- Spiker workings
    self.descending = false
    -- Fuseball workings: position across the lane, 0/1 = edges (invulnerable),
    -- mid-lane = hittable.
    self.edge_t = 0
    self.edge_v = 0.008 + math.random() * 0.006
end

--- Whether the enemy can be hit and can harm.
--- @return boolean
function Enemy:is_active()
    return not self.dead
end

--- Hittable lane set: a flipping enemy is generously hittable in both its
--- source and target lanes.
--- @param lane number
--- @return boolean
function Enemy:occupies(lane)
    if self.lane == lane then return true end
    return self.state == "flip" and self.target_lane == lane
end

--- The fuseball is only vulnerable mid-lane; everything else always is.
--- @return boolean
function Enemy:is_vulnerable()
    if self.kind.name ~= "fuseball" then return true end
    return self.edge_t > 0.2 and self.edge_t < 0.8
end

--- @param view table {tube, claw_lane, pulsing}
--- @return boolean false when the enemy should be culled
function Enemy:update(view)
    if self.flash > 0 then self.flash -= 1 end
    self[self.kind.behavior](self, view)
    return not self.dead and self.depth <= 1.05
end

-- ------------------------------------------------------------------ shared

--- One lane step around the tube; returns the same lane at an open end so the
--- caller can rebound.
local function lane_step(tube, lane, dir)
    if tube.closed then
        return (lane - 1 + dir) % N_LANES + 1
    end
    local target = lane + dir
    if target < 1 or target > N_LANES then return lane end
    return target
end

--- Shortest signed direction around the tube toward the claw.
function Enemy:_dir_toward_claw(view)
    local diff = view.claw_lane - self.lane
    if view.tube.closed then
        diff = (diff + N_LANES / 2) % N_LANES - N_LANES / 2
    end
    if diff == 0 then
        return math.random() < 0.5 and -1 or 1
    end
    return diff > 0 and 1 or -1
end

function Enemy:_start_flip(view, dir)
    local target = lane_step(view.tube, self.lane, dir)
    if target == self.lane then
        dir = -dir
        target = lane_step(view.tube, self.lane, dir)
        if target == self.lane then return end   -- degenerate single-lane tube
    end
    self.state = "flip"
    self.flip_t = 0
    self.flip_dir = dir
    self.target_lane = target
end

function Enemy:_maybe_shoot(view)
    if self.kind.shoots and self.depth > 0.15 and self.depth < 0.95
        and math.random() < self.spec.shot_freq then
        self.wants_shot = true
    end
end

-- ----------------------------------------------------------------- flipper

--- Climb -> (rim) pause -> cartwheel flip, hunting the claw. The rim pause is
--- the player's read-and-react window; later levels also flip mid-tube.
function Enemy:_update_flipper(view)
    if self.state == "climb" then
        self.depth -= self.speed
        self:_maybe_shoot(view)

        if self.spec.flips_in_tube and self.depth < 0.5 then
            self.flip_wait -= 1
            if self.flip_wait <= 0 then
                self.flip_wait = 90 + math.random(0, 120)
                self:_start_flip(view, math.random() < 0.5 and -1 or 1)
                return
            end
        end

        if self.depth <= 0 then
            self.depth = 0
            self.state = "pause"
            self.pause = self.spec.rim_pause
        end

    elseif self.state == "pause" then
        self.pause -= 1
        if self.pause <= 0 then
            self:_start_flip(view, self:_dir_toward_claw(view))
        end

    elseif self.state == "flip" then
        self.flip_t += self.spec.flip_speed
        if self.flip_t >= 1 then
            self.lane = self.target_lane
            self.flip_t = 0
            self.state = (self.depth <= 0) and "pause" or "climb"
            if self.state == "pause" then self.pause = self.spec.rim_pause end
        end
    end
end

-- ------------------------------------------------------------------ tanker

--- Slow climber. Splitting -- on being shot or on reaching the rim -- is the
--- controller's job; the tanker only signals arrival by parking at depth 0.
function Enemy:_update_tanker(view)
    self.depth -= self.speed
    self:_maybe_shoot(view)
    if self.depth <= 0 then
        self.depth = 0
        self.wants_split = true
    end
end

--- Children to replace a split tanker (or one shot mid-climb). Two flippers
--- in adjacent lanes, already mid-flip outward, so the split reads as the
--- shell bursting.
--- @param view table
--- @return table
function Enemy:split_children(view)
    local out = {}
    for _, dir in ipairs({ -1, 1 }) do
        local e = Enemy(ENEMY_KINDS.flipper, self.lane, self.spec)
        e.depth = math.max(self.depth, 0)
        e:_start_flip(view, dir)
        out[#out + 1] = e
    end
    return out
end

-- ------------------------------------------------------------------ spiker

--- Spirals up building the lane's spike, then dives and rebuilds. Writes
--- tube.spike directly: the tube is shared world state, not a Game array.
function Enemy:_update_spiker(view)
    local tube = view.tube
    if self.descending then
        self.depth += self.speed * 1.6
        if self.depth >= 0.98 then self.descending = false end
    else
        self.depth -= self.speed
        local tip = tube.spike[self.lane] or 1.0
        if self.depth < tip then tube.spike[self.lane] = self.depth end
        if self.depth <= self.spec.spike_tip_min then
            self.descending = true
        end
    end
end

-- ---------------------------------------------------------------- fuseball

--- Rides the lane edges, sliding across the lane and hopping lanes at the
--- crossings; only vulnerable in the open middle. Climbs in surges.
function Enemy:_update_fuseball(view)
    self.edge_t += self.edge_v
    if self.edge_t >= 1 then
        self.edge_t = 0
        self.lane = lane_step(view.tube, self.lane,
            math.random() < 0.5 and -1 or 1)
    end
    self.depth -= self.speed * (0.4 + 0.6 * math.abs(math.sin(self.depth * 9)))
    if self.depth <= 0 then self.depth = 0 end
end

-- ------------------------------------------------------------------ pulsar

--- Climbs and pulses on the shared global cadence; the lethal-lane check is
--- the controller's, keyed off view.pulsing and PULSAR_LETHAL_DEPTH.
function Enemy:_update_pulsar(view)
    if not view.pulsing then
        self.depth -= self.speed
        if self.depth <= 0.1 then self.depth = 0.1 end
    end
    self:_maybe_shoot(view)
end

-- ------------------------------------------------------------------- draw

local function rotate(x, y, c, s)
    return x * c - y * s, x * s + y * c
end

--- @param view table
function Enemy:draw(view)
    local tube = view.tube
    local name = self.kind.name

    local lane, frac = self.lane, 0
    if self.state == "flip" then frac = self.flip_t end

    local x, y, tx, ty = tube:lane_point(lane, math.max(0, self.depth), 0.5)
    if frac > 0 then
        -- Cartwheel: swing the drawing position from the source lane centre to
        -- the target's around their shared vertex spoke.
        local sx, sy = tube:lane_point(self.target_lane, math.max(0, self.depth), 0.5)
        x, y = x + (sx - x) * frac, y + (sy - y) * frac
    end

    -- Size from the lane's projected width so depth scaling is exact; the
    -- clamp keeps deep enemies a readable tick instead of sub-pixel noise.
    local lane_w = math.sqrt(tx * tx + ty * ty)
    local s = math.max(lane_w * 0.42, 3)
    local len = lane_w > 0.01 and lane_w or 1
    local ux, uy = tx / len, ty / len
    if frac > 0 then
        -- The cartwheel rotation itself: half a turn across the flip.
        local a = frac * math.pi * self.flip_dir
        ux, uy = rotate(ux, uy, math.cos(a), math.sin(a))
    end
    local nx, ny = -uy, ux

    if self.flash > 0 then
        gfx.setColor(gfx.kColorBlack)
    end

    -- Near threats get a heavier stroke: presence scales with danger.
    local near = self.depth < 0.3
    if near then gfx.setLineWidth(2) end
    local frame = view.frame or 0

    if name == "flipper" then
        -- Angular wings that beat while climbing: filled, notched, and
        -- strutted, with a small head at the hinge -- a machine, not a shape.
        local beat = 1 + 0.14 * math.sin(frame * 0.8 + self.lane)
        local w = s * beat
        gfx.fillTriangle(x, y, x - ux * w + nx * s * 0.62, y - uy * w + ny * s * 0.62,
                         x - ux * w - nx * s * 0.62, y - uy * w - ny * s * 0.62)
        gfx.fillTriangle(x, y, x + ux * w + nx * s * 0.62, y + uy * w + ny * s * 0.62,
                         x + ux * w - nx * s * 0.62, y + uy * w - ny * s * 0.62)
        gfx.setColor(gfx.kColorBlack)
        -- Wing notches and inner struts.
        gfx.drawLine(x - ux * w * 0.55, y - uy * w * 0.55,
                     x - ux * w * 0.55 + nx * s * 0.5, y - uy * w * 0.55 + ny * s * 0.5)
        gfx.drawLine(x + ux * w * 0.55, y + uy * w * 0.55,
                     x + ux * w * 0.55 - nx * s * 0.5, y + uy * w * 0.55 - ny * s * 0.5)
        gfx.drawLine(x, y, x - ux * w * 0.8 + nx * s * 0.3, y - uy * w * 0.8 + ny * s * 0.3)
        gfx.drawLine(x, y, x + ux * w * 0.8 + nx * s * 0.3, y + uy * w * 0.8 + ny * s * 0.3)
        gfx.setColor(self.flash > 0 and gfx.kColorBlack or gfx.kColorWhite)
        -- Head at the hinge, outward side.
        gfx.fillCircleAtPoint(x + nx * s * 0.35, y + ny * s * 0.35, math.max(1.5, s * 0.14))

    elseif name == "tanker" then
        -- Nested double diamond with corner spurs and fold seams -- an
        -- armoured shell with its cargo showing through.
        local vx1, vy1 = x - ux * s, y - uy * s
        local vx2, vy2 = x + nx * s * 0.8, y + ny * s * 0.8
        local vx3, vy3 = x + ux * s, y + uy * s
        local vx4, vy4 = x - nx * s * 0.8, y - ny * s * 0.8
        gfx.drawLine(vx1, vy1, vx2, vy2)
        gfx.drawLine(vx2, vy2, vx3, vy3)
        gfx.drawLine(vx3, vy3, vx4, vy4)
        gfx.drawLine(vx4, vy4, vx1, vy1)
        -- Inner rotated diamond.
        local i1x, i1y = (ux + nx) * s * 0.4, (uy + ny) * s * 0.4
        local i2x, i2y = (ux - nx) * s * 0.4, (uy - ny) * s * 0.4
        gfx.drawLine(x - i1x, y - i1y, x + i2x, y + i2y)
        gfx.drawLine(x + i2x, y + i2y, x + i1x, y + i1y)
        gfx.drawLine(x + i1x, y + i1y, x - i2x, y - i2y)
        gfx.drawLine(x - i2x, y - i2y, x - i1x, y - i1y)
        -- Fold seam and corner spurs.
        gfx.drawLine(vx1, vy1, vx3, vy3)
        gfx.drawLine(vx1, vy1, vx1 - ux * s * 0.25, vy1 - uy * s * 0.25)
        gfx.drawLine(vx3, vy3, vx3 + ux * s * 0.25, vy3 + uy * s * 0.25)

    elseif name == "spiker" then
        -- Spiral drill: four crossed strokes spinning, shorter cross-ticks
        -- between them, and a bright core.
        local a = self.depth * 14
        for k = 0, 3 do
            local c, sn = math.cos(a + k * math.pi / 4), math.sin(a + k * math.pi / 4)
            local dx, dy = rotate(ux * s, uy * s, c, sn)
            local r = (k % 2 == 0) and 1 or 0.55
            gfx.drawLine(x - dx * r, y - dy * r, x + dx * r, y + dy * r)
        end
        gfx.fillCircleAtPoint(x, y, math.max(1.5, s * 0.18))

    elseif name == "fuseball" then
        -- Spark cluster at its lane-edge position, five arms jittering per
        -- frame with a hot core -- barely contained electricity.
        local ex, ey = tube:lane_point(self.lane, math.max(0, self.depth), self.edge_t)
        for k = 0, 4 do
            local a = k * math.pi / 5 + frame * 0.3
            local r = s * (0.6 + 0.55 * math.random())
            local c, sn = math.cos(a), math.sin(a)
            gfx.drawLine(ex - c * r, ey - sn * r, ex + c * r, ey + sn * r)
        end
        gfx.fillCircleAtPoint(ex, ey, math.max(1.5, s * 0.2))

    elseif name == "pulsar" then
        -- The glyph: a compact zigzag bar.
        local amp = view.pulsing and s or s * 0.5
        local px, py = x - ux * s, y - uy * s
        for k = 1, 4 do
            local qx = x - ux * s + ux * (s * k / 2)
            local qy = y - uy * s + uy * (s * k / 2)
            local off = (k % 2 == 1) and amp or -amp
            gfx.drawLine(px, py, qx + nx * off * 0.5, qy + ny * off * 0.5)
            px, py = qx + nx * off * 0.5, qy + ny * off * 0.5
        end
        gfx.drawLine(px, py, x + ux * s, y + uy * s)

        -- While pulsing, the WHOLE lane electrifies: jagged strands down both
        -- lane edges from the rim to the pulsar's depth. The lane itself is
        -- the weapon; the player must see the lane as lethal, not the glyph.
        if view.pulsing then
            for _, edge in ipairs({ 0.12, 0.88 }) do
                local d = 0
                local lx, ly = tube:lane_point(self.lane, 0, edge)
                while d < self.depth do
                    local nd = math.min(d + 0.09, self.depth)
                    local jitter = edge + ((frame + d * 40) % 2 == 0 and 0.06 or -0.06)
                    local qx, qy = tube:lane_point(self.lane, nd, jitter)
                    gfx.drawLine(lx, ly, qx, qy)
                    lx, ly, d = qx, qy, nd
                end
            end
        end
    end

    if near then gfx.setLineWidth(1) end
    if self.flash > 0 then
        gfx.setColor(gfx.kColorWhite)
    end
end
