#!/usr/bin/env python3
"""生成Windows x64发行包与可单独交付的版本化代码、资源DAT。"""
from pathlib import Path
import argparse
import hashlib
import json
import re
import struct
import subprocess
import sys
import zipfile
from release_version import game_version
from windows_dat import source_hash
from windows_split_dat import write_split_dat
from windows_atlases import read_atlases

ROOT=Path(__file__).resolve().parents[1]
TOOL_ROOT=ROOT
ENGINE_ROOT=ROOT
OUTPUT=ROOT/'windows/dist'
sys.path.insert(0,str(TOOL_ROOT/'android'))
from asset_policy import include_asset,native_font_images


def prepared_resources(files,profile_name,prepared):
    from build import PROFILES
    metadata=json.loads((prepared.parent.parent/'build-profile.json').read_text(encoding='utf-8'))
    commit=subprocess.check_output(['git','-C',str(ROOT),'rev-parse','HEAD'],text=True).strip()
    assert metadata['profile']==profile_name and metadata['version']==game_version(ROOT),'预处理资源档位或版本不符'
    assert metadata['source_commit']==commit,'预处理资源不是当前提交，请先重新构建安卓资源'
    variants=dict(re.findall(r'\["(.*?)"\]="(.*?)"',(prepared/'asset_variants.lua').read_text(encoding='utf-8')))
    atlas_frames=read_atlases(prepared/'asset_atlases.lua')
    selected={name:atlas_frames[name] for name in files if name in atlas_frames}
    result={};media=0
    for name,path in files.items():
        if path.suffix.lower() in {'.png','.wav','.flac','.ogg'}:
            if name in selected:
                page=selected[name][0];assert (prepared/page).is_file(),page
                result[page]=prepared/page;media+=1
                continue
            packed=prepared/variants.get(name,name);assert packed.is_file(),f'预处理资源缺失：{name}'
            result[name]=packed;media+=1
        else:result[name]=path
    return result,{'version':game_version(ROOT),'profile':profile_name,'source_commit':commit,
        'architecture':'x86_64','media_files':media,'windows_fonts_original':True,**PROFILES[profile_name]},selected


def check_six_engine(root, data):
    # 新版 Lua 需要同版 Sub 原生绑定，避免旧引擎进入练习或战记后才报缺接口。
    if not (root/'mod/GAME/original/windows_audio.lua').is_file():
        return
    table=(TOOL_ROOT/'windows/native/official_six_register.inc').read_bytes()
    names=re.findall(rb'\{\s*"([A-Za-z0-9_]+)"\s*,',table)
    missing=[name.decode('ascii') for name in names if name+b'\0' not in data]
    if not names or missing:
        raise RuntimeError('请用 windows/build_source_mesh.py 重建六作 Windows 引擎，缺少 '+', '.join(missing))


def package(version,optimize=False,compression_profile=None,prepared=None,resource_base=None):
    assert version==game_version(ROOT),'交付版本必须与游戏界面一致'
    exe=ENGINE_ROOT/'LuaSTGSub.exe';data=exe.read_bytes();header=struct.unpack_from('<I',data,0x3c)[0]
    assert data[:2]==b'MZ' and data[header:header+4]==b'PE\0\0' and struct.unpack_from('<H',data,header+4)[0]==0x8664,'需要有效Windows x64引擎'
    check_six_engine(ROOT,data)
    bsm_header=ROOT/'native/bsm/bridge.h'
    exports=re.findall(rb'^BSM_PUBLIC .*?\b(BR(?:BSM|SP)_\w+)\(',bsm_header.read_bytes(),re.M)
    if not exports or any(name+b'\0' not in data for name in exports):
        raise RuntimeError('引擎缺少魔宝城接口，请用 windows/build_source_mesh.py 重建')
    ssg_header=ROOT/'native/ssg/bridge.h'
    if ssg_header.is_file():
        exports=re.findall(rb'^BRSSG_API .*?\b(BRSSG_\w+)\(',ssg_header.read_bytes(),re.M)
        if not exports or any(name+b'\0' not in data for name in exports):
            raise RuntimeError('引擎未导出完整的秋霜玉接口，请用 windows/build_source_mesh.py 重建')
    files={name:ROOT/name for name in ['launch.lua','launcher.lua','core.lua','manual']}
    for folder in ['THlib','Resources','mod','music','BadApple','shader']:
        for path in (ROOT/folder).rglob('*'):
            if path.is_file() and not path.name.startswith('.') and include_asset(path.relative_to(ROOT)):
                files[path.relative_to(ROOT).as_posix()]=path
    generated={};aliases={};profile=None;atlas_frames={}
    font_bitmaps={p.relative_to(ROOT).as_posix() for p in native_font_images(ROOT)}
    if compression_profile:
        assert version==game_version(ROOT),'压缩档位必须使用当前界面版本'
        files,profile,atlas_frames=prepared_resources(files,compression_profile,prepared);optimize=True
    elif optimize:
        from asset_optimizer import optimize_images
        from audio_optimizer import optimize_audio
        images,_=optimize_images([p for p in files.values() if p.suffix=='.png'],TOOL_ROOT/'android/.cache/lossless-images',ROOT,True)
        sounds,_=optimize_audio([p for p in files.values() if p.suffix=='.wav'],TOOL_ROOT/'android/.cache/vorbis-sounds')
        files={name:images.get(path,sounds.get(path,path)) for name,path in files.items()}
    if optimize:
        copies={}
        for name in sorted(list(files)):
            if not name.endswith('.png'):continue
            digest=hashlib.file_digest(files[name].open('rb'),'sha256').digest()
            if digest in copies and name not in font_bitmaps:aliases[name]=copies[digest];del files[name]
            else:copies.setdefault(digest,name)
        aliases.update({name:frame[0] for name,frame in atlas_frames.items()})
        generated['windows/asset_aliases.lua']=('return {\n'+''.join(
            ' ['+json.dumps(a,ensure_ascii=False)+']='+json.dumps(b,ensure_ascii=False)+',\n'
            for a,b in sorted(aliases.items()))+'}\n').encode('utf-8')
        files['windows/assets.lua']=ROOT/'windows/assets.lua'
    if atlas_frames:
        from texture_atlas import manifest
        generated['windows/asset_atlases.lua']=manifest(atlas_frames).encode('utf-8')
        files['windows/atlas_textures.lua']=ROOT/'windows/atlas_textures.lua'
    files['windows/archive.lua']=ROOT/'windows/archive.lua'
    if ssg_header.is_file():
        files['windows/ph3-LICENSE.txt']=ROOT/'native/bsm/ph3/LICENSE'
        files['windows/ph3sx-LICENSE.txt']=ROOT/'native/bsm/sx/LICENSE'
        files['windows/SSG-LICENSE.txt']=ROOT/'native/ssg/upstream/LICENSE'
    names=sorted(set(files)|set(generated)|set(aliases)|{'windows/file_index.lua','windows/resume-version.txt','windows/package.lua','windows/resources.lua'})
    generated['windows/file_index.lua']=('return {\n'+''.join(' '+json.dumps(n,ensure_ascii=False)+',\n' for n in names)+'}\n').encode('utf-8')
    generated['windows/resume-version.txt']=source_hash(files,generated).encode('ascii')
    name=(f'Touhou Collection-Windows-{version}-{compression_profile.upper()}' if compression_profile else
          f'Touhou Collection-Windows-x64-{version}'+('-slim' if optimize else ''))
    OUTPUT.mkdir(parents=True,exist_ok=True)
    dat_directory=OUTPUT/'dat'/(compression_profile or ('slim' if optimize else 'original'))
    code,resources,dat_report=write_split_dat(dat_directory,version,
        compression_profile or ('slim' if optimize else 'original'),files,generated,resource_base)
    outer={'launch':ROOT/'launch','LuaSTGSub.exe':exe,code.name:code,resources.name:resources}
    lenen=ROOT/'.cache/lenen/windows/bossrush_lenen.dll'
    if (ROOT/'Resources/LenEn').is_dir() and lenen.is_file():
        outer[lenen.name]=lenen
    for dll in ['d3dcompiler_47.dll','xaudio2_9redist.dll']:
        assert (ENGINE_ROOT/dll).is_file(),dll
        outer[dll]=ENGINE_ROOT/dll
    target=OUTPUT/(name+'.partial.zip')
    with zipfile.ZipFile(target,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as archive:
        for relative,path in sorted(outer.items()):
            archive.write(path,name+'/'+relative,compress_type=zipfile.ZIP_STORED if relative.endswith('.dat') else zipfile.ZIP_DEFLATED)
    with zipfile.ZipFile(target) as archive:
        assert archive.testzip() is None,'Windows外层ZIP校验失败'
        assert set(archive.namelist())=={name+'/'+n for n in outer},'混入非运行文件'
        for relative,path in outer.items():
            assert hashlib.sha256(archive.read(name+'/'+relative)).digest()==hashlib.file_digest(path.open('rb'),'sha256').digest(),relative
    if profile and target.stat().st_size>=profile['max_bytes']:raise RuntimeError('Windows包超过容量预算')
    target=target.replace(OUTPUT/(name+'.zip'))
    digest=hashlib.file_digest(target.open('rb'),'sha256').hexdigest()
    reports=OUTPUT/'reports';reports.mkdir(exist_ok=True)
    (reports/(target.name+'.sha256')).write_text(digest+'  '+target.name+'\n',encoding='utf-8')
    report={'file':target.name,'bytes':target.stat().st_size,'sha256':digest,'dat':dat_report,
            'dat_directory':str(dat_directory.resolve()),
            'source_commit':subprocess.check_output(['git','-C',str(ROOT),'rev-parse','HEAD'],text=True).strip(),
            'source_dirty':bool(subprocess.check_output(['git','-C',str(ROOT),'status','--porcelain','--untracked-files=normal'],text=True).strip()),
            'compression_profile':profile,'deduplicated_images':len(aliases),'user_data_excluded':True,
            'outer_files':sorted(outer),'font_bitmaps_kept':sorted(font_bitmaps),
            'atlas_images':len(atlas_frames),'atlas_pages':len({f[0] for f in atlas_frames.values()})}
    (reports/(name+'-verification.json')).write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    for dat in [code,resources]:
        digest=hashlib.file_digest(dat.open('rb'),'sha256').hexdigest()
        (reports/(dat.name+'.sha256')).write_text(digest+'  '+dat.name+'\n',encoding='utf-8')
    count=dat_report['code']['files']+dat_report['resources']['files']
    print(f'Windows加密包校验通过：{count}个运行资源，外层{len(outer)}个文件，{target.stat().st_size/1048576:.1f} MiB',flush=True)
    print('本次DAT交付：'+', '.join(str(dat_directory/n) for n in dat_report['update_files']),flush=True)
    return target


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--version')
    parser.add_argument('--game-root',type=Path)
    parser.add_argument('--engine-root',type=Path,default=ENGINE_ROOT)
    parser.add_argument('--output-dir',type=Path,default=OUTPUT)
    parser.add_argument('--optimize-assets',action='store_true')
    parser.add_argument('--compression-profile',choices=('1gb','750mb','500mb'))
    parser.add_argument('--prepared-assets',type=Path,default=ROOT/'android/build/assets/game')
    parser.add_argument('--resource-base',type=Path,help='指定已有资源DAT；内容必须完全一致')
    args=parser.parse_args()
    if args.game_root:ROOT=args.game_root.resolve()
    ENGINE_ROOT=args.engine_root.resolve();OUTPUT=args.output_dir.resolve()
    package(args.version or game_version(ROOT),args.optimize_assets,args.compression_profile,args.prepared_assets.resolve(),args.resource_base)
