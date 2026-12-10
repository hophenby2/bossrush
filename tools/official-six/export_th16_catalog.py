#!/usr/bin/env python3
"""从原TH16 ECL同步调用与514/521转段图导出独立练习阶段。"""
import argparse,json
from pathlib import Path
from export_ecl import export,ROOT
from lua_data import lua
SPELLS={522,528,537,538,539}
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',required=True,type=Path);a=p.parse_args();cases=[];files={}
    for chapter in range(1,8):
        difficulty=4 if chapter==7 else 3;mask=1<<difficulty;loaded={};programs={};locations={}
        def load(name):
            name=Path(name).stem
            if name in loaded:return
            d,_=export(a.inputs/'th16'/(name+'.ecl'),16);loaded[name]=d;files[d['file']]=d['sha256']
            for key,body in d['programs'].items():assert key not in programs;programs[key]=body;locations[key]=d
            for included in d['includes']:load(included)
        load(f'st{chapter:02}')
        def selected(name):
            body=programs[name];pending=[0];reachable=set()
            while pending:
                index=pending.pop()
                if index in reachable or not 0<=index<len(body):continue
                reachable.add(index);r=body[index]
                if not r['mask']&mask:pending.append(index+1);continue
                if r['op']in(1,10):continue
                if r['op']in(12,13,14):pending.append(r['args'][0]['target']-1)
                if r['op']!=12:pending.append(index+1)
            return[body[i]for i in sorted(reachable)if body[i]['mask']&mask]
        season_targets={}
        if chapter==6:
            body=programs['Boss6']
            for i,r in enumerate(body):
                if r['op']==11 and i>=4:
                    previous=body[i-4:i]
                    if [x['op']for x in previous]==[42,42,59,13]and previous[0]['args'][0].get('var')==-9903:
                        season=previous[1]['args'][0]['value'];assert season in range(4);season_targets[r['args'][0]['value']]=season
            assert season_targets=={'BossCard6':0,'BossCard7':1,'BossCard8':2,'BossCard9':3},season_targets
        spell_rows={name:[r for r in selected(name)if r['op']in SPELLS]for name in programs}
        def nested_slots(name,visited=None):
            visited=set()if visited is None else visited
            if name in visited:return[]
            visited.add(name);out=[]
            for r in selected(name):
                if r['op']==514 and r['args'][1].get('value',-1)>=0:out.append((name,r))
                if r['op']==11:
                    target=r['args'][0].get('value')
                    if target in programs and not spell_rows[target]:out.extend(nested_slots(target,visited))
            return out
        seen=set();order=0;by_spell={}
        for entry in('Boss','BossB','MBoss','MBossB'):
            if entry not in programs or entry in seen:continue
            def visit(name,owner=None):
                nonlocal order
                if name in seen:return
                seen.add(name);rows=selected(name);slots=[r for r in rows if r['op']==514 and r['args'][1].get('value',-1)>=0]
                spells=spell_rows[name];assert len(spells)<=1,(chapter,name,len(spells));spell=spells[0]if spells else None
                nested=nested_slots(name)if spell else[(name,r)for r in slots]
                if nested and(owner is None or spell):
                    d=locations[name]
                    source=dict(file=d['file'],sha256=d['sha256'],program=name,slot_addresses=[r['at']for _,r in nested],slot_programs=sorted(set(n for n,_ in nested)));spell_id=None
                    if spell:
                        source['spell_addresses']=[spell['at']];spell_id=spell['args'][0]['value']+({537:difficulty,538:difficulty-1,539:difficulty-2}.get(spell['op'],0))
                    if spell_id is not None and spell_id in by_spell:
                        owner=by_spell[spell_id];owner.setdefault('companions',[]).append(dict(program=name,title=spell['args'][3]['value'],source=source))
                    else:
                        order+=1;owner=dict(id=110000+chapter*1000+order,chapter=chapter,difficulty=difficulty,entry='main',actor_entry=entry,program=name,
                            kind='spell'if spell else'nonspell',role='boss'if entry in('Boss','BossB')else'mid',title=spell['args'][3]['value']if spell else name,
                            spell_id=spell_id,season=4 if chapter==7 else season_targets.get(name),survival=any(r['op']==542 for r in rows),source=source,
                            secondary_actor=entry in('BossB','MBossB'))
                        cases.append(owner)
                        if spell_id is not None:by_spell[spell_id]=owner
                for r in rows:
                    index=0 if r['op']==11 else 3 if r['op']==514 else 1 if r['op']==521 else None
                    if index is not None:
                        dest=r['args'][index].get('value')
                        if dest in programs:visit(dest,owner if r['op']==11 else None)
            visit(entry)
        d=loaded[f'st{chapter:02}'];boundaries=[r for rows in programs.values()for r in rows if r['mask']&mask and r['op']==518 and r['args'][0].get('value')==0];assert boundaries
        cases.append(dict(id=110000+chapter*1000,chapter=chapter,difficulty=difficulty,entry='main',program='main',kind='road',role='road',title=f'{"EX"if chapter==7 else chapter}面道中',season=4 if chapter==7 else None,stop_transition=0,
            source=dict(file=d['file'],sha256=d['sha256'],program='main',stop_addresses=[r['at']for r in boundaries],stop='原始518(0)开始Boss对话前')))
        print(chapter,'面：',order,'个Boss/中Boss阶段')
    # 五面及EX的副Boss在同一攻击内执行协同子程序；完整主入口时序另有运行记录核对。
    pairs={5:{'Boss1B':'Boss1','Boss2Bp':'Boss2p','Boss3Bp':'Boss3p','BossCard4B':'BossCard4'},
        7:{'MBossBCard1':'MBossCard1','MBossBCard2':'MBossCard2','MBossBCard3':'MBossCard3'}}
    merged=[]
    for chapter,relations in pairs.items():
        rows={c['program']:c for c in cases if c['chapter']==chapter}
        for secondary,primary in relations.items():
            child,parent=rows[secondary],rows[primary];assert child['kind']=='nonspell'and child['secondary_actor']
            parent.setdefault('companions',[]).append(dict(program=secondary,title=secondary,source=child['source'],secondary_actor=True))
            merged.append(child['id'])
    cases=[c for c in cases if c['id']not in merged];cases.sort(key=lambda c:c['id'])
    assert len([c for c in cases if c['kind']=='spell'])==40
    result=dict(game=16,difficulty_scope=['Lunatic','Extra'],cases=cases,files=files,
        scope='原始同步调用/514/521转段图、跨子程序符卡初始化及双Boss协同目录；40张L/EX符卡包含五面两条先转段分支和六面四季最终符卡；正式练习入口可达性仍需逐项运行。')
    (ROOT/'mod/GAME/original/16/catalog.lua').write_text('-- TH16原始514/521转段及同步调用图；export_th16_catalog.py生成。\nreturn '+lua(result)+'\n')
    (ROOT/'tools/official-six/th16-catalog-manifest.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print('总计',len(cases),'阶段，',len(files),'份原始ECL')
if __name__=='__main__':main()
