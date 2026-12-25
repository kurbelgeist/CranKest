-- lua tests/test_smoke.lua (from the project root)
local H = dofile("tests/stub.lua")
math.randomseed(5)
H.load("main", "\nGAME = game")
local g, ok = GAME, H.ok
local function play()
	for _ = 1, 400 do
		if g.state == "playing" then return true end
		H.frame(g.state ~= "levelIntro" and "A" or "")
	end
end
ok(play(), "A starts a run")

-- the last life goes when no enemy is left to come
g._pool_remaining = function() return 0 end
g.lives = 1
g:_kill_claw()
for _ = 1, 200 do H.frame() end
ok(g.lives <= 0 and g.state == "gameOver", "the last life ends the run even at the end of a level (" .. tostring(g.state) .. ")")
g._pool_remaining = nil

for _ = 1, 100 do H.frame(); if g.state ~= "gameOver" then break end end
ok(play(), "a new run starts")
-- a spike that is shot down to the rim is gone
for _, tip in ipairs({ 0.3, 0.6, 0.9 }) do
	g.state, g.lives, g.warp_cam, g.shots, g.enemies, g.enemy_shots = "warp", 3, 0, {}, {}, {}
	g.tube.spike = { [g.claw.lane] = tip }
	for f = 1, 400 do
		if g.state ~= "warp" then break end
		H.frame(f == 1 and "A" or "", "A")
	end
	ok(g.lives == 3, "a spike shot all the way down does not kill (" .. tip .. ")")
end

ok(play(), "play goes on")
do
	local before = g.score
	g.enemies, g.zaps_left = {}, 2
	g:_superzap()
	ok(g.score == before and g.zaps_left == 1, "the first superzap on an empty field scores nothing")
	g.enemies, g.zaps_left = { { lane = 1, depth = 0.5 } }, 2
	g:_superzap()
	ok(g.score == before + ZAP_POINTS and #g.enemies == 0, "and still pays when it clears something")
	g.zaps_left = 2
end
g.zap_flash = 9
H.frame()
g.lives = 1
g:_kill_claw()
for _ = 1, 200 do H.frame() end
ok(g.state == "gameOver" and not H.inverted, "the screen is never left inverted")

ok(play(), "one more run")
g.lives = 1
g:_kill_claw()
for _ = 1, 400 do if g.state == "gameOver" then break end H.frame() end
for _ = 1, 30 do H.frame("A") end
ok(g.state == "gameOver", "the result stays up while A is still being tapped")
for _ = 1, 15 do H.frame() end
ok(play(), "and A leads on after a moment")
g.zap_flash = 9
H.frame()
g.enemies, g.enemy_shots = {}, {}
g._pool_remaining = function() return 0 end
H.frame(); H.frame()
g._pool_remaining = nil
ok(g.state == "warp" and not H.inverted, "clearing a level during a superzap leaves the warp the right way round")

local zombie = 0
for _ = 1, 60000 do
	H.fuzz(1)
	if g.lives and g.lives <= 0 and (g.state == "playing" or g.state == "warp") then zombie = zombie + 1 end
end
ok(zombie == 0, "random input, and no play without lives (" .. zombie .. ")")
H.done()
