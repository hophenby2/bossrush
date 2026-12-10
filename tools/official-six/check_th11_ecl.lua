-- 原始ECL与正式VM/发射器联调；动画中断在本检查只记录，不代表游戏画面验收。
local ffi=require('ffi')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/11/emitters.lua')
local data=dofile('mod/GAME/original/11/ecl/stage01.lua')
local loops={8,8,14,16}
local columns={4,4,4,8}
for difficulty=0,3 do
    local frame,records,interrupts=0,{},{}
    local g=G.new({difficulty_index=difficulty,position=function()return{x=0,y=128,z=0}end,
        emit=function(r)
            local snapshot=ffi.new(G.Record);ffi.copy(snapshot,r,ffi.sizeof(r))
            records[#records+1]={frame=frame,record=snapshot}
        end})
    local vm=V.new(data,'Boss1At1',{difficulty=2^difficulty,command=function(v,row)
        if G.command(g,v,row) then return true end
        if row.op==269 then interrupts[#interrupts+1]={frame=frame,slot=V.read(v,row.args[1],'i')};return true end
        error('联调遇到未实现指令：'..row.op)
    end},{{kind='f',value=V.f32(.7853982)},{kind='f',value=V.f32(-.06544985)}})
    for t=0,100 do frame=t;if not V.tick(vm) then break end end
    assert(vm.done and frame==8+2*loops[difficulty+1],'实际ECL等待或循环时序不同')
    assert(#records==2*loops[difficulty+1] and #interrupts==1 and interrupts[1].frame==0)
    local bullets=0
    for n,event in ipairs(records) do
        local r=event.record
        assert(event.frame==7+n,'实际ECL发射时间不同')
        assert(r.count0==columns[difficulty+1] and r.count1==1 and r.type==1 and r.subtype==6)
        assert(r.position.x==8 and r.position.y==96 and r.value20==24)
        for row=0,r.count1-1 do for column=0,r.count0-1 do
            local p=G.geometry(r,column,row,1.25)
            assert(p.x==p.x and p.y==p.y and p.angle==p.angle and p.speed>0)
            bullets=bullets+1
        end end
    end
    assert(bullets==2*loops[difficulty+1]*columns[difficulty+1])
    print(string.format('TH11 Boss1At1 难度%d：%d原作帧、%d发射事件、%d出生状态',difficulty,frame,#records,bullets))
end
