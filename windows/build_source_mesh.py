#!/usr/bin/env python3
"""从锁定的官方 Sub 干净源码完整构建，再接入独立维护的背景网格与原作对象接口。"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import uuid
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
NS='http://schemas.microsoft.com/developer/msbuild/2003'
ET.register_namespace('',NS)
def tag(name): return '{'+NS+'}'+name

def add_ssg(group,output):
    # 与 Mac 和 Android 使用同一份源文件及项目回调，按独立的 C++23 编译单元链接进 EXE。
    sys.path.insert(0,str(ROOT/'tools/ssg-tests'))
    from build_native import inputs
    sources,includes=inputs(output/'ssg')
    for source in sources:
        item=ET.SubElement(group,tag('ClCompile'),{'Include':str(source)})
        ET.SubElement(item,tag('ObjectFileName')).text='$(IntDir)ssg_'+source.stem+'.obj'
        ET.SubElement(item,tag('PrecompiledHeader')).text='NotUsing'
        ET.SubElement(item,tag('ForcedIncludeFiles')).text=str(ROOT/'native/ssg/std.hpp')
        ET.SubElement(item,tag('LanguageStandard')).text='stdcpplatest'
        ET.SubElement(item,tag('PreprocessorDefinitions')).text='HATOYAMA_API_LIB;NOMINMAX;%(PreprocessorDefinitions)'
        ET.SubElement(item,tag('AdditionalIncludeDirectories')).text=';'.join(map(str,includes))+';%(AdditionalIncludeDirectories)'
    hashes={}
    for path in sources:
        base=ROOT/'native/ssg' if path.is_relative_to(ROOT/'native/ssg') else output/'ssg/source'
        hashes[path.relative_to(base).as_posix()]=hashlib.sha256(path.read_bytes()).hexdigest()
    return hashes

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--engine',type=Path,default=ROOT/'windows/build/official-sub')
    ap.add_argument('--no-install',action='store_true')
    args=ap.parse_args()
    engine=args.engine.resolve()
    lock=json.loads((ROOT/'windows/engine.lock.json').read_text(encoding='utf-8'))
    def git(*commands):
        return subprocess.check_output(['git','-C',str(engine),*commands],text=True,encoding='utf-8').strip()
    if git('remote','get-url','origin')!=lock['repository']:
        raise RuntimeError('引擎 origin 必须对应 windows/engine.lock.json 中的官方仓库')
    if git('rev-parse','HEAD')!=lock['commit']:
        raise RuntimeError('引擎提交与 windows/engine.lock.json 不一致')
    if git('status','--porcelain','--untracked-files=no','--ignore-submodules=none'):
        raise RuntimeError('引擎或子模块存在本地修改，拒绝混入构建')
    modules=git('submodule','status','--recursive')
    if any(line.startswith(('-', '+', 'U')) for line in modules.splitlines()):
        raise RuntimeError('官方引擎的子模块未按锁定版本初始化')
    version=json.loads((engine/'version.json').read_text(encoding='utf-8'))
    if (version['major'],version['minor'],version['patch'])!=(0,21,129):
        raise RuntimeError('此补丁对应 Sub 0.21.129，请先核对其他版本的接口和对象文件')
    # 先从该工作区构建全部引擎目标，不读取其他目录的历史对象文件。
    subprocess.run(['cmake','--preset','vs2022-amd64'],check=True,cwd=engine)
    subprocess.run(['cmake','--build','--preset','windows-amd64-release','--parallel','6'],check=True,cwd=engine)
    project=engine/'build/amd64/LuaSTG/LuaSTG.vcxproj'
    object_dir=project.parent/'LuaSTG.dir/Release'
    original=engine/'LuaSTG/LuaSTG/LuaBinding/LW_Renderer.cpp'
    header=ROOT/'windows'/lock['patch']
    six=ROOT/'windows'/lock['official_six_patch']
    bindings=six.with_name('official_six_register.inc')
    native=ROOT/'android/native'
    pmd_manifest=ROOT/'tools/official-six/pc98-pmd-source.json'
    pmd=json.loads(pmd_manifest.read_text(encoding='utf-8'))['files']
    for path,row in pmd.items():
        if hashlib.sha256((ROOT/path).read_bytes().replace(b'\r\n',b'\n')).hexdigest()!=row['sha256']:
            raise RuntimeError(f'PMD/YMFM 源码与清单不符 {path}')
    pcm=[ROOT/path for path in pmd if path.endswith('.cpp')]
    output=ROOT/'windows/build/source_mesh'
    output.mkdir(parents=True,exist_ok=True)
    # 所有补丁翻译单元使用同一份头文件镜像，避免相对 include 绕过对象池接口补丁。
    game_headers=engine/'LuaSTG/LuaSTG'
    for path in game_headers.rglob('*'):
        if path.is_file() and path.suffix.lower() in {'.h','.hpp','.inl'}:
            target=output/'include'/path.relative_to(game_headers)
            target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(path,target)
    order_header=ROOT/'android/native/source_draw_order.h'
    shutil.copy2(order_header,output/'include/GameObject/SourceDrawOrder.hpp')
    pool_header=output/'include/GameObject/GameObjectPool.h'
    pool_text=pool_header.read_text(encoding='utf-8-sig')
    compare='\t\t\treturn left->unique_id < right->unique_id;'
    assert pool_text.count(compare)==1,'Sub 渲染比较器入口变化'
    pool_text=pool_text.replace('#include "GameObject/GameObject.hpp"',
        '#include "GameObject/GameObject.hpp"\n#include "GameObject/SourceDrawOrder.hpp"',1)
    pool_text=pool_text.replace(compare,'\t\t\treturn bossrush::sourceDrawBefore(left->id,left->unique_id,right->id,right->unique_id);',1)
    declaration='\t\tvoid setLayer(GameObject* object, double layer);'
    assert pool_text.count(declaration)==1
    pool_text=pool_text.replace(declaration,declaration+'\n\t\tvoid setSourceDrawOrder(GameObject* object,uint64_t anchor,uint64_t group,int layer,int blend,int64_t serial,bool reverse);'
        '\n\t\tuint64_t sourceDrawAnchor() const { return m_iUid%GameObject::max_unique_id+1; }',1)
    pool_header.write_text(pool_text,encoding='utf-8')
    pool_source=(game_headers/'GameObject/GameObjectPool.cpp').read_text(encoding='utf-8-sig')
    uid_line='\t\tp->unique_id = m_iUid % GameObject::max_unique_id; // GameObject::max_unique_id is reserved'
    assert pool_source.count(uid_line)==2,'Sub 对象分配与重置入口变化'
    pool_source=pool_source.replace(uid_line,uid_line+'\n\t\tbossrush::sourceDrawOrders[p->id]={};')
    pool_source+='''
void luastg::GameObjectPool::setSourceDrawOrder(GameObject* p,uint64_t anchor,uint64_t group,int layer,int blend,int64_t serial,bool reverse) {
    const bossrush::SourceDrawOrder next{p->unique_id,anchor,group,reverse?-serial:serial,layer,blend};
    auto& current=bossrush::sourceDrawOrders[p->id];
    if(!bossrush::sameSourceDrawOrder(current,next)) {
        m_render_list.erase(p);current=next;m_render_list.insert(p);
    }
}
'''
    patched_pool=output/'GameObjectPool.cpp';patched_pool.write_text(pool_source,encoding='utf-8')
    source=original.read_text(encoding='utf-8-sig')
    anchor='namespace luastg {'
    register='\tstatic luaL_Reg const lib_compat[] = {'
    if source.count(anchor)!=1 or source.count(register)!=1:
        raise RuntimeError('Sub 渲染绑定的补丁上下文不匹配')
    source=source.replace(anchor,f'#include "{header.as_posix()}"\n#include "{six.as_posix()}"\n\n'+anchor,1)
    source=source.replace(register,register+f'\n#include "{bindings.as_posix()}"',1)
    # Lua 桥接使用 lstg.*；lib_func 注册到 lstg.Renderer，不能把接口插在那里。
    source=source.replace(register,register+'\n'
        '\t\t{ "CopySourceTable", &source_mesh::copyTable },\n'
        '\t\t{ "SyncSourceBulletGeometry", &source_mesh::syncBulletGeometry },\n'
        '\t\t{ "SetSourceDrawOrder", &source_mesh::setSourceDrawOrder },\n'
        '\t\t{ "CreateSourceDrawGroup", &source_mesh::createSourceDrawGroup },\n'
        '\t\t{ "FindSourceTargetInList", &source_mesh::findTargetInList },\n'
        '\t\t{ "SetSourceActorDamageShape", &source_mesh::setActorDamageShape },\n'
        '\t\t{ "CreateSourceTargetView", &source_mesh::createTargetView },\n'
        '\t\t{ "GetSourceFrameStatistics", &source_mesh::frameStatistics },\n'
        '\t\t{ "SetSourceSoundVolume", &source_mesh::soundVolume },\n'
        '\t\t{ "SetSourceImageStateRGBA", &source_mesh::imageStateRGBA },\n'
        '\t\t{ "RenderSourceObjectImage", &source_mesh::renderObjectImage },\n'
        '\t\t{ "CreateSourceModelMesh", &source_mesh::create },\n'
        '\t\t{ "RenderSourceModelMesh", &source_mesh::draw },\n'
        '\t\t{ "RenderSourceModelMeshes", &source_mesh::drawBatch },',1)
    source=source.replace(register,register+'\n\t\t{ "CreateSourceTextureAlias", &source_mesh::textureAlias },',1)
    patched=output/'LW_Renderer.cpp'
    patched.write_text(source,encoding='utf-8')
    # 单个原作环境音的淡入淡出不应改动玩家设置的全局音效音量。
    # 只增加非虚成员，不改变官方资源对象布局或现有虚表。
    audio_header=engine/'LuaSTG/LuaSTG/GameResource/Implement/ResourceSoundEffectImpl.hpp'
    audio_source=audio_header.read_text(encoding='utf-8-sig')
    audio_anchor='\t\tfloat GetSpeed() override;'
    if audio_source.count(audio_anchor)!=1:
        raise RuntimeError('官方音效资源补丁上下文不匹配')
    audio_source=audio_source.replace(audio_anchor,audio_anchor+'\n'
        '\t\tvoid SetSourceVolume(float volume) {\n'
        '\t\t\tif (m_last_command.type == CommandType::play) m_last_command.vol = volume;\n'
        '\t\t\tm_player->setVolume(volume);\n'
        '\t\t}',1)
    audio_include=output/'include/GameResource/Implement/ResourceSoundEffectImpl.hpp'
    audio_include.parent.mkdir(parents=True,exist_ok=True)
    audio_include.write_text(audio_source,encoding='utf-8')
    # 同页精灵保留独立资源名，共享GPU纹理；不改变资源池布局与虚表。
    manager_header=output/'include/GameResource/ResourceManager.h'
    manager_source=manager_header.read_text(encoding='utf-8-sig')
    manager_anchor='        // 纹理\n'
    assert manager_source.count(manager_anchor)==1
    manager_source=manager_source.replace('#include "GameResource/ResourceTexture.hpp"',
        '#include "GameResource/ResourceTexture.hpp"\n#include "GameResource/Implement/ResourceTextureImpl.hpp"',1)
    manager_source=manager_source.replace(manager_anchor,manager_anchor+'''
        bool CreateSourceTextureAlias(const char* name,IResourceTexture* source) noexcept {
            try {
                core::SmartReference<IResourceTexture> resource;
                resource.attach(new ResourceTextureImpl(name,source->GetTexture()));
                return m_TexturePool.emplace(name,resource).second;
            } catch (...) { return false; }
        }
''',1)
    manager_header.write_text(manager_source,encoding='utf-8')
    # 着色器原先到第一次画模型时才编译；构建时也编译两入口，避免把语法错误带进游戏。
    sdk=Path(os.environ.get('ProgramFiles(x86)','C:/Program Files (x86)'))/'Windows Kits/10/bin'
    compilers=sorted(sdk.glob('*/x64/fxc.exe'),key=lambda p:tuple(int(n) for n in p.parents[1].name.split('.')))
    if not compilers: raise RuntimeError('缺少 Windows SDK 的 x64 fxc.exe')
    for h in (header,six.with_name('six_graphics.hpp')):
        shader=re.search(r'shader\[\]=R"\((.*?)\)";',h.read_text(encoding='utf-8'),re.S)
        if not shader: raise RuntimeError(f'未找到着色器源码 {h}')
        shader_path=output/(h.stem+'.hlsl');shader_path.write_text(shader[1],encoding='utf-8')
        for stage in ('vs','ps'):
            subprocess.run([str(compilers[-1]),'/nologo','/T',stage+'_4_0','/E',stage+'_main','/O3',
                '/Fo',str(output/(h.stem+'_'+stage+'.cso')),str(shader_path)],check=True)

    # 官方限帧器沿旧截止时间追赶十帧以内的延迟；项目暂时改为按上一帧实际起点限帧。
    pacer_original=engine/'engine/window-system/windows/FrameRateController.cpp'
    pacer_source=pacer_original.read_text(encoding='utf-8-sig')
    deadline='const int64_t target = m_baseline + m_frame_count * m_interval;'
    if pacer_source.count(deadline)!=2:
        raise RuntimeError('官方限帧器补丁上下文不匹配')
    pacer_source=pacer_source.replace(deadline,
        'const int64_t target = m_last + m_interval;')
    # 将限帧等待与 DXGI 队列等待分开记录；读取上一完整帧，避免错配当前帧。
    pacer_anchor='    double FrameRateController::update() noexcept {'
    if pacer_source.count(pacer_anchor)!=1:
        raise RuntimeError('官方限帧计时入口不匹配')
    pacer_source=('namespace { double source_pacer_wait{}, source_previous_pacer_wait{}; }\n'
        'extern "C" double GetSourcePacerWait() { return source_previous_pacer_wait; }\n'+pacer_source)
    pacer_source=pacer_source.replace(pacer_anchor,pacer_anchor+'\n'
        '        source_previous_pacer_wait = source_pacer_wait;\n'
        '        const core::ScopeTimer source_wait_timer(&source_pacer_wait);',1)
    patched_pacer=output/'FrameRateController.cpp'
    patched_pacer.write_text(pacer_source,encoding='utf-8')

    # 无垂直同步时先让 CPU 更新，再在 Present 必要时等待队列，避免前一画面的显示等待串行挡住逻辑。
    app_original=engine/'LuaSTG/LuaSTG/AppFrame.cpp'
    app_source=app_original.read_text(encoding='utf-8-sig')
    wait_anchor='if (m_swap_chain) {\n\t\t\tm_swap_chain->waitFrameLatency();'
    if app_source.count(wait_anchor)!=1:
        raise RuntimeError('官方交换链等待入口不匹配')
    app_source=app_source.replace(wait_anchor,
        'if (m_swap_chain && m_swap_chain->getVSync()) {\n\t\t\tm_swap_chain->waitFrameLatency();',1)
    patched_app=output/'AppFrame.cpp';patched_app.write_text(app_source,encoding='utf-8')
    swap_original=engine/'engine/graphics/d3d11/SwapChain.cpp'
    swap_source=swap_original.read_text(encoding='utf-8-sig')
    present_flags='flags |= DXGI_PRESENT_DO_NOT_WAIT;'
    present_call='const auto present_result = m_swap_chain->Present(interval, flags);'
    if swap_source.count(present_flags)!=1 or swap_source.count(present_call)!=1:
        raise RuntimeError('官方画面提交入口不匹配')
    swap_source=swap_source.replace(present_flags,'if (m_vsync) flags |= DXGI_PRESENT_DO_NOT_WAIT;',1)
    swap_source=('namespace { unsigned long long source_present_busy{}; }\n'
        'extern "C" unsigned long long GetSourcePresentBusy() { return source_present_busy; }\n'+swap_source)
    swap_source=swap_source.replace(present_call,present_call+'\n'
        '        if (present_result == DXGI_ERROR_WAS_STILL_DRAWING) ++source_present_busy;',1)
    patched_swap=output/'SwapChain.cpp';patched_swap.write_text(swap_source,encoding='utf-8')

    # 保留单线程逻辑和原线程优先级，让系统选择运行核心，避免所有逻辑固定挤在 CPU 0。
    application_original=engine/'engine/window-system/windows/ApplicationManager.cpp'
    application_source=application_original.read_text(encoding='utf-8-sig')
    affinity_anchor='        SetThreadAffinityMask(g_main_thread, 0x1);'
    if application_source.count(affinity_anchor)!=1:
        raise RuntimeError('官方主线程亲和性入口不匹配')
    application_source=application_source.replace(affinity_anchor,
        '        // 主线程保留系统默认亲和性，由调度器选择核心。',1)
    patched_application=output/'ApplicationManager.cpp';patched_application.write_text(application_source,encoding='utf-8')

    # 精简包的PNG逻辑路径可能保存WebP。WIC会先枚举系统安装的解码器，
    # 每次探测都有额外等待；识别文件头后直接复用引擎自带的libwebp解码与上传。
    texture_original=engine/'engine/graphics/d3d11/Texture2D.cpp'
    texture_source=texture_original.read_text(encoding='utf-8-sig')
    texture_anchor='        win32::com_ptr<ID3D11Resource> resource;\n\n        // DDS'
    if texture_source.count(texture_anchor)!=1:
        raise RuntimeError('官方纹理解码入口不匹配')
    texture_source='#include <cstring>\n'+texture_source.replace(texture_anchor,
        '        if (data->size() >= 12 &&\n'
        '            std::memcmp(data->data(), "RIFF", 4) == 0 &&\n'
        '            std::memcmp(static_cast<const unsigned char*>(data->data()) + 8, "WEBP", 4) == 0) {\n'
        '            return createFromImage(data.get());\n'
        '        }\n\n'+texture_anchor,1)
    patched_texture=output/'Texture2D.cpp';patched_texture.write_text(texture_source,encoding='utf-8')

    # 加密DAT保持原生读取，只把反复线性查找替换为挂载时建立的成员位置索引。
    from patch_archive_index import patch as patch_archive
    archive_original=engine/'engine/file-system/core/FileSystemArchive.cpp'
    archive_header=archive_original.with_suffix('.hpp')
    archive_h,archive_cpp=patch_archive(archive_header.read_text(encoding='utf-8-sig'),
        archive_original.read_text(encoding='utf-8-sig'))
    for path in archive_original.parent.glob('*.hpp'):
        target=output/'include/core'/path.name
        target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(path,target)
    (output/'include/core/FileSystemArchive.hpp').write_text(archive_h,encoding='utf-8')
    patched_archive=output/'FileSystemArchive.cpp';patched_archive.write_text(archive_cpp,encoding='utf-8')

    # 在刚完成的官方构建上接入独立补丁，不改写上游源码。
    objects=sorted(object_dir.rglob('*.obj'))
    old_renderer=[p for p in objects if p.name=='LW_Renderer.obj']
    old_app=[p for p in objects if p.name=='AppFrame.obj']
    old_pool=[p for p in objects if p.name=='GameObjectPool.obj']
    if len(old_renderer)!=1 or len(old_app)!=1 or len(old_pool)!=1 or len(objects)<20:
        raise RuntimeError('缺少完整的 Sub x64 Release 构建，请先在上游完成正常构建')
    objects=[p for p in objects if p not in old_renderer+old_app+old_pool]
    resources=list(object_dir.rglob('*.res'))
    if not resources: raise RuntimeError('缺少 Sub 已编译的程序资源')
    tree=ET.parse(project);root=tree.getroot()
    for group in list(root):
        for item in list(group):
            if item.tag in {tag('ProjectReference'),tag('CustomBuild'),tag('ResourceCompile')}:
                group.remove(item)
            elif group.tag==tag('ItemGroup') and item.tag==tag('ClCompile'):
                group.remove(item)
    for group in root.findall(tag('ItemDefinitionGroup')):
        for name in ('PreBuildEvent','PostBuildEvent','PreLinkEvent'):
            event=group.find(tag(name))
            if event is not None: group.remove(event)
        link=group.find(tag('Link'))
        if link is not None:
            deps=link.find(tag('AdditionalDependencies'))
            if deps is not None:
                values=[]
                for value in deps.text.split(';'):
                    if value.startswith('..'):
                        value=str((project.parent/value).resolve())
                    values.append(value)
                deps.text=';'.join([*values,*map(str,objects),*map(str,resources),'d3dcompiler.lib'])
    for item in root.iter():
        name=item.tag.rsplit('}',1)[-1]
        if name=='OutDir': item.text=str(output/'bin')+os.sep
        elif name=='IntDir': item.text=str(output/'obj')+os.sep
        elif name=='ProjectGuid': item.text='{'+str(uuid.uuid5(uuid.NAMESPACE_URL,str(output)))+'}'
        elif name in {'ProgramDataBaseFile','ImportLibrary'} and item.text:
            item.text=str(output/Path(item.text.replace('\\','/')).name)
    group=ET.SubElement(root,tag('ItemGroup'))
    for source_file in (patched,patched_pacer,patched_app,patched_swap,patched_application,patched_texture,patched_pool,patched_archive):
        item=ET.SubElement(group,tag('ClCompile'),{'Include':str(source_file)})
        ET.SubElement(item,tag('PrecompiledHeader')).text='NotUsing'
        ET.SubElement(item,tag('ForcedIncludeFiles')).text=str(project.parent/'CMakeFiles/LuaSTG.dir/Release/cmake_pch.hxx')
        ET.SubElement(item,tag('AdditionalIncludeDirectories')).text=(str(output/'include')+';'+str(engine/'engine/window-system')+';'
            +str(engine/'engine/graphics')+';%(AdditionalIncludeDirectories)')
    # XAudio2 Redist 沿用 Core.Audio 公开的头文件目录。YMFM 在 MSVC 需要 _BitScanReverse。
    for source_file in pcm:
        item=ET.SubElement(group,tag('ClCompile'),{'Include':str(source_file)})
        ET.SubElement(item,tag('PrecompiledHeader')).text='NotUsing'
        ET.SubElement(item,tag('ForcedIncludeFiles')).text='intrin.h'
        ET.SubElement(item,tag('PreprocessorDefinitions')).text='NOMINMAX;%(PreprocessorDefinitions)'
        ET.SubElement(item,tag('LanguageStandard')).text='stdcpp20'
    bsm_sources={}
    for source in sorted((ROOT/'native/bsm').rglob('*')):
        if not source.is_file():continue
        bsm_sources[source.relative_to(ROOT).as_posix()]=hashlib.sha256(source.read_bytes()).hexdigest()
        if source.suffix!='.cpp':continue
        item=ET.SubElement(group,tag('ClCompile'),{'Include':str(source)})
        for key,value in [('ObjectFileName','$(IntDir)bsm_'+source.parent.name+'_'+source.stem+'.obj'),
                          ('PrecompiledHeader','NotUsing'),('ForcedIncludeFiles',''),('LanguageStandard','stdcpp17'),
                          ('PreprocessorDefinitions','NOMINMAX;_SILENCE_CXX17_CODECVT_HEADER_DEPRECATION_WARNING;%(PreprocessorDefinitions)'),
                          ('AdditionalOptions','/utf-8 /EHsc %(AdditionalOptions)')]:
            ET.SubElement(item,tag(key)).text=value
    ssg_sources=add_ssg(group,output)
    local_project=output/'SourceModelMesh.vcxproj'
    tree.write(local_project,encoding='utf-8',xml_declaration=True)
    vswhere=Path(os.environ.get('ProgramFiles(x86)','C:/Program Files (x86)'))/'Microsoft Visual Studio/Installer/vswhere.exe'
    installation=subprocess.check_output([str(vswhere),'-latest','-products','*','-requires','Microsoft.Component.MSBuild','-property','installationPath'],text=True).strip()
    if not installation: raise RuntimeError('未找到 Visual Studio MSBuild')
    msbuild=Path(installation)/'MSBuild/Current/Bin/MSBuild.exe'
    subprocess.run([str(msbuild),str(local_project),'/m','/t:Build','/p:Configuration=Release','/p:Platform=x64',
        '/p:BuildProjectReferences=false','/verbosity:minimal','/nologo'],check=True,cwd=output)
    built=output/'bin/LuaSTGSub.exe'
    if not built.is_file(): raise RuntimeError('编译未生成 Windows 引擎')
    if git('status','--porcelain','--untracked-files=no','--ignore-submodules=none'):
        raise RuntimeError('构建后官方源码或子模块出现修改，拒绝安装引擎')
    record={'engine':str(engine),'version':'0.21.129','repository':lock['repository'],'ref':lock['ref'],
        'commit':lock['commit'],'submodules':modules,'renderer_sha256':hashlib.sha256(original.read_bytes()).hexdigest(),
        'pacer_source_sha256':hashlib.sha256(pacer_original.read_bytes()).hexdigest(),
        'pacer_patch_sha256':hashlib.sha256(patched_pacer.read_bytes()).hexdigest(),
        'frame_pacing':'按上一帧实际起点限帧，不追赶旧截止时间',
        'presentation':'无垂直同步时不在更新前等待 DXGI 队列；Present 必要时阻塞，保留画面提交',
        'app_source_sha256':hashlib.sha256(app_original.read_bytes()).hexdigest(),
        'app_patch_sha256':hashlib.sha256(patched_app.read_bytes()).hexdigest(),
        'swap_source_sha256':hashlib.sha256(swap_original.read_bytes()).hexdigest(),
        'swap_patch_sha256':hashlib.sha256(patched_swap.read_bytes()).hexdigest(),
        'main_thread_affinity':'系统默认亲和性，不固定 CPU 0',
        'application_source_sha256':hashlib.sha256(application_original.read_bytes()).hexdigest(),
        'application_patch_sha256':hashlib.sha256(patched_application.read_bytes()).hexdigest(),
        'texture_source_sha256':hashlib.sha256(texture_original.read_bytes()).hexdigest(),
        'texture_patch_sha256':hashlib.sha256(patched_texture.read_bytes()).hexdigest(),
        'texture_loading':'WebP按文件头直接使用引擎libwebp，其他格式保留官方加载路径',
        'patch_sha256':hashlib.sha256(header.read_bytes()).hexdigest(),'exe_sha256':hashlib.sha256(built.read_bytes()).hexdigest()}
    six_inputs=[six,bindings,six.with_name('six_graphics.hpp'),six.with_name('six_audio.hpp'),
        native/'pc98_pmd.inc',pmd_manifest,*(ROOT/path for path in pmd)]
    record['official_six_sha256']={p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in six_inputs}
    record['bsm_sources_sha256']=bsm_sources
    record['ssg_sources_sha256']=ssg_sources
    record['sound_volume']='独立音效资源音量；不改动全局音效混音器'
    record['sound_header_sha256']=hashlib.sha256(audio_header.read_bytes()).hexdigest()
    record['sound_patch_sha256']=hashlib.sha256(audio_include.read_bytes()).hexdigest()
    record['source_draw_order_sha256']=hashlib.sha256(order_header.read_bytes()).hexdigest()
    record['source_render_pool_sha256']=hashlib.sha256(patched_pool.read_bytes()).hexdigest()
    record['archive_lookup']='挂载时建立中央目录位置索引；解密、解压及CRC仍由原生minizip处理'
    record['archive_source_sha256']=hashlib.sha256(archive_original.read_bytes()).hexdigest()
    record['archive_patch_sha256']=hashlib.sha256(patched_archive.read_bytes()).hexdigest()
    record['texture_alias']='独立纹理资源名共享同池图集页面，由Lua保留散图尺寸及裁图坐标'
    record['texture_alias_header_sha256']=hashlib.sha256(manager_header.read_bytes()).hexdigest()
    (output/'build.json').write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    if not args.no_install:
        target=ROOT/'LuaSTGSub.exe';backup=output/'LuaSTGSub.before.exe'
        if target.exists() and not backup.exists(): shutil.copy2(target,backup)
        shutil.copy2(built,target)
        print('已更新本地 Windows 引擎：'+str(target))
    print('仅完成编译；未启动游戏或运行测试。')

if __name__=='__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    main()
