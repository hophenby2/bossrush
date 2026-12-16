-- TH16 464F10：D3D源/目标混合因子；各模式单独注册，不能套用项目Soft Additive。
local B={}
-- Sub 直接提交当前图元。采样、顶点雾和深度状态只属于当前场景。
function B.windows(c)
    local point,u,v,sky
    c.depth=0
    c.sampler=function(name,nearest,x,y)point,u,v=nearest,x,y end
    c.blend=function(mode,fog)sky=fog;return mode end
    c.draw_native=function(texture,blend,kind,vertices)
        lstg.RenderOriginal16(texture,blend,kind,vertices,point,u or 1,v or 1,c.depth,sky)
        point,u,v,sky=nil,nil,nil,nil
        return true
    end
end
local modes={}
local sampler_states=setmetatable({},{__mode='k'})
local alpha_program,fog_program
function B.sampler(name,point,u,v)
    local resource=assert(FindResTexture(name)or FindResRenderTarget(name),'TH16采样纹理不存在：'..name)
    local texture=assert(resource:getTexture());local key=(point and'p'or'l')..u..':'..v
    if sampler_states[texture]==key then return end
    local address=ccb.SamplerAddressMode;local map={[0]=address.REPEAT,[1]=address.CLAMP_TO_EDGE,[2]=address.MIRROR_REPEAT}
    local x,y=assert(map[u],'TH16 U轴采样模式未接入：'..u),assert(map[v],'TH16 V轴采样模式未接入：'..v)
    local filter=point and ccb.SamplerFilter.NEAREST or ccb.SamplerFilter.LINEAR
    assert(lstg.AndroidFlushRenderState,'TH16采样状态批次边界未提供')()
    texture:setTexParameters(filter,filter,x,y);sampler_states[texture]=key
end
function B.blend(mode,sky)
    local key=sky and('fog:'..mode)or mode
    if modes[key]then
        if sky then B.fog(modes[key],sky,mode)end
        return modes[key]
    end
    local factor,op=ccb.BlendFactor,ccb.BlendOperation
    local states={
        [0]={op.ADD,factor.SRC_ALPHA,factor.ONE_MINUS_SRC_ALPHA},
        [1]={op.ADD,factor.SRC_ALPHA,factor.ONE},
        [2]={op.RESERVE_SUBTRACT,factor.SRC_ALPHA,factor.ONE},
        [3]={op.ADD,factor.ONE,factor.ZERO},
        [4]={op.ADD,factor.ONE_MINUS_DST_COLOR,factor.ONE_MINUS_SRC_COLOR},
        [5]={op.ADD,factor.DST_COLOR,factor.ZERO},
        [6]={op.ADD,factor.ONE_MINUS_SRC_COLOR,factor.ONE_MINUS_SRC_ALPHA},
        [7]={op.ADD,factor.DST_ALPHA,factor.ONE_MINUS_DST_ALPHA}}
    if mode==8 or mode==9 then
        local minimum,maximum=assert(lstg.AndroidBlendMinMaxOperations,'TH16 MIN/MAX原生混合未接入')()
        states[8],states[9]={minimum,factor.SRC_ALPHA,factor.ONE},{maximum,factor.SRC_ALPHA,factor.ONE}
    end
    local state=assert(states[mode],'TH16混合模式尚未绑定：'..mode)
    local program
    if sky then
        if not fog_program then
            local path='game/shader/original16_fog.frag'
            assert(cc.FileUtils:getInstance():isFileExist(path),'TH16顶点雾着色器文件缺失')
            local vertex='game/shader/original16_fog.vert'
            assert(cc.FileUtils:getInstance():isFileExist(vertex),'TH16顶点雾顶点着色器文件缺失')
            fog_program=assert(CreateShaderProgramFromPath(vertex,path),'TH16顶点雾着色器创建失败')
        end
        program=fog_program
    elseif mode==3 then program=assert(lstg.RenderMode:getByName('mul+alpha')):getProgram()
    else
        if not alpha_program then
            local path='game/shader/original16_color.frag'
            assert(cc.FileUtils:getInstance():isFileExist(path),'TH16透明度测试着色器文件缺失')
            alpha_program=assert(CreateShaderProgramFromPath('shader/Fog_Liner.vert',path),'TH16透明度测试着色器创建失败')
        end
        program=alpha_program
    end
    local name='original16:blend:'..key
    assert(lstg.RenderMode:create(name,state[1],state[2],state[3],program),'TH16混合模式创建失败')
    assert(lstg.AndroidSetBlendAlpha,'TH16原始Alpha混合未接入')(name,state[1],state[2],state[3])
    modes[key]=name;if sky then B.fog(name,sky,mode)end;return name
end
function B.fog(name,sky,mode)
    assert(lstg.AndroidFlushRenderState,'TH16雾参数批次边界未提供')()
    local render=assert(lstg.RenderMode:getByName(name))
    render:setFloat('u_fogStart',sky[1]);render:setFloat('u_fogEnd',sky[2])
    render:setColor('u_fogColor',Color(sky[6]%256,sky[5]%256,sky[4]%256,sky[3]%256))
    render:setFloat('u_alphaTest',mode==3 and 0 or 1)
end
return B
