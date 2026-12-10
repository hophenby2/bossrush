#!/usr/bin/env python3
"""逐首合成原FM26曲目，混合全部已使用音效，固定驱动/资源/时钟并保存PCM摘要。"""
import argparse,hashlib,json,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--game',type=int,choices=(2,4,5),required=True);p.add_argument('--frames',type=int,default=18000);p.add_argument('--out',type=Path,required=True);a=p.parse_args();out=a.out.resolve();assert not out.exists();out.mkdir(parents=True);inputs=out/'inputs';inputs.mkdir()
 # 使用正式归档解码器，同名文件按各作MAIN/音乐归档的既定顺序解析。
 lua='''local R=dofile('mod/GAME/original/pc98/assets.lua');local game=tonumber(arg[2]);local a=R.new(game);local order=game==5 and{'a3/','a2/','a1/'}or{'a1/','a2/'};local names={};for key in pairs(a.source)do local name=key:match('/([^/]+)$');if name:match(game==4 and'%.M26$'or'%.M$')or name==(game==2 and'HUUMA.EFC'or'MIKO.EFC')then names[name]=true end end;for name in pairs(names)do if game~=5 or name:match('^ST%d%d[BCD]?%.M$')or name=='MIKO.EFC'then for _,prefix in ipairs(order)do local key=prefix..name;if a.source[key]then local f=assert(io.open(arg[1]..'/'..name,'wb'));f:write(R.read(a,key));f:close();print(name,key);break end end end end'''
 inventory=subprocess.check_output(['luajit','-e',lua,'-',str(inputs),str(a.game)],input='',cwd=ROOT,text=True);(out/'inventory.txt').write_text(inventory)
 manifest=json.loads((ROOT/'tools/official-six/pc98-pmd-source.json').read_text());sources=[ROOT/name for name in manifest['files']if name.endswith('.cpp')]
 files=[Path(__file__),ROOT/'tools/official-six/pc98_pmd_probe.cpp',ROOT/'tools/official-six/pc98-pmd-source.json',*map(lambda n:ROOT/n,manifest['files'])];producer_hashes={str(f.relative_to(ROOT)):hashlib.sha256(f.read_bytes()).hexdigest()for f in files};(out/'producer-sha256.json').write_text(json.dumps(producer_hashes,indent=2)+'\n')
 for name,row in manifest['files'].items():assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==row['sha256'],name
 executable=out/'pmd-probe';subprocess.run(['c++','-std=c++17','-O2','-I'+str(ROOT/'android/native'),str(ROOT/'tools/official-six/pc98_pmd_probe.cpp'),*map(str,sources),'-o',str(executable)],check=True)
 effects=inputs/('HUUMA.EFC'if a.game==2 else'MIKO.EFC');songs=sorted(inputs.glob('*.M26'if a.game==4 else'*.M'));assert songs
 with(out/'trace.txt').open('w')as trace:subprocess.run([str(executable),str(a.frames),str(19 if a.game==2 else 17),str(effects),*map(str,songs)],stdout=trace,stderr=subprocess.STDOUT,check=True,timeout=1200)
 records=[]
 for line in(out/'trace.txt').read_text().splitlines():
  filename,samples,nonzero,pcm_hash=line.split();records.append(dict(name=Path(filename).name,samples=int(samples),nonzero=int(nonzero),pcm_fnv64=f'{int(pcm_hash):016x}'));assert int(samples)>0 and int(nonzero)>0
 assert len(records)==len(songs)
 assert {str(f.relative_to(ROOT)):hashlib.sha256(f.read_bytes()).hexdigest()for f in files}==producer_hashes,'检查期间生产者/原生驱动发生变化'
 report=dict(passed=True,game=a.game,run=str(out),board='PC-9801-26K',master_hz=4000000,sample_rate=48000,refresh_ns=17723227,frames_per_song=a.frames,records=records,resource_sha256={p.name:hashlib.sha256(p.read_bytes()).hexdigest()for p in inputs.iterdir()},sha256=producer_hashes,scope='正式导入的PMD/IRQ/YMFM驱动逐首实际解码与PCM合成，音效每503个刷新切换，覆盖所有使用ID。固定4MHz与原刷新纳秒。未把CPU合成等同实际音频设备；M86/MIDI未覆盖。')
 (ROOT/f'tools/official-six/verification-th{a.game:02d}-pmd-core.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH',a.game,'PMD合成通过',len(records),'首',sum(r['samples']for r in records),'个立体声采样')
if __name__=='__main__':main()
