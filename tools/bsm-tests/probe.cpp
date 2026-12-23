#include "runtime.hpp"
#include <fstream>
#include <cstdio>
using namespace bsm;
int main(int argc,char** argv){
 if(argc<3)return 2;
 std::ifstream f(argv[1],std::ios::binary);
 Pack pack(string((std::istreambuf_iterator<char>(f)),{}));
 string filter=argv[2];
 int rank=argc>3?std::stoi(argv[3]):1,craft=argc>4?std::stoi(argv[4]):0;
 int limit=argc>5?std::stoi(argv[5]):30000,keys=argc>6?std::stoi(argv[6]):0;
 int fails=0;
 for(auto& [name,s]:pack.files){
  if(name.find("stg/stage")!=0||name.find(filter)==string::npos||s.find("@Initialize")==string::npos)continue;
  World w(pack,0);
  try{
   w.begin(name,rank,craft,keys>=0,argc>7);
   while(!w.done&&w.tick<limit){
    if(w.inspect){
     if(w.scene>2&&w.find(w.scene))w.find(w.scene)->removed=true;
     if(w.tick>600)break;
    }
    if(argc>7&&w.tick%2000==0)fprintf(stderr,"tick=%d objects=%zu enemies=%zu scripts=%zu shots=%d\n",w.tick,w.objects.size(),w.enemyIds.size(),w.scripts.size(),w.shots);
    auto phases=w.phaseCount;
    w.step(keys<0?0:keys);
    if(argc>7&&phases!=w.phaseCount)fprintf(stderr,"%d %s\n",w.tick,w.history.back().c_str());
   }
   if(w.inspect){
    for(auto& [id,group]:w.groups)for(auto& phase:group)printf("%s %s\n",name.c_str(),phase.c_str());
   }else{
    printf("%s %d %d %d %d %d %s\n",name.c_str(),rank,craft,w.tick,w.shots,w.timer,w.done?"done":"running");
   }
  }catch(const std::exception& e){
   ++fails;fprintf(stderr,"%s @%d %s\n",name.c_str(),w.tick,e.what());
  }
  if(pack.programs.size()>12)pack.programs.clear();
  fflush(stdout);
 }
 return fails?1:0;
}
