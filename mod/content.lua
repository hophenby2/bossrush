-- 精简分支的内容边界；保留实际level和符卡ID，只接受当前版本与当前内容范围。
local C={stages={'31','32','33','34','35','37','38','39','40','41','42','43'},ports={},levels={[29]=true,[30]=true,[31]=true,[32]=true,[33]=true,[35]=true,[36]=true,[37]=true,[38]=true,[39]=true,[40]=true,[41]=true}}
local names={}
table.insert(C.stages,'44');C.levels[42]=true
table.insert(C.stages,'45');C.levels[43]=true
table.insert(C.stages,'46');C.levels[44]=true
table.insert(C.stages,'47');C.levels[45]=true
table.insert(C.stages,'48');C.levels[46]=true
table.insert(C.stages,'49');C.levels[47]=true
table.insert(C.stages,'50');C.levels[48]=true
table.insert(C.stages,'51');C.levels[49]=true
if dofile('mod/GAME/original/hsob/installed.lua') then table.insert(C.stages,'52');C.levels[50]=true end
if dofile('mod/GAME/original/sp/installed.lua') then table.insert(C.stages,'53');C.levels[51]=true end
for _,game in ipairs(dofile('mod/GAME/ports/lenen/installed.lua'))do
    table.insert(C.stages,game.code:sub(3))
    C.levels[game.level]=true
end
for _,id in ipairs(C.stages) do names['TH'..id..'@BossRush']=true end
local randomStages={['RogueTen@RogueTen']=true,['RogueTwo@RogueTwo']=true,['RogueAffixed@RogueAffixed']=true,['RogueDuo@RogueDuo']=true,['RogueChain@RogueChain']=true}
function C.supportsRecord(record)
    if type(record)~='table' or type(record.stageName)~='string' then return false end
    local ok,v=pcall(DeSerialize,record.stageExtendInfo)
    if not ok or type(v)~='table' then return false end
    if v.current_system and v.current_system~='' then return false end
    local native=v.__native_player_version~=nil
    if native and (not NativePlayers or not NativePlayers.enabled(v)) then return false end
    if names[record.stageName] then
        return not native or v.native_player_level==NativePlayers.practiceLevel(record.stageName)
    end
    if record.stageName=='Spell Practice@Spell Practice' then
        local group=v.sc_group
        return type(group)=='table' and C.levels[group[1]]==true
            and (not native or v.native_player_level==group[1])
            and _sc_pr_table[group[1]] and _sc_pr_table[group[1]][group[2]]~=nil
    end
    local sequence=dofile('mod/sequence_catalog.lua')
    for _,entry in ipairs(sequence.entries) do
        if record.stageName==entry.battle then
            if v.__sequence_version~=sequence.VERSION or v.sequence_key~=entry.key then return false end
            if entry.native then
                if v.__sequence_system_version then return false end
                if native then return v.native_player_level==entry.level and v.native_player_id==v.sequence_player end
                if entry.level>=38 then return v.sequence_player==nil end
                return v.sequence_player=='reimu' or v.sequence_player=='marisa'
            end
            if native then return false end
            if v.__sequence_system_version then
                if not SequenceResources or v.__sequence_system_version~=SequenceResources.VERSION then return false end
                return SequenceResources.machine(SequenceResources.gameByLevel[entry.level],v.sequence_player)~=nil
            end
            return true
        end
    end
    if native then return false end
    if randomStages[record.stageName] then
        for _,card in ipairs(v.rogue_run and v.rogue_run.cards or {}) do
            if not C.levels[card.level] then return false end
        end
        return true
    end
    return false
end
function C.supportsReplay(info)
    if type(info)~='table' or info.gameVersion~=plus.REPLAY_GAME_VERSION or type(info.stages)~='table' or #info.stages==0 then return false end
    for _,record in ipairs(info.stages) do if not C.supportsRecord(record) then return false end end
    return true
end
C.replayMessage='该录像的版本或关卡内容不受当前版本支持。'
return C
