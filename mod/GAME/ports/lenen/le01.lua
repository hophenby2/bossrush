-- Le01 1.20a. Coordinates are playfield-local, y down. All clocks and pool indices start at 0.
-- Numerical subset only. Bindings to a scene require the original lifecycle and resource data.
local bit = require('bit')
local box = require('ffi').new('float[1]')
local function f(x)
    box[0] = x
    return box[0]
end

local M = {}
local pi = 3.141592653589 -- 0x847b30
local floor, ceil, sin, cos = math.floor, math.ceil, math.sin, math.cos
local band, bor, bxor, shl, shr = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift

-- DxUseCLib.cpp srandMT / generateMT_C and DxSystemWin.cpp NS_GetRand.
-- The seed expansion is different from the usual MT19937 init_genrand.
function M.random(seed)
    local mt, k = {}, 624
    for i = 0, 623 do
        local upper = band(seed, 0xffff0000)
        seed = bit.tobit(69069 * seed + 1)
        mt[i] = bor(upper, shr(seed, 16))
        seed = bit.tobit(69069 * seed + 1)
    end
    return function(maximum)
        if k == 624 then
            for i = 0, 623 do
                local y = bor(band(mt[i], 0x80000000), band(mt[(i+1)%624], 0x7fffffff))
                mt[i] = bxor(mt[(i+397)%624], shr(y, 1), band(y, 1) == 1 and 0x9908b0df or 0)
            end
            k = 0
        end
        local x = mt[k]
        k = k + 1
        x = bxor(x, shr(x, 11))
        x = bxor(x, band(shl(x, 7), 0x9d2c5680))
        x = bxor(x, band(shl(x, 15), 0xefc60000))
        x = bxor(x, shr(x, 18))
        if x < 0 then x = x + 4294967296 end
        return floor(x * (maximum + 1) / 4294967296)
    end
end

-- 0x4c8d60 reuses the first free slot. Index parity affects the turn on the first spell.
local function spawn(s, x, y, angle, speed, color, kind, phase, scale, flag)
    local i = s.free
    while s.shots[i] do i = i + 1 end
    s.free = i + 1
    if i > s.last then s.last = i end
    s.shots[i] = {x=x, y=y, age=0, angle=angle, speed=speed, color=color, kind=kind, phase=phase,
                  scale=scale or 1, flag=flag or 0}
end

-- 0x4c8ea0 and 0x42c950. The active attacks use the primary angle, no vector offset
-- and no grace period. Round each single-precision instruction before accumulating.
local function advance(s)
    for i = 0, s.last do
        local b = s.shots[i]
        if b then
            b.x = f(b.x + f(f(cos(b.angle)) * b.speed))
            b.y = f(b.y + f(f(sin(b.angle)) * b.speed))
            b.age = b.age + 1
            if b.x < -50 or b.y < -50 or b.x > 434 or b.y > 498 then
                s.shots[i] = nil
                if i < s.free then s.free = i end
            end
        end
    end
    while s.last >= 0 and not s.shots[s.last] do s.last = s.last - 1 end
end

-- 0x42f350 selects a point. 0x42f240 stores the curve and 0x42f470 updates it
-- before the next attack tick. The last sample is at duration - 1.
local function move(s)
    for _ = 1, 1000 do
        local a = s.rand(10000) * (2*pi) / 10000 - pi
        local x, y = s.x + 100*cos(a), s.y + 100*sin(a)
        if x >= 30 and x <= 354 and y >= 50 and y <= 120 then
            local dx, dy = f(s.x-f(x))*2, f(s.y-f(y))*2
            s.motion = {t=0, x=s.x, y=s.y, vx=f(dx/80), vy=f(dy/80),
                        ax=f(dx/6400), ay=f(dy/6400)}
            return
        end
    end
end

local function update_motion(s)
    local m = s.motion
    if not m then return end
    local t = m.t
    s.x = f(m.x - (t*m.vx - m.ax*0.5*t*t))
    s.y = f(m.y - (t*m.vy - m.ay*0.5*t*t))
    m.t = t + 1
    if m.t >= 80 then s.motion = nil end
end

local function aim(s)
    return f(math.atan2(f(s.py - s.y), f(s.px - s.x)))
end

-- 0x433390
local side = {pi, -pi, 3*pi/4, -3*pi/4, pi/4, -pi/4}
local function opening(s)
    local t, d = s.tick % 250, s.difficulty
    if t == 170 then move(s) end
    if t == 100 then
        local n = d + 4
        local a = aim(s) - pi/n
        for i = 0, n-1 do
            spawn(s, s.x, s.y, pi/floor(n/2)*i + a, 3.5, 1, 12, 0, 1, 1)
        end
    end
    if s.tick % (17 - 3*d) == 0 then
        for i = 0, s.last do
            local b = s.shots[i]
            if b and b.phase == 0 then
                for j = 1, 6 do
                    local v = f(f(s.rand(10000)/10000 - 0.5) + 1)
                    spawn(s, b.x, b.y, b.angle+side[j], v, 5, 8, 1)
                end
            end
        end
    end
    if t >= 150 and t % (4-d) == 0 then
        for i = 0, 1 do
            local angle = (t-150)*(2*pi/15) + pi/15 + i*pi + aim(s)
            for j = 0, d do
                spawn(s, s.x, s.y, angle, j+91.5, 6, 12, 2)
            end
        end
    end
    for i = 0, s.last do
        local b = s.shots[i]
        if b and b.phase == 2 and b.age < 3 then b.speed = f(b.speed-30) end
    end
end

local function jitter(rand)
    local offset = rand(10000)*10/10000 - 5
    return offset < 0 and ceil(offset) or floor(offset)
end

-- 0x434190. Angles use doubles, speed and position use singles.
local function blind(s)
    local t, d, rand = s.tick % 300, s.difficulty, s.rand
    if t >= 200 and s.tick % (7-d) == 0 then
        local base, n = aim(s), d + 4
        for i = 0, n-1 do
            local x = f(s.x + jitter(rand))
            local y = f(s.y + jitter(rand))
            local a = base + (rand(10000)*(pi/40)/10000 - pi/80) - n*(pi/13)*0.5 + i*(pi/13)
            local v = f(f(f(rand(10000)/10000 - 0.5) + 1.5) - f(0.3))
            spawn(s, x, y, a, f(f(d*f(0.1))+v), 0, 3, 2)
        end
    end
    if t <= 100 then
        for i = 0, d do
            local a = t*(pi/10) + (rand(10000)*(pi/5)/10000 - pi/10)
                      - (d+1)*(pi/40)*0.5 + i*(pi/20)
            local v = f(f(rand(10000)*2/10000 - 1) + 10)
            spawn(s, s.x, s.y, a, v, 0, 8, 0)
        end
    end
    for i = 0, s.last do
        local b = s.shots[i]
        if b and b.phase ~= 1 then
            if b.phase == 0 then
                if b.age < 20 then b.speed = math.max(0, f(b.speed - f(0.6))) end
                if b.age == 100 then
                    local v = f(f(rand(10000)*f(1.2))/10000 - f(0.6))
                    b.speed = f(f(d*f(0.1)) + f(f(v + f(1.6)) - f(0.3)))
                    b.color = 7
                    b.angle = b.angle + (i%2 == 0 and pi/2 or -pi/2)
                end
            elseif b.age == 50 then
                b.color = 7
            end
            if b.y >= 250 + d*30 then
                b.color, b.phase = rand(5)+1, 1
            end
        end
    end
end

-- 0x434bf0
local function fans(s)
    local t, d = s.tick % 360, s.difficulty
    if s.tick % 180 == 170 then move(s) end
    if t % 90 == 0 then
        local step = t < 180 and pi/60 or (t == 180 and pi/30 or pi/20)
        local offset = aim(s) - step*2
        local even = t%180 == 0
        for i = 0, even and 3 or 4 do
            local a = i*step + offset
            if even then a = a + step*0.5 end
            for j = 0, 2*d+3 do
                spawn(s, s.x, s.y, a, j*0.125+3, 6, 12, 0)
            end
        end
    elseif t%90 == 5 or t%90 == 55 then
        local n = (d+1)*10
        local first = t%90 == 5
        local wave = first and cos or sin
        local base = aim(s) - (first and 0 or pi/10)
        for i = 0, n-1 do
            local a = 2*pi/n*i + base
            local speed = f(f(wave(i*(pi/5))) + 2)
            for j = 0, 2 do
                spawn(s, s.x, s.y, a, f(speed+f(j/3)), j+3, 8, 0)
            end
        end
    end
end

-- 0x435cd0
local function snake(s)
    local t, d, rand = s.tick, s.difficulty, s.rand
    if t%325 == 0 then
        local first = t%650 == 0
        local a = aim(s) + (first and pi/9 or -pi/9) - pi/4
        for i = 0, 2 do
            spawn(s, s.x, s.y, a+i*(pi/4), 0, 6, 12, first and 0 or 2, 1, 1)
        end
    end
    for i = 0, s.last do
        local b = s.shots[i]
        if b and b.phase ~= 1 and b.age < 200 then
            b.speed = f(b.speed + f(0.03))
            b.angle = b.angle + (b.phase == 0 and pi/50 or -pi/50)
        end
    end
    for i = 0, s.last do
        local b = s.shots[i]
        if b and b.phase ~= 1 then
            if t%(17-4*d) == 0 then
                for j = 1, 6 do
                    local offset = j <= 2 and pi/2 or (j <= 4 and 3*pi/4 or pi/4)
                    local a = b.angle + (j%2 == 1 and offset or -offset)
                    local v = f(f(f(rand(10000)*f(0.2))/10000 - f(0.1)) + 1)
                    spawn(s, b.x, b.y, a, v, j <= 2 and 4 or 5, 15, 1)
                end
            end
            if t%2 == 0 and b.age > 160 then
                for j = 0, 2 do
                    local color = rand(6)
                    local a = b.angle + pi - pi/25 + j*(pi/25) + (rand(10000)*(pi/25)/10000 - pi/50)
                    local v = f(f(rand(10000)/10000 - 0.5) + 2)
                    spawn(s, b.x, b.y, a, v, color, 8, 1)
                end
            end
        end
    end
end

-- 0x436dd0
local function rings(s)
    local d, rand = s.difficulty, s.rand
    if s.tick%50 == 0 then
        local n, spread = (d+2)*20, 2*pi/(15*d+55)*0.5
        for i = 0, n-1 do
            local a = 2*pi/n*i + (rand(10000)*spread*2/10000 - spread)
            local speed = f(f(rand(10000)*2/10000 - 1) + 10)
            spawn(s, s.x, s.y, a, speed, 7, 12, 2, 0)
        end
    end
    for i = 0, s.last do
        local b = s.shots[i]
        if b then
            if b.age < 20 then
                b.speed = math.max(0, f(b.speed - f(0.6)))
            elseif b.age == 20 then
                local base = f(f(rand(10000)*2/10000 - 1) + 2)
                b.speed = f(f(d*f(0.1)) + f(base-f(0.3)))
                b.color, b.scale = 6, 1
                b.angle = b.angle + (i%2 == 0 and pi/2 or -pi/2)
            end
        end
    end
end

-- 0x437340. Both distance tests use a strict comparison. The swept test
-- in 0x42f0c0 cannot trigger here (max speed 17, minimum diameter 80).
local function near(b, x, y, squared)
    local dx, dy = b.x - x, b.y - y
    return dx*dx + dy*dy < squared
end

local function imperceptible(s)
    local t, d, rand = s.tick % 100, s.difficulty, s.rand
    if s.tick%180 == 170 then move(s) end
    if s.tick < 51 then return end
    if t%2 == 0 then
        local start = t <= 50 and 10 or 25
        local v = f(f((t <= 50 and t or t-50)/5) + 0.5)
        for i = 0, 12 do
            spawn(s, i*30+start, 0, pi/2, v, 7, 8, 1, 0, 1)
        end
    end
    if t%(55-d*10) == 0 then
        for i = 1, d*7+19 do
            local a = rand(10000)*(4*pi)/10000 - 2*pi
            local v = f(f(rand(10000)*4/10000 - 2) + 15)
            spawn(s, s.x, s.y, a, v, 1, 12, 2)
        end
    end
    local r2 = ((7-d)*20)^2
    for i = 0, s.last do
        local b = s.shots[i]
        if b and b.phase == 2 then
            if b.age < 8 then
                b.speed = math.max(0, f(b.speed - 0.5))
            elseif b.age == 8 then
                local v = f(f(rand(10000)/10000 - 0.5) + 2)
                b.speed = f(f(d*f(0.2)) + f(v-f(0.6)))
                b.angle = b.angle + (i%2 == 0 and pi/2 or -pi/2)
            end
            if near(b, s.px, s.py, r2) then
                b.color, b.scale = 3, 1
            elseif near(b, s.x, s.y, r2) then
                b.color, b.scale = 1, 1
            else
                b.color, b.scale = 7, 0
            end
        elseif b then
            if near(b, s.px, s.py, r2) then
                s.shots[i] = nil
                if i < s.free then s.free = i end
            else
                b.color = near(b, s.x, s.y, r2) and -1 or 7
            end
        end
    end
end

local attacks = {[0]=opening, [1]=blind, [2]=fans, [3]=snake, [4]=rings, [5]=imperceptible}

function M.new(slot, difficulty, rand, x, y)
    assert(attacks[slot], 'unsupported Le01 stage 1 slot')
    assert(difficulty >= 0 and difficulty <= 3 and difficulty == floor(difficulty))
    return {tick=0, attack=attacks[slot], difficulty=difficulty, rand=rand,
            x=f(x), y=f(y), shots={}, last=-1, free=0}
end

function M.step(s, player_x, player_y)
    s.px, s.py = f(player_x), f(player_y)
    update_motion(s)
    s.attack(s)
    advance(s)
    s.tick = s.tick + 1
end

return M
