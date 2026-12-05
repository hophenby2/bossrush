#!/usr/bin/env python3
"""从实际角色元数据核对核心清单，确保新图默认非核心且战斗贴图保持无损。"""
from pathlib import Path
import json, subprocess, sys

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'android'))
from image_policy import CORE_IMAGES, is_core_image, noncore_category
from asset_policy import include_asset, native_font_images

registered=json.loads((ROOT/'android/core_images.json').read_text(encoding='utf-8'))
assert registered==sorted(set(registered)),'核心清单必须排序且无重复'
for path in registered:
    assert (ROOT/path).is_file() and include_asset(path),('失效的核心登记',path)
    assert is_core_image(path) and noncore_category(path) is None,path
for path in native_font_images(ROOT):
    assert is_core_image(path.relative_to(ROOT)),('位图字体页必须登记为核心',path)

script=r'''
local d=dofile('mod/GAME/th38/actors.lua')
local function collect(t,out,seen)
 if type(t)~='table' or seen[t]then return end;seen[t]=true
 for _,v in pairs(t)do
  if type(v)=='string'and d.sprites[v]then out[v]=true
  elseif type(v)=='string'and d.controllers[v]then collect(d.controllers[v],out,seen)
  elseif type(v)=='table'then collect(v,out,seen)end
 end
end
local core={};collect(d.profiles,core,{})
for key in pairs(core)do print('core\tResources/th38/actors/'..d.sprites[key].file)end
for _,kind in ipairs({'portraits','backgrounds'})do local set={};collect(d[kind],set,{})
 for key in pairs(set)do if not core[key]then print(kind..'\tResources/th38/actors/'..d.sprites[key].file)end end
end
'''
lines=subprocess.check_output(['luajit','-'],input=script,text=True,cwd=ROOT).splitlines()
expected={}
for line in lines:
    kind,path=line.split('\t')
    assert (ROOT/path).is_file(),path
    if kind=='core':assert noncore_category(path) is None,('行走图不能有损',path)
    else:expected[path]='雪莲华开符立绘' if kind=='portraits' else '雪莲华符卡背景'
for path in expected:
    assert not is_core_image(path) and noncore_category(path),('背景/开符立绘不应登记为核心',path)
for path in ['Resources/th43/boss/Sonia/BossWalkImage1.png','Resources/th43/player/reimu/normal.png',
             'Resources/th39/barrages.png','Resources/th38/bullet.png',
             'Resources/ports/theis/res/item/item.png','Resources/ports/theis/res/player/reimu/reimu_player.png',
             'Resources/ports/theis/res/ui/ui_item_16_9_1.png',
             'Resources/th39/scene/bg2-32.png','Resources/th39/scene/2-19.png',
             'Resources/th39/scene/4bgs-01.png',
             'Resources/UI/tech_tree/frame_small.png','Resources/UI/tech_tree/frame_big.png',
             'Resources/UI/tech_tree/bulb.png']:
    assert noncore_category(path) is None,path
for path in ['Resources/th43/performer/Sonia/spellcard/1.png','Resources/th43/boss/Sonia/red_moon/0.png',
             'Resources/th40/scene/万花镜素材.png','Resources/th39/5bg-2.png',
             'Resources/ports/theis/res/ui/ui_stage_bg_16_9_1.png',
             'Resources/UI/tech_tree/background.png','Resources/UI/tech_tree/bar.png',
             'Resources/UI/tech_tree/button.png','THlib/UI/loading.png','unknown.png',
             'THlib/bullet/img/new_bullet.png','Resources/th38/actors/new_actor.png']:
    assert noncore_category(path),path
assert is_core_image('THlib\\item\\item.png') and is_core_image('./THlib/item/item.png')
print(f'核心清单通过：{len(CORE_IMAGES)} 张已登记贴图；{len(expected)} 张雪莲华背景/立绘及未登记新图均按非核心处理')
