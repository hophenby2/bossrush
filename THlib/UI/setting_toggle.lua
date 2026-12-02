-- 设置页与高级选项共用的六边形开关：空心未选中，绿色实心选中。
return function(x,y,height,checked,alpha,focused,color)
    SetImageState('white','',alpha*255,0,0,0)
    misc.SectorRender(x+1,y-1,height/3,height/2.7,0,360,6)
    SetImageState('white','',alpha*255,unpack(color))
    misc.SectorRender(x,y,height/3,height/2.7,0,360,6)
    if checked then
        SetImageState('white','',alpha*255,0,0,0)
        misc.SectorRender(x+1,y-1,0,height/4,0,360,6)
        local brightness=focused and 1 or .5
        SetImageState('white','',alpha*255,189*brightness,252*brightness,201*brightness)
        misc.SectorRender(x,y,0,height/4,0,360,6)
    end
end
