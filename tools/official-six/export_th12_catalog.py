#!/usr/bin/env python3
"""从TH12原始ECL同步调用和414/421转段图整理Lunatic及Extra的独立阶段。"""
import argparse,json
from pathlib import Path
from export_ecl import export,ROOT
from lua_data import lua
SPELLS={422,428,437,438,439}
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);a=p.parse_args();source=a.inputs/'th12';cases=[];files={}
    for chapter in range(1,8):
        difficulty=4 if chapter==7 else 3;mask=1<<difficulty;loaded={};programs={};locations={}
        def load(name):
            name=Path(name).stem
            if name in loaded:return
            data,_=export(source/(name+'.ecl'),12);loaded[name]=data;files[data['file']]=data['sha256']
            for key,body in data['programs'].items():
                assert key not in programs,(name,key);programs[key]=body;locations[key]=data
            for included in data['includes']:load(included)
        load(f'stage{chapter:02}')
        def selected(name):
            # 原作保留被无条件跳转跨过的调试入口；不能把死代码中的符卡当正式阶段。
            body=programs[name];pending=[0];reachable=set()
            while pending:
                index=pending.pop()
                if index in reachable or not 0<=index<len(body):continue
                reachable.add(index);row=body[index]
                if not row['mask']&mask:pending.append(index+1);continue
                if row['op']in(1,10):continue
                if row['op']in(12,13,14):pending.append(row['args'][0]['target']-1)
                if row['op']!=12:pending.append(index+1)
            return[body[i]for i in sorted(reachable)if body[i]['mask']&mask]
        seen=set();order=0
        for entry in ('Boss','MBoss','MBossB','MBoss2'):
            if entry not in programs or entry in seen:continue
            if not any(r['op']==412 and r['args'][0].get('value',-1)>=0 for r in selected(entry)):continue
            before=order
            def visit(name):
                nonlocal order
                if name in seen:return
                seen.add(name);rows=selected(name);slots=[r for r in rows if r['op']==414 and r['args'][1].get('value',-1)>=0]
                if slots:
                    spells=[r for r in rows if r['op']in SPELLS];spell=spells[0]if spells else None;order+=1;data=locations[name]
                    meta={'file':data['file'],'sha256':data['sha256'],'program':name,'slot_addresses':[r['at']for r in slots]}
                    phase_id=None
                    if spell:
                        meta['spell_addresses']=[r['at']for r in spells]
                        phase_id=spell['args'][0]['value']+(difficulty if spell['op']==437 else difficulty-1 if spell['op']==438 else difficulty-2 if spell['op']==439 else 0)
                    cases.append({'id':100000+chapter*1000+order,'chapter':chapter,'difficulty':difficulty,'entry':entry,'program':name,
                        'kind':'spell'if spell else'nonspell','role':'boss'if entry=='Boss'else'mid','title':spell['args'][3]['value']if spell else name,
                        'spell_id':phase_id,'survival':any(r['op']==442 for r in rows),'source':meta})
                for r in rows:
                    arg=0 if r['op']==11 else 3 if r['op']==414 else 1 if r['op']==421 else None
                    if arg is not None:
                        target=r['args'][arg].get('value')
                        if target in programs:visit(target)
            visit(entry)
            if entry=='MBoss'and order==before:
                # 四/六面飞碟中Boss没有414转段槽，由MBoss1的原始1号删除指令结束。
                assert chapter in(4,6)and'MBoss1'in programs
                exits=[r for r in selected('MBoss1')if r['op']==1];assert exits
                order+=1;data=locations[entry]
                cases.append({'id':100000+chapter*1000+order,'chapter':chapter,'difficulty':difficulty,'entry':entry,'program':'MBoss1',
                    'kind':'nonspell','role':'mid','title':'MBoss1','survival':True,'script_phase':True,
                    'source':{'file':data['file'],'sha256':data['sha256'],'program':'MBoss1','exit_addresses':[r['at']for r in exits]}})
        # 正式道中按原始main运行；在开Boss对话的418(0)停止，不用固定模拟帧数代替。
        assert 'main'in programs and any(r['op']==418 and r['args'][0].get('value')==0 for rows in programs.values()for r in rows if r['mask']&mask)
        data=loaded[f'stage{chapter:02}'];cases.append({'id':100000+chapter*1000,'chapter':chapter,'difficulty':difficulty,'entry':'main','program':'main',
            'kind':'road','role':'road','title':f'{"EX"if chapter==7 else chapter}面道中','stop_transition':0,
            'source':{'file':data['file'],'sha256':data['sha256'],'program':'main','stop':'原始418(0)开始Boss对话前'}})
        print(chapter,'面：',order,'个Boss/中Boss阶段')
    cases.sort(key=lambda c:c['id']);result={'game':12,'difficulty_scope':['Lunatic','Extra'],'cases':cases,'files':files}
    (ROOT/'mod/GAME/original/12/catalog.lua').write_text('-- 原始TH12同步调用与414/421转段图；不依赖运行时条目枚举。\nreturn '+lua(result)+'\n')
    (ROOT/'tools/official-six/th12-catalog-manifest.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print('总计',len(cases),'个道中/非符/符卡，',len(files),'份来源')
if __name__=='__main__':main()
