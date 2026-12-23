-- A shot travelling along a lane: player shots run rimward-to-pit (dir +1),
-- enemy shots pit-to-rim (dir -1). Collision is a 1-D crossing test done by
-- the controller against prev_depth/depth, so a fast shot cannot tunnel a
-- thin depth window between frames.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Shot").extends()

--- @param lane number
--- @param depth number starting depth
--- @param dir number +1 (player, into the tube) or -1 (enemy, toward the rim)
function Shot:init(lane, depth, dir)
    Shot.super.init(self)
    self.lane = lane
    self.depth = depth
    self.prev_depth = depth
    self.dir = dir
end

--- @return boolean false once the shot has left the tube
function Shot:update()
    self.prev_depth = self.depth
    self.depth += self.dir * SHOT_SPEED
    return self.depth > -0.02 and self.depth < 1.02
end

--- @param tube Tube
--- @param cam number|nil camera depth during the warp
function Shot:draw(tube, cam)
    local x1, y1 = tube:lane_point(self.lane, math.max(0, self.depth), 0.5, cam)
    local x2, y2 = tube:lane_point(self.lane,
        math.max(0, math.min(1, self.depth + self.dir * 0.03)), 0.5, cam)
    if self.dir > 0 then
        gfx.drawLine(x1, y1, x2, y2)
    else
        -- Enemy shots read as a small cross so the two directions are never
        -- confused at a glance.
        gfx.drawLine(x1 - 3, y1, x1 + 3, y1)
        gfx.drawLine(x1, y1 - 3, x1, y1 + 3)
    end
end
