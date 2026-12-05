-- 共用底框按类别染色、白字黑边、逐行音序以及单次合成；不访问玩家存档。
local n=0
local function check(v,label)assert(v,label);n=n+1 end
screen={width=960,height=540};lstg={viewmode='world',world={scrl=288,scrr=672,scrb=46,scrt=494}}
local T=dofile('mod/rogue_tag_le04.lua')
local sounds={};PlaySound=function(name) sounds[#sounds+1]=name end
local s={rows={'a','b','c','d'},age=0}
for age=1,T.DURATION do s.age=age;T.frame(s) end
check(table.concat(sounds,',')=='rogue_tag_le04_note_0,rogue_tag_le04_note_1,rogue_tag_le04_note_2,rogue_tag_le04_note_3','原作四行音序与每行仅播放一次')
s.age=141;T.frame(s);check(#sounds==4,'续玩恢复不重播已触发的音效')
local terms={a={text='实时词条a',kind='positive'},b={text='bomb封印 lv3',kind='negative'},c={text='实时词条c',kind='calamity'},d={text='实时词条d',kind='negative'}}
local colors={positive={110,235,145},negative={255,225,90},calamity={255,65,80}}
local loaded,stack,draws,texts,posts={}, {},{},{},{}
GetResourceStatus=function()return 'stage'end;SetResourceStatus=function()end
LoadTexture=function(name,path)
    check(path:find('sub_event_waku_',1,true)~=nil,'只载入底框，不载入任何词条文字图')
    loaded[#loaded+1]={name,path}
end
LoadSound=function(name,path)check(path:match('sub_event_0[0-3]%.wav$')~=nil,'使用四段原始音效');loaded[#loaded+1]={name,path}end
CreateRenderTarget=function()end;LoadFX=function()end
SetViewMode=function(m)lstg.viewmode=m end;SetRenderRect=function()end
Color=function(...)return {...}end
PushRenderTarget=function(name)check(#stack==0,'单个文字层只捕获一次');stack[#stack+1]=name end
PopRenderTarget=function(name)check(stack[#stack]==name,'文字层目标配对');stack[#stack]=nil end
RenderClear=function()end;SetImageState=function()end;RenderRect=function()end
RenderTexture=function(name,blend,...)draws[#draws+1]={name,...}end
PostEffect=function(name,target,filter,blend,bounds,textures)bounds.textures=textures;posts[#posts+1]=bounds end
ui={RenderText=function(self,font,text,x,y,size,color)texts[#texts+1]={text=text,x=x,y=y,size=size,color=color}end}
s.age=162;T.render(s,terms,colors)
check(#loaded==5,'共用底框和四声音各加载一次')
check(#draws==4 and #texts==4 and #posts==1 and #stack==0,'四行文字与底框只合成一次')
for i=1,4 do
    local b=posts[1][i]
    check(b[1]>=288/960 and b[3]<=672/960 and b[2]>=46/540 and b[4]<=494/540,'词条合成不能覆盖战斗区外框')
end
for i=1,4 do
    check(texts[i].text==terms[s.rows[i]].text:upper(),'词条名称来自实时文本并将英文大写')
    local tint=colors[terms[s.rows[i]].kind]
    for channel=1,3 do
        check(texts[i].color[channel+1]==255,'独立文字层保持白字')
        check(posts[1][i+4][channel]==tint[channel]/255,'底图按类别使用绿/黄/红染色参数')
    end
end
for _,draw in ipairs(draws) do check(draw[1]=='rogue_tag_le04_frame_1','统一使用原黄色底图纹样') end
check(posts[1].textures[1][1]=='rogue_tag_le04_layer_text','文字层独立采样，不能随底图染色')
local rows=T.layout(s,terms,colors)
check(rows[1].size>1.8*rows[1].scale,'短标签字号应接近原始字号的两倍')
terms.a.text=string.rep('长词条',20)
local fitted=T.layout(s,terms,colors)[1]
check(fitted.size*dofile('mod/rogue_titles.lua').textWidth(fitted.text)<=280*fitted.scale+1e-8,'长标签仍限制在底框内')
check(posts[1][5][4]==0,'GLES使用自下向上的裁切坐标')
AndroidPlatform,BossRushDesktop={},true
FindResFont=function()return {calcSize=function(_,text)return {x=#text*16}end}end
T.render(s,terms,colors)
check(posts[2][5][4]==1,'Metal单独翻转裁切坐标，不翻转素材采样')
AndroidPlatform,BossRushDesktop=nil,nil
terms.a.text='修改后的实时词条';T.render(s,terms,colors)
check(texts[9].text=='修改后的实时词条' and #loaded==5,'文本可即时改变，不烘焙或重载文字图片')
for _,size in ipairs({{960,540},{540,1200}})do
    screen.width,screen.height=unpack(size)
    for age=0,307 do s.age=age;local rows=T.layout(s,terms,colors)
        for _,r in ipairs(rows)do check(r.y>0 and r.y<screen.height and r.size>0,'横竖屏行位置和字号有效')end
    end
end
check(lstg.viewmode=='world','显示后还原绘制视图')
-- 检查整行外框而非中心点；横屏四行也应保留与竖屏接近的底部留白。
local Titles=dofile('mod/rogue_titles.lua')
for _,case in ipairs({{960,540,288,672,46,494},{960,432,288,672,24,408},{960,540,70,454,46,494}})do
    screen.width,screen.height=case[1],case[2]
    local w=lstg.world;w.scrl,w.scrr,w.scrb,w.scrt=case[3],case[4],case[5],case[6]
    for count=1,4 do
        local sample={age=200,rows={}}
        for i=1,count do sample.rows[i]=s.rows[i] end
        local p=Titles.presentationLayout(count)
        check(p.tagBottom>=w.scrb+(w.scrt-w.scrb)*.18,'横屏标签组太靠近场地下沿')
        check(p.stageY+11*p.stageSize<=w.scrt-24+1e-8,'上移标签挤出了顶部报幕')
        for _,row in ipairs(T.layout(sample,terms,colors))do
            check(row.y-25*row.scale>=p.bottom-1e-8 and row.y+25*row.scale<=p.top+1e-8,'完整标签外框越过安全区域')
            check(row.x-150*row.scale>=w.scrl and row.x+150*row.scale<=w.scrr,'标签没有跟随实际场地居中')
        end
    end
end
print('Le04词条绘制检查通过：'..n..'项')
