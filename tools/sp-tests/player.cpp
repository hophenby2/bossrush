// Exercise spell requests, item pickups, damage and rebirth with protection disabled.
#include "bridge.h"
#include <fstream>
#include <iostream>
#include <iterator>
#include <stdexcept>
#include <string>

static void check(const char* error) {
    if (error) throw std::runtime_error(error);
}

int main(int argc,char** argv) {
    if (argc!=2) return 2;
    std::ifstream input(argv[1],std::ios::binary);
    std::string blob((std::istreambuf_iterator<char>(input)),{});
    try {
        check(BRSP_Open(blob.data(),int(blob.size())));
        for(int craft=0;craft<4;craft++) {
            check(BRSP_Start("stg/stg1/boss/main_non01.dnh",3,craft,1,1,8,3,0));
            const auto& s=*BRSP_Read();
            bool bomb=false,down=false,respawn=false;
            while(!s.done&&s.tick<5000) {
                const int keys=(s.tick==1||s.tick==4?64:0)|(s.tick==330?128:0);
                check(BRSP_Step(keys,0,0,0,0));
                if(s.tick==6) bomb=s.bombs==2;
                if(s.down>0)down=true;
                else if(down&&s.bombs==3&&s.x==192&&s.y==348)respawn=true;
            }
            std::cout<<"craft="<<craft<<" bomb="<<bomb<<" deaths="<<s.deaths<<" respawn="<<respawn
                     <<" graze="<<s.graze<<" score="<<s.score<<" ticks="<<s.tick<<std::endl;
            if(!s.done||!bomb||!respawn||!s.deaths)return 1;
            BRSP_Stop();
        }
    } catch(const std::exception& e) {
        std::cerr<<BRSP_Read()->tick<<" "<<e.what()<<std::endl;
        return 2;
    }
}
