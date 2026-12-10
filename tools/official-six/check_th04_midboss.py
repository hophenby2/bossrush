#!/usr/bin/env python3
"""道中Boss源码完整向量、共享池与滚动前景对照。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--stage',choices=('1','2','3','4','x'),required=True);a=p.parse_args();src=a.repo/'port64';name='midboss'+(''if a.stage=='1'else a.stage)
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));fixture_name='extra'if a.stage=='x'else name;module=importlib.import_module('verify_'+fixture_name);rows=list(module.fixtures())
    files=[src/f for f in(fixture_name+'_contracts.cpp',name+'.cpp','enemy_bullets.cpp','bullet_geometry.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-'+name+'-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';text=files[0].read_text()
        # 仅保留原始向量入口；去掉无关素材/session构造验收的链接需求。
        end=text.index('Bytes file(')if name=='midboss'else text.index('void setup_vectors(')if a.stage in('3','4')else text.index('} // namespace\nint main')
        cpp.write_text(text[:end]+'}\nint main(int argc,char** argv){vectors(argv[2]);}\n');exe=tmp/'oracle'
        compile_files=[cpp,*files[1:]]
        if a.stage!='1':files +=[src/'effects.cpp'];compile_files +=files[-1:]
        subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(a.repo),*map(str,compile_files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        checker='tools/official-six/check_th04_midboss'+('1'if a.stage=='x'else a.stage)+'.lua'
        oracle=subprocess.Popen([str(exe),'--vectors',str(vectors)],stdout=subprocess.PIPE,text=True);lua=subprocess.Popen(['luajit',checker,str(vectors),a.stage],cwd=ROOT,stdout=subprocess.PIPE,text=True);count=0;trace=hashlib.sha256()
        try:
            for want in oracle.stdout:
                got=lua.stdout.readline();x,y=want.split(),got.split()
                if x!=y:
                    at=next((i for i,(l,r)in enumerate(zip(x,y))if l!=r),min(len(x),len(y)));raise AssertionError(dict(frame=count,field=at,expected=[v[:100]for v in x[max(0,at-2):at+3]],actual=[v[:100]for v in y[max(0,at-2):at+3]]))
                count+=1;trace.update((' '.join(x)+'\n').encode())
            assert not lua.stdout.readline();assert oracle.wait()==lua.wait()==0
        finally:
            for proc in(oracle,lua):
                if proc.poll()is None:proc.terminate();proc.wait()
    files +=[src/('verify_'+fixture_name+'.py'),ROOT/('mod/GAME/original/pc98/th04_midboss'+a.stage+'.lua'),ROOT/'mod/GAME/original/pc98/th04_midboss_common.lua',ROOT/checker,ROOT/'tools/official-six/check_th04_midboss_wire.lua',ROOT/'tools/official-six/check_th04_boss_wire.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),frames=count,trace_sha256=trace.hexdigest(),scope='CPU全部上游向量及其连续路径；道中Boss、弹池、随机与有序事件、滚动前景请求；非原生画面验收。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/('tools/official-six/verification-th04-midboss'+a.stage+'.json')).write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04道中Boss'+a.stage+'对照通过',len(rows),'组',count,'帧')
if __name__=='__main__':main()
