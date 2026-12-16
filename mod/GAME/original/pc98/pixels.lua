-- 原生画面上传：资源池拥有独立纹理，退出时先释放图像再释放纹理。
local P={}
-- Sub 直接持有 RGBA8 纹理。两层各自管理句柄，释放不依赖当前资源池。
if lstg and lstg.UploadPC98Pixels then
    function P.new(name,width,height,rgba)
        return{name=name,width=width,height=height,texture=lstg.UploadPC98Pixels(nil,width,height,rgba)}
    end
    function P.update(p,rgba)
        lstg.UploadPC98Pixels(assert(p.texture),p.width,p.height,rgba)
    end
    function P.draw(p,x,y,scale,blend)
        lstg.DrawPC98Pixels(assert(p.texture),x,y,scale or 1,blend=='pc98:affix:premul')
    end
    function P.stop(p)
        if p.texture then lstg.ClosePC98Pixels(p.texture);p.texture=nil;p.stopped=true end
    end
    return P
end
function P.new(name,width,height,rgba)
    assert(lstg.AndroidCreateTexturePixels and lstg.AndroidUpdateTexturePixels,'当前引擎缺少PC-98画面上传接口')
    assert(not CheckRes('tex',name),'PC-98画面纹理名称冲突')
    local pool=GetResourceStatus()
    local texture=assert(lstg.AndroidCreateTexturePixels(name,width,height,rgba),'PC-98独立画面纹理创建失败')
    lstg.getResourcePool()[pool][1]:insert(name,texture)
    SetTextureSamplerState(texture,'point-clamp')
    local p={name=name,image=name..':image',pool=pool,width=width,height=height,texture=texture}
    LoadImage(p.image,name,0,0,width,height);return p
end
function P.update(p,rgba)
    assert(not p.stopped,'PC-98画面已经释放');assert(lstg.AndroidUpdateTexturePixels(p.texture,p.width,p.height,rgba))
end
function P.draw(p,x,y,scale,blend)
    SetImageState(p.image,blend or '',Color(255,255,255,255));Render(p.image,x,y,0,scale or 1,scale or 1)
end
function P.stop(p)
    if p.stopped then return end;p.stopped=true;RemoveResource(p.pool,2,p.image);RemoveResource(p.pool,1,p.name);p.texture=nil
end
return P
