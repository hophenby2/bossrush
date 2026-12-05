-- 跑正式神说脚本，核对自机静止时四轮六边形；弹速词条不能扭曲不可见母弹的轨迹。
arg={'th38-light-hexagons'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
local cut=assert(source:find('if path == "--all" then',1,true))
assert(loadstring(source:sub(1,cut-1)))()
local R=dofile('mod/GAME/th38/runtime.lua')
R.actor=dofile('mod/GAME/th38/actor.lua')
player.x,player.y=0,-70
local function trace(rate)
    math.randomseed(1)
    RogueAffixes={bulletRate=rate}
    local c=R.controller({_live=true,x=0,y=100,hp=15000},'L/stage5/boss2/6')
    local events,warning
    for _,e in ipairs(R.patterns[c.key].items) do
        if e.name=='core1.txt' then events=e.sonEvents end
        if e.name=='yujing1_line.txt' then warning=e.sonEvents end
    end
    local waves,seen={},{}
    for _=1,4570 do
        R.step(c)
        for _,s in ipairs(c.entities) do
            if s.events==warning and c.time>s.birth and s.age<198 then
                local px,py=R.player()
                local expected=math.deg(math.atan2(py-s.y,px-s.x))+90
                assert(math.abs((s.rotation-expected+180)%360-180)<1e-5,
                    '预警自机狙的-99999被提前加90破坏，或重复添加旋转偏移')
            end
            if s.events==events and not seen[s.birth] then
                local wave=math.floor(s.birth/1440)+1
                waves[wave]=waves[wave] or {}
                -- 一次出生的两颗对称母弹均参与轮廓，不保存可回收状态表的长期引用。
                for _,other in ipairs(c.entities) do if other.events==events and other.birth==s.birth then
                    waves[wave][#waves[wave]+1]={state=other,birth=other.birth,points={}}
                end end
                seen[s.birth]=true
            end
        end
        for _,rows in ipairs(waves) do for _,row in ipairs(rows) do
            if c.time<=row.birth+120 then
                row.points[#row.points+1]={row.state.x,row.state.y}
            end
        end end
    end
    local paths={}
    for i,rows in ipairs(waves) do
        paths[i]={}
        for _,row in ipairs(rows) do for _,p in ipairs(row.points) do paths[i][#paths[i]+1]=p end end
        assert(#rows==2 and #paths[i]>=240,'未覆盖完整的自机周围六边形：'..i)
    end
    assert(#paths==4,'未覆盖四轮六边形')
    R.clear(c)
    return paths
end
local reference=trace(1)[1]
for _,rate in ipairs({1,.8,1.2}) do
    local paths=trace(rate)
    for wave,points in ipairs(paths) do for _,p in ipairs(points) do
        local nearest=math.huge
        for _,q in ipairs(reference) do nearest=math.min(nearest,(p[1]-q[1])^2+(p[2]-q[2])^2) end
        assert(nearest*48^2<.01^2,('弹速%s下第%d轮六边形偏离原轨迹%.3f像素'):format(rate,wave,math.sqrt(nearest)*48))
    end end
end
RogueAffixes=nil
print('PASS 神说连续四轮六边形、慢枪手/快枪手下的母弹轨迹重合')
