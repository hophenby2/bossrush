-- 精简分支的内容边界；保留实际level和符卡ID，只接受当前版本与当前内容范围。
local C={stages={'31','32','33','34','35','37','38','39','40','41','42','43'},ports={},levels={[29]=true,[30]=true,[31]=true,[32]=true,[33]=true,[35]=true,[36]=true,[37]=true,[38]=true,[39]=true,[40]=true,[41]=true}}
local names={}
for _,id in ipairs(C.stages) do names['TH'..id..'@BossRush']=true end
local randomStages={['RogueTen@RogueTen']=true,['RogueTwo@RogueTwo']=true,['RogueAffixed@RogueAffixed']=true,['RogueDuo@RogueDuo']=true,['RogueChain@RogueChain']=true}
function C.supportsRecord(record)
    if type(record)~='table' or type(record.stageName)~='string' then return false end
    local ok,v=pcall(DeSerialize,record.stageExtendInfo)
    if not ok or type(v)~='table' then return false end
    if v.current_system and v.current_system~='' then return false end
    local native=v.__native_player_version~=nil
    local group=v.sc_group
    if v.cave_key then
        local catalog=dofile('mod/GAME/cave/catalog.lua')
        local f=catalog.byKey[v.cave_key]
        if not f or v.__cave_version~=catalog.version or native or v.sequence_player or v.__sequence_system_version then return false end
        if record.stageName==catalog.levels[f.level].stageName then return true end
        if record.stageName~='Spell Practice@Spell Practice' or type(group)~='table' or group[1]~=f.level then return false end
        local unit=_sc_pr_table[f.level] and _sc_pr_table[f.level][group[2]]
        if not unit then return false end
        local card=unit.sc_group[1].card
        return card.cave_key==f.key or (f.key=='v15_216' and card.futari_bar==group[2])
    end
    local futariSpell=record.stageName=='Spell Practice@Spell Practice' and type(group)=='table' and group[1]==102
    if record.stageName=='futari15@Futari15' or futariSpell then
        if native or v.sequence_player or v.__sequence_system_version or v.__futari15_version~=1 then return false end
        if not futariSpell then return true end
        local unit=_sc_pr_table[102] and _sc_pr_table[102][group[2]]
        return unit~=nil and unit.sc_group[1].card.futari_bar==group[2]
    end
    local soloSpell=record.stageName=='Spell Practice@Spell Practice' and type(group)=='table' and group[1]==101
    if record.stageName=='solo@SoloBoss' or soloSpell then
        local catalog=dofile('mod/GAME/solo/catalog.lua')
        if native or v.sequence_player or v.__sequence_system_version
            or v.__solo_version~=catalog.version or not catalog.byKey[v.solo_key] then return false end
        if not soloSpell then return true end
        local unit=_sc_pr_table[catalog.level] and _sc_pr_table[catalog.level][group[2]]
        return unit~=nil and unit.sc_group[1].card.solo_key==v.solo_key
    end
    local mathStage=record.stageName=='stagetest@MathTest'
    local mathSpell=record.stageName=='Spell Practice@Spell Practice' and type(group)=='table' and group[1]==100
    if mathStage or mathSpell then
        local cards=v.math_stage_cards
        local model=dofile('mod/GAME/stagetest_patterns.lua')
        -- 前两批的显示、判定和运动未变，继续接受其v4/v5录像。
        local limit=v.__math_stage_version==model.VERSION and #model.catalog
            or v.__math_stage_version==5 and 18 or v.__math_stage_version==4 and 12 or 0
        if native or limit==0 or type(cards)~='table' or #cards<1 or #cards>limit then return false end
        for _,id in ipairs(cards) do
            if type(id)~='number' or id%1~=0 or id<1 or id>limit then return false end
        end
        if mathSpell then
            local unit=_sc_pr_table[100] and _sc_pr_table[100][group[2]]
            if #cards~=1 or not unit or unit.sc_group[1].card.math_index~=cards[1] then return false end
        end
        return v.sequence_player==nil and v.__sequence_system_version==nil
    end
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
