#!/usr/bin/env python3
"""从安卓锁定的源码包构建Windows LuaSTG-x，仅用于同机引擎对照。"""
from pathlib import Path
import argparse,hashlib,json,subprocess,zipfile

ROOT=Path(__file__).resolve().parents[1]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--work-dir',type=Path,default=ROOT/'windows/build/lstgx-compare')
    parser.add_argument('--jobs',type=int,default=4)
    args=parser.parse_args();base=args.work_dir.resolve();source=base/'engine'
    archive=ROOT/'android/.cache/engine.zip';lock=json.loads((ROOT/'android/engine.lock.json').read_text())
    assert hashlib.file_digest(archive.open('rb'),'sha256').hexdigest()==lock['sha256'],'引擎包与安卓锁定版本不符'
    source.mkdir(parents=True,exist_ok=True)
    if not (source/'CMakeLists.txt').exists():
        with zipfile.ZipFile(archive) as packed:
            for info in packed.infolist():
                path=Path(info.filename);assert not path.is_absolute() and '..' not in path.parts
            packed.extractall(source)
    def replace(name,old,new):
        path=source/name;text=path.read_text(encoding='utf-8-sig')
        if new in text:return
        if old in text:text=text.replace(old,new)
        else:assert new in text,f'LuaSTG-x构建上下文变化：{name}'
        path.write_text(text,encoding='utf-8',newline='\n')
    # 与安卓构建相同的配置修复；启用GFX/GLES及ANGLE构建宏，运行驱动另行记录。
    replace('CMakeLists.txt','set(CC_USE_GFX LSTGX_USE_GFX)','set(CC_USE_GFX ${LSTGX_USE_GFX})')
    replace('CMakeLists.txt','set(CC_USE_ANGLE LSTGX_USE_ANGLE)','set(CC_USE_ANGLE ${LSTGX_USE_ANGLE})')
    replace('frameworks/cocos2d-x/external/CMakeLists.txt','configure_target_outdir(common)',
            'if(TARGET common)\n    configure_target_outdir(common)\nendif()')
    # 复用安卓的WebP Alpha修正，保持未预乘纹理的解码口径。
    replace('frameworks/cocos2d-x/cocos/platform/CCImage.cpp',
            'config.output.colorspace = config.input.has_alpha ? MODE_rgbA : MODE_RGB;',
            'const bool premultiplied = config.input.has_alpha && PNG_PREMULTIPLIED_ALPHA_ENABLED;\n'
            '        config.output.colorspace = config.input.has_alpha ? (premultiplied ? MODE_rgbA : MODE_RGBA) : MODE_RGB;')
    replace('frameworks/cocos2d-x/cocos/platform/CCImage.cpp',
            '// we ask webp to give data with premultiplied alpha\n        _hasPremultipliedAlpha = (config.input.has_alpha != 0);',
            '// WebP与PNG共用渲染器指定的Alpha模式。\n        _hasPremultipliedAlpha = premultiplied;')
    cmake=source/'CMakeLists.txt';text=cmake.read_text(encoding='utf-8')
    if '# Windows比较构建' not in text:
        text+='''
# Windows比较构建：不改动渲染实现；补齐静态后端链接并并行编译主目标。
if(MSVC)
  foreach(target cocos2d luacocos2d ${APP_NAME})
    target_compile_options(${target} PRIVATE /MP4 /utf-8)
  endforeach()
  target_link_libraries(OpenAL PRIVATE dsound dxguid)
endif()
'''
        cmake.write_text(text,encoding='utf-8',newline='\n')
    subprocess.run(['cmake','-S',str(source),'-B',str(base/'native'),'-G','Visual Studio 17 2022','-A','x64',
        '-DCMAKE_POLICY_VERSION_MINIMUM=3.5','-DLSTGX_NO_LIVE2D=ON','-DLSTGX_NO_VIDEO=ON','-DLSTGX_NO_YUESCRIPT=ON',
        '-DLSTGX_USE_GFX=ON','-DLSTGX_USE_ANGLE=ON','-DCMAKE_CXX_SCAN_FOR_MODULES=OFF','-DALSOFT_ENABLE_MODULES=OFF',
        '-DFT_DISABLE_PNG=ON','-DFT_DISABLE_BZIP2=ON','-DFT_DISABLE_BROTLI=ON'],check=True)
    subprocess.run(['cmake','--build',str(base/'native'),'--config','Release','--target','LuaSTG-x','--parallel',str(args.jobs)],check=True)
    record={'engine':lock,'backend':'Windows GFX/GLES，启用CC_USE_ANGLE构建宏；实际驱动以运行报告为准','configuration':'Release/x64',
            'build_tool_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest()}
    (base/'build-record.json').write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
