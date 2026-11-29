-- 覆盖查询改为共享函数后，保留绑定、出生雾、旋转范围和进入/离开行为。
local runtime=arg[1] or 'mod/GAME/th39/runtime.lua'
arg={'th39-cover-query'}
local f=assert(io.open('tools/check_stage.lua','rb'));local src=f:read('*a');f:close()
local popen=io.popen;io.popen=function()return nil end
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
io.popen=popen
local R=dofile(runtime)
local function upvalue(fn,key)
    for i=1,100 do local name,value=debug.getupvalue(fn,i)
        if not name then break end;if name==key then return value end
    end
end
local field=assert(upvalue(R.tick,'field') or upvalue(assert(upvalue(R.tick,'stepEmitter')),'field'))
local checks=0
local function check(bound,circle,degree,mist,age,sourceAge,missing,inside)
    local b,source={alive=true},{alive=true}
    local s={fx=0,fy=0,layerid=0,parentid=2,Cover=true,Mist=mist,age=age,alpha=0,wscale=0,hscale=0}
    local center={fx=0,fy=0,Mist=true,age=sourceAge}
    local bucket={members={[b]=s}}
    local layer={[2]=bucket}
    if not missing then layer[1]={members={[source]=center}}end
    local c={visual=true,offsetx=0,offsety=0,bullets={[b]=s},parents={[0]=layer}}
    local o={kind='cover',parentid=0,type=1,controlid=3,bindid=bound and 1 or -1,
        x=0,y=0,halfw=10,halfh=20,Circle=circle,degree=degree,Sonevents=function()end}
    field(o,c,1)
    assert((s.covers and s.covers[o]~=nil or false)==inside,'覆盖查询进入条件改变')
    if inside then
        assert(s.maskEntered==1 and #s.coverOrder==1,'覆盖进入状态不正确')
        field(o,c,2);assert(#s.coverOrder==1,'重复查询重复挂载覆盖事件')
        s.fx=100;field(o,c,3)
        assert(s.covers[o]==nil and #s.coverOrder==0,'离开范围后没有解除覆盖')
    end
    checks=checks+1
end
for _,circle in ipairs({false,true})do for _,degree in ipairs({0,90})do
    check(false,circle,degree,false,20,20,false,true)
    check(false,circle,degree,true,15,20,false,false)
    check(false,circle,degree,true,16,20,false,true)
    check(true,circle,degree,false,20,15,false,true)
    check(true,circle,degree,false,20,14,false,false)
    check(true,circle,degree,false,20,20,true,false)
end end
print('PASS 覆盖查询 '..checks..' 组绑定/缺失来源、旋转矩形/椭圆、出生雾、透明辅助弹及进入/离开边界')
