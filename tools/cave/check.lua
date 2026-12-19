-- 单次批量覆盖三种模式，不读写玩家目录。
local C=dofile('mod/GAME/cave/catalog.lua')
local M=dofile('mod/GAME/cave/model.lua')
local filter=arg[1] or ''
local passed,failed=0,0
local function check(f)
    local late={steam_144=1250,steam_192=2550,steam_224=1900}
    local frames=tonumber(arg[2]) or (f.key=='steam_144' and 13500 or 3700)
    local start=tonumber(arg[3]) or late[f.key] or (f.ver=='steam' and 1100 or 650)
    local s=M.new(f,42)
    local peak,body,targets,rate,hit,missing,drawn=0,0,0,1,0,{},0
    local index=s.art or dofile('mod/GAME/cave/'..f.ver..'/art.lua')
    local function tile(r)
        if not r then return end
        if not index[r.id] then missing[r.id]=true end
    end
    local ok,err=pcall(function()
        for i=1,frames do
            M.step(s,(120+math.floor(80*math.sin(i/80)))*65536,40*65536)
            peak=math.max(peak,s.count)
            body=math.max(body,#s.body)
            targets=math.max(targets,#s.targets)
            rate=math.max(rate,s.rate)
            for _,r in ipairs(s.body) do tile(r) end
            for _,b in pairs(s.shots) do
                tile(b.sprite)
                if b.active and b.sprite then assert(index[b.sprite.id],('敌弹缺图 %x'):format(b.sprite.id)) end
                if b.sprite then drawn=drawn+1 end
            end
            if s.done then break end
            if i>=start and i%6==0 and s.targets[1] then
                hit=hit+1
                M.damage(s,s.targets[(hit-1)%#s.targets+1],32768)
            end
        end
    end)
    local n=0
    for _ in pairs(missing) do n=n+1 end
    print(f.key,s.t,body,targets,peak,drawn>0 and '图' or '-',hit,rate,n,s.done and '结束' or '-',ok and '' or tostring(err)..(' %x'):format(s.vm.last or 0))
    if os.getenv('CAVE_DETAIL') then
        for id in pairs(missing) do io.write(('%x '):format(id)) end
        print()
        for id,count in pairs(s.external) do io.write(('%x:%d '):format(id,count)) end
        print()
        local W=s.vm.W
        for a,d in pairs(s.works) do print(('%x %x %x'):format(a,d.addr,d.size)) end
        print(('主控 %x %x'):format(W(s.first+64),W(s.first+68)))
    end
    io.flush()
    assert(ok,err)
    if not arg[2] then
        assert(s.done,'超出本次检查帧数')
        assert(body>0 and targets>0 and drawn>0 and hit>0,'缺少本体、受弹判定、发弹图形或注入伤害')
    end
end
for level=102,104 do
    for _,f in ipairs(C.levels[level].rows) do
        if f.key:find(filter) and f.key~='v15_216' then
            local ok,msg=pcall(check,f)
            if not ok then failed=failed+1 print(f.key,msg) else passed=passed+1 end
            collectgarbage()
        end
    end
end
assert(passed+failed>0,'没有匹配的新战斗，原三管请运行 tools/futari15/check.lua')
assert(failed==0,('未通过 %d 场'):format(failed))
print('通过',passed)
