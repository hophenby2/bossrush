-- TH05 reimu.cpp、marisa.cpp、mima.cpp、yuuka.cpp的四角色0..9级原射击。
local S=dofile('mod/GAME/original/pc98/th05_shots.lua');local M=S.math;local bit=require('bit');local W={shots=S}
local function offset(s,n)s.x=M.word(s.x+n)end
local function option(s,left,extra)offset(s,(left and -1 or 1)*(384+(extra or 0)))end
local function sub(s,damage,homing)s.pattern,s.damage=22,damage;if homing then s.type=1 end end
local function random_angle(r,min,max)return(min+bit.band(r:next16(),max-min-1))%256 end
local function reimu(m,p,level,r,out)
    local cycle=S.cycle(m,p.shot_time,out);local base=({1,2,3,3,3,5,7,7})[level-1];local secondary=level==8 and 0 or 2
    local second_mask=level<=4 and 8 or 2;if level==8 then second_mask=0 end
    if bit.band(cycle,1+second_mask)==0 then return end
    local i=base+(bit.band(cycle,second_mask)~=0 and secondary or 0);local angle
    while true do local s=S.add(m,p);if not s then break end
        local forward=level>=7 and 5 or level>=4 and 3 or level==3 and 2 or 1
        local set_velocity=true
        if i<=forward then
            if level==2 then angle=random_angle(r,184,200);s.damage=10
            elseif level==3 then offset(s,i==2 and -128 or 128);s.damage=9;set_velocity=false
            else
                local start=level>=7 and -79 or level>=5 and -78 or -76;local delta=level>=7 and 5 or level>=5 and 7 or 6
                if i==forward then angle=start end;angle=(angle+delta)%256;s.damage=9
            end
        else
            local left
            if level<=4 then left=i==base+2;option(s,left);angle=left and 184 or 200;sub(s,level<=3 and 4 or 3,true)
            elseif level<=7 then
                left=i==base+2;option(s,left);angle=left and random_angle(r,182,186)or random_angle(r,198,202)
                if not left and bit.band(cycle,1)==0 then i=1 end;sub(s,3,true)
            elseif level==8 then
                left=i==7;option(s,left);angle=left and random_angle(r,182,186)or random_angle(r,198,202);sub(s,3,true)
            else
                if i<=7 then left=i==7;option(s,left);angle=left and 184 or 200
                else left=i==9;option(s,left);angle=left and 170 or 214;if not left and bit.band(cycle,1)==0 then i=1 end end
                sub(s,2,true)
            end
        end
        if set_velocity then S.velocity(s,assert(angle))end;i=(i-1)%256;if i==0 then break end
    end
end
local marisa_low={{2,-22,36},{3,22,36},{4,-16,-48},{4,16,-48},{4,0,-64},{4,0,-64}}
local marisa_middle={{2,-28,36},{3,28,36},{3,32,32},{2,-32,32},{4,-16,48},{4,16,48},{4,0,-80},{4,0,-80},{4,0,-32},{4,0,-32}}
local marisa_full={{2,-32,36},{3,32,36},{3,32,32},{2,-32,32},{4,0,48},{4,0,48},{4,-16,0},{4,16,0},{4,0,-128},{4,0,-128},{4,0,-64},{4,0,-64}}
local function marisa(m,p,level,r,out)
    local cycle=S.cycle(m,p.shot_time,out);if bit.band(cycle,9)==0 then return end
    local base=({1,2,3,3,4,4,4,6})[level-1];local count=({2,4,6,6,8,10,10,12})[level-1]
    local i=base+(bit.band(cycle,8)~=0 and count or 0);local angle;local star_distance=128-math.floor(base/2)*256
    while true do local s=S.add(m,p);if not s then break end
        if i<=base then
            if level==2 then S.velocity(s,random_angle(r,184,200));s.damage=8
            elseif level==3 then offset(s,i==2 and -128 or 128);s.damage=7
            elseif level<=5 then if i==3 then angle=level==4 and -76 or -78 end;angle=(angle+(level==4 and 6 or 7))%256;S.velocity(s,angle);s.damage=6
            else offset(s,star_distance);s.damage=level<=7 and 5 or 4;s.vy=-192;star_distance=star_distance+256 end
        else
            local index=level==2 and 3-i or i-base-1;local entry
            if level==2 then entry=index==0 and{2,-26,32}or{3,26,32}
            elseif level==3 then entry=({{2,-22,36},{3,22,36},{4,0,-48},{4,0,-48}})[index+1]
            elseif level==4 then entry=marisa_low[index+1]
            elseif level==5 then entry=({{2,-22,36},{3,22,36},{4,-16,-48},{4,16,-48},{4,8,-64},{4,-8,-64}})[index+1]
            elseif level==6 then entry=({{2,-22,36},{3,22,36},{4,-16,-48},{4,16,-48},{4,0,-80},{4,0,-80},{4,0,-32},{4,0,-32}})[index+1]
            elseif level<=8 then entry=marisa_middle[index+1]else entry=marisa_full[index+1]end
            assert(entry,'TH05魔理沙武器原迭代器越界');option(s,index%2==0);s.type,s.vx,s.vy=unpack(entry)
            sub(s,level==2 and 16 or level==3 and 13 or level==4 and 12 or level<=7 and 11 or level==8 and 10 or 9,false)
        end
        i=(i-1)%256;if i==0 then break end
    end
end
local function mima(m,p,level,r,out)
    local cycle=S.cycle(m,p.shot_time,out);if bit.band(cycle,5)==0 then return end
    local base=level<=3 and 2 or level<=6 and 4 or 6;local extra=level==2 and 1 or level<=4 and 2 or level<=8 and 3 or 4
    local i=base+(bit.band(cycle,1)~=0 and extra or 0);local angle=186
    while true do local s=S.add(m,p);if not s then break end
        if i<=base then
            local index=i-1;local left,extra_offset=false,0;s.vy=-320
            if level<=3 then left=i==2
            elseif level==4 then left=index==1 or index==3;s.vx=index==0 and 16 or index==1 and -16 or 0
            elseif level==5 then left=index==0 or index==3;s.vx=index==0 and 16 or index==1 and -16 or 0
            elseif level==6 then left=index%2==1;s.vx=({16,-16,-8,8})[index+1]
            elseif level<=8 then
                left=index%2==1;extra_offset=index<2 and(level==8 and 128 or 64)or 0
                s.vx=({level==8 and 28 or 16,level==8 and -28 or -16,-8,8,0,0})[index+1]
            else
                left=index%2==1;extra_offset=index<2 and 128 or 0;s.vx=({42,-42,-8,8,8,-8})[index+1];if index<2 then s.vy=-288 end
            end
            option(s,left,extra_offset);sub(s,level<=3 and 5 or 4,false)
        else
            if level==2 then S.velocity(s,random_angle(r,184,200));s.damage=8
            elseif level<=4 then offset(s,i==base+2 and -128 or 128);s.vy=-192;s.damage=7
            elseif level<=8 then S.velocity(s,angle);angle=(angle+6)%256;s.damage=7
            else
                local index=i-7;angle=({184,192,192,200})[index+1];if index==1 then offset(s,-128)elseif index==2 then offset(s,128)end
                S.velocity(s,angle);s.damage=7
            end
        end
        i=(i-1)%256;if i==0 then break end
    end
end
local yuuka_options={
    [5]={178,206,186,198},[6]={176,208,184,200},[7]={176,208,183,201,190,194},[8]={176,208,183,201,190,194},[9]={168,216,176,208,184,200,193,191},
}
local function yuuka(m,p,level,r,out)
    local cycle=S.cycle(m,p.shot_time,out);local second_mask=level==2 and 8 or 2;if bit.band(cycle,1+second_mask)==0 then return end
    local base=({1,2,3,3,4,4,5,5})[level-1];local extra=({2,2,2,4,4,6,6,8})[level-1]
    local i=base+(bit.band(cycle,second_mask)~=0 and extra or 0);local angle
    while true do local s=S.add(m,p);if not s then break end
        local set_velocity=true
        if i<=base then
            if level==2 then angle=random_angle(r,184,200);s.damage=9
            elseif level==3 then offset(s,i==2 and -128 or 128);s.damage=8;set_velocity=false
            elseif level<=5 then if i==3 then angle=180 end;angle=(angle+6)%256;s.damage=7
            elseif level<=7 then angle=({186,192,192,198})[i];if i==2 then offset(s,-128)elseif i==3 then offset(s,128)end;s.damage=7
            else angle=({180,186,192,198,204})[i];s.damage=7 end
        else
            local index=i-base-1;local left=level<=4 and i==base+2 or level>=5 and index%2==0;option(s,left)
            if level<=3 then angle=left and 184 or 200;if level==3 and not left and bit.band(cycle,1)==0 then i=1 end
            elseif level==4 then angle=left and random_angle(r,180,188)or random_angle(r,196,204);if not left and bit.band(cycle,1)==0 then i=1 end
            else angle=assert(yuuka_options[level][index+1]);if index==0 and bit.band(cycle,1)==0 then i=1 end end
            sub(s,6,false)
        end
        if set_velocity then S.velocity(s,assert(angle))end;i=(i-1)%256;if i==0 then break end
    end
end
local characters={[0]=reimu,marisa,mima,yuuka}
function W.fire(m,p,character,level,random,out)
    assert(characters[character]and level>=0 and level<=9,'TH05原机体/火力等级无效')
    if level<=1 then return S.basic(m,p,level,random,out)end
    return characters[character](m,p,level,random,out)
end
return W
