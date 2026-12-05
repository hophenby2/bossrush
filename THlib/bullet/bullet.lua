
local cos, sin = cos, sin
local max = max
local table = table
local ChangeImage
-- 朝向仅用于绘制；部分 ECL 用 rot 计算下一帧位移，不能让引擎 navi 回写破坏弹道。
local function follows(style)
    style=style.visual_style or style
    return style~=star_small and style~=star_big and style~=music
end
local function motion_angle(self)
    local x,y=self.dx or 0,self.dy or 0
    if x*x+y*y<1e-12 then x,y=self.vx or 0,self.vy or 0 end
    if x*x+y*y>=1e-12 then return math.deg(math.atan2(y,x)) end
end
local function render_rotation(self)
    local p=self.imgclass.native_profile
    if p then
        if p.spin~=0 then return -(self.ani-(self._native_visual_start or 0)+1)*p.spin*180/math.pi end
        if not p.follow then return 0 end
        -- 原生逻辑角与贴图角分开，不能为了自转改rot而改变下一帧的弹道。
        if self.th06_angle then return -self.th06_angle*180/math.pi end
        if self.ex_angle then return self.ex_angle*180/math.pi end
        if self.tb then return -self.tb.angle*180/math.pi end
        if self.th07_cull_managed then return self._original_collision_rot or self.rot end
        local vx,vy=self.vx or 0,self.vy or 0
        if vx*vx+vy*vy>=1e-12 then return math.deg(math.atan2(vy,vx)) end
        return motion_angle(self) or self._motion_rot or self._original_collision_rot or self.rot
    end
    local follow=self.auto_rotate
    if follow==nil then follow=self._follow_motion and (self.omiga or 0)==0 end
    if follow then return motion_angle(self) or self._motion_rot or self.rot end
    return self.rot
end
--------------------------
---支持妖梦斩击效果变化，开启gray即可
---支持拖影
---@class bullet
local bullet = Class(object)
_G.bullet = bullet
function bullet:frame()
    if self._native_anm then OriginalBulletVisual.step_anm(self) end
    -- 这些原作后端已有独立逻辑角，绘制不会使用通用运动朝向。
    if not (self._native_anm and (self.tb or self.th06_angle or self.ex_angle or self.th07_cull_managed)) then
        self._motion_rot=motion_angle(self) or self._motion_rot
    end
    task.Do(self)
    -- 原作弹的换色/消弹由自己的 ECL/ANM 决定；通用 gray 会把八色精灵索引换到消散图上。
    if self._native_anm then return end
    if (lstg.var.gray or self.own_gray) and (not self._no_gray) then
        if self._index ~= 16 then
            ChangeImage(self, self.imgclass, 16, true)
        end
        table.insert(self.graysmear, { x = self.x, y = self.y, rot = render_rotation(self), alpha = 80, img = self.img, hscale = self.hscale, vscale = self.vscale })
    else
        if self._index ~= self.real_index then
            ChangeImage(self, self.imgclass, self.real_index)
        end
    end
    local s
    for i = #self.graysmear, 1, -1 do
        s = self.graysmear[i]
        s.alpha = max(0, s.alpha - 10)
        if s.alpha == 0 then
            table.remove(self.graysmear, i)
        end
    end
end
function bullet:kill()
    if self._native_anm and OriginalBulletVisual.emit_despawn(self,true) then return end
    local w = lstg.world
    New(item.obj.faith_minor, self.x, self.y)
    if self._index and BoxCheck(self, w.boundl, w.boundr, w.boundb, w.boundt) then
        BulletBreak_Table:New(self.x, self.y, self._index,self)
    end
    if self.imgclass.size == 2.0 then
        self.imgclass.del(self)
    end
end
function bullet:del()
    if self._original_silent_remove then return end
    if self._native_anm and OriginalBulletVisual.emit_despawn(self,false) then return end
    --	self.imgclass.del(self)
    local w = lstg.world
    if self.imgclass.size == 2.0 then
        self.imgclass.del(self)
    end
    if self._index and BoxCheck(self, w.boundl, w.boundr, w.boundb, w.boundt) then
        BulletBreak_Table:New(self.x, self.y, self._index,self)
    end
end
function bullet:render()
    if self._native_anm and OriginalBulletVisual.render_anm(self) then return end
    local c = self.imgclass
    local drawrot=render_rotation(self)
    for _, s in ipairs(self.graysmear) do
        c.SetColorFunc(s.img, "add+alpha", s.alpha, 255, 255, 255)
        c.RenderFunc(s.img, s.x, s.y, s.rot, s.hscale, s.vscale, 0.5, self.ani)
    end
    if self.graze2 and self.graze2 > 0 and self.graze2ing then
        local t = int((self.ani + self.gzz_off) / 6) % 4 * 90
        c.SetColorFunc(self.img, self._blend, self._a, self._r, self._g * 0.7, self._b * 0.7)
        c.RenderFunc(self.img, self.x + cos(t), self.y + sin(t), drawrot, self.hscale, self.vscale, 0.5, self.ani)
        self.graze2ing = nil
    else
        c.SetColorFunc(self.img, self._blend, self._a, self._r, self._g, self._b)
        c.RenderFunc(self.img,self.x,self.y,drawrot,self.hscale,self.vscale,0.5,self.ani)
    end
end

---@param imgclass bulletStyle
---@param index number
---@param stay boolean
---@param destroyable boolean
---@param fogtime number@雾化时间
function bullet:init(imgclass, index, stay, destroyable, fogtime)
    self._blend, self._a, self._r, self._g, self._b = "", 255, 255, 255, 255
    self._layer = -200
    self.logclass = self.class
    self.imgclass = imgclass
    self.class = imgclass
    self.own_gray = false
    self._no_gray = false
    self.smear = {}
    self.graysmear = {}
    self.group = destroyable and 1 or 5
    self.fogtime = fogtime or 11
    --绀珠传用的
    self.graze2 = 0
    self.gzz_off = imgclass.native_game and 0 or ran:Int(0, 60)
    if tonumber(index) then
        self.colli = true
        self.stay = stay
        index = int(Forbid(index, 1, 16))
        self.layer = self._layer + 100 - imgclass.size * 0.001 + index * 0.00001
        self._index = index
        self.real_index = index
        self.index = int((index + 1) / 2)
    end
    imgclass.init(self, index)
    if imgclass.native_game then self.class=self.logclass end
    self._native_visual_start=self.ani
    if imgclass.native_game==7 or imgclass.native_game==95 or imgclass.native_game==10 then self.bound=false end
    self._follow_motion=follows(imgclass)
    self._motion_rot=self.rot
end

---@param layer number
---@param real boolean@图层真正是这个(可能会被覆盖)
function bullet:SetLayer(layer, real)
    if real then
        self.layer = layer
    else
        self._layer = layer or LAYER.ENEMY_BULLET
        self.layer = self._layer + ((self.class == self.logclass) and 0 or 100) - self.imgclass.size * 0.001 + self._index * 0.00001
    end
end

---@param imgclass bulletStyle
---@param index number
---@param fake boolean@设置假颜色，目前用于妖梦时缓子弹变灰效果
function bullet:ChangeImage(imgclass, index, fake)
    local changed=self.imgclass~=imgclass
    if self.class == self.imgclass then
        self.class = imgclass
        self.imgclass = imgclass
    else
        self.imgclass = imgclass
    end
    if not fake then
        self.real_index = index
    end
    self._index = index
    imgclass.init(self, self._index)
    if changed then
        self._follow_motion=follows(imgclass)
        -- etSprite重开ANM脚本：自转从新弹型的首帧开始，灰化换色不重开。
        self._native_visual_start=self.ani
    end
end
ChangeImage = bullet.ChangeImage
bullet.GetRenderRotation=render_rotation

---取消雾化效果
function bullet:RemoveFog()
    self.timer = self.fogtime
end

---重新雾化
function bullet:RestartFog()
    self.class = self.imgclass
    self.timer = 0
end

bullet.ReBound = object.ReBound
bullet.Shuttle = object.Shuttle

---自动根据style设置角度
---并返回设置速度时是否要设置朝向
function bullet:GetNavi()
    if self.imgclass.native_profile then return self.imgclass.native_profile.follow end
    local style=self.imgclass.visual_style or self.imgclass
    self.rot = (style == music) and -90 or self.rot
    return follows(style)
end
----------------------------------------------------------------

------bullet_break--------
--牺牲内存优化运行性能
LoadTexture('etbreak', 'THlib\\bullet\\etbreak.png')
for j = 1, 16 do
    LoadImageGroup('etbreak' .. j, 'etbreak', 0, 0, 128, 128, 4, 2)
    for i = 1, 8 do
        SetImageScale('etbreak' .. j .. i, 0.5)
    end
end

BulletBreak_Table = Class(object, { bulletbreak = {}, float = function(a, b)
    if a > b then
        a, b = b, a
    end
    local c = (a + b) / 2
    return c + (math.random() - 0.5) * (b - c) * 2
end })
function BulletBreak_Table:init()
    self.group = GROUP.GHOST
    self.layer = LAYER.ENEMY_BULLET - 50
    self.x, self.y = 0, 0
    self.bound = false
    self.class = BulletBreak_Table
    self.class.bulletbreak = {}
    BulletBreakIndex = {
        Color(192, sp:HSVtoRGB(0, 0.5, 0.75)),
        Color(192, sp:HSVtoRGB(0, 0.5, 1)), --red
        Color(192, sp:HSVtoRGB(295, 0.5, 0.75)),
        Color(192, sp:HSVtoRGB(295, 0.5, 1)), --purple
        Color(192, sp:HSVtoRGB(240, 0.5, 0.75)),
        Color(192, sp:HSVtoRGB(240, 0.5, 1)), --blue
        Color(192, sp:HSVtoRGB(189, 0.5, 0.75)),
        Color(192, sp:HSVtoRGB(189, 0.5, 1)), --cyan
        Color(192, sp:HSVtoRGB(113, 0.5, 0.75)),
        Color(192, sp:HSVtoRGB(113, 0.5, 1)), --green
        Color(192, sp:HSVtoRGB(61, 0.5, 0.75)),
        Color(192, sp:HSVtoRGB(61, 0.5, 1)), --yellow
        Color(192, sp:HSVtoRGB(20, 0.5, 0.75)),
        Color(192, sp:HSVtoRGB(20, 0.5, 1)), --orange
        Color(192, sp:HSVtoRGB(0, 0, 0.75)),
        Color(192, sp:HSVtoRGB(0, 0, 1)), --gray
    }
    for j = 1, 16 do
        for l = 1, 8 do
            SetImageState('etbreak' .. j .. l, 'mul+add', BulletBreakIndex[j])
        end
    end
end
function BulletBreak_Table:frame()
    local b
    for i = #self.class.bulletbreak, 1, -1 do
        b = self.class.bulletbreak[i]
        b.timer = b.timer + 1
        if b.timer == 23 then
            table.remove(self.class.bulletbreak, i)
        end
    end
end
local function drawBreaks(black)
    local b
    for i = #BulletBreak_Table.bulletbreak, 1, -1 do
        b = BulletBreak_Table.bulletbreak[i]
        if b.black==black then
            Render("etbreak" .. b.index .. int(b.timer / 3) + 1, b.x, b.y, b.rot, b.scale / 2)
        end
    end
end
function BulletBreak_Table:render() drawBreaks(false) end
local blackBreakRenderer,blackBreakClass
function BulletBreak_Table:New(x, y, index,source)
    -- 黑白化共用独立消弹层，实际颜色由当前词条的合成参数决定。
    local black=source and RogueAffixes and (RogueAffixes.black_bullets or RogueAffixes.white_bullets)
        and RogueAffixes.effects.isBullet(source,false,true) or false
    if black and (not blackBreakRenderer or not IsValid(blackBreakRenderer)) then
        blackBreakClass=blackBreakClass or Class(object,{
            init=function(o)
                o.group,o.layer,o.bound,o.colli=GROUP.GHOST,LAYER.ENEMY_BULLET-50,false,false
                o._affix_enemy_cancel=true
            end,
            render=function() drawBreaks(true) end,
        },true)
        blackBreakRenderer=New(blackBreakClass)
    end
    table.insert(self.bulletbreak, { x = x, y = y, index = index,
                                     black=black,
                                     scale = self.float(0.5, 0.75), rot = self.float(0, 360), timer = 0 })
end

Include("THlib\\bullet\\bulletStyle.lua")
Include("THlib\\bullet\\visual_match.lua")
Include("THlib\\bullet\\clearbullet.lua")

local shuttleBounds,reboundBounds={"l","r"},{"l","r","t"}
local function finishShuttle(o) o.through=nil end
local function finishRebound(o) o._495=nil end
local straight_bullet = Class(bullet, {
    init = function(self, imgclass, index, x, y, v, angle, aim, omiga, stay, destroyable, _495, through, frame, render)
        bullet.init(self, imgclass, index, stay, destroyable)
        self.x = x
        self.y = y
        self.rot = angle
        if aim then
            self.rot = self.rot + Angle(self, player)
        end
        self.omiga = omiga

        object.SetV(self, v, self.rot, true)
        self._495 = _495
        self.through = through
        self.frame_other = frame
        self.render_other = render
    end,
    frame = function(self)
        bullet.frame(self)
        -- 未开启时不调用空操作，也不逐粒逐帧创建参数表和闭包。
        if self.through then bullet.Shuttle(self,shuttleBounds,nil,self.through,finishShuttle) end
        if self._495 then bullet.ReBound(self,reboundBounds,nil,self._495,finishRebound) end
        if self.frame_other then
            self.frame_other(self)
        end
        if OriginalBulletVisual and self.imgclass.native_profile then OriginalBulletVisual.finish_bullet(self) end
    end,
    render = function(self)
        bullet.render(self)
        if self.render_other then
            self.render_other(self)
        end
    end,
    kill = function(self)
        bullet.kill(self)
        if self.kill_other then
            self.kill_other(self)
        end
    end,
    del = function(self)
        bullet.del(self)
        if self.del_other then
            self.del_other(self)
        end
    end
})

---@param style bulletStyle
---@param color number
---@param x number
---@param y number
---@param v number
---@param  a number
---@param aim boolean
---@param omiga number
---@param stay boolean
---@param destroyable boolean
---@param rebound boolean
---@param through boolean
function NewSimpleBullet(style, color, x, y, v, a, aim, omiga, stay, destroyable, rebound, through, frame, render)
    return New(straight_bullet,
            style, color, x, y, v or 0, a or 0, aim,
            omiga or 0,
            (stay or stay == nil) and true,
            (destroyable or destroyable == nil) and true,
            rebound,
            through,
            frame,
            render)
end

