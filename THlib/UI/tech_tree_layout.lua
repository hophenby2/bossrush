-- 整棵树共用起点圆心；节点按圈层和角度定位，连线只包含弧向及径向段。
local L={center={x=1120,y=193},tracks={
    {radius=0,angles={n01=90}},
    {radius=140,angles={n02=90,n03=150,n56=45,n57=0}},
    {radius=280,angles={n04=180,n11=90,n12=127.5,n58=0}},
    {radius=420,angles={n07=165,n13=127.5,n26=90,n27=67.5,n28=45}},
    {radius=630,angles={n05=180,n06=165,n14=127.5,n16=142.5,n29=45,n30=30,n31=15,n32=0,n41=90}},
    {radius=770,angles={n08=165,n15=142.5,n18=127.5,n33=45,n34=30,n35=15,n42=90,n43=105,n48=75,n49=60}},
    {radius=910,angles={n09=165,n17=142.5,n19=127.5,n25=157.5,n36=15,n44=90,n45=105,n46=112.5,n47=75,n50=67.5}},
    {radius=1050,angles={n10=165,n20=127.5,n21=135,n22=142.5,n23=150,n24=157.5,n37=15,n38=30,n39=45,
        n40=52.5,n51=67.5,n52=75,n53=82.5,n54=97.5,n55=112.5}},
}}
function L.point(radius,angle)
    local radians=math.rad(angle)
    return {x=L.center.x+radius*math.cos(radians),y=L.center.y+radius*math.sin(radians)}
end
local function arc(radius,from,to)
    return {kind='arc',radius=radius,from=from,to=to,length=radius*math.rad(math.abs(to-from))}
end
local function radial(angle,from,to)
    return {kind='radial',angle=angle,from=from,to=to,length=math.abs(to-from)}
end
local function route(a,b)
    if a.radius==0 then return {radial(b.angle,0,b.radius)}end
    if b.radius==0 then return {radial(a.angle,a.radius,0)}end
    if a.radius==b.radius then return {arc(a.radius,a.angle,b.angle)}end
    if a.angle==b.angle then return {radial(a.angle,a.radius,b.radius)}end
    -- 630/770 层的该分支两端拐角均有别的节点，使用中间同心轨道转接。
    if a.id=='n14'and b.id=='n15'then
        return {radial(a.angle,a.radius,700),arc(700,a.angle,b.angle),radial(b.angle,700,b.radius)}
    end
    if a.radius<b.radius then
        return {arc(a.radius,a.angle,b.angle),radial(b.angle,a.radius,b.radius)}
    end
    return {radial(a.angle,a.radius,b.radius),arc(b.radius,a.angle,b.angle)}
end
function L.build(tech)
    local out={nodes={},paths={},center=L.center,tracks=L.tracks,
        bounds={l=-10,r=2250,t=113,b=1323}}
    for _,track in ipairs(L.tracks)do for id,angle in pairs(track.angles)do
        assert(tech.byId[id]and not out.nodes[id],'科技圈层节点重复或缺失：'..id)
        local p=L.point(track.radius,angle);p.id,p.radius,p.angle=id,track.radius,angle;out.nodes[id]=p
    end end
    for _,n in ipairs(tech.nodes)do assert(out.nodes[n.id],'科技未配置圈层：'..n.id)end
    for _,e in ipairs(tech.edges)do
        local parts=route(out.nodes[e[1]],out.nodes[e[2]]);local length=0
        for _,part in ipairs(parts)do length=length+part.length end
        out.paths[#out.paths+1]={a=e[1],b=e[2],parts=parts,length=length}
    end
    return out
end
return L
