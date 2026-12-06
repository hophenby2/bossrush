-- 使用正式暂停菜单、播放器包装和曲目所有权，检查暂停恢复不丢失轮播BGM；不读写存档。
local function section(path,first,last)
    local f=assert(io.open(path,'rb'));local code=f:read('*a');f:close()
    local a=assert(code:find(first,1,true));local b=assert(code:find(last,a,true))
    return code:sub(a,b-1)
end
local states,positions,plays,resumes,volume={},{},0,0,1
function CheckRes(_,name) return states[name]~=nil end
function EnumRes2() return {'route','other'} end
function GetMusicState(name) return states[name] end
function PlayMusic(name,_,position) states[name]='playing';positions[name]=position;plays=plays+1 end
function PauseMusic(name) states[name]='paused' end
function ResumeMusic(name) states[name]='playing';resumes=resumes+1 end
function StopMusic(name) states[name]='stopped' end
function SetBGMVolume(_,value) volume=value end
function RemoveResource() end
function SetBGMSpeed() end
LoadFX,LoadImageFromFile=function()end,function()end
Color=function()return {}end
task={New=function(_,fn)fn()end,Wait=function()end}
int=math.floor
lstg={var={}}
stage={current_stage={}}
ext={}
musicList={route={60,60}}
assert(loadstring(section('THlib/ext/ext_other.lua','local CheckRes = CheckRes','function ext.SetMusicSpeed')))()
dofile('mod/rogue_music.lua')
dofile('THlib/ext/ext_pause_menu.lua')
local menu=ext.pause_menu
local function setup(mode,mobile)
    local round={active=true,current='route',elapsed=277,plays=1,remaining={'next'}}
    lstg.var={__rogue_music_version=1,rogue_run={mode=mode,music=round}}
    stage.current_stage={stage_name=mode=='affixed' and 'RogueAffixed@RogueAffixed' or 'RogueTwo@RogueTwo'}
    states={route='playing',other='paused'};positions={route=277/60}
    plays,resumes,volume=0,0,1
    AndroidInput=mobile and {} or nil
    ext.sc_pr=false;ext.music={route={timer=277,faketimer=277,paused=false}}
    menu:init()
    return round,ext.music.route
end
for _,mobile in ipairs({false,true})do for _,mode in ipairs({'affixed','staged'})do
    local round,clock=setup(mode,mobile)
    assert(RogueMusic.keepTrack('route'),'未进入正式轮播所有权分支')
    menu:PauseSound()
    assert(states.route=='paused' and clock.paused and menu.bgmlist.route,'未暂停并登记当前曲目')
    menu:ResumeSound()
    assert(states.route=='playing' and not clock.paused,'继续游戏后轮播BGM仍停在暂停状态：'..mode)
    assert(plays==0 and resumes==1 and positions.route==277/60,'恢复轮播必须继续原音源和播放进度')
    assert(ext.music.route==clock and round.plays==1 and round.elapsed==277 and #round.remaining==1,'暂停恢复改变了轮播时钟或曲袋')
    assert(states.other=='paused','恢复了不属于暂停菜单的其他曲目')
    menu:PauseSound();RogueMusic.stop(stage.current_stage);menu:ResumeSound()
    assert(states.route=='stopped' and resumes==1,'恢复已经停止的旧曲目')
end end
setup('single',false)
menu:PauseSound();menu:ResumeSound()
assert(states.route=='playing' and plays==1 and resumes==0 and positions.route==277/60,'普通PC模式丢失按逻辑时钟定位的恢复行为')
setup('single',false);ext.music={}
menu:PauseSound();menu:ResumeSound()
assert(states.route=='playing' and resumes==1 and plays==0,'未登记逻辑时钟的音源不能恢复')
setup('single',false);ext.sc_pr=true
menu:PauseSound();assert(states.route=='playing' and volume==.5,'符卡练习暂停淡出错误')
menu:ResumeSound();assert(states.route=='playing' and volume==1 and plays==0 and resumes==0,'符卡练习恢复淡入错误')
print('轮播暂停恢复检查通过：PC/移动端战记与挑战、普通PC、无时钟音源及符卡练习。')
