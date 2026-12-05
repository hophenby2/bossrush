-- 检查独立文本、竖屏铺满/换行及动态读条，不加载游戏或玩家数据。
local texts,images,rects,loads={},{},{},0
local function width(text)
    local n=0
    for c in text:gmatch('[%z\1-\127\194-\244][\128-\191]*') do n=n+(#c>1 and 16 or 8) end
    return n
end
lstg={FontRenderer={SetFontProvider=function() end,SetScale=function() end,
    MeasureTextAdvance=width}}
LoadImageFromFile=function(name,path) assert(name=='loading' and path=='THlib/UI/loading.png');loads=loads+1 end
GetTextureSize=function() return 1672,941 end
Color=function(...) return {...} end
SetImageState=function() end
Render=function(...) images[#images+1]={...} end
RenderRect=function(...) rects[#rects+1]={...} end
ui={RenderText=function(_,font,text,x,y,size) texts[#texts+1]={text=text,x=x,y=y,size=size} end}
sin=function(x) return math.sin(math.rad(x)) end
local V=dofile('THlib/UI/loading_view.lua')
local state={index=1,maxindex=4,timer=0,text=V.config.tips[1]}
for _,dims in ipairs({{960,540},{540,960},{540,1200},{540,720},{320,480}}) do
    local w,h=unpack(dims);screen={width=w,height=h}
    local portrait=h>w
    V.render(state,portrait)
    local p=V.layout(state,portrait,w,h)
    assert(p.imageScale*1672>=w and p.imageScale*941>=h,'底图未铺满画布')
    local image=images[#images]
    assert(image[5]==image[6],'底图横纵比例发生拉伸')
    local template=portrait and V.config.portrait or V.config.landscape
    do
        local previous=h-template.margin
        assert(p.panelTop<=previous,'底板顶部超出边距')
        for _,key in ipairs({'title','subtitle','description','credits','tip'}) do
            local row=p[key]
            assert(row.y+row.height/2<=previous,'文本组件相互重叠：'..key)
            for _,line in ipairs(row.lines) do assert(width(line)*row.size<=w-2*template.margin+.001,'文本溢出左右边距') end
            previous=row.y-row.height/2
        end
        assert(p.panelBottom>p.barY+p.barHeight/2,'底板与读条重叠')
        assert(p.status.y-p.status.height/2>=template.margin,'状态文字溢出画布')
        assert(p.title.size>p.subtitle.size,'主副标题缺少字号层级')
        assert(#p.subtitle.lines==1,'制作组副标题被拆行')
    end
end
local words=V.wrap('  Lunar Necro-Night  \n  Team  ','title',1,100)
assert(table.concat(words,'|')=='Lunar|Necro-Night|Team','英文名称被拆开或保留了首尾空格')
local groups=V.wrap('上海爱丽丝幻乐团 东方祈华梦制作组','title',1,160,true)
assert(table.concat(groups,'|')=='上海爱丽丝幻乐团|东方祈华梦制作组','来源名称在中间断开')
-- 修改独立文案后只更新文字，不重新加载背景；百分比与动画点不被布局缓存冻结。
V.config.title.text='独立标题';V.invalidate()
screen={width=540,height=960};texts={}
state.index=3;state.timer=60;V.render(state,true)
local seen={};for _,v in ipairs(texts) do seen[v.text]=true end
assert(seen['独立标题'] and seen['75.00% ( 3 / 4 )'] and seen['少女折寿中....'],'独立文字或动态状态未更新')
assert(loads==1 and #rects>0,'排版刷新重新载入底图或缺少独立底板')
AndroidPlatform={};FindResFont=function() return {calcSize=function(_,text) return {x=width(text)*2} end} end
V.invalidate();V.render(state,true)
print('加载页：主副标题、完整名称换行、横竖屏组件间距、独立文案与动态读条通过')
