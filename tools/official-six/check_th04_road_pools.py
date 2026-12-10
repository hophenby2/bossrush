#!/usr/bin/env python3
"""TH04七道中STD、32敌机/440子弹池与固定上游C++的完整逐帧对照。"""
import argparse,hashlib,json,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
CPP=r'''
}
int main(int argc,char** argv){
 std::ifstream file(argv[1],std::ios::binary);
 stage::Program program(Bytes(std::istreambuf_iterator<char>(file),{}));
 enemy::System enemies;b::System bullets;th04::portable::shot::System shots;
 r::SharedRandomRing ring;unsigned draw=0;ring.fill([&]{return std::uint8_t(draw++*73u+19u);});
 const unsigned rank=std::stoul(argv[2]),frames=std::stoul(argv[3]);
 for(unsigned frame=0;frame<frames;++frame){
  enemy::Context ec;ec.player={3072,5120};ec.rank=rank;ec.performance=rank==3?22:16;
  ec.scroll_delta=frame%3==0?16:0;ec.frame_mod2=frame%2;ec.frame_mod4=frame%4;
  b::Context bc;bc.player=ec.player;bc.rank=ec.rank;bc.performance=ec.performance;bc.frame_mod2=ec.frame_mod2;bc.invincibility=1;bc.turbo=true;
  for(const auto& spawn:program.run(std::uint16_t(frame)))enemies.add(spawn,ec,ring);
  bullets.begin_frame();bullets.update(bc);
  enemies.update(program,ec,ring,shots,[&](const enemy::Event& event){if(event.type==enemy::EventType::fire)bullets.fire(event,bc,ring);});
  enemies.prepare_render();const auto& state=enemies.snapshot();
  std::cout<<frame<<' '<<enemy_hash(enemies)<<' '<<entity_hash(bullets)<<' '<<ring.cursor()<<' '<<state.gone<<' '<<state.killed_count<<' '
   <<state.score_delta+bullets.snapshot().score_delta<<' '<<(state.player_hit||bullets.snapshot().player_hit)<<' ';print_template(bullets.snapshot().scratch);std::cout<<'\n';
 }
}
'''
def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--repo',type=Path,required=True);parser.add_argument('--inputs',type=Path,required=True);parser.add_argument('--thtk',type=Path,required=True);parser.add_argument('--frames',type=int,default=32768);parser.add_argument('--effects',action='store_true');args=parser.parse_args()
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    upstream=args.repo/'port64';source=upstream/'bullet_contracts.cpp';prefix=source.read_text().split('void joint_stage')[0];results=[]
    with tempfile.TemporaryDirectory(prefix='th04-road-pools-')as raw:
        temp=Path(raw);cpp=temp/'oracle.cpp';cpp.write_text(source.read_text()if args.effects else prefix+CPP);exe=temp/'oracle'
        names=('enemy_bullets.cpp','bullet_geometry.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp','stage_program.cpp','enemy_system.cpp','player_shots.cpp')
        files=[upstream/name for name in names]
        if args.effects:files.append(upstream/'effects.cpp')
        subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(upstream),'-I',str(args.repo),str(cpp),*map(str,files),'-o',str(exe)],check=True)
        subprocess.run([str(args.thtk/'thdat'),'-g','-C',str(temp),'-x','4',str(args.inputs/'th04/東方幻想.郷'),'*.STD'],check=True,capture_output=True)
        for path in sorted(temp.glob('*.STD')):
            lua=ROOT/'mod/GAME/original/4/a1'/(path.name.lower().replace('.','_')+'.lua')
            for rank in (0,1,2,3,4):
                command=[str(exe),*(['--stage-effects']if args.effects else[]),str(path),str(rank),str(args.frames)]
                expected=subprocess.check_output(command,cwd=ROOT,text=True).splitlines()
                actual=subprocess.check_output(['luajit','tools/official-six/check_th04_road_pools.lua',str(lua),str(rank),str(args.frames),*(['effects']if args.effects else[])],cwd=ROOT,text=True).splitlines()
                assert len(expected)==len(actual)==args.frames
                for frame,(want,got)in enumerate(zip(expected,actual)):
                    assert want.split()==got.split(),dict(file=path.name,rank=rank,frame=frame,expected=want,actual=got)
                result=dict(file=path.name,rank=rank,frames=args.frames,source_sha256=hashlib.sha256(path.read_bytes()).hexdigest());results.append(result);print('TH04道中池通过',result,flush=True)
    files=[source,*files,*[ROOT/p for p in('mod/GAME/original/pc98/th04_vm.lua','mod/GAME/original/pc98/th04_bullets.lua','mod/GAME/original/pc98/th04_enemies.lua','mod/GAME/original/pc98/th04_effects.lua','mod/GAME/original/pc98/th04_shots.lua','tools/official-six/check_th04_road_pools.lua')],Path(__file__)]
    report=dict(upstream_commit=head,runs=results,frames=sum(row['frames']for row in results),enemy_slots=32,bullet_slots=440,scope='CPU逐帧原始道中脚本与敌机/子弹池、随机环、得分及绘制准备状态；空自机弹、聚集弹回调不创建聚集池，不是实际游戏完整道中或原生验收。',sha256={str(p):hashlib.sha256(p.read_bytes()).hexdigest()for p in files})
    if args.effects:report['scope']='CPU逐帧原始道中、敌机/子弹/火花/聚集、自机弹命中及共享随机环；沿上游私有向量固定放置一颗伤害2的自机弹并每96帧调用聚集生产器；不是正常游玩或原生验收。'
    output='verification-th04-road-effects.json'if args.effects else'verification-th04-road-pools.json'
    (ROOT/'tools/official-six'/output).write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
    print('TH04道中池对照完成',len(results),'组',report['frames'],'帧')
if __name__=='__main__':main()
