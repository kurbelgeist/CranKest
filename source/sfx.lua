-- Sound effects: one pre-allocated synth per effect, dispatched by name.
-- No audio files, matching the sibling games.

local pd <const> = playdate
local snd <const> = pd.sound

Sfx = {}

local voices = {}

function Sfx.init()
    voices.fire = snd.synth.new(snd.kWaveSquare)
    voices.fire:setADSR(0, 0.04, 0, 0.05)

    voices.hit = snd.synth.new(snd.kWaveNoise)
    voices.hit:setADSR(0, 0.1, 0, 0.1)

    voices.flip = snd.synth.new(snd.kWaveTriangle)
    voices.flip:setADSR(0, 0.05, 0, 0.05)

    voices.spike = snd.synth.new(snd.kWaveSquare)
    voices.spike:setADSR(0, 0.03, 0, 0.04)

    voices.death = snd.synth.new(snd.kWaveSawtooth)
    voices.death:setADSR(0, 0.3, 0.2, 0.4)

    voices.zap = snd.synth.new(snd.kWaveNoise)
    voices.zap:setADSR(0, 0.25, 0.2, 0.3)

    voices.pulse = snd.synth.new(snd.kWaveSawtooth)
    voices.pulse:setADSR(0, 0.06, 0, 0.08)

    voices.warp = snd.synth.new(snd.kWaveSine)
    voices.warp:setADSR(0, 0.2, 0.4, 0.4)

    voices.clear = snd.synth.new(snd.kWaveSquare)
    voices.clear:setADSR(0, 0.1, 0.3, 0.2)
end

--- @param name string
function Sfx.play(name)
    if name == "fire" then
        voices.fire:playNote(840, 0.22, 0.05)
    elseif name == "hit" then
        voices.hit:playNote(220, 0.35, 0.1)
    elseif name == "flip" then
        voices.flip:playNote(300, 0.2, 0.06)
    elseif name == "spike" then
        voices.spike:playNote(1200, 0.2, 0.04)
    elseif name == "death" then
        voices.death:playNote(90, 0.5, 0.6)
    elseif name == "zap" then
        voices.zap:playNote(140, 0.6, 0.4)
    elseif name == "pulse" then
        voices.pulse:playNote(520, 0.25, 0.1)
    elseif name == "warp" then
        voices.warp:playNote(240, 0.4, 0.7)
    elseif name == "clear" then
        voices.clear:playNote(660, 0.35, 0.3)
    end
end
