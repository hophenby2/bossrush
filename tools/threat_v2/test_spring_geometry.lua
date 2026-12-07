-- 使用真实春雪运行库查表及sweptHit，检查type0、分数弹型和椭圆扫掠。
arg={'spring-capture-geometry'}
local f=assert(io.open('tools/check_stage.lua','rb'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
local R=dofile('mod/GAME/th37/runtime.lua');TH37={runtime=R}
GetAttr=function(o,k)return o[k]end
local G=dofile('macos/lua/threat_capture_geometry.lua')
local s={type=0,pattern={types={}},fx=317,fy=227,previousX=300,previousY=205,head=38,
    hscale=3,wscale=2,alpha=100,age=20,is_projectile=true,controller={time=20}}
local o={mhj=s,group=GROUP.ENEMY_BULLET,x=0,y=0,a=2,b=3,rot=0,rect=2,colli=false}
R.objects[o]=s
local function collect()
    local rows={}
    G.object(o,function(_,part,shape,x,y,a,b,rot,active,role,tick,u0,u1,u2,u3,px,py)
        rows[#rows+1]={part=part,shape=shape,x=x,y=y,a=a,b=b,rot=rot,active=active,px=px,py=py,tick=tick}
    end,function(_,message)error(message)end)
    return rows
end
local p0=R.weaponProfile(s);s.type=1.9;local p1=R.weaponProfile(s)
assert(p0==p1,'没有沿用运行库对type的取整与最小值钳制')
s.type=0;local rows=collect();assert(#rows==2 and not rows[2].active,'无判定type0母弹被当成了威胁')
s.type=2;o.colli=true;rows=collect();local r=rows[2]
assert(r.shape==6 and r.active)
for x=260,370,2 do for y=170,280,2 do
    local px,py=x-317,227-y
    local vx,vy=r.x-r.px,r.y-r.py;local d=vx*vx+vy*vy
    local t=d>0 and ((px-r.px)*vx+(py-r.py)*vy)/d or 1
    if t<0 or t>1 then t=1 end
    local dx,dy=px-(r.px+t*vx),py-(r.py+t*vy)
    local u,v=dx*cos(r.rot)+dy*sin(r.rot),dy*cos(r.rot)-dx*sin(r.rot)
    assert((u*u/r.a^2+v*v/r.b^2<=1)==R.sweptHit(s,x,y),'春雪手写扫掠无法还原')
end end
o.mhj={age=13,type=1};o.group=GROUP.ENEMY
o.native_actor_collision={contact={12,14,'box'}}
rows=collect();assert(#rows==1 and rows[1].active and rows[1].tick==13,'未挂弹幕控制器的小怪漏掉了本体判定')
print('PASS 春雪实际运行库：type0无判定、取整/最小值查表、旋转椭圆扫掠及端点回退')
