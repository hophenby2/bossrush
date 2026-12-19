-- 一联七秒。发射、月行、题诗共用实战时钟，开卡准备的 60 帧不计在联内。
local P={span=420,lines={
    {'春江潮水连海平','海上明月共潮生'},
    {'滟滟随波千万里','何处春江无月明'},
    {'江流宛转绕芳甸','月照花林皆似霰'},
    {'空里流霜不觉飞','汀上白沙看不见'},
    {'江天一色无纤尘','皎皎空中孤月轮'},
    {'江畔何人初见月','江月何年初照人'},
    {'人生代代无穷已','江月年年望相似'},
    {'不知江月待何人','但见长江送流水'},
    {'白云一片去悠悠','青枫浦上不胜愁'},
    {'谁家今夜扁舟子','何处相思明月楼'},
    {'可怜楼上月徘徊','应照离人妆镜台'},
    {'玉户帘中卷不去','捣衣砧上拂还来'},
    {'此时相望不相闻','愿逐月华流照君'},
    {'鸿雁长飞光不度','鱼龙潜跃水成文'},
    {'昨夜闲潭梦落花','可怜春半不还家'},
    {'江水流春去欲尽','江潭落月复西斜'},
    {'斜月沉沉藏海雾','碣石潇湘无限路'},
    {'不知乘月几人归','落月摇情满江树'},
}}
P.duration=#P.lines*P.span
function P.clock(t)
    local frame=math.max(0,math.min(t,P.duration-1))
    return 1+math.floor(frame/P.span),frame%P.span
end
local function ease(f)
    return .5-.5*math.cos(math.pi*math.min(1,math.max(0,f)))
end
function P.moon(t)
    local k=math.max(t,0)/P.span
    local a=math.pi*k/#P.lines
    local x=114*math.cos(a)+61*ease((k-16.7)/1.3)
    local y=115+30*math.sin(a)-85*(1-ease(k))-106*ease((k-15)/3)
    -- 最初的月轮从海平线升起。第五联独占天空，第十一联在镜台前往复。
    local full=ease((k-3.88)*2)-ease((k-4.68)*2)
    local wander=ease((k-9.8)*3)-ease((k-10.9)*3)
    return x-69*full+45*wander*math.sin(k*math.pi*3),y-24*full,32+23*full
end
return P
