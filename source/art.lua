-- Baked text images. Small on purpose: the tube bakes its own background and
-- every creature is vector-drawn from lane geometry, so the only images here
-- are the scaled logos.

local pd <const> = playdate
local gfx <const> = pd.graphics

Art = {}
ART = {}

--- Bake a string into a tightly-fitting white-on-clear image so it can be
--- blitted or drawn scaled -- a chunky 1-bit logo without shipping a font.
--- @param text string
--- @return playdate.graphics.image
local function bake_text(text)
    local font = gfx.getSystemFont()
    local img = gfx.image.new(font:getTextWidth(text), font:getHeight())
    gfx.pushContext(img)
    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    gfx.drawText(text, 0, 0)
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
    gfx.popContext()
    return img
end

function Art.build()
    ART.logo = bake_text("CRANKEST")
    ART.logo_over = bake_text("GAME OVER")
end
