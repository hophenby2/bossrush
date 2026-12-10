#!/usr/bin/env python3
"""幻月前景全部上游向量对照：双半身、波形邻接字节、爆炸、激光与预警柱。"""
import argparse,ast,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();src=a.repo/'port64'
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_gengetsu_graphics')
    # 上游把纯向量生成器嵌在main内；仅执行row定义至fixture写盘之前的原始AST。
    tree=ast.parse((src/'verify_gengetsu_graphics.py').read_text());body=next(n.body for n in tree.body if isinstance(n,ast.FunctionDef)and n.name=='main')
    start=next(i for i,n in enumerate(body)if isinstance(n,ast.FunctionDef)and n.name=='row')
    end=next(i for i,n in enumerate(body)if isinstance(n,ast.Assign)and any(isinstance(t,ast.Name)and t.id=='fixture'for t in n.targets))
    scope=dict(vars(module));exec(compile(ast.Module(body=body[start:end],type_ignores=[]),str(src/'verify_gengetsu_graphics.py'),'exec'),scope);rows=scope['rows']
    files=[src/f for f in('gengetsu_contracts.cpp','gengetsu.cpp','gengetsu_render.cpp','thick_lasers.cpp','orange.cpp','orange_render.cpp','stage_transition.cpp','enemy_bullets.cpp','bullet_geometry.cpp','effects.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp','circles.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-gengetsu-render-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(a.repo),*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        want=subprocess.check_output([str(exe),'--foreground-vectors',str(vectors)],text=True).splitlines();got=subprocess.check_output(['luajit','tools/official-six/check_th04_gengetsu_render.lua',str(vectors)],cwd=ROOT,text=True).splitlines();assert len(want)==len(got)==len(rows)
        for i,(x,y)in enumerate(zip(want,got)):
            if x.strip()!=y.strip():
                xx,yy=x.split(),y.split();at=next((j for j,(l,r)in enumerate(zip(xx,yy))if l!=r),min(len(xx),len(yy)))
                raise AssertionError(dict(case=i,field=at,expected=xx[max(0,at-1):at+2],actual=yy[max(0,at-1):at+2]))
    files +=[src/'verify_gengetsu_graphics.py',*[ROOT/'mod/GAME/original/pc98'/f for f in('th04_gengetsu.lua','th04_boss_common.lua','th04_lasers.lua')],ROOT/'tools/official-six/check_th04_gengetsu_render.lua',ROOT/'tools/official-six/check_th04_boss_wire.lua',ROOT/'tools/official-six/check_th04_yuuka6_wire.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),scope='CPU上游全部前景有序请求及损伤/角度/爆炸状态；不含原生纹理合成。',trace_sha256=hashlib.sha256(('\n'.join(want)+'\n').encode()).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-gengetsu-render.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04幻月前景对照通过',len(rows),'组')
if __name__=='__main__':main()
