#!/usr/bin/env python3
"""从固定源码构建独立 C ABI；缓存中的兼容处理不改动上游存档。"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor

ROOT = Path(__file__).resolve().parents[2]
NATIVE = ROOT / 'native/ssg'

def prepare(build, oracle=False):
    generated = build / 'source'
    for src in sorted((NATIVE / 'upstream').rglob('*')):
        if not src.is_file() or src.suffix.lower() not in ('.h', '.hpp', '.cpp'):
            continue
        dest = generated / src.relative_to(NATIVE / 'upstream')
        dest.parent.mkdir(parents=True, exist_ok=True)
        text = src.read_text(encoding='utf-8')
        text = text.replace('import std.compat;', '#include "std.hpp"').replace('import std;', '#include "std.hpp"')
        text = re.sub(r'(\w+)\.value_or\(\{\}\)', r'\1.value_or(decltype(\1)::value_type{})', text)
        # 前端 SCL 回调由宿主处理音乐、章节交接和素材槽；逻辑解析器保持原样。
        if src.name == 'SCROLL.CPP':
            begin = text.index('void SCL_Frontend(')
            end = text.index('// 背景を描画する', begin)
            text = text[:begin] + text[end:]
            for name in ('CONFIG.H', 'DEMOPLAY.H', 'ENDING.H', 'GAMEMAIN.H', 'HUD.H', 'LOADER.H', 'WindowSys.h'):
                text = text.replace('#include "' + name + '"', '')
            text = text.replace('#include "hatoyama/engine/bgm.h"', '').replace('#include "hatoyama/engine/debug.h"', '')
        if src.name == 'EFFECT.CPP':
            text = text.replace('#include "hatoyama/engine/text_backend.h"', '')
        if src.name == 'FONTUTY.CPP':
            text = '#include "FONTUTY.H"\n#include "hatoyama/engine/graphics_backend.h"\n' + text[text.index('// Glyph selection'):text.index('PIXEL_SIZE DrawGrdFont(')]
        if src.name == 'HUD.CPP':
            text = '#include <inttypes.h>\n#include "HUD.H"\n#include "FONTUTY.H"\n#include "LogicInstance.h"\n#include "hatoyama/engine/graphics_backend.h"\n#include "hatoyama/logic/ut_math.h"\nvoid MTitleRender(WINDOW_POINT,const PIXEL_LTWH&);\n' + text[text.index('void SEffectDraw('):text.index('void StdStatusOutput(')]
        if not oracle and src.name == 'Maid.cpp':
            text = 'extern bool BRSSG_ProjectDead();\nextern bool BRSSG_TouchDelta(int&,int&);\n' + text
            anchor='if(vx && vy){'
            assert text.count(anchor)==1, 'VIVIT 原作移动位置已变化'
            text=text.replace(anchor,'''if(BRSSG_TouchDelta(vx,vy)){
            Viv.x += vx;
            Viv.y += vy;
        }
        else if(vx && vy){''')
            text = text.replace('void C_VIV::Dead(void)\n{', 'void C_VIV::Dead(void)\n{\n\tif(BRSSG_ProjectDead()) return;')
        if not oracle and src.name == 'Enemy.cpp':
            text='#include "source_hooks.hpp"\n'+text
            text=text.replace('void C_ENEMY::InitEnemyDataX64(ENEMY_DATA *e, int x, int y, uint32_t id)\n{','void C_ENEMY::InitEnemyDataX64(ENEMY_DATA *e, int x, int y, uint32_t id)\n{\n    BRSSG_EnemySpawn(e);')
            text=text.replace('bool C_ENEMY::DamageApply(ENEMY_DATA& e, int damage)\n{','bool C_ENEMY::DamageApply(ENEMY_DATA& e, int damage)\n{\n    BRSSG_DamageApplied(&e,damage);')
        if not oracle and src.name == 'Boss.cpp':
            text='#include "source_hooks.hpp"\n'+text
            text=text.replace('bool C_BOSS::BossDamageApply(BOSS_DATA& b, ENEMY_DATA& e, int damage)\n{','bool C_BOSS::BossDamageApply(BOSS_DATA& b, ENEMY_DATA& e, int damage)\n{\n    BRSSG_DamageApplied(&e,damage);')
        if src.name in ('Boss.hpp','Enemy.hpp'):
            # 仅宿主项目武器通过友元调用原DamageApply；原作射击路径不变。
            text=text.replace('private:', 'private:\n    friend bool BRSSG_ActorDamage(int,int);',1)
        if not oracle and src.name == 'Tama.cpp':
            text = '#include "source_hooks.hpp"\n' + text
            # 延迟出现的圆形弹进入运动时count已非零，出生身份须取自真正的初始化点。
            assert text.count('t->flag   = tama_flag();')==2 and text.count('t.flag   = tama_flag();')==1
            text=text.replace('t->flag   = tama_flag();','t->flag   = tama_flag(); BRSSG_TamaSpawn(t);')
            text=text.replace('t.flag   = tama_flag();','t.flag   = tama_flag(); BRSSG_TamaSpawn(&t);')
            for inds in ('Tama1Ind', 'Tama2Ind'):
                anchor=f'auto* t = &Tama[{inds}[i]];'
                # 只插入Move中的活跃弹遍历，不改变发射和消弹函数。
                at=text.index(anchor,text.index('void C_TAMA::Move('))
                text=text[:at]+text[at:].replace(anchor,anchor+f'\n        BRSSG_TamaBefore(t,{inds}[i]);\n        const int old_x=t->x,old_y=t->y;',1)
                at=text.index('this->Omove(t);',at)
                end=at+len('this->Omove(t);')
                text=text[:end]+f'\n            BRSSG_TamaAfter(t,{inds}[i],old_x,old_y);'+text[end:]
        if not oracle and src.name == 'Laser.cpp':
            text = '#include "source_hooks.hpp"\n' + text
            text = text.replace('\t\tLmove(lp);','\t\tBRSSG_LaserBefore(lp,LaserInd[i]);\n        const int old_x=lp->x,old_y=lp->y;\n\t\tLmove(lp);\n        BRSSG_LaserAfter(lp,LaserInd[i],old_x,old_y);')
        if not oracle and src.name == 'HLaser.cpp':
            text = '#include "source_hooks.hpp"\n' + text
            anchor='\t\t// 今回のしっぽを一時保存する //'
            text=text.replace(anchor,'        BRSSG_MoveEntity(20000+int(hl-HLaserBuf),&hl->p[hl->Current].x,&hl->p[hl->Current].y,x,y,4,1,hl->Count==1);\n'+anchor)
        if not oracle and src.name == 'GameDraw.cpp':
            text = '#include "source_hooks.hpp"\n' + text
            at=text.index('void tama_draw(')
            text=text[:at]+text[at:].replace('auto *t = &storage[ind];','auto *t = &storage[ind];\n        if(BRSSG_DrawTama(ind,*t)) continue;')
        if not dest.exists() or dest.read_text(encoding='utf-8') != text:
            dest.write_text(text,encoding='utf-8')
    return generated

def sources(generated):
    # 上游 DLLMain.cpp 指定独立 DLL 的入口。嵌入 Sub 时必须保留宿主 CRT 入口。
    files = sorted(p for p in (generated / 'ssg/internal').glob('*.cpp') if p.name!='DLLMain.cpp')
    files += [generated / 'hatoyama/logic/ut_math.cpp', generated / 'hatoyama/logic/c/buffer_c.cpp']
    files += [generated / ('GIAN07/' + x) for x in ('GameDraw.cpp', 'GEOMETRY.CPP', 'SCROLL.CPP', 'EFFECT.CPP', 'BossHPG.cpp', 'ECLFront.cpp', 'FONTUTY.CPP', 'HUD.CPP')]
    files += [NATIVE / 'bridge.cpp', NATIVE / 'graphics.cpp']
    includes=[NATIVE, generated, generated/'hatoyama', generated/'GIAN07']
    return files,includes

def inputs(cache, oracle=False):
    from export_api import export
    export(check=True)
    cache.mkdir(parents=True, exist_ok=True)
    return sources(prepare(cache, oracle))

def build(out, cache=None, sanitize=False, oracle=False, *, ndk=None, abi=None, jobs=6):
    cache = Path(cache or ROOT / 'macos/.cache/ssg')
    files,includes=inputs(cache,oracle)
    # BSM and SSG export disjoint C symbols from the bundled native library.
    bsm=ROOT/'native/bsm'
    if not oracle:files+=sorted(bsm.rglob('*.cpp'))
    generated = cache/'source'
    flags = ['-O2','-g','-fPIC','-fvisibility=hidden','-DHATOYAMA_API_LIB','-Wno-unknown-pragmas',
             *('-I'+str(path) for path in includes)]
    if ndk:
        triplet={'arm64-v8a':'aarch64-linux-android','x86_64':'x86_64-linux-android'}[abi]
        compiler=next(ndk.glob('toolchains/llvm/prebuilt/*/bin/clang++'+('.exe' if os.name=='nt' else '')))
        artifact=cache/'libbossrush_ssg.so'
        target='--target='+triplet+'28'
        flags+=['-std=c++2b',target]
        link=[target,'-shared','-Wl,--no-undefined,-z,max-page-size=16384,-soname,'+artifact.name]
    else:
        compiler=os.environ.get('SSG_CXX','/usr/bin/clang++')
        flags+=['-std=c++23','-arch','arm64','-mmacosx-version-min=13.0']
        artifact=cache/('libbossrush_ssg_oracle.dylib' if oracle else 'libbossrush_ssg.dylib')
        link=['-dynamiclib','-Wl,-install_name,@rpath/'+artifact.name]
    if sanitize:
        flags+=['-fsanitize=address,undefined','-fno-omit-frame-pointer']
        link+=['-fsanitize=address,undefined']
    deps = b''.join(p.read_bytes() for directory in (NATIVE, generated, bsm) for p in sorted(directory.rglob('*')) if p.is_file())
    signature = hashlib.sha256(deps + repr((str(compiler),flags,link,files)).encode()).hexdigest()
    stamp = cache / 'signature'
    out = Path(out)
    if artifact.is_file() and stamp.exists() and stamp.read_text() == signature:
        if out.resolve()!=artifact.resolve():
            out.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(artifact,out)
        return out
    def compile_one(src):
        obj = cache / (hashlib.sha256(str(src).encode()).hexdigest()[:16] + '.o')
        extra=['-std=c++17','-Wno-deprecated-declarations','-Wno-switch'] if src.is_relative_to(bsm) else []
        subprocess.run([compiler, *flags, *extra, '-c', str(src), '-o', str(obj)], check=True)
        return obj
    with ThreadPoolExecutor(max_workers=jobs) as pool:
        objects = list(pool.map(compile_one, files))
    out.parent.mkdir(parents=True, exist_ok=True)
    temporary=artifact.with_suffix('.linking')
    subprocess.run([compiler,*link,*map(str,objects),'-o',str(temporary)],check=True)
    temporary.replace(artifact)
    if out.resolve()!=artifact.resolve():shutil.copy2(artifact,out)
    stamp.write_text(signature)
    return out

if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--cache', type=Path)
    p.add_argument('--sanitize', action='store_true')
    p.add_argument('--oracle',action='store_true',help='原核心不插入项目自机、计数或词条回调')
    a = p.parse_args()
    print(build(a.out, a.cache, a.sanitize, a.oracle))
