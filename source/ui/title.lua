-- Title and game-over screens. The attract backdrop is the real circle tube
-- with real flippers cycling on it -- the game demonstrating itself, sibling
-- attract-mode pattern.

local pd <const> = playdate
local gfx <const> = pd.graphics

Title = {}

local LOGO_SCALE <const> = 3

--- Draw a baked text image scaled up and horizontally centred.
local function draw_logo(image, y)
    local w, _ = image:getSize()
    image:drawScaled((SCREEN_WIDTH - w * LOGO_SCALE) // 2, y, LOGO_SCALE)
end

local function draw_centered(text, y)
    local width = gfx.getFont():getTextWidth(text)
    gfx.drawText(text, (SCREEN_WIDTH - width) // 2, y)
end

--- @param game Game
function Title.draw_title(game)
    -- Live rotating tube: the one screen where the tube is drawn per frame
    -- rather than baked, because here it slowly spins.
    gfx.clear(gfx.kColorBlack)
    gfx.setColor(gfx.kColorWhite)
    for _, s in ipairs(game.stars) do
        gfx.fillRect(s.x, s.y, 1, 1)
    end
    game.tube:draw_lines(0)
    for _, e in ipairs(game.attract) do
        e:draw(game.view)
    end

    -- The logo traces itself on, then pulses.
    local t = game.title_t
    local progress = math.min(1, t / 55)
    local scale = 46 * math.min(1, 0.25 + t / 30)
    if progress >= 1 and (t // 25) % 2 == 0 then
        gfx.setLineWidth(2)
    end
    Logo.draw("CranKest", SCREEN_WIDTH / 2, 30, scale, progress)
    gfx.setLineWidth(1)

    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    draw_centered("High Score  " .. game.high_score:best(), 168)
    if game.blink_visible then
        draw_centered("Press Ⓐ to Start", 192)
    end
    draw_centered("Move: crank / d-pad    Fire: Ⓐ    Zap: Ⓑ", 222)
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
end

--- @param game Game
function Title.draw_game_over(game)
    gfx.clear(gfx.kColorBlack)
    gfx.setColor(gfx.kColorWhite)
    for _, s in ipairs(game.stars) do
        gfx.fillRect(s.x, s.y, 1, 1)
    end
    game.tube:draw_lines(0)
    for _, e in ipairs(game.attract) do
        e:draw(game.view)
    end

    local t = game.title_t
    Logo.draw("Game Over", SCREEN_WIDTH / 2, 38, 34, math.min(1, t / 45))

    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    draw_centered("Score  " .. game.score, 162)
    if game.was_record then
        draw_centered("New high score!", 186)
    else
        draw_centered("Best  " .. game.high_score:best(), 186)
    end
    if game.blink_visible then
        draw_centered("Press Ⓐ to Continue", 214)
    end
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
end
