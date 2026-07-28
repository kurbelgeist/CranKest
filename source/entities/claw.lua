-- The player's claw: crank-as-spinner input around the tube rim.
--
-- Position is continuous (fractional lanes) so the crank feels analog; the
-- occupied lane is snapped, with hysteresis, because firing, rim-contact
-- kills and pulsed lanes are all integer-lane questions -- the claw visibly
-- owns exactly one lane, as the original's did.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Claw").extends()

--- @param tube Tube
function Claw:init(tube)
    Claw.super.init(self)
    self.tube = tube
    self.pos = 0.5           -- fractional lanes, [0, 16)
    self.lane = 1
    self.cooldown = 0
    self.invuln = 0
    self.dpad_timer = 0
    self.dpad_held = 0
    -- Smoothed recent motion, for the into-the-turn tilt.
    self.vel = 0
    self.frame = 0
end

--- Reset onto a (possibly new) tube, parked mid-lane.
function Claw:reset()
    self.pos = self.tube.closed and 0.5 or 7.5
    self.lane = math.floor(self.pos) + 1
    self.cooldown = 0
end

--- Whether the claw can currently be killed.
--- @return boolean
function Claw:is_vulnerable()
    return self.invuln <= 0
end

--- D-pad step: -1/0/+1 with auto-repeat while held. ANGULAR mapping, the
--- Tempest 2000 convention: Left always rotates counterclockwise, Right
--- clockwise, wherever the claw sits on the tube. On the bottom half of a
--- closed tube that means Left moves the sprite screen-right -- deliberate:
--- the input is a rotation command, not a screen direction, matching the
--- crank. (A screen-relative variant was tried and rejected by Kai.)
--- @return number
function Claw:_dpad_step()
    local dir = 0
    if pd.buttonIsPressed(pd.kButtonLeft) then
        dir = -1
    elseif pd.buttonIsPressed(pd.kButtonRight) then
        dir = 1
    end

    if dir == 0 then
        self.dpad_held = 0
        return 0
    end

    if dir ~= self.dpad_held then
        -- Fresh press: step immediately, then wait the longer initial delay.
        self.dpad_held = dir
        self.dpad_timer = DPAD_REPEAT_DELAY
        return dir
    end

    self.dpad_timer -= 1
    if self.dpad_timer <= 0 then
        self.dpad_timer = DPAD_REPEAT_RATE
        return dir
    end
    return 0
end

function Claw:update()
    -- Crank contributes a delta, sibling doctrine: relative accumulation via
    -- getCrankChange(), never absolute position (wrap teleport, d-pad
    -- override) and never the accelerated variant (it destroys the fixed
    -- degrees-per-lane mapping the wrist learns).
    local dlane = pd.getCrankChange() / CRANK_DEGREES_PER_LANE

    local step = self:_dpad_step()
    if step ~= 0 then
        -- Land on the lane centre so a d-pad step is always a clean lane.
        self.pos = math.floor(self.pos) + 0.5 + step
    end
    local before = self.pos
    self.pos += dlane
    self.frame += 1

    if self.tube.closed then
        self.pos %= N_LANES
    else
        -- Open tube: hard clamp, overflow discarded -- banking it would make
        -- the end stop feel spongy on the way back.
        self.pos = math.max(0.001, math.min(N_LANES - 0.001, self.pos))
    end

    -- Snap with hysteresis: only change lanes once pos is clearly inside the
    -- neighbour, so a boundary-resting crank cannot flicker the claw.
    local target = math.floor(self.pos) + 1
    if target ~= self.lane then
        local frac = self.pos - math.floor(self.pos)
        if frac > LANE_HYSTERESIS and frac < 1 - LANE_HYSTERESIS then
            self.lane = target
        end
    end

    -- Smooth the frame's travel (in lanes, wrap-corrected) for the tilt.
    local moved = self.pos - before
    if self.tube.closed then
        if moved > N_LANES / 2 then moved -= N_LANES end
        if moved < -N_LANES / 2 then moved += N_LANES end
    end
    self.vel = self.vel * 0.8 + moved * 0.2

    if self.cooldown > 0 then self.cooldown -= 1 end
    if self.invuln > 0 then self.invuln -= 1 end
    return true
end

--- @param shot_count number player shots currently in flight
--- @return boolean
function Claw:can_fire(shot_count)
    return self.cooldown <= 0 and shot_count < MAX_PLAYER_SHOTS
end

function Claw:on_fired()
    self.cooldown = FIRE_COOLDOWN
end

--- The blaster: a V body outside the rim and two talons reaching INTO the
--- tube, curling toward the lane centre with open space between them -- the
--- gap IS the claw. Built from lane geometry every frame so it conforms to
--- every shape, tilts into the direction of travel, and foreshortens with
--- the same perspective as everything else.
--- @param cam number|nil warp camera depth; nil during normal play
function Claw:draw(cam)
    -- Blink through the invulnerability window, sibling cadence: alternate
    -- 4-frame groups skipped reads as a flicker without being painful.
    if self.invuln > 0 and (self.invuln // 4) % 2 == 0 then
        return
    end
    cam = cam or 0
    local tube = self.tube
    local cx, cy = tube:lane_point(self.lane, cam, 0.5, cam)
    local ox, oy = tube:lane_outward(self.lane)

    local nx0, ny0 = tube:lane_point(self.lane, cam, 0.10, cam)
    local nx1, ny1 = tube:lane_point(self.lane, cam, 0.90, cam)

    local dx, dy = nx1 - nx0, ny1 - ny0
    local L = math.sqrt(dx * dx + dy * dy)
    if L < 1 then L = 1 end
    local ux, uy = dx / L, dy / L

    -- Extents capped above AND floored below: uncapped, the claw boxes out on
    -- wide lanes; unfloored, it collapses to a speck on the level fly-in's
    -- tiny rim -- the "claw vanishes between levels" bug.
    local h = math.max(8, math.min(L * 0.34, 14))

    -- Tilt into the turn: shear the outward extent along the lane tangent.
    local tilt = math.max(-0.35, math.min(0.35, self.vel * 2.5))
    local sx, sy = ux * h * 0.9 * tilt, uy * h * 0.9 * tilt

    -- Roots on the rim, pulled in from the lane edges.
    local r0x, r0y = cx + (nx0 - cx) * 0.7, cy + (ny0 - cy) * 0.7
    local r1x, r1y = cx + (nx1 - cx) * 0.7, cy + (ny1 - cy) * 0.7
    -- The V body peaks OUTSIDE the rim between the roots.
    local vx, vy = cx + ox * h * 0.6 + sx, cy + oy * h * 0.6 + sy

    -- Talon shoulders into the tube along the lane edges, tips curling toward
    -- the centre, well apart.
    local s0x, s0y = tube:lane_point(self.lane, cam + 0.05, 0.02, cam)
    local s1x, s1y = tube:lane_point(self.lane, cam + 0.05, 0.98, cam)
    s0x += sx * 0.5 s0y += sy * 0.5
    s1x += sx * 0.5 s1y += sy * 0.5
    local t0x, t0y = tube:lane_point(self.lane, cam + 0.085, 0.30, cam)
    local t1x, t1y = tube:lane_point(self.lane, cam + 0.085, 0.70, cam)

    -- Dimensionality comes from OPEN offsets, never closed contours (closed
    -- ones turned every earlier claw into a box):
    -- inner talon walls, a body plate echo, and tip barbs.
    local w0x, w0y = ux * 2, uy * 2                    -- toward lane centre
    local w1x, w1y = -ux * 2, -uy * 2

    gfx.setLineWidth(1)
    -- Body plate: thin echo V above the bold one, joined at the roots.
    gfx.drawLine(r0x, r0y, vx + ox * 3, vy + oy * 3)
    gfx.drawLine(vx + ox * 3, vy + oy * 3, r1x, r1y)
    -- Inner talon walls: parallel thin lines toward the lane centre.
    gfx.drawLine(r0x + w0x, r0y + w0y, s0x + w0x, s0y + w0y)
    gfx.drawLine(s0x + w0x, s0y + w0y, t0x, t0y)
    gfx.drawLine(r1x + w1x, r1y + w1y, s1x + w1x, s1y + w1y)
    gfx.drawLine(s1x + w1x, s1y + w1y, t1x, t1y)

    gfx.setLineWidth(2)
    gfx.drawLine(r0x, r0y, vx, vy)          -- body, left half
    gfx.drawLine(vx, vy, r1x, r1y)          -- body, right half
    gfx.drawLine(r0x, r0y, s0x, s0y)        -- left talon reaches in
    gfx.drawLine(s0x, s0y, t0x, t0y)        -- and curls toward centre
    gfx.drawLine(r1x, r1y, s1x, s1y)        -- right talon
    gfx.drawLine(s1x, s1y, t1x, t1y)
    gfx.setLineWidth(1)

    -- Tip barbs: the points read as points.
    gfx.drawLine(t0x, t0y, t0x + ux * 3 - ox * 2, t0y + uy * 3 - oy * 2)
    gfx.drawLine(t1x, t1y, t1x - ux * 3 - ox * 2, t1y - uy * 3 - oy * 2)

    -- Thruster flicker behind the body peak, alternating frames.
    if (self.frame // 3) % 2 == 0 then
        gfx.drawLine(vx, vy, vx + ox * 6, vy + oy * 6)
    else
        gfx.drawLine(vx + ux * 3, vy + uy * 3, vx + ux * 2 + ox * 5, vy + uy * 2 + oy * 5)
        gfx.drawLine(vx - ux * 3, vy - uy * 3, vx - ux * 2 + ox * 5, vy - uy * 2 + oy * 5)
    end
end

--- The claw's segments as fragments for the death tumble: each drawn line
--- becomes an independent piece with outward drift and spin, CranKommand's
--- fragment pattern. The controller owns and animates the returned table.
--- @return table
function Claw:make_fragments()
    local tube = self.tube
    local x0, y0 = tube:lane_point(self.lane, 0, 0.06)
    local x1, y1 = tube:lane_point(self.lane, 0, 0.94)
    local cx, cy = tube:lane_point(self.lane, 0, 0.5)
    local ox, oy = tube:lane_outward(self.lane)

    local segs = {
        { x0, y0, cx + ox * 12, cy + oy * 12 },
        { x1, y1, cx + ox * 12, cy + oy * 12 },
        { cx - 6, cy, cx + 6, cy },
        { cx + ox * 6, cy + oy * 6, cx - ox * 4, cy - oy * 4 },
    }
    local out = {}
    for _, s in ipairs(segs) do
        out[#out + 1] = {
            x1 = s[1], y1 = s[2], x2 = s[3], y2 = s[4],
            vx = ox * (1 + math.random() * 1.5) + (math.random() - 0.5) * 2,
            vy = oy * (1 + math.random() * 1.5) + (math.random() - 0.5) * 2,
            spin = (math.random() - 0.5) * 0.3,
            ttl = 40,
        }
    end
    return out
end
