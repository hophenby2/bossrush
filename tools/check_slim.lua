-- 精简范围、共享背景、音乐资源与录像入口契约，不接触玩家目录。
dofile('tools/check_original_practice.lua')
local C=dofile('mod/content.lua')
plus=plus or {};plus.REPLAY_GAME_VERSION=2
local n=0
local function check(v,label) assert(v,label);n=n+1 end
local function exists(path) local f=io.open(path,'rb');if f then f:close();return true end;return false end
for _,id in ipairs(C.stages) do check(exists('mod/GAME/th'..id..'.lua'),'保留五作脚本') end
for _,id in ipairs({'00','06','07','08','09','10','11','36'}) do check(not exists('mod/GAME/th'..id..'.lua'),'删除旧关卡脚本：'..id) end
for _,id in ipairs({'06','07','08'}) do
    local shared='mod/GAME/original/shared_th'..id..'_background.lua'
    check(exists(shared),'独立保留共享符卡背景')
    dofile(shared)
    check(_editor_class['TH'..id].SCBG1,'背景类可实际登记')
end
local music={}
AddMusic=function(id) music[id]=true;check(exists('music/'..id..'.ogg'),'配乐文件存在：'..id) end
dofile('mod/music.lua')
for level=29,33 do
    for _,unit in ipairs(_sc_pr_table[level]) do
        for _,part in ipairs(unit.sc_group) do check(music[part.boss.bgm],'所有保留Boss配乐均在精简曲库中：'..tostring(part.boss.bgm)) end
    end
end
local old=DeSerialize;DeSerialize=function(v) return v end
local function record(name,v) return {stageName=name,stageExtendInfo=v or {current_system=''}} end
local soloIndex=0
for i,fight in ipairs(SoloBoss.fights) do
    check(music[fight.music],'原创战配乐已注册')
    local v={solo_key=fight.key,__solo_version=SoloBoss.version}
    check(C.supportsRecord(record(SoloBoss.stageName,v)),'整战录像可播放')
    check(C.supportsRecord(record(SoloBoss.stageName,{solo_key=fight.key,__solo_version=1}))==(i<=7),'旧录像只允许当时已有的七战')
    local spell=record('Spell Practice@Spell Practice',v)
    for j,phase in ipairs(fight.phases) do
        soloIndex=soloIndex+1
        v.sc_group={101,soloIndex}
        local card=fight.actor.cards[j]
        if i<=7 then
            local oldCard=SoloBoss.cardsForVersion({card},1)[1]
            local hp=i<=3 and ({420,1020,560,1260,2320})[j] or ({420,950,540,1260,710,1600,910,1950,2780,1000000})[j]
            check(oldCard~=card and oldCard.hp==hp and card.hp==phase.hp,'旧版单卡 HP 独立于新练习表')
        end
        check(card.card_id==phase.id and C.supportsRecord(spell),'单卡录像与整战顺序一致')
        check(card.is_sc==not phase.normal and (card.t1==card.t3)==(phase.survival==true),'非符、符卡、耐久注册类型正确')
    end
    v.sc_group={101,soloIndex%#_sc_pr_table[101]+1}
    check(not C.supportsRecord(spell),'拒绝 Boss 与单卡不符的录像')
    v.__solo_version=SoloBoss.version+1
    check(not C.supportsRecord(record(SoloBoss.stageName,v)),'拒绝未知版本的整战录像')
end
local nativePlayers=NativePlayers
NativePlayers={
    enabled=function(v)
        return v.__native_player_version==1 and (v.native_player_level==38 and v.native_player_id=='A'
            or v.native_player_level==41 and v.native_player_id=='reimu')
    end,
    practiceLevel=function(name)
        if name=='TH40@BossRush' then return 38 end
        if name=='TH43@BossRush' then return 41 end
    end,
}
local stageVersions={
    ['40']={__native_player_version=1,native_player_level=38,native_player_id='A'},
    ['43']={__native_player_version=1,native_player_level=41,native_player_id='reimu'},
}
for _,id in ipairs(C.stages) do
    check(C.supportsRecord(record('TH'..id..'@BossRush',stageVersions[id])),'保留关卡录像可播放')
end
local bdbVars=stageVersions['43']
bdbVars.sc_group={41,1}
check(C.supportsRecord(record('Spell Practice@Spell Practice',bdbVars)),'栖霞园独立练习录像可播放')
NativePlayers=nativePlayers
for level=29,33 do check(C.supportsRecord(record('Spell Practice@Spell Practice',{sc_group={level,1}})),'保留符卡练习录像可播放') end
check(C.supportsRecord(record('RogueTen@RogueTen',{current_system=''})),'当前随机模式录像可播放')
check(not C.supportsRecord(record('TH36@BossRush')),'不放行已删整关')
check(not C.supportsRecord(record('Spell Practice@Spell Practice',{sc_group={34,1}})),'不放行已删符卡练习')
check(not C.supportsRecord(record('TH31@BossRush',{current_system='A'})),'不放行不可开局的历史系统组合')
check(not C.supportsReplay{gameVersion=plus.REPLAY_GAME_VERSION,stages={record('TH31@BossRush'),record('TH06@BossRush')}},'播放前检查整份录像')
check(C.supportsReplay{gameVersion=plus.REPLAY_GAME_VERSION,stages={record('TH31@BossRush'),record('TH35@BossRush')}},'保留关卡可组成多阶段录像')
DeSerialize=old
print(('精简内容与录像边界检查通过：%d 项。'):format(n))
