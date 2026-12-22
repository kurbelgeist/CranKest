-- Persistent high score. Structure mirrors the sibling games' keyed datastore
-- classes.

local pd <const> = playdate

class("HighScore").extends()

function HighScore:init()
    HighScore.super.init(self)
    local data = pd.datastore.read(SAVE_KEY)
    self.score = data and data.score or 0
end

--- @return number
function HighScore:best()
    return self.score
end

--- Store a score if it beats the record.
--- @param score number
--- @return boolean true if this was a new record
function HighScore:record(score)
    if score <= self.score then
        return false
    end
    self.score = score
    -- Argument order: value first, key second.
    pd.datastore.write({ score = self.score }, SAVE_KEY)
    return true
end

--- Leaving mid-run (Home, sleep): keep the better score on disk, but not in
--- memory, so game over can still announce a record.
--- @param score number
function HighScore:keep(score)
    if score > self.score then
        pd.datastore.write({ score = score }, SAVE_KEY)
    end
end
