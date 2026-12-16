-- Windows 主程序导出的 FFI、原始关卡数据、触控和弹池回调。Sub 中同时提交画面及声音。
local base='mod/GAME/original/ssg/'
local E=dofile(base..'engine.lua')
local A=E.practice.api
local Audio=dofile(base..'audio.lua')
local function run(read,render)
    local lib=A.library()
    assert(A.ffi.os=='Windows' and lib==A.ffi.C,'请在内嵌秋霜玉的 Windows 主程序内运行')
    local function bytes(index)
        return assert(read(string.format('Resources/SSG/data/%02d.bin',index)))
    end
    local calls=0
    local move=A.ffi.cast('BRSSG_MOVE',function(m)
        if m.phase==1 then calls=calls+1 end
    end)
    for _,stage in ipairs({1,2,3,4,5,6,131})do
        local extra=stage==131
        A.begin(lib,bytes(extra and 24 or stage-1),bytes(extra and 25 or stage+5),
            bytes(extra and 26 or stage+11),stage,extra and 2 or 3,0,1)
        local e={name='ssg-test',pool='stage',textures={},options={},services={},lib=lib,
            ticks=0,renders=0,host_frame=0,stage=stage}
        lib.BRSSG_SetMove(move)
        if render then Audio.start(e)end
        for n=1,600 do
            assert(not E.step(e,80,true))
            if render and (n==120 or n==600)then
                e.host_frame=n
                for layer=0,2 do E.draw(e,layer)end
                assert(e.command_count>0)
            end
        end
        local state=lib.BRSSG_State()[0]
        local x=state.x
        lib.BRSSG_StepTouch(64,1,96,0)
        assert(state.x==x+96,'VIVIT 拖动没有进入原作移动')
        lib.BRSSG_Step(64,1)
        assert(state.x==x+96,'触控增量泄漏到下一帧')
        lib.BRSSG_SetMove(nil)
        if render then
            Audio.stop(e)
            for _,name in pairs(e.textures)do RemoveResource(e.pool,1,name)end
            if e.white then RemoveResource(e.pool,1,e.white)end
        end
        lib.BRSSG_Stop()
    end
    move:free();assert(calls>0,'未收到原作弹池回调')
    return calls
end
jit.off(run,true)
return run
