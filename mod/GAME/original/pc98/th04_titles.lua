-- port64/hud_titles.cpp：独立BYTE时钟、原始标题外字与24帧滚动点阵溶解。
local Text=dofile('mod/GAME/original/pc98/th04_text.lua')
local bit=require('bit')
local data=dofile('mod/GAME/original/4/title_text.lua')
for _,rows in pairs(data)do for i,hex in ipairs(rows)do rows[i]=hex:gsub('..',function(pair)local n=assert(tonumber(pair,16));return string.char(n)end)end end
local T={}
local function stage_name(id)return assert(data.stage_names[id+1],'TH04标题编号越界')end
local function bgm_name(id)return assert(data.bgm_names[id+1],'TH04 BGM标题编号越界')end
function T.new()return{frame=0,boss_frame=0,sprite=0,stage_id=0,bgm_id=0,stage_length=0,bgm_length=0,boss_length=0}end
function T.request_boss(s,overlay,stage,character)
    s.bgm_id=stage*2+2;if stage==3 and character~=0 then s.bgm_id=16 end;overlay.callback=4
end
function T.update(s,overlay,text,stage,character,scroll,scrolling)
    local draws={};local boss=overlay.callback==4;if not boss and overlay.callback~=3 then return draws end
    local key=boss and'boss_frame'or'frame';local frame=s[key]
    local function wipe()for row=1,23 do for col=4,51 do Text.character(text,col,row,32,225)end end end
    local function dissolve(left,y,length,color)
        local right=(left-1+length)*8;if scrolling then y=y+scroll end;if y<0 then y=y+400 elseif y>=400 then y=y-400 end
        for x=(left-1)*8,right-1,16 do draws[#draws+1]={left=x%65536,top=y%65536,sprite=s.sprite,color=color}end
    end
    local function put_bgm(length)Text.gaiji(text,48-length,23,3,193);Text.sjis(text,51-length,23,bgm_name(s.bgm_id),225)end
    local function draw()
        local length=boss and s.boss_length or s.bgm_length
        if not boss then dissolve(stage>=5 and 17 or 21,168,stage>=5 and 22 or 14,11)end
        dissolve(48-length,360,2,11);dissolve(51-length,360,length,15)
        if not boss then dissolve(28-math.floor(s.stage_length/2),200,s.stage_length,15)end
    end
    if frame>=192 then
        if frame==192 then wipe();s.sprite=0 elseif frame%2==0 then s.sprite=(s.sprite+1)%256 end
        if s.sprite>=16 then
            if frame%2==1 then overlay.callback,s[key]=0,0;if not boss then s.sprite=0 end;return draws end
        else draw()end
    else
        if frame==0 then
            s.sprite=16
            if boss then s.boss_length=#bgm_name(s.bgm_id)
            else
                s.stage_id,s.bgm_id=stage+1,stage*2+1;if stage==0 and character==0 then s.stage_id,s.bgm_id=0,0 end
                s.stage_length,s.bgm_length=#stage_name(s.stage_id),#bgm_name(s.bgm_id)
            end
        end
        if s.sprite>=16 then
            if s.sprite==22 then
                if not boss then
                    local label=stage==5 and'\175\178\183\170\181\2\188\189\170\176\174'or(stage==6 and'\174\193\189\187\170\2\188\189\170\176\174'or'\188\189\170\176\174\2'..string.char(161+stage))
                    Text.string(text,stage>=5 and 17 or 21,11,label,193);Text.sjis(text,28-math.floor(s.stage_length/2),13,stage_name(s.stage_id),225)
                end
                put_bgm(boss and s.boss_length or s.bgm_length)
            end
            draw();if frame~=0 and frame%4==0 then s.sprite=(s.sprite+1)%256;if s.sprite>=24 then s.sprite=0 end end
        end
    end
    s[key]=(frame+1)%256;return draws
end
function T.raster(masks,draws,line,pixel)
    assert(#masks==3072 and line>=0 and line<400,'TH04标题溶解素材或显示行无效')
    for _,d in ipairs(draws)do
        assert(d.sprite<24 and d.top<400 and d.left<640,'TH04标题绘制请求越界')
        for y=0,31 do for byte=0,3 do local mask=masks:byte(d.sprite*128+y*4+byte+1);local top=(d.top+y+400-line)%400
            for n=0,7 do if bit.band(mask,bit.rshift(128,n))~=0 then local x=math.floor(d.left/8)*8+byte*8+n;if x<640 then pixel(x,top,d.color)end end end
        end end
    end
end
return T
