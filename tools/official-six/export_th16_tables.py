#!/usr/bin/env python3
"""提取TH16的44种弹型，并将固定仓库C++初始化表与原始EXE逐字节核对。"""
import argparse,hashlib,json,re,struct,subprocess,tempfile
from pathlib import Path
from export_th11_tables import PE
from check_th11_emitters import run
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def braces(text,start):
    first=text.index('{',start);depth=1;at=first+1
    while depth:
        if text[at]=='{':depth+=1
        elif text[at]=='}':depth-=1
        at+=1
    return text[first:at]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);p.add_argument('--source',type=Path,required=True);a=p.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe']
    assert subprocess.check_output(['git','-C',str(a.source),'rev-parse','HEAD'],text=True).strip()==meta['commit']
    raw=Path(identity['path']).read_bytes();assert hashlib.sha256(raw).hexdigest()==identity['sha256']
    header=(a.source/'src/BulletManager.h').read_text();laser=(a.source/'src/Laser.cpp').read_text();bullet=(a.source/'src/BulletManager.cpp').read_text()
    assert '#define BULLET_TYPE_COUNT 44'in header and 'sizeof(BulletTypeInfo) == 0x114'in header
    address=int(re.search(r'// GLOBAL: TH16 (0x[0-9a-f]+)\nBulletTypeInfo g_bullet_types',laser)[1],16)
    native=PE(raw).read(address,44*0x114)
    enum=braces(header,header.index('enum BulletCancelScriptKind'))
    initializer=braces(laser,laser.index('BulletTypeInfo g_bullet_types'))
    cpp='#include <cstdint>\n#include <iostream>\nusing i32=int32_t;using f32=float;\n'
    cpp+='enum BulletCancelScriptKind:i32'+enum+';\nstruct BulletTypeInfo{i32 script,sprites[16][4];f32 extent;i32 layer;BulletCancelScriptKind cancel_kind;i32 overlay_script;};\n'
    cpp+='BulletTypeInfo types[44]='+initializer+';\nint main(){static_assert(sizeof(BulletTypeInfo)==0x114);std::cout.write((char*)types,sizeof(types));}\n'
    with tempfile.TemporaryDirectory(prefix='th16-bullet-table-')as rawdir:
        t=Path(rawdir);(t/'table.cpp').write_text(cpp);run(['c++','-std=c++17','-O2',t/'table.cpp','-o',t/'table'])
        candidate=run([t/'table']);assert candidate==native,'TH16固定仓库弹型表与原始EXE不一致'
    cleanup_address=int(re.search(r'// GLOBAL: TH16 (0x[0-9a-f]+)\nextern const i32 g_bullet_cancel_scripts',bullet)[1],16)
    cleanup=PE(raw).read(cleanup_address,32)
    expected=[int(n)for n in re.search(r'g_bullet_cancel_scripts\[8\] = \{([^}]+)\}',bullet)[1].split(',')]
    assert list(struct.unpack('<8i',cleanup))==expected
    types={}
    for i in range(44):
        row=struct.unpack_from('<65if3i',native,i*0x114)
        types[i]=dict(script=row[0],sprites=list(row[1:65]),extent=row[65],layer=row[66],cleanup_mode=row[67],overlay_script=row[68])
    result=dict(game=16,exe_sha256=identity['sha256'],source_commit=meta['commit'],types=types,cleanup_scripts=expected)
    (ROOT/'mod/GAME/original/16/bullet_types.lua').write_text('-- 原始日文TH16 1.00a的0x114弹型表；extent虽在上游名为radius，原作直接赋给判定直径。\nreturn '+lua(result)+'\n')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],start=address,end=address+len(native),records=44,stride=0x114,
        table_sha256=hashlib.sha256(native).hexdigest(),cleanup_start=cleanup_address,cleanup_sha256=hashlib.sha256(cleanup).hexdigest(),
        cpp_initializer_matches_exe=True,source_files={name:hashlib.sha256((a.source/name).read_bytes()).hexdigest()for name in('src/BulletManager.h','src/Laser.cpp','src/BulletManager.cpp')})
    (ROOT/'tools/official-six/th16-tables-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 44种弹型、8项消弹脚本已导出，C++初始化表与原始EXE逐字节一致')
if __name__=='__main__':main()
