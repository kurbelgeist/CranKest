import "CoreLibs/object"
import "CoreLibs/graphics"
import "CoreLibs/timer"

import "constants"
import "levels"
import "tube"
import "art"
import "sfx"
import "model/highscore"
import "ui/hud"
import "ui/logo"
import "ui/title"
import "entities/claw"
import "entities/shot"
import "entities/enemy"
import "entities/explosion"
import "game"

local pd <const> = playdate

pd.display.setRefreshRate(REFRESH_RATE)

local game = Game()

function pd.update()
    game:update()
    pd.timer.updateTimers()
end

-- Cranking inside the system menu piles up in getCrankChange(); discard it so
-- the claw does not jump lanes on resume.
function pd.gameWillResume()
    pd.getCrankChange()
end
pd.deviceDidUnlock = pd.gameWillResume   -- unlocking does not go through resume

local function keep() game.high_score:keep(game.score) end
pd.gameWillTerminate = keep
pd.deviceWillSleep = keep
