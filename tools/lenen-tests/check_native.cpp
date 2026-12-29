// Small cross-target loader. Exercise the same entry points as the Lua frontend.
#include <cstdio>
#include <cstdlib>
#include <cmath>
#if defined(_WIN32)
#include <windows.h>
#define SYM(n) GetProcAddress(lib,n)
#else
#include <dlfcn.h>
#define SYM(n) dlsym(lib,n)
#endif
struct Frame{
    float x,y,x2,y2;
    int second,count,beams,tick,invalid;
};
int main(){
#ifdef _WIN32
    auto lib=LoadLibraryA("bossrush_lenen.dll");
#else
    auto lib=dlopen("./libbossrush_lenen.so",RTLD_NOW);
    if(!lib) std::puts(dlerror());
#endif
    if(!lib) return 2;
    auto start=reinterpret_cast<void*(*)(int,int,int,int,int,int,int,unsigned,unsigned)>(SYM("BRLE_Open"));
    auto step=reinterpret_cast<const Frame*(*)(void*,float,float,int)>(SYM("BRLE_Step"));
    auto stop=reinterpret_cast<void(*)(void*)>(SYM("BRLE_Close"));
    auto error=reinterpret_cast<const char*(*)()>(SYM("BRLE_Error"));
    if(!start || !step || !stop || !error) return 3;
    for(int game=1;game<=2;++game){
        int hp=game==1?63750:42500;
        void* session=start(game,1,1,1,0,hp,3600,42,game==1?0x434190:0x42e3e0);
        if(!session){std::puts(error());return 4;}
        int peak=0,samples=0;
        for(int i=0;i<3600;++i){
            auto frame=step(session,32+std::abs(i%640-320),400-std::abs(i%160-80),hp);
            if(!frame||frame->tick!=i+1||!std::isfinite(frame->x)||!std::isfinite(frame->y)){
                std::puts(error());return 5;
            }
            samples+=frame->count;
            if(frame->count>peak)peak=frame->count;
        }
        stop(session);
        std::printf("Le0%d ticks=3600 peak=%d samples=%d\n",game,peak,samples);
        if(samples!=(game==1?996935:502719) || peak!=(game==1?349:207))return 6;
    }
    return 0;
}
