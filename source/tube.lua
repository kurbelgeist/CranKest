-- The tube: projection, lane math, per-lane spike state, and the baked
-- background.
--
-- The world lives in (lane, depth) coordinates -- depth 0 at the near rim,
-- 1 at the pit -- and screen coordinates exist only here, at draw time.
-- Projection is true perspective with one divide: the rim sits at z=1, the
-- pit at z=FAR_Z, and offsets from the vanishing point scale by 1/z. That is
-- also what makes constant-depth-speed enemies crawl in the distance and
-- lunge as they near the rim.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Tube").extends()

-- Pit is 1/FAR_Z of rim size. Tune 5..7 for readability: smaller pit reads
-- deeper but hides distant enemies.
local FAR_Z <const> = 6.0

--- Screen-interpolation weight for depth d, seen from a camera that has
--- advanced to depth cam. cam is 0 during play; the warp is nothing more than
--- this parameter becoming nonzero.
local function depth_w(d, cam)
    return 1 / (1 + (d - cam) * (FAR_Z - 1))
end

function Tube:init()
    Tube.super.init(self)
    self.rim = {}
    self.spike = {}
    self.closed = true
    self.nverts = 16
    self.background = nil
end

--- Adopt a level shape: project its rim into screen space, reset spikes, and
--- rebake the background.
--- @param shape table an entry from SHAPES
function Tube:set_shape(shape)
    self.closed = shape.closed
    self.nverts = shape.closed and 16 or 17
    self.vpx = TUBE_CX + shape.vp.x * TUBE_SCALE_X
    self.vpy = TUBE_CY + shape.vp.y * TUBE_SCALE_Y
    self.rim = {}
    self.author_verts = shape.verts
    for i, v in ipairs(shape.verts) do
        self.rim[i] = { x = TUBE_CX + v[1] * TUBE_SCALE_X,
                        y = TUBE_CY + v[2] * TUBE_SCALE_Y }
    end
    self.spike = {}
    self:_bake_background()
end

--- Rotate the shape in AUTHOR space, before the anisotropic screen mapping --
--- the attract screens' slow spin. Rotating in screen space swings the whole
--- ellipse like a tumbling coin (found empirically); in author space the
--- silhouette holds still while the lanes sweep around inside it, which is
--- what a spinning tube looks like. Mutates self.rim, so every consumer
--- (lane_point, enemies, draw_lines) rides the rotation for free. Gameplay
--- always runs at angle 0.
--- @param angle number radians
function Tube:set_rotation(angle)
    local c, s = math.cos(angle), math.sin(angle)
    for i = 1, self.nverts do
        local v = self.author_verts[i]
        local rx = v[1] * c - v[2] * s
        local ry = v[1] * s + v[2] * c
        self.rim[i].x = TUBE_CX + rx * TUBE_SCALE_X
        self.rim[i].y = TUBE_CY + ry * TUBE_SCALE_Y
    end
end

--- Point on vertex spoke i at depth d. Returns two numbers -- never a table;
--- this is the hottest function in the game and must not allocate.
--- @param i number vertex index
--- @param d number depth 0..1
--- @param cam number|nil camera depth (warp); nil reads as 0
--- @return number, number
function Tube:spoke_point(i, d, cam)
    local w = depth_w(d, cam or 0)
    local r = self.rim[i]
    return self.vpx + (r.x - self.vpx) * w,
           self.vpy + (r.y - self.vpy) * w
end

--- Second vertex index of a lane, handling the wrap on closed tubes.
--- @param lane number 1..16
--- @return number
function Tube:lane_v2(lane)
    if self.closed then return lane % 16 + 1 end
    return lane + 1
end

--- Point inside a lane at depth d; t=0.5 is the lane centre, t=0/1 its edges.
--- Also returns the lane's screen tangent so callers can orient drawings
--- along the lane surface.
--- @return number, number, number, number  x, y, tx, ty
function Tube:lane_point(lane, d, t, cam)
    local x1, y1 = self:spoke_point(lane, d, cam)
    local x2, y2 = self:spoke_point(self:lane_v2(lane), d, cam)
    return x1 + (x2 - x1) * t, y1 + (y2 - y1) * t, x2 - x1, y2 - y1
end

--- Outward normal hint for a lane: unit-ish direction from the vanishing
--- point through the lane centre. Used to draw the claw perched outside the
--- rim rather than inside the tube.
--- @return number, number
function Tube:lane_outward(lane)
    local cx, cy = self:lane_point(lane, 0, 0.5)
    local dx, dy = cx - self.vpx, cy - self.vpy
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then return 0, -1 end
    return dx / len, dy / len
end

--- The tube never moves during play, so it is drawn exactly once per level
--- into the background image: walls, dither and all become one blit per frame.
function Tube:_bake_background()
    local img = gfx.image.new(SCREEN_WIDTH, SCREEN_HEIGHT, gfx.kColorBlack)
    gfx.pushContext(img)
    gfx.setColor(gfx.kColorWhite)

    -- Starfield around the tube, kept away from the play area's middle so it
    -- does not read as enemies.
    for _ = 1, 40 do
        local x = math.random(0, SCREEN_WIDTH - 1)
        local y = math.random(0, SCREEN_HEIGHT - 1)
        local dx, dy = x - TUBE_CX, y - TUBE_CY
        if (dx * dx) / (TUBE_SCALE_X * TUBE_SCALE_X)
            + (dy * dy) / (TUBE_SCALE_Y * TUBE_SCALE_Y) > 1.05 then
            gfx.fillRect(x, y, 1, 1)
        end
    end

    self:draw_lines(0)

    -- Neon rim: the near edge doubled, with a faint echo one step into the
    -- tube -- the brightest thing on screen is where the player lives.
    local n = self.nverts
    local last = self.closed and n or (n - 1)
    gfx.setLineWidth(2)
    for i = 1, last do
        local j = self.closed and (i % n + 1) or (i + 1)
        local rx1, ry1 = self:spoke_point(i, 0, 0)
        local rx2, ry2 = self:spoke_point(j, 0, 0)
        gfx.drawLine(rx1, ry1, rx2, ry2)
    end
    gfx.setLineWidth(1)
    for i = 1, last do
        local j = self.closed and (i % n + 1) or (i + 1)
        local ex1, ey1 = self:spoke_point(i, 0.05, 0)
        local ex2, ey2 = self:spoke_point(j, 0.05, 0)
        gfx.drawLine(ex1, ey1, ex2, ey2)
    end

    gfx.popContext()
    self.background = img
end

--- The claw's lane, lit: a faint dithered fill down the whole lane -- the
--- beam the claw fires along -- plus the doubled edge spokes. Dither lives
--- ONLY here, on the active lane; whole-tube shading read as noise.
---
--- (setDitherPattern's argument is the pattern's transparency of the current
--- colour -- higher = fainter -- and the colour must be re-set before each
--- pattern call or subsequent fills stop rendering. Both found empirically.)
--- @param lane number
function Tube:fill_lane(lane)
    local v2 = self:lane_v2(lane)
    local ax, ay = self:spoke_point(lane, 0, 0)
    local bx, by = self:spoke_point(v2, 0, 0)
    local cx, cy = self:spoke_point(v2, 1, 0)
    local dx, dy = self:spoke_point(lane, 1, 0)
    gfx.setColor(gfx.kColorWhite)
    gfx.setDitherPattern(0.92, gfx.image.kDitherTypeBayer8x8)
    gfx.fillPolygon(ax, ay, bx, by, cx, cy, dx, dy)
    gfx.setColor(gfx.kColorWhite)
end

--- Draw the tube's lines: near ring, pit, and one spoke per vertex. Used by
--- the bake during play and called live (with cam) during the warp and intro.
---
--- The near ring sits AT the camera depth, never before it: geometry behind
--- the camera has negative projection weight and inverts through the
--- vanishing point, drawing a ghost ring (found empirically in the warp).
--- @param cam number camera depth
function Tube:draw_lines(cam)
    local n = self.nverts
    local last = self.closed and n or (n - 1)
    local d0 = cam

    for i = 1, last do
        local j = self.closed and (i % n + 1) or (i + 1)
        local rx1, ry1 = self:spoke_point(i, d0, cam)
        local rx2, ry2 = self:spoke_point(j, d0, cam)
        local px1, py1 = self:spoke_point(i, 1, cam)
        local px2, py2 = self:spoke_point(j, 1, cam)
        gfx.drawLine(rx1, ry1, rx2, ry2)   -- near ring (rim, or camera slice)
        gfx.drawLine(px1, py1, px2, py2)   -- pit edge
    end

    for i = 1, n do
        local rx, ry = self:spoke_point(i, d0, cam)
        local px, py = self:spoke_point(i, 1, cam)
        gfx.drawLine(rx, ry, px, py)       -- depth spoke
    end
end

--- Highlight the claw's lane: its two edge spokes and rim segment redrawn
--- doubled. The 1-bit stand-in for the original's lit lane. During the warp
--- the highlight is cam-projected so it stays glued to the visible tube
--- (drawn static, it detaches and the claw reads as lost).
--- @param lane number
--- @param cam number|nil warp camera depth
function Tube:draw_lane_highlight(lane, cam)
    cam = cam or 0
    local v2 = self:lane_v2(lane)
    local rx1, ry1 = self:spoke_point(lane, cam, cam)
    local rx2, ry2 = self:spoke_point(v2, cam, cam)
    local px1, py1 = self:spoke_point(lane, 1, cam)
    local px2, py2 = self:spoke_point(v2, 1, cam)

    gfx.setLineWidth(2)
    gfx.drawLine(rx1, ry1, px1, py1)
    gfx.drawLine(rx2, ry2, px2, py2)
    gfx.drawLine(rx1, ry1, rx2, ry2)
    gfx.setLineWidth(1)
end

function Tube:draw_background()
    self.background:draw(0, 0)
end

--- Scale the rim in author space -- the next-level fly-in. Like set_rotation
--- this mutates self.rim, so the claw and every other consumer ride the zoom
--- for free and stay visible through the transition. Gameplay runs at 1.
--- @param zoom number 0..1
function Tube:set_zoom(zoom)
    for i = 1, self.nverts do
        local v = self.author_verts[i]
        self.rim[i].x = TUBE_CX + v[1] * TUBE_SCALE_X * zoom
        self.rim[i].y = TUBE_CY + v[2] * TUBE_SCALE_Y * zoom
    end
end
