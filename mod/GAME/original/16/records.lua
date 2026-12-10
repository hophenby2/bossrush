-- 原作Scorefile四角色及合计页；普通游玩/符卡练习分别计数，季节不拆分记录。
local R={}
function R.new()
    local r={players={},combined={}}
    for character=0,3 do r.players[character]={}end
    return r
end
local function entry(rows,id)
    local row=rows[id]
    if not row then row={name='',attempts={[0]=0,[1]=0},captures={[0]=0,[1]=0}};rows[id]=row end
    return row
end
function R.get(r,character,id)return entry(assert(r.players[character]),id)end
function R.attempt(r,character,id,name,practice)
    local mode=practice and 1 or 0
    for _,rows in ipairs({assert(r.players[character]),r.combined})do
        local row=entry(rows,id);row.name=name;row.attempts[mode]=math.min(99999,row.attempts[mode]+1)
    end
end
function R.capture(r,character,id,practice)
    local mode=practice and 1 or 0
    for _,rows in ipairs({assert(r.players[character]),r.combined})do
        local row=entry(rows,id);row.captures[mode]=math.min(99999,row.captures[mode]+1)
    end
end
local function encode_rows(rows)
    local out={}
    for id,row in pairs(rows)do out[tostring(id)]={name=row.name,
        attempts={['0']=row.attempts[0],['1']=row.attempts[1]},captures={['0']=row.captures[0],['1']=row.captures[1]}}end
    return out
end
function R.encode(r)
    local out={version=1,players={},combined=encode_rows(r.combined)}
    for character=0,3 do out.players[tostring(character)]=encode_rows(r.players[character])end
    return out
end
function R.decode(stored)
    local r=R.new();if not stored then return r end
    assert(stored.version==1,'TH16符卡记录版本不支持')
    local function decode(rows,target)
        for key,value in pairs(rows)do
            local id=assert(tonumber(key),'TH16符卡记录ID无效')
            assert(id>=0 and id<119 and id==math.floor(id)and type(value.name)=='string','TH16符卡记录结构无效')
            local row=entry(target,id);row.name=value.name
            for _,kind in ipairs({'attempts','captures'})do for mode=0,1 do
                local n=assert(value[kind][tostring(mode)])
                assert(type(n)=='number'and n>=0 and n<=99999 and n==math.floor(n),'TH16符卡次数无效')
                row[kind][mode]=n
            end end
        end
    end
    for character=0,3 do decode(assert(stored.players[tostring(character)]),r.players[character])end
    decode(assert(stored.combined),r.combined);return r
end
return R
