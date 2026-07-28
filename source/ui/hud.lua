-- Heads-up display in the four screen corners the tube leaves free:
-- score top-left, level top-right, life pips bottom-left, superzapper
-- charge bottom-right. Pure drawing, no state.

local pd <const> = playdate
local gfx <const> = pd.graphics

Hud = {}

--- @param game Game
function Hud.draw(game)
    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    gfx.drawText(game.score, 6, 4)
    local level_text = "LV " .. game.level
    gfx.drawText(level_text,
        SCREEN_WIDTH - gfx.getFont():getTextWidth(level_text) - 6, 4)
    gfx.setImageDrawMode(gfx.kDrawModeCopy)

    -- Lives as small claw chevrons.
    for i = 1, math.min(game.lives, 6) do
        local x = 6 + (i - 1) * 12
        gfx.drawLine(x, SCREEN_HEIGHT - 6, x + 4, SCREEN_HEIGHT - 12)
        gfx.drawLine(x + 4, SCREEN_HEIGHT - 12, x + 8, SCREEN_HEIGHT - 6)
    end

    -- Superzapper charge pips.
    for i = 1, 2 do
        local x = SCREEN_WIDTH - 8 - (i - 1) * 12
        if i <= game.zaps_left then
            gfx.fillCircleAtPoint(x, SCREEN_HEIGHT - 9, 4)
        else
            gfx.drawCircleAtPoint(x, SCREEN_HEIGHT - 9, 4)
        end
    end
end
