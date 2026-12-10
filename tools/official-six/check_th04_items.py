#!/usr/bin/env python3
"""TH04道具完整计分、32槽池、死亡掉落及拾取扩散的固定C++上游对照。"""
import argparse,hashlib,json,random,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
MAIN=r'''
#include "item_pool.hpp"
#include <fstream>
#include <iostream>
namespace i=th04::portable::item;namespace m=th04::portable::motion;namespace r=th04::portable::randring;
using Out=std::vector<long long>;
void state(Out& o,const i::ScoreState& s){o.insert(o.end(),{s.power,s.power_overflow,s.dream_items_collected,s.dream_score,s.item_playperf_raise,s.item_playperf_lower,s.score_delta,s.max_valued_point_items,s.total_point_items_collected,s.stage_point_items_collected,s.items_collected,s.remaining_bombs,s.remaining_lives});}
void effect(Out& o,const i::CollectionEffects& e){o.insert(o.end(),{e.base_points,e.awarded_points,e.yellow_point_number,e.shot_level_changed,e.bullets_cleared,e.hud_bombs_changed,e.hud_lives_changed,e.hud_point_items_changed,e.hud_dream_changed,e.extend_sound,e.playperf_raised});}
int main(int argc,char** argv){std::ifstream in(argv[1]);char op;i::Pool pool;i::ScoreState score;i::EnemyDropSequence sequence;r::SharedRandomRing random;
 auto number=[&](){long long n;in>>n;return n;};
 while(in>>op){Out o;
 if(op=='N'){sequence=i::EnemyDropSequence(std::uint8_t(number()));auto cursor=number();pool=i::Pool{};score={};unsigned n=0;random.fill([&]{return std::uint8_t(n++*73+19);});for(int j=0;j<cursor;++j)random.next16();}
 else if(op=='S'){score.power=number();score.power_overflow=number();score.dream_items_collected=number();score.dream_score=number();score.item_playperf_raise=number();score.item_playperf_lower=number();score.score_delta=number();score.max_valued_point_items=number();score.total_point_items_collected=number();score.stage_point_items_collected=number();score.items_collected=number();score.remaining_bombs=number();score.remaining_lives=number();}
 else if(op=='C'){auto type=i::Type(number());auto y=m::wrap(number());auto doubled=number();effect(o,i::collect(score,type,y,doubled));}
 else if(op=='D')o.push_back(i::miss(score,i::Type(number())).playperf_lowered);
 else if(op=='O'){auto x=m::wrap(number()),y=m::wrap(number()),ix=m::wrap(number()),iy=m::wrap(number());o.push_back(i::overlaps_player_pickup_box(x,y,ix,iy));}
 else if(op=='A'||op=='E'||op=='M'){auto x=m::wrap(number()),y=m::wrap(number());
 if(op=='A')o.push_back(pool.add({x,y},i::Type(number())));else if(op=='E')o.push_back(pool.add_enemy_drop({x,y},sequence));
 else {auto result=pool.add_miss(random,{x,y},std::uint8_t(number()));o.insert(o.end(),{result.count,result.big_power_slot,result.discarded_distinct_slot,result.ring_samples_consumed});for(unsigned n=0;n<result.count;++n){auto& e=result.spawns[n];o.insert(o.end(),{e.pool_index,e.drop_slot,int(e.type),e.velocity.x,e.velocity.y});}}}
 else if(op=='R')pool.reset_stage();else if(op=='G'){auto kind=sequence.next();o.push_back(kind?int(*kind):-1);}
 else if(op=='U'){auto x=m::wrap(number()),y=m::wrap(number());auto pull=number();auto miss=number();Out cb;
 auto result=pool.update(score,{x,y},pull,std::uint8_t(miss),[&](auto& e,auto& s){cb.push_back(1);effect(cb,e);state(cb,s);},[&](auto sound){cb.insert(cb.end(),{2,sound});});
 for(auto& e:result.events){o.insert(o.end(),{e.collected,e.missed,e.position.x,e.position.y});effect(o,e.collection);o.push_back(e.miss.playperf_lowered);}o.push_back(cb.size());o.insert(o.end(),cb.begin(),cb.end());}
 else if(op=='P'){auto points=pool.splashes().dots();o.push_back(points.size());for(auto p:points)o.insert(o.end(),{p.x,p.y});}
 o.insert(o.end(),{pool.spawned(),sequence.cycle(),random.cursor()});state(o,score);
 for(auto& e:pool.entities())o.insert(o.end(),{int(e.flag),e.position.current.x,e.position.current.y,e.position.previous.x,e.position.previous.y,e.position.velocity.x,e.position.velocity.y,int(e.type),e.pulled_to_player,e.unused,e.unknown,e.pattern});
 o.push_back(pool.splashes().snapshot().cursor);for(auto& e:pool.splashes().snapshot().entities)o.insert(o.end(),{e.flag,e.time,e.center.x,e.center.y,e.radius,e.previous_radius});
 for(unsigned j=0;j<o.size();++j){if(j)std::cout<<' ';std::cout<<o[j];}std::cout<<'\n';}}
'''
def fixtures():
    rng=random.Random(20261210);rows=[['N',0,0]]
    def score():
        return ['S',rng.choice((0,1,117,118,127,128)),rng.choice((0,1,36,37,41,42)),rng.randrange(8),rng.choice((0,100,1280,65535)),rng.choice((0,31,32,63,255)),rng.choice((0,63,64,255)),rng.choice((0,4294967295)),*[rng.choice((0,65535))for _ in range(2)],rng.choice((0,255)),rng.choice((0,65535)),rng.choice((0,99,255)),rng.choice((0,1,99,255))]
    for kind in range(7):
        for n in range(100):rows +=[score(),['C',kind,rng.choice((-32768,-1,0,831,832,833,5888,32767)),rng.randrange(2)],['D',kind]]
    for block in range(100):
        rows +=[['N',rng.randrange(256),rng.randrange(256)],score()]
        for j in range(rng.choice((0,15,32,40))):rows.append(['A',rng.randrange(-256,6400),rng.randrange(-256,6144),rng.randrange(7)])
        for j in range(60):
            op=rng.choice('UUUUAAEMPGO')
            if op=='U':rows.append([op,rng.randrange(1,6144),rng.randrange(1,5888),rng.randrange(2),rng.choice((0,0,0,1,72))])
            elif op=='A':rows.append([op,rng.choice((-32768,-128,-127,0,3072,6144,6271,6272,32767)),rng.choice((-32768,-129,-128,0,5120,6015,6016,32767)),rng.randrange(7)])
            elif op=='E':rows.append([op,3072,1280])
            elif op=='M':rows.append([op,rng.choice((0,2047,2048,4096,4097,6144)),5120,rng.choice((0,1,2,99))])
            elif op=='O':rows.append([op,*[rng.choice((-32768,-384,-1,0,1,224,384,768,32767))for _ in range(4)]])
            else:rows.append([op])
        rows +=[['R'],['M',3072,5120,1]]
        rows +=[['U',3072,5120,0,0]for _ in range(90)]
    return rows
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    rows=fixtures();files=[src/f for f in('item_system.cpp','item_pool.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-items-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(MAIN);exe=tmp/'oracle'
        subprocess.run(['c++','-std=c++17','-O2','-I',str(src),str(cpp),*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows))
        expected=tmp/'expected.txt';actual=tmp/'actual.txt'
        with expected.open('w')as f:subprocess.run([str(exe),str(vectors)],stdout=f,check=True)
        with actual.open('w')as f:subprocess.run(['luajit','tools/official-six/check_th04_items.lua',str(vectors)],cwd=ROOT,stdout=f,check=True)
        with expected.open()as a,actual.open()as b:
            for n,row in enumerate(rows):
                want,got=a.readline().strip(),b.readline().strip();assert want==got,dict(case=n,input=row,expected=want,actual=got)
            assert not a.readline()and not b.readline()
    files +=[ROOT/'mod/GAME/original/pc98/th04_items.lua',ROOT/'tools/official-six/check_th04_items.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),scope='CPU全道具计分/死亡掉落、32槽完整实体、拾取扩散与有序回调；含满池、坐标边界、100次重置和连续90帧拾取。非原生游戏。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-items.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04道具对照通过',len(rows),'组')
if __name__=='__main__':main()
