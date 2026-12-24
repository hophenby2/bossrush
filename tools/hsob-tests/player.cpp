// 无图形宿主的自机回归。覆盖装备、重复按键、被弹补救和复活。
#include "bridge.h"
#include <cassert>
#include <fstream>
#include <iterator>
#include <iostream>
#include <stdexcept>
#include <string>

static void check(const char* message) {
    if (message) throw std::runtime_error(message);
}
static void start(int craft) {
    check(BRBSM_Start("stg/stage1/road01.dnh",3,craft,1,0,3,3,0));
}
int main() {
    std::ifstream stream("Resources/HSOB/script.bin",std::ios::binary);
    std::string data((std::istreambuf_iterator<char>(stream)),{});
    check(BRBSM_Open(data.data(),int(data.size())));
    const auto& s=*BRBSM_Read();
    for(int craft=0;craft<40;++craft){
        start(craft);
        for(int tick=0;tick<390;++tick){
            const int keys=tick<40?8:tick==60||tick==62?64:tick==240?128:tick==300?256:16;
            check(BRBSM_Step(keys,1,0,0,0));
            if(tick==39)assert(s.x>192 && s.x<=378);
            if(tick==63)assert(s.bombs==2);
            if(tick%30==0){int count=0;BRBSM_Render(&count);assert(count>0);}
        }
        BRBSM_Stop();
        std::cout<<"craft "<<craft<<" passed"<<std::endl;
    }
    for(int a=0;a<6;++a)for(int b=a+1;b<7;++b)for(int pilot=0;pilot<4;++pilot){
        const int craft=(a==0&&b==1?28:40+4*(7*a+b))+pilot;
        check(BRBSM_Start("stg/stage7/road07.dnh",4,craft,1,0,3,3,0));
        for(int t=0;t<240;++t)check(BRBSM_Step(t==100?128:t==180?256:16,1,0,0,0));
        assert(s.tick==240&&!s.done);
        BRBSM_Stop();
    }
    std::cout<<"84 rainbow combinations passed"<<std::endl;
    for(int save=0;save<=1;++save){
        start(0);
        while(!s.done&&!s.hit)check(BRBSM_Step(0,0,0,0,0));
        assert(s.hit&&!s.down&&s.lives==3);
        int first=s.tick;
        if(save){
            check(BRBSM_Step(64,0,0,0,0));
            for(int n=0;n<30;++n)check(BRBSM_Step(0,0,0,0,0));
            assert(s.bombs==2&&s.lives==3&&!s.down);
        }else{
            while(!s.down&&s.tick<first+60)check(BRBSM_Step(0,0,0,0,0));
            assert(s.down>0&&s.lives==2&&s.deaths==1);
            while(s.down)check(BRBSM_Step(0,0,0,0,0));
            assert(s.lives==2);
        }
        std::cout<<(save?"deathbomb":"rebirth")<<" passed at tick "<<s.tick<<std::endl;
        BRBSM_Stop();
    }
}
