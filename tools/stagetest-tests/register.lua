-- 无窗口注册两个原创练习入口，不创建引擎场景或对象。
local previous=stage.group
stage.group={New=function() end,AddStage=function() return {} end}
stage_selects=stage_selects or {}
local result=dofile('mod/GAME/stagetest.lua')
dofile('mod/GAME/solo.lua')
stage.group=previous
return result
