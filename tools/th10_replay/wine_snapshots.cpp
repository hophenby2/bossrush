// 给同一原版回放进程附加只读截图观察器；保持既有 Present 和游戏更新。
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d9.h>
#include <cstdio>
#include <cstring>
#include <cstdint>
typedef HRESULT(WINAPI*Present)(IDirect3DDevice9*,const RECT*,const RECT*,HWND,const RGNDATA*);
typedef HRESULT(WINAPI*Save)(LPCSTR,int,IDirect3DSurface9*,const PALETTEENTRY*,const RECT*);
static Present previous=nullptr;static Save save=nullptr;static FILE*index=nullptr;
template<class T>T value(uintptr_t p){return *(T*)p;}
static HRESULT WINAPI draw(IDirect3DDevice9*d,const RECT*a,const RECT*b,HWND w,const RGNDATA*r){
 uintptr_t replay=value<uintptr_t>(0x477838),spell=value<uintptr_t>(0x4776f4);
 static int oldStage=-1,oldSpell=-1,start=0,next=0;
 if(replay&&spell&&value<int>(replay+0x10)==1&&!strcmp((char*)(replay+0x1d4),"th10_01.rpy")){
  int stage=value<int>(replay+0x1d0),frame=value<int>(replay+0x1c8),sid=value<int>(spell+0x3788);unsigned flags=value<unsigned>(spell+0x378c);
  if(stage!=oldStage||sid!=oldSpell){oldStage=stage;oldSpell=sid;start=frame;next=0;}
  if((flags&1)&&frame-start>=next){
   char file[128];sprintf(file,"native-stage%d-spell%d-t%d.png",stage,sid,frame);IDirect3DSurface9*surface=nullptr;
   if(save&&SUCCEEDED(d->GetRenderTarget(0,&surface))){HRESULT hr=save(file,3,surface,nullptr,nullptr);surface->Release();fprintf(index,"%d\t%d\t%d\t%u\t%d\t%ld\t%s\t%s\n",stage,frame,sid,flags,frame-start,hr,file,(char*)(spell+0x3748));fflush(index);}
   next+=stage==6?240:1200;
  }
 }
 return previous(d,a,b,w,r);
}
extern "C" BOOL WINAPI DllMain(HINSTANCE instance,DWORD reason,LPVOID){if(reason!=DLL_PROCESS_ATTACH)return TRUE;DisableThreadLibraryCalls(instance);
 index=fopen("native-snapshots.tsv","wb");fprintf(index,"stage\tcounter\tspell\tflags\tage\thr\tfile\tname_cp932\n");fflush(index);
 save=(Save)GetProcAddress(GetModuleHandleA("d3dx9_31.dll"),"D3DXSaveSurfaceToFileA");auto*d=(IDirect3DDevice9*)value<uintptr_t>(0x491c30);if(!d)return FALSE;
 auto**old=*(void***)d;auto**v=(void**)VirtualAlloc(nullptr,119*sizeof(void*),MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);memcpy(v,old,119*sizeof(void*));previous=(Present)v[17];v[17]=(void*)draw;*(void***)d=v;return TRUE;}
