#!/usr/bin/env python3
"""从原始TH11 ECL的同步调用/血量与时间转段图整理Lunatic及Extra练习阶段。"""
import argparse,hashlib,json,re
from pathlib import Path
from export_ecl import export,ROOT
from lua_data import lua
SPELLS={342,348,357,358,359}
def main():
 ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args();source=a.inputs/'th11';all_rows=[];files={}
 for chapter in range(1,8):
  difficulty=4 if chapter==7 else 3;mask=1<<difficulty;programs={};locations={};loaded={}
  def load(name):
   name=Path(name).stem
   if name in loaded:return
   data,_=export(source/(name+'.ecl'),11);loaded[name]=data;files[data['file']]=data['sha256']
   for key,body in data['programs'].items():
    assert key not in programs,(name,key);programs[key]=body;locations[key]=data
   for included in data['includes']:load(included)
  load(f'stage{chapter:02}')
  def selected(name):return [row for row in programs[name]if row['mask']&mask]
  def edges(name):
   result=[]
   for row in selected(name):
    arg=0 if row['op']==11 else 3 if row['op']==334 else 1 if row['op']==341 else None
    if arg is not None:
     dest=row['args'][arg].get('value')
     if dest and dest in programs:result.append(dest)
   return result
  visited=set();phase_order=0
  transition_targets=set()
  for body in programs.values():
   for row in body:
    if row['mask']&mask and row['op']==334:
     name=row['args'][3].get('value')
     if name in programs:transition_targets.add(name)
  def inherited(name):
   if name not in transition_targets:return False
   todo=[name];seen=set();rows=[]
   while todo:
    program=todo.pop()
    if program in seen:continue
    seen.add(program);body=selected(program);rows+=body
    todo += [r['args'][0].get('value')for r in body if r['op']==11 and r['args'][0].get('value')in programs]
   return (not any(r['op']==334 and r['args'][1].get('value',-1)>=0 for r in rows)
       and not any(r['op']==332 and r['args'][0].get('value')==-1 for r in rows)
       and any(r['op']==401 for r in rows))
  for entry in ('Boss','MBoss','MBoss2'):
   if entry not in programs or entry in visited:continue
   before=phase_order
   def visit(name):
    nonlocal phase_order
    if name in visited:return
    visited.add(name);rows=selected(name)
    slots=[r for r in rows if r['op']==334 and r['args'][1].get('value',-1)>=0]
    if slots or inherited(name):
     spells=[r for r in rows if r['op']in SPELLS];phase_order+=1
     spell=spells[0]if spells else None;route=re.search(r'_(0[01])([ABC])$',name)
     character=int(route[1])*3+ord(route[2])-65 if route else None
     data=locations[name];source_meta={'file':data['file'],'sha256':data['sha256'],'program':name,'slot_addresses':[r['at']for r in slots]}
     if not slots:source_meta['inherited_slot']=True
     title=spell['args'][3]['value']if spell else name
     if spell:
      source_meta['spell_addresses']=[r['at']for r in spells]
      phase_id=spell['args'][0]['value']+(difficulty if spell['op']==357 else difficulty-1 if spell['op']==358 else difficulty-2 if spell['op']==359 else 0)
     else:phase_id=None
     all_rows.append({'id':90000+chapter*1000+phase_order,'chapter':chapter,'difficulty':difficulty,'entry':entry,'program':name,
       'kind':'spell'if spell else 'nonspell','role':'boss'if entry=='Boss'else 'mid','title':title,'character':character,
       'spell_id':phase_id,'survival':any(r['op']==362 for r in rows),'source':source_meta})
    for child in edges(name):visit(child)
   visit(entry)
   if entry=='MBoss'and phase_order==before:
    # 四面第一段中Boss由脚本撤退，无血量转段槽；原生命令和调用仍完整保存。
    assert chapter==4,'出现尚未核对的无转段槽中Boss'
    data=locations[entry];phase_order+=1
    all_rows.append({'id':90000+chapter*1000+phase_order,'chapter':chapter,'difficulty':difficulty,'entry':entry,'program':entry,
      'kind':'nonspell','role':'mid','title':'MBoss','survival':True,'script_phase':True,
      'source':{'file':data['file'],'sha256':data['sha256'],'program':entry,'retreat_program':'MBossEscape'}})
  data=loaded[f'stage{chapter:02}']
  assert 'main'in programs and any(r['op']==338 and r['args'][0].get('value')==0 for r in selected('main'))
  all_rows.append({'id':90000+chapter*1000,'chapter':chapter,'difficulty':difficulty,'entry':'main','program':'main','kind':'road','role':'road',
    'title':f'{"EX"if chapter==7 else chapter}面道中','stop_transition':0,
    'source':{'file':data['file'],'sha256':data['sha256'],'program':'main','stop':'原始338(0)开始Boss对话前'}})
  print(chapter,'面Boss/中Boss',phase_order,'阶段')
 all_rows.sort(key=lambda r:r['id']);result={'game':11,'difficulty_scope':['Lunatic','Extra'],'cases':all_rows,'files':files}
 target=ROOT/'mod/GAME/original/11/catalog.lua';target.write_text('-- 从原始ECL同步调用和转段图导出；原作索引、来源地址与分支机体均保留。\nreturn '+lua(result)+'\n')
 (ROOT/'tools/official-six/th11-catalog-manifest.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
 print('总计',len(all_rows),'阶段，来源文件',len(files))
if __name__=='__main__':main()
