-- 供已有无窗口注册检查复用：真实执行12卡注册，不创建引擎场景或对象。
local previous=stage.group
stage.group={New=function() end,AddStage=function() return {} end}
stage_selects=stage_selects or {}
local result=dofile('mod/GAME/stagetest.lua')
stage.group=previous
return result
