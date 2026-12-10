-- 原作ScoreRecordingWorkspace的六机体符卡记录及合计页；存档读写由会话宿主负责。
local R={}
function R.new()
    local r={players={},combined={}}
    for selection=0,5 do r.players[selection]={}end
    return r
end
local function entry(rows,id)
    local value=rows[id]
    if not value then value={name='',clears=0,attempts=0};rows[id]=value end
    return value
end
function R.get(r,selection,id)return entry(assert(r.players[selection]),id)end
function R.attempt(r,selection,id,name)
    for _,rows in ipairs({assert(r.players[selection]),r.combined})do
        local value=entry(rows,id);value.name=name
        if value.attempts<99999 then value.attempts=value.attempts+1 end
    end
end
function R.clear(r,selection,id)
    for _,rows in ipairs({assert(r.players[selection]),r.combined})do
        local value=entry(rows,id);if value.clears<99999 then value.clears=value.clears+1 end
    end
end
-- cjson将数字key推断为数组；符卡ID是稀疏索引，持久化时必须显式转为对象key。
local function encode_rows(rows)
    local out={};for id,value in pairs(rows)do out[tostring(id)]={name=value.name,clears=value.clears,attempts=value.attempts}end
    return out
end
function R.encode(r)
    local out={version=1,players={},combined=encode_rows(r.combined)}
    for selection=0,5 do out.players[tostring(selection)]=encode_rows(r.players[selection])end
    return out
end
function R.decode(stored)
    local r=R.new();if not stored then return r end
    assert(stored.version==1,'TH12 符卡记录存档版本不支持')
    local function decode(rows,target)
        for key,value in pairs(rows)do
            local id=assert(tonumber(key),'TH12 符卡记录ID无效')
            assert(id>=0 and id==math.floor(id)and type(value.name)=='string'
                and type(value.clears)=='number'and type(value.attempts)=='number','TH12 符卡记录结构无效')
            target[id]={name=value.name,clears=value.clears,attempts=value.attempts}
        end
    end
    for selection=0,5 do decode(assert(stored.players[tostring(selection)]),r.players[selection])end
    decode(stored.combined,r.combined);return r
end
return R
