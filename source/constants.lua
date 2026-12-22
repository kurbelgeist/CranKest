-- Shared constants for CranKest.
-- Screen is 400x240, 1-bit. Globals by convention (never <const> on globals --
-- that is a local-only Lua attribute and has broken sibling builds).

SCREEN_WIDTH = 400
SCREEN_HEIGHT = 240

REFRESH_RATE = 50

-- Tube screen mapping. The rim owns the middle of the screen; the four corners
-- stay free for HUD. Anisotropic on purpose: a circle becomes an ellipse, which
-- reads correctly on the wide screen the way the original's circle read on a
-- taller monitor.
TUBE_CX = 200
TUBE_CY = 122
TUBE_SCALE_X = 185
TUBE_SCALE_Y = 102

N_LANES = 16

-- Crank = spinner. One lane -- the escape-a-flipper move -- is a single 55-
-- degree wrist flick; a full circuit of a closed tube is ~2.4 revolutions.
-- CrankAttack's one-revolution-per-sweep would be wrong here: overshoot kills
-- now. Expected tuning range 40-70; frozen at the on-device feel milestone.
CRANK_DEGREES_PER_LANE = 55

-- Snap hysteresis: the claw only changes lanes once the fractional position is
-- clearly inside the neighbour, so a crank resting on a boundary cannot
-- flicker the claw between lanes.
LANE_HYSTERESIS = 0.12

-- D-pad fallback: one lane per press, auto-repeat while held.
DPAD_REPEAT_DELAY = 12
DPAD_REPEAT_RATE = 6

-- Firing
MAX_PLAYER_SHOTS = 8
MAX_ENEMY_SHOTS = 6
SHOT_SPEED = 0.035          -- depth per frame
FIRE_COOLDOWN = 5
HIT_HALF_WINDOW = 0.035     -- depth window for the 1-D crossing test

-- The rim-contact kill: an active enemy at or nearer than this depth in the
-- claw's lane is touching the claw.
RIM_KILL_DEPTH = 0.02

MAX_ENEMIES = 12
MAX_EXPLOSIONS = 8

STARTING_LIVES = 3
BONUS_LIFE_SCORE = 20000
CLAW_INVULN_FRAMES = 100

-- Spikes: a player shot entering a spiked lane shaves the spike back by this
-- much and is consumed.
SPIKE_SHAVE = 0.05
SPIKE_POINTS = 10
SPIKE_PAID_MAX = 320     -- 16 lanes x 20 shaves: paid shaves per level

-- Pulsars electrify their lane on a shared global cadence: lethal for
-- PULSE_ON frames out of every PULSE_PERIOD, but only while the pulsar is
-- within PULSAR_LETHAL_DEPTH of the rim.
PULSE_PERIOD = 150
PULSE_ON = 30
PULSAR_LETHAL_DEPTH = 0.4

-- Superzapper: two charges per level. First use clears the field, the second
-- kills only the nearest enemy.
ZAP_FLASH_FRAMES = 6
ZAP_POINTS = 100

-- Warp
WARP_FRAMES = 110
WARP_DEATH_SHAVE = 0.06
INTRO_FRAMES = 45

STATE_START = "start"
STATE_LEVEL_INTRO = "levelIntro"
STATE_PLAYING = "playing"
STATE_WARP = "warp"
STATE_GAME_OVER = "gameOver"

SAVE_KEY = "crankest"

-- Enemy roster. Behaviours differ genuinely (unlike CrankAttack's numbers-only
-- roster), so each kind names its update method on the Enemy class; the kind
-- table still centralises every number.
ENEMY_KINDS = {
    flipper = { name = "flipper", behavior = "_update_flipper",
                points = 150, climb_mul = 1.0, shoots = true },
    tanker = { name = "tanker", behavior = "_update_tanker",
               points = 100, climb_mul = 0.55, shoots = true,
               splits_into = "flipper" },
    spiker = { name = "spiker", behavior = "_update_spiker",
               points = 50, climb_mul = 1.3 },
    fuseball = { name = "fuseball", behavior = "_update_fuseball",
                 points = 250, climb_mul = 0.8 },
    pulsar = { name = "pulsar", behavior = "_update_pulsar",
               points = 200, climb_mul = 0.9, shoots = true },
}

-- Set true to overlay fps and entity counts. Simulator numbers mean nothing;
-- only device readings count.
DEBUG_PERF = false

-- Set to a level number to start there.
DEBUG_START_LEVEL = nil
