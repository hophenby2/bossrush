-- 圈层位置与完整连接路径检查，不依赖引擎，也不读写玩家存档。
local Tech=dofile('mod/war_chronicle_tech.lua')
local L=dofile('THlib/UI/tech_tree_layout.lua')
local g=L.build(Tech)
local total=0
local function check(v,why)assert(v,why);total=total+1 end
local function near(a,b)return math.abs(a-b)<1e-6 end
local function same(a,b)return near(a.x,b.x)and near(a.y,b.y)end
local function endpoint(part,finish)
    local v=finish and part.to or part.from
    if part.kind=='arc'then return L.point(part.radius,v)end
    return L.point(v,part.angle)
end
local tracks={};for _,t in ipairs(g.tracks)do tracks[t.radius]=true end
for id,n in pairs(g.nodes)do
    check(tracks[n.radius],'节点未落在固定圈层：'..id)
    check(near((n.x-g.center.x)^2+(n.y-g.center.y)^2,n.radius^2),'节点偏离共用圆心：'..id)
end
check(#g.paths==#Tech.edges,'连接缺失')
local compound=0
for _,path in ipairs(g.paths)do
    local previous=g.nodes[path.a];local length=0
    for _,part in ipairs(path.parts)do
        check(part.kind=='arc'or part.kind=='radial','出现斜向连接')
        check(same(previous,endpoint(part,false)),'路径转接处不连续：'..path.a..'/'..path.b)
        previous=endpoint(part,true);length=length+part.length
        if part.kind=='arc'then
            check(part.radius>0,'零半径弧段')
        else
            check(near(part.length,math.abs(part.to-part.from)),'径向段长度错误')
        end
        -- 连线不能穿过另一节点中心，造成视觉关系与解锁前置不一致。
        for id,n in pairs(g.nodes)do if id~=path.a and id~=path.b then
            local inside=false
            if part.kind=='arc'and near(n.radius,part.radius)then
                inside=n.angle>math.min(part.from,part.to)+1e-6 and n.angle<math.max(part.from,part.to)-1e-6
            elseif part.kind=='radial'and near(n.angle,part.angle)then
                inside=n.radius>math.min(part.from,part.to)+1e-6 and n.radius<math.max(part.from,part.to)-1e-6
            end
            check(not inside,'连线跳过节点：'..path.a..'/'..path.b..' 经 '..id)
        end end
    end
    check(same(previous,g.nodes[path.b])and near(length,path.length),'连接终点错误')
    if #path.parts>1 then compound=compound+1 end
end
check(compound==3,'三条跨圈跨角连接应由弧向/径向段转接')
check(g.nodes.n05.radius==g.nodes.n41.radius and g.nodes.n41.radius==g.nodes.n32.radius,'绿色内层没有共用圆轨道')
check(g.nodes.n10.radius==g.nodes.n54.radius and g.nodes.n54.radius==g.nodes.n37.radius,'外层没有共用圆轨道')
scoredata={war_chronicle_tech={nodes={n41=true}}}
check(Tech.status('n42')=='available','中央下一节点未解锁')
check(Tech.status('n44')=='locked','中央径向链跳过了中间节点')
scoredata.war_chronicle_tech.nodes.n42=true
check(Tech.status('n44')=='available','中央中间节点点亮后下一层仍未解锁')
print('科技树同心圆布局检查通过：'..total..'项；58节点、'..#g.paths..'条弧向/径向连接')
