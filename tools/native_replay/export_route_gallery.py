#!/usr/bin/env python3
"""导出可直接托管/离线打开的走位图；展示数据与原始运行归档分开。"""
import argparse
import hashlib
from html import escape
import json
from pathlib import Path
import shutil
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[2]
SLUGS={'nitori':'nitori','shintoku':'shintoku','musou':'musou','typhoon210':'typhoon210'}
STYLE='''
html{color-scheme:light dark}body{margin:0;padding:1.25rem;font:16px/1.5 system-ui,sans-serif;background:var(--background);color:var(--foreground)}
main{max-width:960px;margin:auto;display:grid;gap:1.25rem}header{display:grid;gap:.45rem}h1{font-size:1.6rem;font-weight:500;margin:0}h2{font-size:1.2rem;font-weight:500}p{margin:0}
nav{display:flex;gap:1.25rem;flex-wrap:wrap}.meta{color:var(--muted-foreground);font-size:.875rem}.table-wrap{overflow:auto}table{width:100%;border-collapse:collapse}th,td{padding:.75rem .5rem;text-align:left;border-bottom:1px solid var(--border)}th{font-weight:500}code{font-size:.875rem;overflow-wrap:anywhere}a{color:var(--blue)}details>summary{cursor:pointer}footer{font-size:.875rem;color:var(--muted-foreground)}
'''


def document(fragment,title,stylesheet):
    # 不依赖客户端本机路径、插件运行时或远程脚本。浏览位置是设备偏好，记录本体在文件中。
    bridge='''<script>
(()=>{const id=document.querySelector('main>div[id]').id,key='refuge-position:'+location.pathname;let state=null;
try{state=JSON.parse(localStorage.getItem(key)||'null');}catch{}
const p=new URLSearchParams(location.hash.slice(1));if(p.has('t'))state={...state,kind:id,card:document.querySelector('[data-ui="card"]').value,frame:Math.max(0,Number(p.get('t'))||0),view:p.get('view')||'full',trail:p.get('trail')!=='0',safety:p.get('safe')||state?.safety||'all',speed:state?.speed||1,revision:Date.now()};
window.openai={widgetState:state,setWidgetState:async({privateContent,modelContent})=>{const s=privateContent||modelContent;if(!s)return;try{localStorage.setItem(key,JSON.stringify(s));}catch{}const p=new URLSearchParams({t:s.frame,view:s.view,trail:s.trail?'1':'0',safe:s.safety||'all'});history.replaceState(null,'','#'+p.toString());}};
})();
</script>'''
    pos=fragment.index('<script>');fragment=fragment[:pos]+bridge+fragment[pos:]
    return '<!doctype html>\n<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>'+escape(title)+'</title><style>'+stylesheet+STYLE+'</style></head><body><main><nav><a href="index.html">全部卡片</a><a href="manifest.json">运行清单</a></nav>'+fragment+'<footer>滑动时间轴逐帧查看；浏览器地址保留当前帧，可复制分享。数据与原贴图已内嵌，可保存本页离线查看。</footer></main></body></html>\n'


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--mac-dir',type=Path,required=True);p.add_argument('--out-dir',type=Path,required=True)
    p.add_argument('--stylesheet',type=Path,required=True,help='独立页使用的可视化基础样式')
    p.add_argument('--fragment-dir',type=Path,help='另存可在对话中直接查看的原版图')
    p.add_argument('--native-run',action='append',type=Path,default=[])
    a=p.parse_args();a.out_dir.mkdir(parents=True,exist_ok=True);style=a.stylesheet.read_text()
    mac=json.loads((a.mac_dir/'mac-manifest.json').read_text());rows=[]
    for row in mac['rows']:
        row=dict(row);src=a.mac_dir/row['file'];dst=a.out_dir/row['file']
        dst.write_text(document(src.read_text(),row['name']+' · 移植宿主',style))
        shutil.copy2(a.mac_dir/f'{row["slug"]}-mac.json.gz',a.out_dir/f'{row["slug"]}-mac.json.gz')
        rows.append(row)
    for run in a.native_run:
        r=json.loads((run/'live-result.json').read_text());spec=r['case'];slug=SLUGS[spec['key']]
        assert r['kernel_sha256']==mac['kernel_sha256'],'不同内核必须放入不同版本的集合'
        scratch=a.out_dir/f'{slug}-native.fragment.html'
        frame=min(r['frames']-1,{'shintoku':2462,'musou':766,'nitori':300,'typhoon210':600}[spec['key']])
        subprocess.run([sys.executable,str(Path(__file__).with_name('build_live_view.py')),str(run),'--frame',str(frame),'--out',str(scratch)],check=True)
        if a.fragment_dir:
            a.fragment_dir.mkdir(parents=True,exist_ok=True);shutil.copy2(scratch,a.fragment_dir/f'{slug}-native.html')
        dst=a.out_dir/f'{slug}-native.html';title=next(v['name'] for v in rows if v['slug']==slug)
        dst.write_text(document(scratch.read_text(),title+' · 原版闭环',style));scratch.unlink()
        c=json.loads((run/'solver.refuge.json').read_text())
        assert r['attack_finished'] and r['native_dead_frames']==r['native_input_mismatches']==0
        assert not any(c[k] for k in ['collision_frames','margin_violation_frames','late_notices','illegal_motion_frames'])
        key=next(v['key'] for v in rows if v['slug']==slug)
        rows.append(dict(key=key,name=title,slug=slug,variant='native',backend='原版闭环',file=dst.name,
          host_frames=r['frames'],seconds=r['frames']/60,kernel_sha256=r['kernel_sha256'],
          first=spec['first'],initial_position=r.get('initial_position'),
          x_range=r['movement']['x_range'],y_range=r['movement']['y_range'],
          constraints={k:c[k] for k in ['collision_frames','margin_violation_frames','late_notices','illegal_motion_frames']},
          termination=r['termination'],replay_sha256=r['replay_sha256'],native_input_mismatches=0,
          maximum_input_feedback_error=r['maximum_input_feedback_error']))
    for row in rows:
        f=a.out_dir/row['file'];row.update(bytes=f.stat().st_size,sha256=hashlib.sha256(f.read_bytes()).hexdigest())
    manifest=dict(schema=1,kernel_sha256=mac['kernel_sha256'],cards=7,runs=len(rows),rows=rows,
      distinction='移植宿主为完整时限物理回归；原版闭环为原版执行输入直至实际击破或耐久结束。不同环境/初始条件分开保存。',
      storage='每个HTML内嵌完整展示数据与原贴图；元数据按版本保存；原始几何另行归档并校验，不依赖/tmp。')
    (a.out_dir/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    trs=[]
    for row in mac['rows']:
        slug=row['slug'];native=next((v for v in rows if v['slug']==slug and v['variant']=='native'),None)
        primary=native or row;label='原版闭环'+(' · 版边起步' if native and native.get('initial_position') else '') if native else '移植宿主'
        more='<a href="'+escape(row['file'])+'">移植宿主全时限</a>' if native else '—'
        trs.append('<tr><td><a href="'+escape(primary['file'])+'">'+escape(row['name'])+'</a></td><td>'+escape(label)+'</td><td>'+f'{primary["seconds"]:.2f}秒'+'</td><td>'+more+'</td></tr>')
    page='''<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>弹幕安全区与实际走位</title><style>'''+style+STYLE+'''</style></head><body><main><header><h1>弹幕安全区与实际走位</h1><p>七张样例 · 逐帧弹场、实际自机位置、全程路线与必要操作</p><p class="meta">内核 <code>'''+mac['kernel_sha256'][:16]+'''</code> · 当前速度预测，a=0</p></header><div class="table-wrap"><table><thead><tr><th>卡片</th><th>打开的记录</th><th>已运行时长</th><th>同版对照</th></tr></thead><tbody>'''+''.join(trs)+'''</tbody></table></div><p class="meta">移植宿主记录完整时限避弹；原版记录实际击破或耐久结束。无双原版单独标明版边初始条件。环境、种子与起点不同的记录不混作同一次运行。</p><details><summary>数据保存与版本</summary><p>交互页可直接保存后离线打开。展示数据、实际路线和贴图均随页面保存；浏览器只记当前查看位置。</p><p><a href="manifest.json">查看本版本的来源、初始条件、约束检查与文件SHA-256清单</a></p></details><footer>这些图用于检查走法；零碰撞不代表已校准人类难度排名。</footer></main></body></html>'''
    (a.out_dir/'index.html').write_text(page);(a.out_dir/'.nojekyll').touch()
    print('集合已导出',len(rows),'条记录',sum(p.stat().st_size for p in a.out_dir.iterdir() if p.is_file()),'字节')


if __name__=='__main__':main()
