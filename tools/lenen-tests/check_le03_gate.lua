-- Exercise the actual sequence loop at the EX+α boundary with empty chapters.
local entry={native='lenen',level=54,title='Le03'}
local extra={level=54,name='EX',units={}}
local hidden={level=54,name='EX+α',units={}}
local catalog={
    entries={},
    get=function() return entry end,
    chapters=function(_,_,practice)
        return practice and {hidden} or {extra,hidden}
    end,
    chapterForRun=function(_,chapter) return chapter end,
}
local state
local env=setmetatable({
    dofile=function(path)
        if path=='mod/sequence_catalog.lua' then return catalog end
    end,
    lstg={var={}},
    NativePlayers={state=function() return state end},
},{__index=_G})
local sequence=setfenv(assert(loadfile('mod/original_sequence.lua')),env)()
function sequence.finish(scene,won) assert(won);scene.won=true end
local function check(souls,practice,count,last)
    local v=env.lstg.var
    v.sequence_practice_chapter=practice
    state=souls and {lenen=true,souls=souls} or nil
    local scene={}
    sequence.run(scene,'le03_1_4')
    local r=v.sequence_run
    assert(scene.won and r.total==count and r.completed==count and r.chapter_name==last)
    if practice then assert(r.lenenSouls==nil) else assert(r.lenenSouls==(souls or 0)) end
end
check(nil,nil,1,'EX')
check(999,nil,1,'EX')
check(1000,nil,2,'EX+α')
check(1001,nil,2,'EX+α')
check(0,'EX+α',1,'EX+α')
print('Le03 EX+α transition, project machine and chapter practice verified')
