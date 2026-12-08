#!/usr/bin/env python3
"""归档完整运行的逐帧状态、指令、事件及关键帧；逐文件校验，不依赖 /tmp 长期保留。"""
import argparse
import gzip
import hashlib
import io
import json
from pathlib import Path
import tarfile

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]


def digest(path):
    value=hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda:stream.read(1024*1024),b''):value.update(chunk)
    return value.hexdigest()


def add_file(archive,path,name):
    info=tarfile.TarInfo(name);info.size=path.stat().st_size;info.mode=0o644
    with path.open('rb') as stream:archive.addfile(info,stream)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run-dir',required=True,type=Path)
    parser.add_argument('--summary',type=Path,default=HERE/'refuge_four_20261208.json')
    parser.add_argument('--out-dir',type=Path,default=HERE/'evidence')
    args=parser.parse_args();base=args.run_dir.resolve()
    plan=json.loads((base/'plan.json').read_text());summary=json.loads(args.summary.read_text())
    assert summary['expected']==summary['completed']==len(plan['cards'])
    assert not summary['missing_keys'] and not summary['duplicate_keys']
    assert summary['fingerprint']==plan['fingerprint']
    assert summary['score_sha256']==digest(HERE/'score_refuge.py')
    assert {r['key'] for r in summary['rows']}=={r['key'] for r in plan['cards']}
    args.out_dir.mkdir(parents=True,exist_ok=True)
    common=[(base/'plan.json','plan.json'),
            (HERE/'refuge_kernel.cpp','source/refuge_kernel.cpp'),
            (HERE/'score_refuge.py','source/score_refuge.py'),
            (ROOT/'macos/lua/threat_capture.lua','source/threat_capture.lua'),
            (ROOT/'macos/lua/threat_capture_geometry.lua','source/threat_capture_geometry.lua')]
    if plan.get('validation'):
        original=Path(plan['validation']['path']);assert digest(original)==plan['validation']['sha256']
        common.append((original,'validation/start.json'))
    final=HERE/'refuge_technical_validation_final_20261208.json'
    assert final.exists(),'先生成最终计分版本的技术核验记录'
    gate=json.loads(final.read_text())
    assert gate['technical_passed'] and gate['scorer_sha256']==summary['score_sha256']
    assert gate['source_fingerprint']+':'+gate['kernel_sha256']==plan['fingerprint']
    common.append((final,'validation/final.json'))
    summary['final_technical_validation']={'path':final.relative_to(ROOT).as_posix(),'sha256':digest(final)}
    groups={}
    for card in plan['cards']:
        folder=base/str(card['level'])/'bossrush/User'
        paths=sorted(folder.glob(f"{card['key']}.*"))
        assert paths and (folder/f"{card['key']}.capture.json").exists()
        groups.setdefault(card['level'],[]).append((card['key'],paths))
    archives=[]
    for level,cards in sorted(groups.items()):
        parts=[[]];size=0
        for card in cards:
            amount=sum(p.stat().st_size for p in card[1])
            if parts[-1] and size+amount>64*1024*1024:parts.append([]);size=0
            parts[-1].append(card);size+=amount
        for index,part in enumerate(parts,1):
            path=args.out_dir/f'refuge_four_20261208_level{level}_part{index:02}.tar.gz'
            payload=common+[(p,p.relative_to(base).as_posix()) for _,files in part for p in files]
            manifest={'fingerprint':plan['fingerprint'],'level':level,'keys':[k for k,_ in part],
                      'geometry_storage':'key-frame snapshots; full geometry was checked online, not stored for every frame',
                      'files':[{'path':name,'size':p.stat().st_size,'sha256':digest(p)} for p,name in payload]}
            metadata=(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n').encode()
            with path.open('wb') as output:
                with gzip.GzipFile(filename='',fileobj=output,mode='wb',mtime=0,compresslevel=6) as compressed:
                    with tarfile.open(fileobj=compressed,mode='w|') as archive:
                        for source,name in payload:add_file(archive,source,name)
                        info=tarfile.TarInfo('evidence-manifest.json');info.size=len(metadata);info.mode=0o644
                        archive.addfile(info,io.BytesIO(metadata))
            # 重新读取归档内的实际字节，不仅校验打包前的源文件。
            with tarfile.open(path,'r:gz') as archive:
                assert len(archive.getmembers())==len(payload)+1
                for row in manifest['files']:
                    stream=archive.extractfile(row['path']);value=hashlib.sha256()
                    for chunk in iter(lambda:stream.read(1024*1024),b''):value.update(chunk)
                    assert value.hexdigest()==row['sha256'],row['path']
            assert path.stat().st_size<95*1024*1024,'归档超过单文件提交上限，需进一步分卷'
            archives.append({'path':path.resolve().relative_to(ROOT).as_posix(),'bytes':path.stat().st_size,
                             'sha256':digest(path),'level':level,'cards':len(part),'members':len(payload)+1})
            print(path.name,len(part),path.stat().st_size,flush=True)
    summary['evidence_archives']=archives
    args.summary.write_text(json.dumps(summary,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    report=ROOT/'安全区换位全目录报告.md'
    original_text=report.read_text().split('\n## 可下载的原始记录',1)[0]
    with report.open('w') as stream:
        stream.write(original_text.rstrip()+'\n')
        stream.write('\n## 可下载的原始记录\n\n')
        stream.write('四作记录按作品分卷，包含逐帧状态、自机轨迹、指令、事件、判定接触及关键帧快照；每卷内附逐文件 SHA-256 清单，并已重新解读归档逐文件校验。\n\n')
        for row in archives:stream.write(f"- [{Path(row['path']).name}]({row['path']})：{row['cards']} 条，{row['bytes']/1024/1024:.2f} MiB，SHA-256 `{row['sha256']}`。\n")


if __name__=='__main__':main()
