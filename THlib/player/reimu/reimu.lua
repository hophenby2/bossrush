reimu_player = Class(player_class)
do
    LoadTexture('reimu_player', 'THlib\\player\\reimu\\reimu.png')
    -----------------------------------------
    LoadImageGroup('reimu_player', 'reimu_player', 0, 0, 32, 48, 8, 3, 0.5, 0.5)
    -----------------------------------------
    LoadImage('reimu_bullet_red', 'reimu_player', 192, 160, 64, 16, 16, 16)
    SetImageState('reimu_bullet_red', '', 160, 255, 255, 255)
    SetImageCenter('reimu_bullet_red', 56, 8)
    LoadAnimation('reimu_bullet_red_ef', 'reimu_player', 0, 144, 16, 16, 4, 1, 4)
    SetAnimationState('reimu_bullet_red_ef', 'mul+add', 160, 255, 255, 255)
    LoadImage('reimu_bullet_ef_img', 'reimu_player', 48, 144, 16, 16)
    -----------------------------------------
    LoadImage('reimu_bullet_blue', 'reimu_player', 0, 160, 16, 16, 16, 16)
    SetImageState('reimu_bullet_blue', '', 100, 255, 255, 255)
    LoadAnimation('reimu_bullet_blue_ef', 'reimu_player', 0, 160, 16, 16, 4, 1, 4)
    SetAnimationState('reimu_bullet_blue_ef', 'mul+add', 160, 255, 255, 255)
    -----------------------------------------
    LoadImage('reimu_bullet_orange', 'reimu_player', 0, 208, 80, 32, 64, 16)
    SetImageState('reimu_bullet_orange', '', 90, 255, 255, 255)
    CopyImage('reimu_bullet_orange_ef', 'reimu_bullet_orange')
    -----------------------------------------
    LoadImage('reimu_support', 'reimu_player', 96, 144, 16, 16)
    LoadPS('reimu_bullet_ef', 'THlib\\player\\reimu\\reimu_bullet_ef.psi', 'reimu_bullet_ef_img')
    -----------------------------------------
end
local New = New
local Style=dofile('THlib/player/reimu/th10_style.lua')
local mainShot,supportShot=Style.mainShot,Style.supportShot
-- 按射击间隔换算单颗伤害，将主炮、普通子机和追加弹的火力提高至原来的1.2倍。
local mainDamage=2*mainShot.interval/4*1.2
local supportDamage=.3*supportShot.interval/2*1.2
local extraDamage=.65*supportShot.interval/8*1.2
reimu_player.updateSupport=Style.updateSupport

function reimu_player:init()
    player_class.init(self)
    self.name = 'Reimu'
    self.hspeed = 4.5
    self.imgs = {}
    self.A = 0
    self.B = 0
    for i = 1, 24 do
        self.imgs[i] = 'reimu_player' .. i
    end
    self.support_sign = 1
    Style.init(self)
end
function reimu_player:shoot()
    if self.timer % mainShot.interval == mainShot.frame then
        PlaySound('plst00', 0.3, self.x / 1024)
        New(self.class.bullets.square, self.x + 10, self.y, mainShot.speed, 90, mainDamage)
        New(self.class.bullets.square, self.x - 10, self.y, mainShot.speed, 90, mainDamage)
    end
    if self.timer % supportShot.interval == supportShot.frame then
        for i = 1, 4 do
            New(self.class.bullets.needle, self.sp[i][1], self.sp[i][2], supportShot.speed, 90, supportDamage)
        end
        if lstg.var.man >= 80 then
            for i = 1, 4 do
                New(self.class.bullets.trail, self.sp[i][1], self.sp[i][2], supportShot.speed, 90,900, extraDamage)
            end
        end
    end
end
function reimu_player:frame()
    player_class.frame(self)
    player_class.findtarget(self)
    if (lstg.var.gray or self.own_gray) and not PlayerRespawn.hidden(self) then
        for i = 1, 4 do
            table.insert(self.graysmear, { x = self.sp[i][1], y = self.sp[i][2], rot = self.timer * 3, alpha = 20, img = 'reimu_support', hscale = 1.5, vscale = 1.5 })
            table.insert(self.graysmear, { x = self.sp[i][1], y = self.sp[i][2], rot = self.timer * 3, alpha = 50, img = 'reimu_support', hscale = 1, vscale = 1 })

        end
    end
end
function reimu_player:render()
    if PlayerRespawn.hidden(self) then player_class.render(self);return end
    player_class.render(self)
    for i = 1, 4 do
        SetImageState('reimu_support', 'mul+add', 100, 255, 255, 255)
        Render('reimu_support', self.sp[i][1], self.sp[i][2], self.timer * 3, 1.5)
        SetImageState('reimu_support', '', 255, 255, 255, 255)
        Render('reimu_support', self.sp[i][1], self.sp[i][2], self.timer * 3)
    end
end

-------------------------------------------------------
local bullets = {}
reimu_player.bullets = bullets

local square = Class(player_bullet_straight)
function square:init(x, y, v, a, dmg)
    player_bullet_straight.init(self, "reimu_bullet_red", x, y, v, a, dmg)
    -- 直接采用风神录SHT主炮的18×48全尺寸，碰撞阶段保持轴对齐。
    Style.bindCollision(self,mainShot)
end
function square:kill()
    New(bullets.square_ef, self.x, self.y, player_bullet_straight.GetEffectRotation(self))
end
bullets.square = square
-------------------------------------------------------
local square_ef = Class(object)
function square_ef:init(x, y, rot)
    self.x = x
    self.y = y
    self.img = 'reimu_bullet_red_ef'
    self.layer = LAYER.PLAYER_BULLET + 50
    self.group = GROUP.GHOST
    self.vy = 2.25
    self.omiga = ran:Sign()
    self.rot = rot
end
function square_ef:frame()
    if self.timer == 15 then
        object.RawDel(self)
    end
    self.hscale = self.hscale + 0.1
    self.vscale = self.hscale
end
bullets.square_ef = square_ef
-------------------------------------------------------
local needle = Class(player_bullet_trail)
function needle:init(x, y, v, a, dmg)
    player_bullet_trail.init(self, "reimu_bullet_orange", x, y, v, a, nil, 900, dmg)
    Style.bindCollision(self)
    self.master=player
    Style.newShot(self,false)
end
function needle:frame()
    if IsValid(self.master) then self.target=self.master.target end
    player_bullet_trail.frame(self)
    Style.step(self)
end
function needle:render()
    Style.render(self)
end
function needle:del()
    Style.release(self)
end
function needle:kill()
    Style.release(self)
    local effect=New(bullets.needle_ef, self.x, self.y, player_bullet_straight.GetEffectRotation(self))
    if GameDrops then GameDrops.inheritShot(effect,self) end
end
bullets.needle = needle
-------------------------------------------------------
local needle_ef = Class(object)
function needle_ef:init(x, y, rot)
    self.x,self.y=x,y
    self.layer = LAYER.PLAYER_BULLET + 50
    self.group = GROUP.GHOST
    self.rot = rot
    self.bound=false
    Style.newShot(self,true)
end
function needle_ef:frame()
    Style.step(self)
    if self.reimu_vm.finished then
        object.RawDel(self)
    end
end
function needle_ef:render()
    Style.render(self)
end
function needle_ef:del()
    Style.release(self)
end
needle_ef.kill=needle_ef.del
bullets.needle_ef = needle_ef

-------------------------------------------------------
local trail = Class(player_bullet_trail)
function trail:init(x, y, v, angle, Trail, dmg)
    player_bullet_trail.init(self, "reimu_bullet_blue", x, y, v, angle, nil, Trail, dmg)
    Style.bindCollision(self)
    self.master = player
    Style.newShot(self,false)
end
function trail:frame()
    if not IsValid(self.master) then
        object.RawDel(self)
        return
    end
    self.target = self.master.target
    player_bullet_trail.frame(self)
    Style.step(self)
end
-- 高火力追加弹也使用同一诱导札动画，不再叠加旧圆弹的逐片残影。
trail.render,trail.del,trail.kill=needle.render,needle.del,needle.kill
bullets.trail = trail
-------------------------------------------------------
bullets.trail_ef = needle_ef
-------------------------------------------------------


