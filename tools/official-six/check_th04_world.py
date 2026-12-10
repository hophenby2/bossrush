#!/usr/bin/env python3
"""核对已连接MAIN帧顺序；上游静态核心和Lua推进同一原始资源及输入。"""
import argparse,hashlib,json,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
CPP=r'''
#include "main_state.hpp"
#include "demo_pool_wire.hpp"
#include <fstream>
#include <iostream>
#include <sstream>
extern "C" volatile std::uint8_t th04_suppress_player_hits;
using namespace th04::portable;
std::vector<std::uint8_t> read(const std::string& path){std::ifstream f(path,std::ios::binary);if(!f)throw std::runtime_error(path);return{std::istreambuf_iterator<char>(f),{}};}
std::uint32_t hash(const std::string& s){std::uint32_t h=2166136261;for(unsigned char c:s)h=(h^c)*16777619u;return h;}
int main(int argc,char** argv){unsigned character=std::stoul(argv[2]),shot=std::stoul(argv[3]),rank=std::stoul(argv[4]),steps=std::stoul(argv[5]),seed=std::stoul(argv[6]);std::string dir=argv[1];
 application::State app;menu::Options options;options.rank=rank==4?1:rank;options.turbo=true;app.apply_options(options);for(unsigned i=0;i<seed;++i)app.advance_op_menu_frame();if(rank==4)app.start_extra(application::Playchar(character),application::ShotType(shot));else app.start_normal(application::Playchar(character),application::ShotType(shot));
 gameplay::State w(app);unsigned stage=rank==4?6:0;auto path=[&](unsigned s,const char* ext){return dir+"/ST0"+std::to_string(s)+ext;};auto standard=read(path(stage,".STD"));stage::Background bg(read(path(stage,".MAP")),standard);stage::Program program(standard);w.load_stage(standard);th04_suppress_player_hits=0xa5;
 for(unsigned step=0;step<=steps;++step){const auto& p=w.player().position();const auto& l=w.life();const auto& s=w.score();const auto& board=w.scoreboard();const auto& b=w.boss_snapshot();const auto& a=w.midboss_state();
 std::cout<<step<<' '<<stage<<' '<<w.frames()<<' '<<app.process_random_state()<<' '<<app.process_random_draws()<<' '<<w.random_cursor()<<' '<<w.random_samples()<<' '<<+board.performance<<' '<<p.current.x<<' '<<p.current.y<<' '<<+l.invincibility<<' '<<+l.miss_time<<' '<<+l.respawn_time<<' '<<+l.hit<<' '<<+l.bombing<<' '<<+l.bomb_frame<<' '<<+s.power<<' '<<+s.remaining_lives<<' '<<+s.remaining_bombs<<' '<<s.score_delta<<' '<<board.frame_delta;
 for(auto d:board.digits)std::cout<<' '<<+d;
 std::cout<<' '<<bg.scroll_line()<<' '<<bg.display_line()<<' '<<+bg.fraction()<<' '<<+bg.speed()<<' '<<bg.last_delta()<<' '<<w.bullets().snapshot().graze<<' '<<+w.bullets().snapshot().clear_time<<' '<<+w.bullets().snapshot().zap_frame<<' '<<w.shots().snapshot().time<<' '<<+w.shots().snapshot().reimu_cycle<<' '<<+w.shots().snapshot().spark_cycle<<' '<<w.sparks().snapshot().ring_offset<<' '<<+w.drop_cycle()<<' '<<w.enemies().snapshot().gone<<' '<<w.enemies().snapshot().killed_count<<' '<<w.items().spawned();
 std::cout<<' '<<w.boss_active()<<' '<<b.position.current.x<<' '<<b.position.current.y<<' '<<b.position.velocity.x<<' '<<b.position.velocity.y<<' '<<b.hp<<' '<<+b.sprite<<' '<<+b.phase<<' '<<b.phase_frame<<' '<<b.end_hp<<' '<<+b.damage<<' '<<+b.mode<<' '<<+b.patterns_or_bonus<<' '<<+b.invincibility<<' '<<b.palette_tone<<' '<<a.active<<' '<<a.position.current.x<<' '<<a.position.current.y<<' '<<a.hp<<' '<<+a.phase<<' '<<a.phase_frame<<' '<<w.hud_hp_previous();
 std::uint32_t digest=0,text_hash=0;if(step%16==0){std::ostringstream out;demo_wire::pools(out,0,w,program);digest=hash(out.str());auto text=w.hud_text_plane().bytes();text_hash=hash(std::string(text.begin(),text.end()));}std::cout<<' '<<digest<<' '<<text_hash<<'\n';if(step==steps || w.bad_ending_requested() || w.good_ending_requested() || w.extra_ending_requested())break;
 if(w.next_stage_requested()){++stage;standard=read(path(stage,".STD"));bg=stage::Background(read(path(stage,".MAP")),standard);program=stage::Program(standard);w.prepare_next_stage_actors(standard);app.publish_main_resource_stage(stage);}
 if(w.post_boss_dialog_pending())w.finish_post_boss_dialog();if(w.extra_post_dialog_blocked())w.start_gengetsu_after_dialog();if(w.extra_final_dialog_blocked())w.finish_extra_final_dialog();
 if(w.stage1_dialog_ready(bg))w.start_orange_after_dialog();else if(w.stage2_dialog_ready(bg))w.start_kurumi_after_dialog({0,0,0});else if(w.stage3_dialog_ready(bg))w.start_elly_after_dialog({0,0,0});else if(w.stage4_dialog_ready(bg)){if(character==1)w.start_reimu_after_dialog({0,0,0});else w.start_marisa_after_dialog({0,0,0});}else if(w.stage5_dialog_ready(bg))w.start_yuuka5_after_dialog({0,0,0});else if(w.stage6_dialog_ready(bg)){w.begin_stage6_dialog(bg);w.start_yuuka6_after_dialog({0,0,0});}else if(w.extra_dialog_ready(bg)){w.begin_extra_dialog(bg);w.start_mugetsu_after_dialog({0,0,0});}
 const auto before=w.frames();const unsigned keys=32+((step/240)%2==0?4:8)+((step==1024 || step==2048)?16:0);w.update(pc98_input::Snapshot{std::uint16_t(keys),step%600>=300},false,bg.last_delta(),&bg);
 if(w.frames()!=before && !w.next_stage_requested()){for(auto e:w.life_events())if(e.kind==player::LifeKind::scroll)bg.set_display_line(e.value);if(!bg.streams_released())bg.update(w.life().scroll_active!=0);}
 if(w.game_over())throw std::runtime_error("probe window crossed gameover");
 } }
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--build',type=Path,required=True);p.add_argument('--steps',type=int,default=2000);p.add_argument('--character',type=int,default=0);p.add_argument('--shot',type=int,default=0);p.add_argument('--rank',type=int,default=1);a=p.parse_args()
    src=a.repo/'port64';head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    with tempfile.TemporaryDirectory(prefix='th04-world-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(CPP.replace("<<w.shots().snapshot().time", "<<+w.shots().snapshot().time"));exe=tmp/'oracle'
        subprocess.run(['c++','-O2','-std=c++17','-DGAME=4','-I',str(src),'-I',str(a.repo),str(cpp),str(a.build/'libth04-portable-core.a'),str(a.build/'libth04-ymfm.a'),'-o',str(exe)],check=True)
        subprocess.run(['luajit','tools/official-six/check_th04_world.lua','--export',str(tmp)],cwd=ROOT,check=True)
        args=list(map(str,[a.character,a.shot,a.rank,a.steps,17]));want=subprocess.Popen([str(exe),str(tmp)]+args,stdout=subprocess.PIPE,text=True);got=subprocess.Popen(['luajit','tools/official-six/check_th04_world.lua']+args,stdout=subprocess.PIPE,text=True,cwd=ROOT)
        trace=hashlib.sha256();count=0;coverage={};last=None
        try:
            for x in want.stdout:
                y=got.stdout.readline()
                if x.split()!=y.split():
                    report=dict(frame=count,columns=[(i,l,r)for i,(l,r)in enumerate(zip(x.split(),y.split()))if l!=r],expected=x,actual=y)
                    (Path(tempfile.gettempdir())/f'th04-world-mismatch-{a.character}{a.shot}-{a.rank}.json').write_text(json.dumps(report,indent=2)+'\n');raise ValueError(report)
                fields=x.split();key=f'stage{fields[1]}-boss{fields[45]}-phase{fields[52]}'
                coverage[key]=coverage.get(key,0)+1;last=fields
                trace.update(x.encode());count+=1
            assert not got.stdout.readline();assert want.wait()==got.wait()==0
        finally:
            for proc in(want,got):
                if proc.poll()is None:proc.terminate();proc.wait()
    files=[src/'main_state.cpp',src/'stage_session.cpp',a.build/'libth04-portable-core.a',a.build/'libth04-ymfm.a',ROOT/'tools/official-six/check_th04_world.lua',ROOT/'tools/official-six/check_th04_world_wire.lua',Path(__file__)]+sorted((ROOT/'mod/GAME/original/pc98').glob('th04_*.lua'))
    report=dict(upstream_commit=head,frames=count-1,character=a.character,shot=a.shot,rank=a.rank,seed=17,coverage=coverage,last=last,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='已连接MAIN全局状态逐帧、每16帧九池完整布局和8KB字符/属性双库散列，后者包括HUD/标题/提示/结算的真实调用顺序；显式关闭自机命中消费，战前/战后对话立即交还，不替代对话时序/完整原生显示验收。')
    (ROOT/f'tools/official-six/verification-th04-world-{a.character}{a.shot}-{a.rank}.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04已连接MAIN通过',count-1,'帧',args)
if __name__=='__main__':main()
