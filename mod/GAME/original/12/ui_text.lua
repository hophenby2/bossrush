-- TH12 AsciiTextRequest/ActorPopupDrawing；字符选择、间距和弹出数字沿原始ASCII图。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local Timer=dofile('mod/GAME/original/12/player_shots.lua')
local H={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function H.layout(value,font,x,y,sx,sy,mode,alignment,digits)
    sx,sy=sx or 1,sy or 1;font=font or 0;mode=mode or 1;alignment=alignment or 0
    local advance=f((font==1 or font==2 or font==5)and sx*7 or(font==3 or font==4)and sx*12 or sx*assert(digits,'TH12 ASCII字符间距未指定'))
    local line=font==1 and 9 or(font==2 or font==5)and 10 or(font==3 or font==4)and 16 or 14
    local px,py=x,y
    if mode==0 or mode==2 then
        local factor=mode==0 and .5 or 1
        local individual=font==2 or font==3 or font==4 or mode==2 and font==5
        if individual then
            for i=1,#value do local char=value:byte(i);local width=advance
                if(font==2 or font==5)and char==46 or(font==3 or font==4)and char==44 then width=f(sx*4)end
                px=f(px-width*factor)
            end
        else px=f(px-#value*advance*factor)end
    end
    if alignment==0 then py=f(py-line*.5)elseif alignment==2 then py=f(py-line)end
    local rows={}
    for i=1,#value do local char=value:byte(i)
        if char==10 then px=x;py=f(py+sy*line)
        elseif char==32 then px=f(px+advance)
        else
            local sprite
            if font==0 then sprite=char-32
            elseif font==1 then sprite=char+66
            elseif font==2 or font==5 then
                advance=f(7*sx);sprite=({[47]=237,[58]=238,[45]=239,[42]=240,[37]=241,[36]=262,[46]=242})[char]or char+179
                if char==46 then advance=f(sx*4)end
            elseif font==3 or font==4 then
                advance=f(12*sx);py=y;sprite=({[47]=253,[46]=254,[115]=255,[42]=256,[44]=257})[char]or char+195
                if char==44 then advance=f(sx*4);py=f(y+3)end
            else error('TH12 ASCII字体编号未接入：'..font)end
            rows[#rows+1]={sprite,px,py};px=f(px+advance)
        end
    end
    return rows
end
function H.new(random)
    local h={vm=OriginalANM.new(12,'ascii',0,nil,nil,assert(random)),popups={},next_popup=0}
    for i=0,12 do h.popups[i]={active=false,time={}}end
    return h
end
function H.text(h,value,x,y,font,color,sx,sy,mode,alignment,shadow)
    local vm=h.vm;vm.visible=true;vm.native_origin=nil;vm.anchor_x,vm.anchor_y=1,1;vm.scale={sx or 1,sy or sx or 1}
    local co=color or 0xffffffff
    for _,row in ipairs(H.layout(value,font,x,y,vm.scale[1],vm.scale[2],mode,alignment,14))do
        OriginalANM.sprite(vm,row[1]);vm.position={row[2],row[3],0}
        if shadow then
            vm.color={0,0,0};vm.alpha[1]=math.floor(bit.rshift(co,24)/2);vm.position={row[2]+2,row[3]+2,0}
            OriginalANM.draw_vm(vm,(screen.width-640)/2,(screen.height+480)/2);vm.position={row[2],row[3],0}
        end
        vm.color={bit.band(bit.rshift(co,16),255),bit.band(bit.rshift(co,8),255),bit.band(co,255)};vm.alpha[1]=bit.rshift(co,24)
        OriginalANM.draw_vm(vm,(screen.width-640)/2,(screen.height+480)/2)
    end
end
function H.popup(h,value,p,color)
    if h.next_popup>=10 then h.next_popup=0 end
    local row=h.popups[h.next_popup];row.active=true;row.digits={};row.position={p[1],p[2],p[3]};row.color=color
    if value<0 then row.digits[1]=10 else repeat row.digits[#row.digits+1]=value%10;value=math.floor(value/10)until value==0 end
    Timer.reset_timer(row.time,0);h.next_popup=h.next_popup+1
end
function H.update(h,scale)
    for index=0,12 do local p=h.popups[index]
        if p.active then p.position[2]=f(p.position[2]-scale*.5);Timer.tick_timer(p.time,scale,1);if p.time.current>60 then p.active=false end end
    end
end
function H.draw_popups(h,player)
    local vm=h.vm;vm.visible=true;vm.native_origin=nil;vm.scale={1,1};vm.anchor_x,vm.anchor_y=0,0
    for index=0,12 do local p=h.popups[index]
        if p.active then
            -- 43DEC0允许生成当帧fraction=0；间距为Inf，后续字位置可为NaN。
            -- 保留原公式和时钟，非有限几何由绘制桥丢弃，下一帧正常出现。
            local spacing=p.time.current<8 and f(8/p.time.fraction)or 8
            local x=f(p.position[1]-#p.digits*spacing*.5+224);local y=f(p.position[2]+16)
            local dx,dy=player.x-p.position[1],player.y-p.position[2];local distance=trunc(dx*dx+dy*dy)
            local alpha=distance>16384 and 208 or distance>4096 and trunc((distance-4096)*160/12288)+48 or 48
            vm.color={bit.band(bit.rshift(p.color,16),255),bit.band(bit.rshift(p.color,8),255),bit.band(p.color,255)};vm.alpha[1]=alpha
            for digit=#p.digits,1,-1 do local n=p.digits[digit]
                local sprite=n+(p.time.current>=52 and n~=10 and(p.time.current<56 and 207 or 217)or 196)
                OriginalANM.sprite(vm,sprite);vm.position={x,y,0};OriginalANM.draw_vm(vm,(screen.width-640)/2,(screen.height+480)/2);x=f(x+spacing)
            end
        end
    end
end
return H
