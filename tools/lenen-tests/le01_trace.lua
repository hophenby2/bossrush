-- Stream one little-endian frame at a time to check_le01.py. No game resources or host state.
local ffi = require('ffi')
local le01 = dofile('mod/GAME/ports/lenen/le01.lua')
local slot, difficulty, seed, ticks = tonumber(arg[1]), tonumber(arg[2]), tonumber(arg[3]), tonumber(arg[4])
local random = le01.random(seed)
local frame = ffi.new('struct {float x, y; int count, draws;}')
local shots = ffi.new('struct {double angle; float x, y, speed; int age, color, kind, phase, slot; float scale; int flag;}[2000]')
local draws = ffi.new("uint32_t[4096]")
local function rand(maximum)
    local value = random(maximum)
    local i = frame.draws*2
    assert(i+1 < 4096)
    draws[i], draws[i+1] = maximum, value
    frame.draws = frame.draws + 1
    return value
end

local state = le01.new(slot, difficulty, rand, 192, 112)
for t = 0, ticks-1 do
    frame.draws = 0
    le01.step(state, 32 + math.abs(t%640-320), 400 - math.abs(t%160-80))
    local n = 0
    for i = 0, state.last do
        local b = state.shots[i]
        if b then
            assert(n < 2000)
            local dst = shots[n]
            dst.angle, dst.x, dst.y, dst.speed = b.angle, b.x, b.y, b.speed
            dst.age, dst.color, dst.kind, dst.phase, dst.slot = b.age, b.color, b.kind, b.phase, i
            dst.scale, dst.flag = b.scale, b.flag
        n = n + 1
        end
    end
    frame.x, frame.y, frame.count = state.x, state.y, n
    io.write(ffi.string(frame, ffi.sizeof(frame)), ffi.string(draws, frame.draws*8),
             ffi.string(shots, n*ffi.sizeof(shots[0])))
end
