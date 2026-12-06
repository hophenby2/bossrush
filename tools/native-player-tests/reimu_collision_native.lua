-- 独立Sub进程：用真实碰撞API检查TH10A方框，不受诱导角度影响。
for key,value in pairs(lstg)do _G[key]=value end
local done=false
function GameInit()
    local ok,message=xpcall(function()
        GROUP={ENEMY=2,PLAYER_BULLET=3}
        local C=dofile('collision.lua')
        local rows=dofile('shots.lua').pl00a.levels[5].shots
        local noop=function()end
        local hits=0
        local cls={is_class=true,noop,noop,noop,noop,function()hits=hits+1 end,noop}
        local target=New(cls);target.group=2;target.bound=false;target.a=.001;target.b=.001;target.rect=true
        local bullet=New(cls);bullet.group=3;bullet.bound=false;bullet.x,bullet.y=0,0
        for _,index in ipairs({1,3})do
        local row=rows[index];local a,b=row.hx/2,row.hy/2
        C.bindShot(bullet,a,b)
        for _,angle in ipairs({0,37,90,147,270})do
            for _,point in ipairs({{a-.1,b-.1,true},{-a+.1,-b+.1,true},{a+.1,0,false},{0,-b-.1,false}})do
                bullet.rot=angle;target.x,target.y=point[1],point[2];hits=0
                C.begin();C.shots()
                assert(bullet.rot==0 and bullet._original_collision_rot==angle)
                CollisionCheck(2,3)
                assert((hits>0)==point[3],'判定边界或转向改变命中：'..angle..':'..point[1]..':'..point[2])
                C.finish();assert(bullet.rot==angle and bullet._original_collision_rot==nil)
            end
        end
        end
    end,debug.traceback)
    local f=assert(io.open('result.json','wb'));f:write(cjson.encode({ok=ok,error=message}));f:close();done=true
end
function FrameFunc()return done end
function RenderFunc()end
function GameExit()end
