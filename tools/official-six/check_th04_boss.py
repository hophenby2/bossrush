#!/usr/bin/env python3
"""流式对照TH04固定上游Boss全套向量，不保存大体积池快照。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--boss',choices=('kurumi','elly','reimu','marisa','yuuka5','mugetsu','gengetsu'),required=True);p.add_argument('--short-only',action='store_true');args=p.parse_args();src=args.repo/'port64';name=args.boss
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));fixture_module=importlib.import_module('verify_'+name);rows=[r for r in fixture_module.fixtures()if not args.short_only or r[1]==1]
    names=(name+'_contracts.cpp',name+'.cpp',*([name+'_render.cpp']if name in('kurumi','reimu','marisa','yuuka5')else[]),*(['sprite_sheet.cpp']if name in('reimu','marisa','yuuka5')else[]),*(['reimu_render.cpp','kurumi_render.cpp']if name=='marisa'else[]),*(['thick_lasers.cpp','grcg_raster.cpp']if name=='yuuka5'else[]),'player_motion.cpp','orange.cpp','orange_render.cpp','stage_transition.cpp','enemy_bullets.cpp','bullet_geometry.cpp','effects.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp','circles.cpp')
    files=[src/f for f in names]
    if name=='gengetsu':files +=[src/'gengetsu_render.cpp',src/'thick_lasers.cpp']
    with tempfile.TemporaryDirectory(prefix='th04-'+name+'-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';compile_files=files
        if name=='mugetsu':
            cpp=tmp/'oracle.cpp';cpp.write_text(files[0].read_text().split('void graphics_vectors(')[0]+'}\nint main(int argc,char** argv){vectors(argv[2]);}\n');compile_files=[cpp,*files[1:]]
        subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(args.repo),*map(str,compile_files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        oracle=subprocess.Popen([str(exe),'--vectors',str(vectors)],stdout=subprocess.PIPE,text=True)
        lua=subprocess.Popen(['luajit','tools/official-six/check_th04_'+name+'.lua',str(vectors)],cwd=ROOT,stdout=subprocess.PIPE,text=True)
        frames=0;trace=hashlib.sha256()
        try:
            for want in oracle.stdout:
                got=lua.stdout.readline();a,b=want.strip(),got.strip()
                if a!=b:
                    aa,bb=a.split(),b.split();at=next((i for i,(x,y)in enumerate(zip(aa,bb))if x!=y),min(len(aa),len(bb)))
                    raise AssertionError(dict(frame=frames,field=at,expected=[v[:100]for v in aa[max(0,at-2):at+3]],actual=[v[:100]for v in bb[max(0,at-2):at+3]]))
                frames+=1;trace.update((a+'\n').encode())
                if frames%1000==0:print(name+'源码帧对照',frames,flush=True)
            assert not lua.stdout.readline();assert oracle.wait()==lua.wait()==0
        finally:
            for proc in(oracle,lua):
                if proc.poll()is None:proc.terminate();proc.wait()
    files +=[src/('verify_'+name+'.py'),*[ROOT/'mod/GAME/original/pc98'/f for f in('th04_'+name+'.lua','th04_boss_common.lua','th04_transition.lua','th04_bullets.lua','th04_effects.lua',*(['th04_marisa_patterns.lua','th04_kurumi.lua']if name=='marisa'else[]),*(['th04_lasers.lua']if name in('yuuka5','gengetsu')else[]))],ROOT/('tools/official-six/check_th04_'+name+'.lua'),ROOT/'tools/official-six/check_th04_boss_wire.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),frames=frames,trace_sha256=trace.hexdigest(),scope='CPU上游全部短向量与'+('Extra击破/超时至交接对话前'if name in('mugetsu','gengetsu')else'普通四rank击破/超时')+'连续路径；完整Boss、专属池、440子弹/16聚集/96火花状态和有序事件。池更新、绘制和实际自机受弹不在本向量内。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six'/('verification-th04-'+name+('-short'if args.short_only else'')+'.json')).write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04 '+name+'对照通过',len(rows),'组',frames,'帧')
if __name__=='__main__':main()
