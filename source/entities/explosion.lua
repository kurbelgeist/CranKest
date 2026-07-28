-- Cosmetic burst: a dithered disc that grows, holds, then collapses.
-- Ported from the sibling games; positioned via the tube's lane_point by the
-- caller, so it knows nothing about lanes.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Explosion").extends()

local GROW_FRAMES <const> = 5
local HOLD_FRAMES <const> = 4
local SHRINK_FRAMES <const> = 6

function Explosion:init(x, y, max_radius)
    Explosion.super.init(self)
    self.x = x
    self.y = y
    self.max_radius = max_radius or 12
    self.radius = 0
    self.phase = "grow"
    self.timer = 0
end

--- @return boolean false once the burst has finished collapsing
function Explosion:update()
    self.timer += 1

    if self.phase == "grow" then
        self.radius = self.max_radius * (self.timer / GROW_FRAMES)
        if self.timer >= GROW_FRAMES then
            self.phase = "hold"
            self.timer = 0
        end
    elseif self.phase == "hold" then
        self.radius = self.max_radius
        if self.timer >= HOLD_FRAMES then
            self.phase = "shrink"
            self.timer = 0
        end
    else
        self.radius = self.max_radius * (1 - self.timer / SHRINK_FRAMES)
        if self.timer >= SHRINK_FRAMES then
            return false
        end
    end

    return true
end

function Explosion:draw()
    gfx.setDitherPattern(0.5, gfx.image.kDitherTypeBayer4x4)
    gfx.fillCircleAtPoint(self.x, self.y, self.radius)
    gfx.setColor(gfx.kColorWhite)
    gfx.drawCircleAtPoint(self.x, self.y, self.radius)
end
