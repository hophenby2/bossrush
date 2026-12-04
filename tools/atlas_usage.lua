-- 离线读取真实动画、预制体与加载器依赖；不按图片文件名推断分组。
local rows,sources,excluded={},{},{}
local function read(path)sources[path]=true;return dofile(path)end
local function claim(path,owner,contract)
    local row=rows[path]
    if not row then row={path=path,pool='global',contract=contract,uses={}};rows[path]=row end
    assert(row.contract==contract,'同一贴图存在未经核对的不同加载路径：'..path)
    row.uses[owner]=true
end
local function strings(value,fn)
    if type(value)=='string'then fn(value)
    elseif type(value)=='table'then for _,v in pairs(value)do strings(v,fn)end end
end
local function clipRefs(value,clips,images,emit,seen)
    seen=seen or {}
    strings(value,function(key)
        if images[key]then emit(key)end
        if clips[key]and not seen[key]then seen[key]=true;clipRefs(clips[key],clips,images,emit,seen)end
    end)
end
local d=read('THlib/native_player_visual_data.lua')
sources['THlib/native_player_visual.lua']=true;sources['THlib/native_player_death.lua']=true
for _,map in ipairs({d.unity.lasers,d.unity.playerlasers})do for _,key in pairs(map)do excluded['Resources/native_players/source/'..key..'.png']='原生激光/重复UV'end end
excluded['Resources/native_players/source/43_marisa_laser.png']='重复UV光束'
local function native(value,owner)
    clipRefs(value,d.unity.clips,d.images,function(key)
        claim('Resources/native_players/source/'..key..'.png',owner,'native-sprite')
    end)
end
for key,player in pairs(d.players)do native(player,'native/player/'..key)end
for key,enemy in pairs(d.unity.enemies)do native(enemy,'native/enemy/'..key)end
for key,clip in pairs(d.unity.bulletclips)do native(clip,'native/bullet/'..key)end
native(d.unity.items,'native/items/36')
for key,prefab in pairs(d.unity.prefabs)do native(prefab,'native/prefab/'..key)end
-- 未被上层表显式引用的动画仍属于同一实际动画的生命周期，保留独立动画依赖。
for key,clip in pairs(d.unity.clips)do native(clip,'native/clip/'..key)end
local p=read('mod/GAME/th38/native_players/data.lua')
sources['mod/GAME/th38/native_players/bridge.lua']=true
for key,prefab in pairs(p.prefabs)do
    clipRefs(prefab,p.clips,p.sprites,function(sprite)
        claim('Resources/th38/player/'..sprite..'.png','unity/player-prefab/'..key,'unity-player-sprite')
    end)
end
local a=read('mod/GAME/th38/actors.lua')
sources['mod/GAME/th38/actor.lua']=true
local function actorNodes(nodes,owner)
    local found={}
    local function sprite(key)if a.sprites[key]then
        local file=a.sprites[key].file
        claim('Resources/th38/actors/'..file,owner,'unity-boss-sprite');found[key]=true
    end end
    for _,node in ipairs(nodes)do
        if node.sprite then sprite(node.sprite)end
        local controller=a.controllers[node.controller]
        for _,clip in pairs(controller and controller.states or {})do
            for _,track in ipairs(clip.tracks)do
                if track.path==''then for _,frame in ipairs(track.keys)do sprite(frame[2])end end
            end
        end
    end
    return found
end
for key,profile in pairs(a.profiles)do actorNodes(profile.nodes,'unity/boss-prefab/'..key)end
-- 立绘和符卡背景保留独立：与战斗身体的驻留/采样方式不同。
local m=read('mod/GAME/th38/mist_data.lua');sources['mod/GAME/th38/mist.lua']=true
for _,sprite in ipairs(m.sprites)do claim(sprite.file,'unity/birth-mist','unity-mist')end
local e=read('mod/GAME/th38/bullet_effects_data.lua')
sources['mod/GAME/th38/bullet_effects.lua']=true;sources['mod/GAME/th38/particles.lua']=true
for key,prefab in pairs(e.prefabs)do
    strings(prefab,function(sprite)if e.sprites[sprite]then claim(e.sprites[sprite].file,'unity/bullet-effect/'..key,'unity-bullet-effect')end end)
end
-- prepare一次加载整套Sprite，未由Prefab字符键直接引用的仍在同一全局特效集合。
for key,sprite in pairs(e.sprites)do claim(sprite.file,'unity/bullet-effect-resident','unity-bullet-effect')end
local result={version=2,images={},sources={},excluded=excluded}
for _,row in pairs(rows)do
    local uses={};for owner in pairs(row.uses)do uses[#uses+1]=owner end;table.sort(uses);row.uses=uses
    result.images[#result.images+1]=row
end
table.sort(result.images,function(x,y)return x.path<y.path end)
for source in pairs(sources)do result.sources[#result.sources+1]=source end;table.sort(result.sources)
local function encode(v)
    if type(v)=='string'then return '"'..v:gsub('[%z\1-\31\\"]',function(c)
        if c=='"'or c=='\\'then return '\\'..c end;return ('\\u%04x'):format(c:byte())end)..'"'end
    if type(v)=='number'or type(v)=='boolean'then return tostring(v)end
    local out={}
    if #v>0 then for _,x in ipairs(v)do out[#out+1]=encode(x)end;return '['..table.concat(out,',')..']'end
    for k,x in pairs(v)do out[#out+1]=encode(k)..':'..encode(x)end;table.sort(out);return '{'..table.concat(out,',')..'}'
end
io.write(encode(result),'\n')
