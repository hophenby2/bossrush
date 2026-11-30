-- 星蝶联动只查询专用蝴蝶标记，避免每颗星逐帧遍历整组不可消弹。
-- 原脚本的标记判断、Dist及后续协程不变；位置/分组/标记均实时读取。
return function(env)
    local index={use_index=true}
    local members=setmetatable({},{__mode='k'})
    local originalList=env.ObjList
    local valid=env.IsValid
    local group=env.GROUP_INDES
    local function nextMarker(list,previous)
        local o=next(list,previous)
        while o do
            if valid(o) then
                if o.group==group then return o,o end
            else
                list[o]=nil
            end
            o=next(list,o)
        end
    end
    local function query(requested)
        if not index.use_index or requested~=group then return originalList(requested) end
        return nextMarker,members,nil
    end
    local marker=assert(env._editor_class.stage_3_boss_yuyuko_Spell2_starbutterfly_bullet1)
    local init=assert(marker.init)
    marker.init=function(o,...)
        init(o,...)
        -- 先登记尚未激活的标记；15帧后改为1时，同帧后续星弹立即可见。
        members[o]=true
    end
    marker[1]=marker.init
    local constructors={}
    for _,name in ipairs({
        'stage_3_boss_marisa_Spell2_star1_bullet',
        'stage_3_boss_marisa_Spell2_star1_HL_bullet_HL',
    }) do
        local sourceInit=assert(env._editor_class[name].init)
        assert(getfenv(sourceInit)==env,'星蝶查询入口已被其他环境包装：'..name)
        -- 仅这两个构造器及其内部协程使用候选索引。
        -- 其他全组操作继续走原ObjList，原脚本全局变量的写入仍回到作品环境。
        local scope=setmetatable({ObjList=query},{__index=env,__newindex=env})
        setfenv(sourceInit,scope)
        constructors[#constructors+1]={sourceInit,scope}
    end
    function index.setEnabled(enabled)
        index.use_index=enabled
        -- 对照时恢复原构造器环境，避免把额外的环境转发也算进旧路径成本。
        for _,row in ipairs(constructors) do setfenv(row[1],enabled and row[2] or env) end
    end
    function index.clear() members=setmetatable({},{__mode='k'}) end
    return index
end
