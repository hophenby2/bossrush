// Report the resource names used by the real draw and sound queues, without a window.
#include "bridge.h"
#include <iostream>
#include <fstream>
#include <iterator>
#include <map>
#include <string>
#include <cmath>
#include <stdexcept>

static void check(const char* error) { if(error)throw std::runtime_error(error); }

int main(int argc,char** argv) {
    if(argc<2)return 2;
    std::ifstream input(argv[1],std::ios::binary);
    std::string pack((std::istreambuf_iterator<char>(input)),{});
    try {
        check(BRSP_Open(pack.data(),int(pack.size())));
        for(int p=0;p<4;++p) {
            std::map<std::string,int> seen;
            const char* path=argc>2?argv[2]:"stg/stg1/boss/main_non01.dnh";
            check(BRSP_Start(path,3,p,1,1,8,3,0));
            const auto& s=*BRSP_Read();
            int voices=0,shots=0,player=0;
            while(!s.done&&s.tick<3000) {
                check(BRSP_Step(48,1,0,0,0));
                for(int i=0;i<s.sounds;++i){
                    const char* name=BRSP_Sound(i);
                    float gain=-1,pan=-2;
                    BRSP_SoundMix(i,&gain,&pan);
                    if(!name||!(gain>=0&&gain<=1&&pan>=-1&&pan<=1))return 3;
                    if(gain>0)++voices;
                    ++seen[name];
                }
                if(s.tick%10==0){
                    int n=0;
                    auto cmds=BRSP_Render(&n);
                    for(int i=0;i<n;++i){
                        std::string tex=cmds[i].texture;
                        if(tex.empty()||tex[0]=='@')throw std::runtime_error("fallback: "+tex);
                        ++seen[tex];
                        if(tex=="img/bullet/shots.png")++shots;
                        if(tex=="img/player/sprite_players.png")++player;
                    }
                }
            }
            for(auto& [name,count]:seen)std::cout<<p<<"\t"<<name<<"\t"<<count<<'\n';
            std::cerr<<"craft="<<p<<" voices="<<voices<<" shots="<<shots<<" player="<<player<<"\n";
            BRSP_Stop();
            if(!voices||!shots||!player)return 4;
        }
    }catch(const std::exception& e){std::cerr<<e.what()<<"\n";return 1;}
}
