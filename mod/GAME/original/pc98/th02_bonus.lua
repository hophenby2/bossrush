-- TH02 stage/bonus.cpp：原16位行求和、点道具乘数与保留delta的奖金提交。
local V=dofile('mod/GAME/original/pc98/th02_math.lua');local S=dofile('mod/GAME/original/pc98/th02_score.lua');local text=dofile('mod/GAME/original/2/bonus_text.lua');local B={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function put(o,x,y,label)o('text',{x=x,y=y,text=assert(text[label]),attribute=0xe1})end
local function number(o,x,y,digits,value)o('overlay_uint',{x=x,y=y,digits=digits,value=value%4294967296})end
function B.run(w,extra,o,h)
    local p,c,score=w.player,w.context,w.score;local sum=0;local rows={}
    o('overlay_wipe');c.palette_tone=62;o('palette',{tone=62,colors=c.palette});o('gaiji_text',{x=24,y=4,text=string.char(0xab,0xb8,0xb6,0xbe,0xbc),attribute=0xe1})
    local function row(y,label,value)
        value=V.word(value);put(o,8,y,label);number(o,22,y,5,value);sum=V.word(sum+trunc(value/10));rows[#rows+1]={y=y,label=label,value=value}
    end
    if extra then
        row(6,'BONUS_EXTRA_CLEAR',10000);row(8,'BONUS_EXTRA_LIVES',math.max(0,V.word(20000-p.stage_misses*4000)));row(10,'BONUS_EXTRA_BOMBS',math.max(0,V.word(20000-w.bomb.stage_used*4000)))
        local v=math.max(0,V.word(20000-w.common.sigma_frame));v=V.word(trunc(v/10)*10);row(12,'BONUS_EXTRA_SIGMA_FRAMES',v)
    else
        row(6,'BONUS_RANK',c.rank*2000);row(8,'BONUS_PLAYPERF',(p.playperf+16)*200);row(10,'BONUS_BOMBS',math.max(0,V.word(2500-w.bomb.stage_used*500)));row(12,'BONUS_LIVES',math.max(0,V.word(3000-p.stage_misses*1000)))
        row(14,'BONUS_START_BOMBS',(4-w.options.start_bombs)*800);row(16,'BONUS_START_LIVES',(4-w.options.start_lives)*1000);if sum>25600 then sum=25600 end
    end
    put(o,6,18,'BONUS_POINT');number(o,10,18,3,w.items.point_collected);put(o,18,18,'BONUS_TIMES')
    local total=S.long(sum*10);number(o,22,18,5,total);put(o,34,18,'BONUS_EQUALS');total=S.long(total*w.items.point_collected);number(o,extra and 36 or 38,18,extra and 7 or 6,total)
    total=trunc(total/10);score.delta=S.long(score.delta+total);o('sound_reset');assert(h.score_bonus)();o('sound_update');c.keys=1;assert(h.key_delay)()
    return{sum=sum,total=total,rows=rows}
end
return B
