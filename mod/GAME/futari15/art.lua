-- Arcade 的 SD 纹理页已经在导出时转正。所有投影都在这里处理。
return function(Model)
local T,M=Model.tables,Model.math
local U,trunc,floor=M.unit,M.trunc,math.floor
local Art={scale=448/320}
local prefix='futari15_ultra'
local names={}
for id in pairs(T.sprites) do names[id]=prefix..'_'..id end
function Art.load()
    if CheckRes('tex',prefix) then return end
    local pool=GetResourceStatus()
    SetResourceStatus('stage')
    LoadTexture(prefix,'Resources/futari15/ultra.png')
    for id,r in pairs(T.sprites) do
        LoadImage(names[id],prefix,r[1],r[2],r[3],r[4])
    end
    SetResourceStatus(pool)
end
function Art.project(x,y)
    return (floor(x/U)-120)*Art.scale,(floor(y/U)-160)*Art.scale
end
function Art.input(x,y)
    return floor((x/Art.scale+120)*U),floor((y/Art.scale+160)*U)
end

local div={[0xa58d4]=18,[0xa5a60]=18,[0xa592c]=20,[0xa5ab8]=20,
    [0xa5b34]=12,[0xa5b98]=14,[0xa5c88]=17}
local function pose(s,r)
    local site,id=r[1],r[2]
    local tx,ty=r[3],r[4]
    local f
    if site==0xa78f4 then
        local frames=T.poses['rider'..s.rider]
        local period=(s.rider==0 or s.rider==2) and 3 or 2
        local p=frames[floor((s.t-s.poseStart)/period)%#frames+1]
        local x=s.x+(s.riderX or (s.bar==3 and 64 or 0)*U)+p[2]*U
        local y=s.y+(s.riderY or (s.bar==3 and -36 or 48)*U)+(p[3]-48)*U
        local index=s.bar==3 and 107 or 10
        return p[1],x+trunc(s.ox[index]/10),y+trunc(s.oy[index]/10)
    elseif site==0xa6db0 or site==0xa701c then f=s.wing
    elseif site==0xa592c or site==0xa5ab8 then f=s.change
    elseif site==0xa6378 or site==0xa64bc then f=s.hand
    elseif site==0xa579c then f=s.change end
    if f then
        local p=T.poses[site][f+1]
        id,tx,ty=p[1],p[2],p[3]
    end
    local d=s.bar==3 and div[site] or 10
    local x,y=s.x+trunc(s.ox[r[5]]/d),s.y+trunc(s.oy[r[6]]/d)
    if site==0xa54ac then return 0x990f+s.head,s.eyeX,s.eyeY end
    if site==0xa5c88 or site==0xa5d64 then
        local k=32-trunc((s.arm-190)/4)
        local joint=site==0xa5c88
        if joint then k=math.min(k,22) end
        local a=joint and T.joint or T.arm
        local factor=joint and 128 or 512
        local vx=M.dx(s.arm)*factor
        if s.arm>256 then vx=vx+trunc(2*vx/3) end
        x=x+vx+(-70+a[k*2+1])*U
        y=y+M.dy(s.arm)*factor+((joint and -24 or -32)+a[k*2+2])*U
        return (joint and 0x983a or 0x9863)+k,x,y
    end
    if site==0xa65a8 then id=0x9825+s.jaw
    elseif site==0xa73d4 then id=0x980d+floor((s.left-256)/6)
    elseif site==0xa7460 then id=0x9819+floor((256-s.right)/6)
    elseif site==0xa72a8 or site==0xa7328 then
        y=s.y+trunc(s.oy[22]/10)+trunc(s.oy[23]/10)
    elseif site==0xa6a2c then
        y=s.y+trunc(s.oy[96]/10)+trunc(s.oy[98]/20)
    end
    return id,x+tx*U,y+ty*U
end
-- 880a4f48 的两层发光贴图。偏移量以炮口为原点。
local lights={
    [1]={{0x27c4}},[2]={{0x27cc}},[3]={{0x27d4}},
    [4]={{0x274c,-24,14},{0x274c},{0x274c,24,-14},{0x2754,24,14},{0x2754},{0x2754,-24,-14}},
    [5]={{0x275c},{0x2764}},[6]={{0x276c}},
    [7]={{0x2774,0,-2},{0x277c,0,-2}},[8]={{0x27a4},{0x27ac}},
    [9]={{0x27cc},{0x27d4},{0x2784,-15,6},{0x2784,-6,-9},{0x2784,8,-22},
         {0x278c,16,1},{0x278c,6,-14},{0x278c,-7,-27}},
    [11]={{0x27bc}},
}
local function light(s)
    if s.alpha==0 then return end
    local i=8+trunc(M.dx(s.t*2)*112/U)
    local big,small=names[394+i],names[380+i]
    SetImageState(big,'mul+add',s.alpha,128,16,16)
    SetImageState(small,'mul+add',s.alpha,255,255,255)
    for _,p in ipairs(lights[s.group]) do
        local x,y=s:port(p[1])
        local u,v=Art.project(x+(p[2] or 0)*U,y+(p[3] or 0)*U)
        Render(big,u,v,0,Art.scale,Art.scale)
        Render(small,u,v,0,Art.scale,Art.scale)
    end
end
local hidden={[0xa7090]='hideLeft',[0xa717c]='hideRight',[0xa678c]='hideShieldLeft',
    [0xa6820]='hideShieldRight',[0xa6664]='hideCrown'}
function Art.body(s)
    for _,r in ipairs(T.layouts[s.arms and 2 or s.bar]) do
        if not s[hidden[r[1]]] then
            local id,x,y=pose(s,r)
            local u,v=Art.project(x,y)
            Render(names[id],u,v,0,Art.scale,Art.scale)
        end
    end
    light(s)
end
-- 练习封面只用第一管的中立姿态，切回关卡时由关卡资源池重新加载。
function Art.preview(x,y,t,alpha,w,h)
    Art.load()
    local size=math.min(w/137,h/152)
    SetImageState('white','',alpha*245,18,11,24)
    RenderRect('white',x-w,x+w,y-h,y+h)
    for _,r in ipairs(T.layouts[1]) do
        local name=names[r[2]]
        SetImageState(name,'',alpha*255,255,255,255)
        Render(name,x+r[3]*size,y+r[4]*size,0,size,size)
        SetImageState(name,'',255,255,255,255)
    end
    SetImageState('white','',255,255,255,255)
end

local directed={[15]=1747,[17]=2431,[18]=2295,[19]=2363,[35]=3436,[58]=3759,[61]=2747,[138]=3555}
local pulse={[20]=3229,[45]=3221,[137]=3233}
local fixed={[46]=3169,[48]=3147,[51]=3847,[139]=3169}
local bounce={0,1,2,3,2,1}
local function tile(b)
    local k,t=b.kind,b.age
    if k==135 or k==136 then
        if t>0 then return 420-t,1,1,t*4 end
        return
    end
    local f=floor((t+1)/2)
    if t==0 or directed[k] then
        local a=floor((b.a+4)/8)%64
        local sector,q=floor(a/16),a%16
        if sector%2==1 then q=16-q end
        local id
        if t==0 then id=2635+q*4+b.flash
        elseif k==61 then id=directed[k]+12*q+floor((t+2)/3)%4
        else id=directed[k]+q*4+f%4 end
        return id,a>32 and -1 or 1,(a>16 and a<=48) and -1 or 1
    end
    if k==26 then return 3185+(b.color+t)%8,1,1 end
    if k==137 then f=f+math.min(5,b.color) end
    if pulse[k] then return pulse[k]+bounce[f%6+1],1,1 end
    return fixed[k]+f%4,1,1
end
function Art.bullet(b,x,y)
    local id,sx,sy,alpha=tile(b)
    if not id then return end
    local name=names[id]
    -- 88156958 在图形记录 +0x30 写入 0x804080。分裂光本身没有碰撞。
    if alpha then SetImageState(name,'',alpha,128,64,128) end
    Render(name,x,y,0,sx*Art.scale,sy*Art.scale)
end
return Art
end
