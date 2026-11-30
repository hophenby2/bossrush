-- 私有诊断开关 graphics：验证宽屏 RT 坐标、NPOT 平铺和 2D/3D 批次切换。
local Q = {}
function Q.run()
    local options=io.open('User/android-diagnostics','rb')
    local mode=options and options:read('*a') or ''
    if options then options:close() end
    local iaCompare=mode:match('input%-assembler%-compare')~=nil
    local uniformCompare=mode:match('uniform%-compare')~=nil
    local textCompare=mode:match('text%-compare')~=nil
    local compare=textCompare or iaCompare or uniformCompare or mode:match('batch%-compare')~=nil
    -- 像素对照中固定FPS文字，避免两张静态画面因帧率数字变化产生伪差异。
    if compare then GetFPS=function() return 60 end;lstg.GetFPS=GetFPS end
    local s = stage.New('android_graphics', true, true)
    function s:init()
        LoadTexture('android:checker', 'android/test-sampler.png')
        SetTextureSamplerState('android:checker', 'nearest+wrap')
        LoadImage('android:clip-probe','android:checker',0,0,1,1)
        CreateRenderTarget('android:coordinates')
        CopyImage('android:object-probe','white')
        SetImageState('android:object-probe','',Color(255,70,130,230))
        local function init(o,x)
            o.img='android:object-probe';o.group=GROUP.GHOST;o.layer=1000;o.bound=false;o.colli=false
            o.x,o.y=x,40;o.vy=compare and 0 or 1;o.hscale,o.vscale=1,1
        end
        -- 仅用原生速度积分，从 y=40 移动到截图里的 y≈100，检查空场中的两条矩阵更新路径。
        New(Class(object,{init=init,render=DefaultRenderFunc},true),140)
        New(Class(object,{init=init,render=function(o) DefaultRenderFunc(o) end},true),170)
    end
    function s:frame()
        if compare then
            -- 固定同一画面，对比原上传和集中上传，包含超过16位索引容量的多材质数据。
            local optimized=self.timer>=61
            if textCompare then optimized=self.timer>=100 and self.timer<220 end
            if iaCompare then lstg.AndroidReuseInputAssemblers(optimized)
            elseif uniformCompare then lstg.AndroidSharedUniforms(optimized)
            elseif textCompare then lstg.AndroidStableTextLayout(optimized)
            else lstg.AndroidStreamUploads(optimized);lstg.AndroidGroupedUploads(optimized) end
            if self.timer==60 or self.timer==(textCompare and 150 or 62) then
                if not plus.DirectoryExists('snapshot') then plus.CreateDirectory('snapshot') end
                Snapshot('snapshot/android-'..(textCompare and 'text-' or iaCompare and 'input-assembler-' or uniformCompare and 'uniforms-' or 'triangles-')..(optimized and 'grouped' or 'original')..'.png')
            end
            -- 截图异步读回；截图前后都保留稳定画面和同一开关，避免跨组。
            if textCompare and (self.timer==210 or self.timer==250) then
                Snapshot('snapshot/android-text-changed-'..(optimized and 'grouped' or 'original')..'.png')
            end
        elseif self.timer==60 then
            if not plus.DirectoryExists('snapshot') then plus.CreateDirectory('snapshot') end
            Snapshot('snapshot/android-graphics.png')
        end
        if self.timer==90 then lstg.SystemLog('BOSSRUSH_GRAPHICS_READY: 转场后稳定像素画面') end
    end
    function s:render()
        SetViewMode('ui'); RenderClear(Color(255,0,0,0))
        PushRenderTarget('android:coordinates')
        RenderClear(Color(255,0,0,0)); SetViewMode('world')
        local w = lstg.world
        local rectangles = {
            {w.l,0,0,w.t,Color(255,255,0,0)}, {0,w.r,0,w.t,Color(255,0,255,0)},
            {w.l,0,w.b,0,Color(255,0,0,255)}, {0,w.r,w.b,0,Color(255,255,255,0)},
        }
        for _,r in ipairs(rectangles) do SetImageState('white','',r[5]); RenderRect('white',r[1],r[2],r[3],r[4]) end
        -- 中心在视口外而角点仍可见：覆盖四边、旋转、负缩放和RT内透明叠加。
        local clips={{-210,40,0,48,30},{210,80,0,-48,30},{-100,240,35,48,60},
            {80,-240,-35,48,-60},{-222,-80,45,90,90},{222,-120,-45,-90,90},
            {-600,0,0,20,20},{600,0,0,20,20}}
        for i,p in ipairs(clips) do
            SetImageState('android:clip-probe',i%2==0 and 'mul+add' or '',Color(160,230,100,190))
            Render('android:clip-probe',unpack(p))
        end
        PopRenderTarget('android:coordinates')
        local x1,y1=WorldToScreen(w.l,w.t); local x2,y2=WorldToScreen(w.r,w.b)
        local white=Color(255,255,255,255)
        RenderTexture('android:coordinates','',
            {w.l,w.t,.5,x1,y1,white}, {w.r,w.t,.5,x2,y1,white},
            {w.r,w.b,.5,x2,y2,white}, {w.l,w.b,.5,x1,y2,white})
        SetViewMode('ui')
        RenderTexture('android:checker','',
            {20,450,.5,0,0,white}, {240,450,.5,12,0,white},
            {240,90,.5,12,8,white}, {20,90,.5,0,8,white})
        local k,dx,dy=screen.scale,screen.dx,screen.dy
        local portrait=AndroidPortrait and AndroidPortrait.enabled()
        local px,py=portrait and 330 or 760,portrait and screen.height-180 or 270
        SetViewport(px*k+dx,(px+160)*k+dx,py*k+dy,(py+160)*k+dy)
        SetPerspective(0,0,4,0,0,0,0,1,0,math.pi/2,1,.1,20)
        SetImageState('white','',Color(255,180,60,220))
        Render4V('white',-2,2,0,2,2,0,2,-2,0,-2,-2,0)
        SetViewMode('ui')
        RenderTTF('title','Android 2D / RT / NPOT / 3D',480,520,white,'centerpoint')
        if compare and not textCompare and self.timer>=58 and self.timer<=64 then
            for i=0,20479 do
                local row=math.floor(i/64)
                SetImageState('white',row%2==0 and '' or 'mul+add',Color(100,70+i%160,90+row%150,210))
                Render('white',30+(i%64)*5,110+(row%64)*3,0,4,2)
            end
        end
        if textCompare then
            -- 同字串的多个实例、三种对齐、多行、变色与缩放，覆盖HUD的五重描边。
            local changed=self.timer>=180
            for i,align in ipairs(changed and {'right','left','center'} or {'left','center','right'}) do
                local x=300+i*100
                ui:RenderText('title',changed and '挑战倍率 ×123.4' or '雪莲华 HUD 0123456789',x,460-i*50,changed and .65 or .5,
                    Color(180+i*20,60*i,250-40*i,220),align,'vcenter')
                RenderTTF2('title','多行文字\nAlignment',x,250-i*50,.6,white,align,'bottom')
                SetFontState('Score','',Color(160+i*25,70*i,230,140))
                RenderText('Score','0123456789',x,90-i*20,.8,align)
            end
            lstg.RenderTTF('title','矩形内换行文字 wrap 0123456789',270,changed and 490 or 650,530,590,16,white,.7)
        end
        if uniformCompare then
            -- 同帧改变矩阵、雾参数与混合，防止仅按大小/哈希误共享不同uniform。
            for i=0,5 do
                SetFog(0,100,Color(255,30*i,255-30*i,60))
                SetImageState('white',i%2==0 and 'add+alpha' or 'add+add',Color(140,60,120,200))
                RenderRect('white',250+44*i,284+44*i,400,430)
            end
            SetFog()
        end
        SetViewMode('world')
    end
    stage.Set('none','android_graphics')
end
return Q
