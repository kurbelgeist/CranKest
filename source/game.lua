-- Central game controller: state machine, entity arrays, spawning, the 1-D
-- lane/depth collision pass, the superzapper and the warp.
--
-- Entities never mutate these arrays; they raise flags (wants_shot,
-- wants_split) or return children, and the controller drains them -- the
-- sibling contract that keeps the reverse-iterate culling loops safe.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Game").extends()

function Game:init()
    Game.super.init(self)

    Art.build()
    Sfx.init()

    self.high_score = HighScore()
    self.tube = Tube()
    self.claw = Claw(self.tube)

    self.blink_timer = 0
    self.blink_visible = true

    -- One persistent view table handed to every enemy update/draw; mutated in
    -- place each frame so the hot path allocates nothing.
    self.view = { tube = self.tube, claw_lane = 1, pulsing = false, frame = 0 }

    self.score = 0
    self.lives = STARTING_LIVES
    self.level = 1
    self.zaps_left = 2
    self.was_record = false

    self.enemies = {}
    self.shots = {}
    self.enemy_shots = {}
    self.explosions = {}
    self.attract = {}
    self.popups = {}
    self.fragments = {}
    self.shake = 0
    self.muzzle = 0
    self.title_t = 0
    self.attract_angle = 0

    -- Fixed star positions for the live-drawn screens and the twinkle set.
    self.stars = {}
    for _ = 1, 26 do
        self.stars[#self.stars + 1] = {
            x = math.random(0, SCREEN_WIDTH - 1),
            y = math.random(0, SCREEN_HEIGHT - 1),
            phase = math.random(0, 36),
        }
    end

    self.wait_for_a_release = false

    self:_enter_start()
end

-- ---------------------------------------------------------------- lifecycle

function Game:_enter_start()
    self.state = STATE_START
    self.title_t = 0
    self.spec = Levels.spec(1)
    self.tube:set_shape(self.spec.shape)

    -- Attract cast: real flippers looping on the real tube.
    self.attract = {}
    for i = 1, 3 do
        local e = Enemy(ENEMY_KINDS.flipper, i * 5, self.spec)
        e.depth = 0.3 + i * 0.22
        self.attract[#self.attract + 1] = e
    end
    self.view.claw_lane = math.random(1, N_LANES)
    self.view.pulsing = false
end

function Game:_start_game()
    self.score = 0
    self.lives = STARTING_LIVES
    self.level = DEBUG_START_LEVEL or 1
    self.was_record = false
    self.next_bonus = BONUS_LIFE_SCORE
    self.wait_for_a_release = true
    self:_setup_level()
end

function Game:_setup_level()
    self.spec = Levels.spec(self.level)
    self.tube:set_shape(self.spec.shape)
    self.claw:reset()

    self.enemies = {}
    self.shots = {}
    self.enemy_shots = {}
    self.explosions = {}
    -- A death tumble or kill receipt must not drift into the next level or run.
    self.fragments = {}
    self.popups = {}
    self.zaps_left = 2
    self.spikes_paid = 0
    self.pulse_t = 0

    -- Reserve pools drain from the pit on a cadence.
    self.pool = {
        { kind = ENEMY_KINDS.flipper, n = self.spec.n_flippers },
        { kind = ENEMY_KINDS.tanker, n = self.spec.n_tankers },
        { kind = ENEMY_KINDS.spiker, n = self.spec.n_spikers },
        { kind = ENEMY_KINDS.fuseball, n = self.spec.n_fuseballs },
        { kind = ENEMY_KINDS.pulsar, n = self.spec.n_pulsars },
    }
    self.spawn_timer = 20

    self.state = STATE_LEVEL_INTRO
    self.intro_t = 0
end

--- @param enemy Enemy
--- @return boolean
function Game:_add_enemy(enemy)
    if #self.enemies >= MAX_ENEMIES then return false end
    self.enemies[#self.enemies + 1] = enemy
    return true
end

function Game:_add_score(points)
    self.score += points * self.spec.multiplier
    if self.score >= self.next_bonus then
        self.lives += 1
        self.next_bonus += BONUS_LIFE_SCORE
        Sfx.play("clear")
    end
end

function Game:_add_explosion(lane, depth, size)
    if #self.explosions >= MAX_EXPLOSIONS then return end
    local x, y = self.tube:lane_point(lane, math.max(0, depth), 0.5)
    self.explosions[#self.explosions + 1] = Explosion(x, y, size or 12)
end

-- ----------------------------------------------------------------- update

function Game:update()
    self.view.frame += 1
    self.blink_timer += 1
    if self.blink_timer >= 30 then
        self.blink_timer = 0
        self.blink_visible = not self.blink_visible
    end

    -- The claw reads the crank only from the level intro on. Drain it on the
    -- title and game-over screens, or a turn made there lands on frame one.
    if self.state == STATE_START or self.state == STATE_GAME_OVER then
        pd.getCrankChange()
    end

    if self.state == STATE_START then
        self.title_t += 1
        self.attract_angle += 0.0035
        self.tube:set_rotation(self.attract_angle)
        self:_update_attract()
        if pd.buttonJustPressed(pd.kButtonA) then
            self.tube:set_rotation(0)
            self:_start_game()
        else
            Title.draw_title(self)
        end

    elseif self.state == STATE_LEVEL_INTRO then
        self.intro_t += 1
        -- The claw stays live through the transition: it rides the zooming
        -- rim, and the player can already reposition during the fly-in.
        self.claw:update()
        self.view.claw_lane = self.claw.lane
        self:_draw_intro()
        if self.intro_t >= INTRO_FRAMES then
            self.tube:set_zoom(1)
            self.state = STATE_PLAYING
        end

    elseif self.state == STATE_PLAYING then
        self:_update_playing()
        self:_draw_playing()

    elseif self.state == STATE_WARP then
        self:_update_warp()
        self:_draw_warp()

    elseif self.state == STATE_GAME_OVER then
        self.title_t += 1
        self.attract_angle += 0.0035
        self.tube:set_rotation(self.attract_angle)
        self:_update_attract()
        -- A is fire too: ignore it for a moment, or the results flash past
        if self.title_t > 40 and pd.buttonJustPressed(pd.kButtonA) then
            self.tube:set_rotation(0)
            self:_enter_start()
        else
            Title.draw_game_over(self)
        end
    end
end

--- The attract cast loops forever: culled or rim-parked flippers are sent
--- back down the tube, and the imagined claw wanders so their hunts vary.
function Game:_update_attract()
    self.view.pulsing = false
    for _, e in ipairs(self.attract) do
        e:update(self.view)
        if e.depth <= 0 and e.state == "pause" and e.pause == self.spec.rim_pause then
            self.view.claw_lane = math.random(1, N_LANES)
        end
        if e.depth <= 0 and math.random() < 0.002 then
            e.depth = 1.0
            e.state = "climb"
        end
    end
end

function Game:_update_playing()
    if self.wait_for_a_release then
        if not pd.buttonIsPressed(pd.kButtonA) then
            self.wait_for_a_release = false
        end
    end

    self.claw:update()
    self.view.claw_lane = self.claw.lane

    -- The shared pulse clock: pulsars only pulse when at least one is alive.
    self.pulse_t += 1
    local has_pulsar = false
    for _, e in ipairs(self.enemies) do
        if e.kind.name == "pulsar" then has_pulsar = true break end
    end
    local was_pulsing = self.view.pulsing
    self.view.pulsing = has_pulsar and (self.pulse_t % PULSE_PERIOD) < PULSE_ON
    if self.view.pulsing and not was_pulsing then Sfx.play("pulse") end

    self:_handle_fire()
    self:_spawn()
    self:_update_entities()
    self:_resolve_shots()
    self:_resolve_claw_threats()
    -- The last life may just have gone, and that empties the field: without
    -- this the level counts as cleared and the run goes on with no lives.
    if self.state ~= STATE_PLAYING then return end

    -- Level clear: pools empty and field empty. Spikes do not block clearing
    -- -- they are the warp's hazard, not this phase's.
    if #self.enemies == 0 and self:_pool_remaining() == 0 then
        Sfx.play("warp")
        self.state = STATE_WARP
        self.zap_flash = 0
        pd.display.setInverted(false)
        self.warp_cam = 0
        self.shots = {}
        self.enemy_shots = {}
    end
end

function Game:_pool_remaining()
    local n = 0
    for _, p in ipairs(self.pool) do n += p.n end
    return n
end

function Game:_spawn()
    self.spawn_timer -= 1
    if self.spawn_timer > 0 then return end
    self.spawn_timer = self.spec.spawn_interval

    -- Weighted draw from the non-empty pools so the mix interleaves rather
    -- than arriving type by type.
    local total = self:_pool_remaining()
    if total == 0 then return end
    local pick = math.random(total)
    for _, p in ipairs(self.pool) do
        if pick <= p.n then
            local e = Enemy(p.kind, math.random(1, N_LANES), self.spec)
            if self:_add_enemy(e) then p.n -= 1 end
            return
        end
        pick -= p.n
    end
end

function Game:_handle_fire()
    if self.wait_for_a_release then return end

    if pd.buttonIsPressed(pd.kButtonA) and self.claw:can_fire(#self.shots) then
        self.shots[#self.shots + 1] = Shot(self.claw.lane, 0.02, 1)
        self.claw:on_fired()
        self.muzzle = 2
        Sfx.play("fire")
    end

    if pd.buttonJustPressed(pd.kButtonB) and self.zaps_left > 0 then
        self:_superzap()
    end
end

--- First zap clears the field; the second kills only the nearest enemy.
function Game:_superzap()
    Sfx.play("zap")
    self.zap_flash = ZAP_FLASH_FRAMES

    if self.zaps_left == 2 then
        local hit = #self.enemies > 0 -- an empty field pays nothing
        for i = #self.enemies, 1, -1 do
            local e = self.enemies[i]
            self:_add_explosion(e.lane, e.depth, 10)
            table.remove(self.enemies, i)
        end
        if hit then self:_add_score(ZAP_POINTS) end
    else
        local best, best_i = nil, nil
        for i, e in ipairs(self.enemies) do
            if not best or e.depth < best.depth then best, best_i = e, i end
        end
        if best_i then
            self:_add_explosion(best.lane, best.depth, 10)
            table.remove(self.enemies, best_i)
            self:_add_score(ZAP_POINTS)
        end
    end
    self.zaps_left -= 1
end

function Game:_update_entities()
    for i = #self.explosions, 1, -1 do
        if not self.explosions[i]:update() then
            table.remove(self.explosions, i)
        end
    end

    for i = #self.enemies, 1, -1 do
        local e = self.enemies[i]
        if not e:update(self.view) then
            table.remove(self.enemies, i)
        else
            if e.wants_shot then
                e.wants_shot = false
                if #self.enemy_shots < MAX_ENEMY_SHOTS then
                    self.enemy_shots[#self.enemy_shots + 1] =
                        Shot(e.lane, e.depth, -1)
                end
            end
            if e.wants_split then
                -- Tanker reached the rim intact: burst into flippers.
                e.wants_split = false
                self:_split_enemy(i)
            end
        end
    end
end

--- Replace enemy i with its split children (cap-checked).
function Game:_split_enemy(i)
    local e = self.enemies[i]
    local children = e:split_children(self.view)
    table.remove(self.enemies, i)
    Sfx.play("flip")
    for _, c in ipairs(children) do
        self:_add_enemy(c)
    end
end

-- -------------------------------------------------------------- collisions

--- Player shots against enemies, spikes and enemy shots -- all 1-D
--- lane/depth crossing tests.
function Game:_resolve_shots()
    for i = #self.shots, 1, -1 do
        local shot = self.shots[i]
        local consumed = false

        if not shot:update() then
            table.remove(self.shots, i)
            goto continue
        end

        -- Enemies first: the nearest (shallowest) match, so a shot cannot
        -- skip past a close enemy to hit a far one in the same frame.
        local best, best_i = nil, nil
        for j, e in ipairs(self.enemies) do
            if e:is_vulnerable() and e:occupies(shot.lane)
                and shot.prev_depth <= e.depth + HIT_HALF_WINDOW
                and shot.depth >= e.depth - HIT_HALF_WINDOW then
                if not best or e.depth < best.depth then best, best_i = e, j end
            end
        end
        if best then
            self:_kill_enemy(best_i)
            consumed = true
        end

        -- Enemy shots: mutual destruction.
        if not consumed then
            for j = #self.enemy_shots, 1, -1 do
                local es = self.enemy_shots[j]
                if es.lane == shot.lane
                    and shot.depth >= es.depth - HIT_HALF_WINDOW
                    and shot.prev_depth <= es.depth + HIT_HALF_WINDOW then
                    table.remove(self.enemy_shots, j)
                    consumed = true
                    break
                end
            end
        end

        -- Spikes: shave and be consumed.
        if not consumed then
            local tip = self.tube.spike[shot.lane]
            if tip and shot.depth >= tip then
                self.tube.spike[shot.lane] = tip + SPIKE_SHAVE
                if self.tube.spike[shot.lane] > 0.98 then
                    self.tube.spike[shot.lane] = nil
                end
                -- Paid up to every lane's spike once a level. A lone spiker
                -- rebuilding its spike was an endless, riskless income.
                self.spikes_paid += 1
                if self.spikes_paid <= SPIKE_PAID_MAX then
                    self:_add_score(SPIKE_POINTS)
                end
                Sfx.play("spike")
                consumed = true
            end
        end

        if consumed then
            table.remove(self.shots, i)
        end

        ::continue::
    end
end

--- @param i number index into self.enemies
function Game:_kill_enemy(i)
    local e = self.enemies[i]

    if e.kind.splits_into then
        -- Shot tankers burst where they stand.
        self:_add_explosion(e.lane, e.depth, 8)
        self:_add_score(e.kind.points)
        self:_split_enemy(i)
        return
    end

    self:_add_explosion(e.lane, e.depth, 10)
    self:_add_score(e.kind.points)
    self:_add_popup(e.lane, e.depth, e.kind.points * self.spec.multiplier)
    Sfx.play("hit")
    table.remove(self.enemies, i)
end

--- The kill's worth, floating outward from where it happened -- the arcade's
--- own receipt.
function Game:_add_popup(lane, depth, points)
    if #self.popups >= 4 then table.remove(self.popups, 1) end
    local x, y = self.tube:lane_point(lane, math.max(0, depth), 0.5)
    local dx, dy = x - self.tube.vpx, y - self.tube.vpy
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then len = 1 end
    self.popups[#self.popups + 1] = {
        x = x, y = y,
        vx = dx / len * 0.8, vy = dy / len * 0.8 - 0.3,
        text = tostring(points), ttl = 32,
    }
end

--- Everything that can kill the claw, all integer-lane questions.
function Game:_resolve_claw_threats()
    -- Shots fly whether or not the claw can be hit; frozen through the
    -- respawn grace they would hang mid-tube and fill MAX_ENEMY_SHOTS.
    for i = #self.enemy_shots, 1, -1 do
        if not self.enemy_shots[i]:update() then
            table.remove(self.enemy_shots, i)
        end
    end

    if not self.claw:is_vulnerable() then return end
    local lane = self.claw.lane

    -- Enemy contact at the rim.
    for _, e in ipairs(self.enemies) do
        if e:occupies(lane) and e.depth <= RIM_KILL_DEPTH then
            self:_kill_claw()
            return
        end
    end

    -- Enemy shots crossing the rim.
    for i = #self.enemy_shots, 1, -1 do
        local es = self.enemy_shots[i]
        if es.lane == lane and es.depth <= RIM_KILL_DEPTH then
            table.remove(self.enemy_shots, i)
            self:_kill_claw()
            return
        end
    end

    -- Pulsed lanes.
    if self.view.pulsing then
        for _, e in ipairs(self.enemies) do
            if e.kind.name == "pulsar" and e.lane == lane
                and e.depth < PULSAR_LETHAL_DEPTH then
                self:_kill_claw()
                return
            end
        end
    end
end

function Game:_kill_claw()
    Sfx.play("death")
    self:_add_explosion(self.claw.lane, 0, 18)
    self.fragments = self.claw:make_fragments()
    self.shake = 8
    self.lives -= 1
    self.enemy_shots = {}

    if self.lives <= 0 then
        self.was_record = self.high_score:record(self.score)
        self.state = STATE_GAME_OVER
        self:_enter_game_over_attract()
        return
    end

    self.claw.invuln = CLAW_INVULN_FRAMES
end

--- Reuse whatever is on the field as the game-over backdrop cast.
function Game:_enter_game_over_attract()
    -- a superzap flash that was still running must not leave the screen inverted
    self.zap_flash = 0
    pd.display.setInverted(false)
    self.attract = self.enemies
    self.enemies = {}
    self.title_t = 0
    self.shake = 0
end

-- ------------------------------------------------------------------- warp

function Game:_update_warp()
    self.claw:update()
    self.view.claw_lane = self.claw.lane

    -- Ease-in: slow launch, full tilt by the end.
    local t = self.warp_cam
    self.warp_cam += (0.4 + 0.6 * t) / WARP_FRAMES * 1.4

    -- Shots still fire and shave spikes ahead -- the warp is flown, not
    -- watched.
    if pd.buttonIsPressed(pd.kButtonA) and self.claw:can_fire(#self.shots) then
        self.shots[#self.shots + 1] = Shot(self.claw.lane, self.warp_cam + 0.05, 1)
        self.claw:on_fired()
        Sfx.play("fire")
    end
    for i = #self.shots, 1, -1 do
        local shot = self.shots[i]
        if not shot:update() then
            table.remove(self.shots, i)
        else
            local tip = self.tube.spike[shot.lane]
            if tip and shot.depth >= tip then
                -- shot down to the rim, a spike is gone
                tip = tip + SPIKE_SHAVE
                self.tube.spike[shot.lane] = tip <= 0.98 and tip or nil
                self:_add_score(SPIKE_POINTS)
                Sfx.play("spike")
                table.remove(self.shots, i)
            end
        end
    end

    -- A spike in the claw's lane at camera depth is a hull strike: lose a
    -- life and re-fly the warp. Completion is never revoked.
    local tip = self.tube.spike[self.claw.lane]
    if tip and self.warp_cam >= tip then
        Sfx.play("death")
        self.lives -= 1
        self.warp_cam = 0
        self.shots = {}
        for lane, s in pairs(self.tube.spike) do
            s = s + WARP_DEATH_SHAVE
            self.tube.spike[lane] = s <= 0.98 and s or nil
        end
        if self.lives <= 0 then
            self.was_record = self.high_score:record(self.score)
            self.state = STATE_GAME_OVER
            self:_enter_game_over_attract()
        end
        return
    end

    if self.warp_cam >= 1 then
        self.level += 1
        self:_setup_level()
    end
end

-- ------------------------------------------------------------------- draw

function Game:_draw_playing()
    if self.zap_flash and self.zap_flash > 0 then
        self.zap_flash -= 1
        pd.display.setInverted(self.zap_flash % 2 == 0)
        if self.zap_flash == 0 then pd.display.setInverted(false) end
    end

    -- Screen shake on death: the whole scene, HUD included, jolts.
    if self.shake > 0 then
        self.shake -= 1
        local jolt = ({ 2, -2, 1, -2, 2, -1, 1, 0 })[self.shake + 1] or 0
        gfx.setDrawOffset(jolt, -jolt)
    else
        gfx.setDrawOffset(0, 0)
    end

    self.tube:draw_background()
    gfx.setColor(gfx.kColorWhite)

    self.tube:fill_lane(self.claw.lane)
    self.tube:draw_lane_highlight(self.claw.lane)
    self:_draw_twinkle()
    self:_draw_spikes(0)

    for _, e in ipairs(self.enemies) do e:draw(self.view) end
    for _, s in ipairs(self.shots) do s:draw(self.tube) end
    for _, s in ipairs(self.enemy_shots) do s:draw(self.tube) end
    for _, x in ipairs(self.explosions) do x:draw() end

    self:_draw_fragments()
    self.claw:draw()
    self:_draw_muzzle()
    self:_draw_popups()
    Hud.draw(self)

    if DEBUG_PERF then
        gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
        pd.drawFPS(4, SCREEN_HEIGHT - 34)
        gfx.drawText(#self.enemies .. "e", 40, SCREEN_HEIGHT - 36)
        gfx.setImageDrawMode(gfx.kDrawModeCopy)
    end
end

--- Six of the baked stars re-drawn live on a blink cycle: a sky that moves.
function Game:_draw_twinkle()
    for i = 1, 6 do
        local s = self.stars[i]
        if (self.view.frame + s.phase) % 37 < 26 then
            gfx.fillRect(s.x, s.y, 1, 1)
        end
    end
end

--- The claw's death tumble.
function Game:_draw_fragments()
    for i = #self.fragments, 1, -1 do
        local f = self.fragments[i]
        f.ttl -= 1
        if f.ttl <= 0 then
            table.remove(self.fragments, i)
        else
            f.x1 += f.vx f.y1 += f.vy
            f.x2 += f.vx f.y2 += f.vy
            -- Spin about the midpoint.
            local mx, my = (f.x1 + f.x2) / 2, (f.y1 + f.y2) / 2
            local c, s = math.cos(f.spin), math.sin(f.spin)
            local ax, ay = f.x1 - mx, f.y1 - my
            f.x1, f.y1 = mx + ax * c - ay * s, my + ax * s + ay * c
            local bx, by = f.x2 - mx, f.y2 - my
            f.x2, f.y2 = mx + bx * c - by * s, my + bx * s + by * c
            gfx.drawLine(f.x1, f.y1, f.x2, f.y2)
        end
    end
end

--- One-frame burst at the cannon.
function Game:_draw_muzzle()
    if self.muzzle <= 0 then return end
    self.muzzle -= 1
    local x, y = self.tube:lane_point(self.claw.lane, 0.02, 0.5)
    gfx.fillCircleAtPoint(x, y, 3)
end

--- Floating kill receipts.
function Game:_draw_popups()
    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    for i = #self.popups, 1, -1 do
        local p = self.popups[i]
        p.ttl -= 1
        if p.ttl <= 0 then
            table.remove(self.popups, i)
        else
            p.x += p.vx
            p.y += p.vy
            if p.ttl % 3 > 0 then
                local w = gfx.getTextSize(p.text)
                gfx.drawText(p.text, math.max(2, math.min(398 - w, p.x)), math.max(2, p.y))
            end
        end
    end
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
end

--- Spikes: a coiled zigzag from the pit to the tip, with a tip dot -- reads
--- as something grown rather than a stray line, and stays legible as the
--- warp's hazard.
--- @param cam number
function Game:_draw_spikes(cam)
    local tube = self.tube
    for lane, tip in pairs(tube.spike) do
        if tip >= cam then
            local d = tip
            local lx, ly = tube:lane_point(lane, tip, 0.5, cam)
            local side = 1
            while d < 1 do
                local nd = math.min(d + 0.07, 1)
                local qx, qy = tube:lane_point(lane, nd, 0.5 + side * 0.06, cam)
                gfx.drawLine(lx, ly, qx, qy)
                lx, ly, d, side = qx, qy, nd, -side
            end
            local tx, ty = tube:lane_point(lane, tip, 0.5, cam)
            gfx.fillCircleAtPoint(tx, ty, 2)
        end
    end
end

function Game:_draw_warp()
    gfx.setDrawOffset(0, 0)      -- a death shake may still have been running
    gfx.clear(gfx.kColorBlack)
    gfx.setColor(gfx.kColorWhite)

    self.tube:draw_lines(self.warp_cam)
    self:_draw_spikes(self.warp_cam)

    -- The claw and its lit lane ride at camera depth, glued to the visible
    -- tube for the whole flight.
    self.tube:draw_lane_highlight(self.claw.lane, self.warp_cam)
    self.claw:draw(self.warp_cam)
    for _, s in ipairs(self.shots) do s:draw(self.tube, self.warp_cam) end

    Hud.draw(self)
end

--- The next tube flies in from a point under the level banner, with the claw
--- riding its rim the whole way.
function Game:_draw_intro()
    gfx.clear(gfx.kColorBlack)
    gfx.setColor(gfx.kColorWhite)

    local zoom = 0.15 + 0.85 * (self.intro_t / INTRO_FRAMES)
    self.tube:set_zoom(zoom)
    self.tube:draw_lines(0)
    self.tube:draw_lane_highlight(self.claw.lane)
    self.claw:draw()

    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    local name = self.spec.shape.name
    local text = "Level " .. self.level .. "  -  "
        .. name:sub(1, 1):upper() .. name:sub(2)
    local w = gfx.getFont():getTextWidth(text)
    gfx.drawText(text, (SCREEN_WIDTH - w) // 2, 8)
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
end
