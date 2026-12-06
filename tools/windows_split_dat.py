"""按内容复用带版本号的资源DAT，代码DAT记录唯一的资源依赖。"""
from pathlib import Path
import hashlib
import json
import re
import shutil
import zipfile
import zlib
from windows_dat import PASSWORD, create_dat, run_zip

RESOURCE_TABLES={'windows/asset_aliases.lua','windows/asset_atlases.lua','windows/resources.lua'}


def lua_table(values):
    return ('return {\n'+''.join(' '+key+'='+json.dumps(value,ensure_ascii=False)+',\n'
            for key,value in values.items())+'}\n').encode('utf-8')


def fingerprint(files,generated):
    rows=[]
    for name in sorted(set(files)|set(generated)):
        digest=(hashlib.sha256(generated[name]).hexdigest() if name in generated else
                hashlib.file_digest(files[name].open('rb'),'sha256').hexdigest())
        rows.append(name+'\0'+digest)
    return hashlib.sha256('\n'.join(rows).encode('utf-8')).hexdigest()


def split_payload(files,generated):
    def resource(name):
        return name in RESOURCE_TABLES or not name.lower().endswith('.lua') and name!='windows/resume-version.txt'
    return ({n:p for n,p in files.items() if not resource(n)},
            {n:p for n,p in generated.items() if not resource(n)},
            {n:p for n,p in files.items() if resource(n)},
            {n:p for n,p in generated.items() if resource(n)})


def resource_info(path):
    with zipfile.ZipFile(path) as archive:
        source=archive.read('windows/resources.lua',pwd=PASSWORD.encode()).decode('utf-8')
    # 只读取本工具生成的纯数据，不执行包内Lua。
    return {key:json.loads(value) for key,value in re.findall(r'^ (\w+)=("[^"\n]*"|\d+),$',source,re.M)}


def build_dat(path,files,generated):
    # 校验成功后再替换正式文件，中断构建不会破坏已有更新包。
    temporary=path.with_name('.'+path.name+'.partial')
    report=create_dat(temporary,files,generated)
    temporary.replace(path)
    return report


def write_split_dat(directory,version,profile,files,generated,resource_base=None):
    assert re.fullmatch(r'\d+\.\d+\.\d+\.\d+',version),'DAT版本必须为年.月.日.序号'
    assert re.fullmatch(r'[a-z0-9]+',profile),'资源档位必须为小写字母或数字'
    directory=Path(directory);directory.mkdir(parents=True,exist_ok=True)
    code,cgen,resources,rgen=split_payload(files,generated)
    content=fingerprint(resources,rgen)
    candidates=([Path(resource_base)] if resource_base else sorted(directory.glob('resources-*-'+profile+'.dat')))
    resource=None;reused=False
    for candidate in candidates:
        info=resource_info(candidate)
        compatible=info.get('format')==1 and info.get('profile')==profile and info.get('fingerprint')==content
        if resource_base:assert compatible,'指定的资源DAT与当前资源内容或档位不符'
        if not compatible:continue
        assert candidate.name==f'resources-{info["version"]}-{profile}.dat','资源DAT文件名与版本不符'
        run_zip('t','-p'+PASSWORD,candidate)
        with zipfile.ZipFile(candidate) as archive:
            assert set(archive.namelist())==set(resources)|set(rgen)|{'windows/resources.lua'},'资源DAT成员不符'
            assert all(i.flag_bits&1 for i in archive.infolist()),'资源DAT含未加密成员'
            for name in set(resources)|set(rgen):
                data=rgen[name] if name in rgen else resources[name].read_bytes()
                member=archive.getinfo(name)
                assert (member.file_size,member.CRC)==(len(data),zlib.crc32(data)),('资源DAT内容与当前输入不符',name)
            saved={'files':len(archive.infolist()),'encrypted':True,'encryption':'ZipCrypto','encoding':'UTF-8',
                   'sha256':hashlib.file_digest(candidate.open('rb'),'sha256').hexdigest(),'bytes':candidate.stat().st_size,**info}
        resource=directory/candidate.name
        if candidate.resolve()!=resource.resolve():
            if resource.exists():assert resource.read_bytes()==candidate.read_bytes(),'资源DAT重名冲突'
            else:shutil.copy2(candidate,resource)
        rreport=saved;reused=True;break
    if resource is None:
        resource=directory/f'resources-{version}-{profile}.dat'
        assert not resource.exists(),'资源版本已存在但内容不同，请递增游戏版本号'
        info={'format':1,'version':version,'profile':profile,'fingerprint':content}
        rgen['windows/resources.lua']=lua_table(info)
        rreport=build_dat(resource,resources,rgen)
        rreport.update(info)
    rreport={**rreport,'file':resource.name}
    cgen['windows/package.lua']=lua_table({'format':1,'version':version,'resources':resource.name,'resource_fingerprint':content})
    codepath=directory/f'code-{version}.dat'
    creport=build_dat(codepath,code,cgen)
    creport.update(file=codepath.name,version=version,resources=resource.name)
    return codepath,resource,{'code':creport,'resources':rreport,'resources_reused':reused,
                            'update_files':[codepath.name]+([] if reused and info['version']!=version else [resource.name])}
