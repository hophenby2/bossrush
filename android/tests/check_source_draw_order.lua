-- 原作的控制器、图层、普通/叠加混合、出生序；与两引擎共用的 C++ 比较器对照。
local native=assert(package.loadlib(assert(arg[1])..'/android_object_fixture.dll','luaopen_android_object_fixture'))()
local nextUID,objects=0,{}
local function make(id)
    local b=native.MakeObject(id);b._uid=nextUID;nextUID=nextUID+1;objects[#objects+1]=b
    return b
end
local function tag(b,a,g,layer,blend,serial,reverse)
    native.SetSourceDrawOrder(b,a,g,layer,blend,serial,reverse)
    b._order={anchor=a,group=g,layer=layer,blend=blend,serial=reverse and -serial or serial}
end
local function verify()
    local expected={};for _,b in ipairs(objects) do if native.IsValid(b) then expected[#expected+1]=b end end
    table.sort(expected,function(a,b)
        if a.layer~=b.layer then return a.layer<b.layer end
        local x,y=a._order,b._order
        local aa,ba=x and x.anchor or a._uid+1,y and y.anchor or b._uid+1
        if aa~=ba then return aa<ba end
        if (x~=nil)~=(y~=nil) then return x~=nil end
        if x then
            if x.group~=y.group then return x.group<y.group end
            if x.layer~=y.layer then return x.layer<y.layer end
            if x.blend~=y.blend then return x.blend<y.blend end
            if x.serial~=y.serial then return x.serial<y.serial end
        end
        return a._uid<b._uid
    end)
    local actual=native.RenderOrder();assert(#actual==#expected,'渲染集合节点丢失或重复')
    local seen={}
    for i,b in ipairs(expected) do assert(actual[i]==b,'原作绘制顺序不一致：'..i);assert(not seen[b]);seen[b]=true end
end
local zeroAnchor,zeroGroup=native.CreateSourceDrawGroup()
assert(zeroAnchor==1 and #native.RenderOrder()==0,'创建绘制组占用了对象池或改变了UID')
local zero=make(0);tag(zero,zeroAnchor,zeroGroup,0,0,1,false);verify();native.Retire(zero)
local before=make(0)
local a,g=native.CreateSourceDrawGroup();local a2,g2=native.CreateSourceDrawGroup()
assert(a==a2 and g<g2,'同一出生点的控制器没有保持创建顺序')
local later=make(1)
-- 第二控制器先出弹，仍须在第一控制器后绘制，不能按第一发的UID分组。
local second=make(2);tag(second,a2,g2,-1,0,1,false)
local first={}
for i=1,18 do
    local b=make(i+2);first[#first+1]=b
    tag(b,a,g,(i*7)%3,i%2,i,false)
end
verify()
for i,b in ipairs(first) do local o=b._order;tag(b,a,g,o.layer,o.blend,i,true) end
verify()
second.layer=-10;verify();second.layer=0;verify()
for i=1,180 do
    local index=i%#first+1;local b=first[index]
    tag(b,a,g,i%4,(i+1)%2,index,i%3==0);verify()
end
local retired=first[9];local id=rawget(retired,2);native.Retire(retired)
local fresh=make(id);verify();assert(native.RenderOrder()[#native.RenderOrder()]==fresh,'复用槽残留原作排序键')
for _,bad in ipairs({{0,g,0,0,1,false},{a,0,0,0,1,false},{a,g,4294967296,0,1,false},{a,g,0,2,1,false},{a,g,0,0,-1,false}}) do
    assert(not pcall(native.SetSourceDrawOrder,before,unpack(bad)),'非法排序键被接受')
end
assert(not pcall(native.SetSourceDrawOrder,{},a,g,0,0,1,false),'非法对象被接受')
for _,b in ipairs(objects) do if native.IsValid(b) then native.Retire(b) end end
assert(#native.RenderOrder()==0,'回收后渲染集合未清空')
print('PASS 原作分层/混合/顺逆序、控制器创建序、普通对象、动态改键、UID零值与回收复用')
