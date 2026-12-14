// 原版 D3D8 回放观察器。只适用于 profiles.hpp 中校验过的日文版本。
// 只控制菜单和回放加速键；不改自机、ECL、随机数、碰撞或录像数据。
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d8.h>
#include <dinput.h>
#include <mmsystem.h>
#include <cstdio>
#include <cstring>
#include <cstdint>
#include <array>
#include <vector>
#include "profiles.hpp"
static FILE *events=nullptr,*trace=nullptr,*captures=nullptr;
static HWND hiddenWindow=nullptr;
static WNDPROC originalWindowProc=nullptr;
static LRESULT CALLBACK hiddenWindowProc(HWND win,UINT message,WPARAM wparam,LPARAM lparam){
 if(message==WM_ACTIVATEAPP)wparam=TRUE;
 return CallWindowProcA(originalWindowProc,win,message,wparam,lparam);
}
static DWORD started=0;
static unsigned polls=0;
static int lastStage=-1,lastCounter=-1,lastMenu=-1,spellStart=0,oldSpell=-1,nextCapture=0;
static bool skipDraw=false,drawMain=true,offscreen=false;static IDirect3DSurface8*backBuffer=nullptr;
static int probeLimit=0,observedFrames=0;
// 只缩短真实等待。逻辑帧和录像输入仍由原版更新，每帧照常观测。
// 与 1 倍采样逐帧对照后才能采用加速采集结果。
static int clockScale=1;static bool clockActive=false;
static LARGE_INTEGER qpcBase{};static DWORD tickBase=0,timeBase=0;
static void activateClock(){if(clockActive||clockScale==1)return;QueryPerformanceCounter(&qpcBase);tickBase=GetTickCount();timeBase=timeGetTime();clockActive=true;}
static BOOL WINAPI virtualQpc(LARGE_INTEGER*out){BOOL ok=QueryPerformanceCounter(out);if(ok&&clockActive)out->QuadPart=qpcBase.QuadPart+(out->QuadPart-qpcBase.QuadPart)*clockScale;return ok;}
static DWORD WINAPI virtualTick(){DWORD t=GetTickCount();return clockActive?tickBase+(t-tickBase)*clockScale:t;}
static DWORD WINAPI virtualTime(){DWORD t=timeGetTime();return clockActive?timeBase+(t-timeBase)*clockScale:t;}
static void WINAPI virtualSleep(DWORD t){Sleep(clockActive&&t!=INFINITE?(t+clockScale-1)/clockScale:t);}
template<class T>T& at(uintptr_t p){return *reinterpret_cast<T*>(p);}
static bool readable(uintptr_t p,size_t n){MEMORY_BASIC_INFORMATION m{};return p&&VirtualQuery((void*)p,&m,sizeof(m))&&m.State==MEM_COMMIT&&!(m.Protect&(PAGE_GUARD|PAGE_NOACCESS))&&p+n<=(uintptr_t)m.BaseAddress+m.RegionSize;}
static uintptr_t ptr(uintptr_t p){return readable(p,4)?at<uintptr_t>(p):0;}
static void event(const char*n,int a=0,int b=0,int c=0){fprintf(events,"%lu\t%s\t%d\t%d\t%d\n",GetTickCount()-started,n,a,b,c);fflush(events);}
#include "game_profile.hpp"
#include "full_field.hpp"
#if NATIVE_GAME == 6
#include "native_scene6.hpp"
#endif
static void observe(){
 NativeFrame f{};if(!nativeFrame(f))return;
 activateClock();
 // 关卡编号先切换、录像计数器稍后复位。不能把旧关卡末帧归进新关卡。
 if(lastStage>=0&&f.stage!=lastStage&&f.counter>1)return;
 if(f.stage!=lastStage){lastStage=f.stage;lastCounter=-1;event("stage_started",f.stage,f.counter);}
 if(lastCounter==f.counter)return;
 if(lastCounter>=0&&f.counter!=lastCounter+1)event("counter_gap",lastCounter,f.counter,f.stage);
 lastCounter=f.counter;
 if(!trace){trace=fopen("native-replay.tsv","wb");fprintf(trace,"counter\tstage\tx\ty\tstate\tinput\tspell\tflags\tbonus\trng\n");event("replay_started",f.stage,f.counter);}
 fprintf(trace,"%d\t%d\t%.6f\t%.6f\t%d\t%u\t%d\t%u\t%d\t%u\n",f.counter,f.stage,f.x,f.y,f.state,f.input,f.spell,f.flags,f.bonus,f.rng);
#if NATIVE_GAME == 6
 if(!field_capture::enabled())observeScene6(f);
#endif
 field_capture::observe(f);
 if(probeLimit&&++observedFrames>=probeLimit){fflush(trace);FILE*out=fopen("native-probe.json","wb");fprintf(out,"{\"game\":%d,\"observed_frames\":%d,\"termination\":\"probe_limit\"}\n",NATIVE_GAME,observedFrames);fclose(out);event("probe_complete",observedFrames);ExitProcess(0);}
 if(f.counter%300==0){fflush(trace);event("replay_progress",f.counter,f.spell,f.state);}
}
static void complete(){
#if NATIVE_GAME == 6
 finishScene6();
#endif
 if(trace){fflush(trace);fclose(trace);trace=nullptr;}
 if(IsWindowVisible(hiddenWindow)){event("unexpected_visible_window");ExitProcess(82);}
 field_capture::finish();
 FILE*f=fopen("native-complete.json","wb");fprintf(f,"{\"game\":%d,\"last_stage\":%d,\"last_observed_counter\":%d,\"termination\":\"returned_to_replay_menu\",\"window_visible\":false,\"screenshots_valid\":%s}\n",NATIVE_GAME,lastStage,lastCounter,skipDraw?"false":"true");fclose(f);event("replay_complete",lastStage,lastCounter);ExitProcess(0);
}
static BOOL WINAPI keyboard(PBYTE data){
 memset(data,0,256);++polls;observe();NativeFrame f{};
 if(nativeFrame(f))return TRUE;
 int screen=-1,state=-1,cursor=-1;
 if(menuState(screen,state,cursor)){
  int key=screen*100+state;if(key!=lastMenu){event("menu",screen,state,cursor);lastMenu=key;}
  if(lastStage>=0&&menuReturned(screen,state))complete();
  menuInput(data,screen,state,cursor,polls);
 }
 return TRUE;
}
static HWND WINAPI createWindow(DWORD ex,LPCSTR cls,LPCSTR title,DWORD style,int x,int y,int w,int h,HWND parent,HMENU menu,HINSTANCE inst,LPVOID arg){
 HWND win=CreateWindowExA(ex&~WS_EX_TOPMOST,cls,title,style&~WS_VISIBLE,x,y,w,h,parent,menu,inst,arg);
 if(!parent){hiddenWindow=win;originalWindowProc=(WNDPROC)SetWindowLongPtrA(win,GWLP_WNDPROC,(LONG_PTR)hiddenWindowProc);event("hidden_window",!!win,IsWindowVisible(win));PostMessageA(win,WM_ACTIVATEAPP,TRUE,0);PostMessageA(win,WM_ACTIVATE,WA_ACTIVE,0);}return win;
}
static BOOL WINAPI show(HWND win,int mode){if(mode!=SW_HIDE){SendMessageA(win,WM_ACTIVATEAPP,TRUE,0);SendMessageA(win,WM_ACTIVATE,WA_ACTIVE,0);}return FALSE;}
static HWND WINAPI foreground(){return hiddenWindow;}
static BOOL WINAPI setForeground(HWND win){SendMessageA(win,WM_ACTIVATEAPP,TRUE,0);SendMessageA(win,WM_ACTIVATE,WA_ACTIVE,0);return TRUE;}
static int WINAPI cursor(BOOL){return 0;}
static int WINAPI message(HWND,LPCSTR text,LPCSTR title,UINT){fprintf(events,"fatal_message\t%s\t%s\n",title?title:"",text?text:"");fflush(events);ExitProcess(81);return 0;}
static void saveFrame(IDirect3DDevice8*d,int stage,int counter,int sid,unsigned flags,const char*name){
 if(skipDraw)return; // 省略主绘制时背缓冲可能残留菜单/旧纹理，不能将其作为原版弹场证据。
 IDirect3DSurface8*s=nullptr;if(FAILED(d->GetBackBuffer(0,D3DBACKBUFFER_TYPE_MONO,&s)))return;
 D3DSURFACE_DESC desc{};D3DLOCKED_RECT r{};s->GetDesc(&desc);HRESULT hr=s->LockRect(&r,nullptr,D3DLOCK_READONLY);
 char file[96];sprintf(file,"native-stage%d-spell%d-t%d.bmp",stage,sid,counter);
 if(SUCCEEDED(hr)&&(desc.Format==D3DFMT_X8R8G8B8||desc.Format==D3DFMT_A8R8G8B8)){
  BITMAPFILEHEADER fh{};BITMAPINFOHEADER ih{};fh.bfType=0x4d42;fh.bfOffBits=sizeof(fh)+sizeof(ih);fh.bfSize=fh.bfOffBits+desc.Width*desc.Height*4;
  ih.biSize=sizeof(ih);ih.biWidth=desc.Width;ih.biHeight=-(LONG)desc.Height;ih.biPlanes=1;ih.biBitCount=32;ih.biCompression=BI_RGB;
  FILE*f=fopen(file,"wb");fwrite(&fh,sizeof(fh),1,f);fwrite(&ih,sizeof(ih),1,f);for(UINT y=0;y<desc.Height;++y)fwrite((BYTE*)r.pBits+y*r.Pitch,4,desc.Width,f);fclose(f);
 }else event("snapshot_failed",hr,desc.Format);
 if(SUCCEEDED(hr))s->UnlockRect();s->Release();
 if(!captures){captures=fopen("native-snapshots.tsv","wb");fprintf(captures,"stage\tcounter\tspell\tflags\tfile\tname_cp932\n");}
 fprintf(captures,"%d\t%d\t%d\t%u\t%s\t%s\n",stage,counter,sid,flags,file,name);fflush(captures);
}
typedef HRESULT(WINAPI*Present)(IDirect3DDevice8*,const RECT*,const RECT*,HWND,const RGNDATA*);
static Present realPresent=nullptr;
// 保留所有原版 render 回调及离屏贴图生成，只省略无截图帧的主画面 GPU 绘制。
// 不能省掉 ANM/场景更新，也不能拿旧帧充当截图。
static bool wantsMainDraw(){NativeFrame f{};return !skipDraw||!nativeFrame(f)||((f.flags&1)&&(f.spell!=oldSpell||f.counter<spellStart||f.counter-spellStart>=nextCapture));}
typedef HRESULT(WINAPI*BeginScene)(IDirect3DDevice8*);
typedef HRESULT(WINAPI*Clear)(IDirect3DDevice8*,DWORD,const D3DRECT*,DWORD,D3DCOLOR,float,DWORD);
typedef HRESULT(WINAPI*SetTarget)(IDirect3DDevice8*,IDirect3DSurface8*,IDirect3DSurface8*);
typedef HRESULT(WINAPI*Draw)(IDirect3DDevice8*,D3DPRIMITIVETYPE,UINT,UINT);
typedef HRESULT(WINAPI*DrawIndexed)(IDirect3DDevice8*,D3DPRIMITIVETYPE,UINT,UINT,UINT,UINT);
typedef HRESULT(WINAPI*DrawUP)(IDirect3DDevice8*,D3DPRIMITIVETYPE,UINT,const void*,UINT);
typedef HRESULT(WINAPI*DrawIndexedUP)(IDirect3DDevice8*,D3DPRIMITIVETYPE,UINT,UINT,UINT,const void*,D3DFORMAT,const void*,UINT);
static BeginScene realBegin=nullptr;static Clear realClear=nullptr;static SetTarget realTarget=nullptr;
static Draw realDraw=nullptr;static DrawIndexed realDrawIndexed=nullptr;static DrawUP realDrawUP=nullptr;static DrawIndexedUP realDrawIndexedUP=nullptr;
static HRESULT WINAPI beginScene(IDirect3DDevice8*d){drawMain=wantsMainDraw();return realBegin(d);}
static HRESULT WINAPI clear(IDirect3DDevice8*d,DWORD n,const D3DRECT*r,DWORD flags,D3DCOLOR color,float z,DWORD stencil){drawMain=wantsMainDraw();return drawMain||offscreen?realClear(d,n,r,flags,color,z,stencil):D3D_OK;}
static HRESULT WINAPI setTarget(IDirect3DDevice8*d,IDirect3DSurface8*c,IDirect3DSurface8*z){auto hr=realTarget(d,c,z);if(SUCCEEDED(hr)&&c)offscreen=c!=backBuffer;return hr;}
static HRESULT WINAPI draw(IDirect3DDevice8*d,D3DPRIMITIVETYPE t,UINT s,UINT n){return drawMain||offscreen?realDraw(d,t,s,n):D3D_OK;}
static HRESULT WINAPI drawIndexed(IDirect3DDevice8*d,D3DPRIMITIVETYPE t,UINT m,UINT v,UINT s,UINT n){return drawMain||offscreen?realDrawIndexed(d,t,m,v,s,n):D3D_OK;}
static HRESULT WINAPI drawUP(IDirect3DDevice8*d,D3DPRIMITIVETYPE t,UINT n,const void*v,UINT stride){return drawMain||offscreen?realDrawUP(d,t,n,v,stride):D3D_OK;}
static HRESULT WINAPI drawIndexedUP(IDirect3DDevice8*d,D3DPRIMITIVETYPE t,UINT m,UINT v,UINT n,const void*i,D3DFORMAT f,const void*b,UINT stride){return drawMain||offscreen?realDrawIndexedUP(d,t,m,v,n,i,f,b,stride):D3D_OK;}
static HRESULT WINAPI present(IDirect3DDevice8*d,const RECT*a,const RECT*b,HWND w,const RGNDATA*r){
 NativeFrame f{};if(nativeFrame(f)){
  if(f.spell!=oldSpell||f.counter<spellStart){oldSpell=f.spell;spellStart=f.counter;nextCapture=0;}
  if((f.flags&1)&&f.counter-spellStart>=nextCapture){saveFrame(d,f.stage,f.counter,f.spell,f.flags,nativeSpellName());nextCapture+=600;}
 }return drawMain?realPresent(d,a,b,w,r):D3D_OK;
}
typedef IDirect3D8*(WINAPI*Create8)(UINT);
typedef HRESULT(WINAPI*CreateDevice)(IDirect3D8*,UINT,D3DDEVTYPE,HWND,DWORD,D3DPRESENT_PARAMETERS*,IDirect3DDevice8**);
static Create8 realCreate8=nullptr;static CreateDevice realCreateDevice=nullptr;
static HRESULT WINAPI device(IDirect3D8*d,UINT a,D3DDEVTYPE t,HWND w,DWORD b,D3DPRESENT_PARAMETERS*p,IDirect3DDevice8**out){
 p->Windowed=TRUE;p->FullScreen_RefreshRateInHz=0;p->FullScreen_PresentationInterval=D3DPRESENT_INTERVAL_IMMEDIATE;p->Flags|=D3DPRESENTFLAG_LOCKABLE_BACKBUFFER;
 HRESULT hr=realCreateDevice(d,a,t,w,b,p,out);event("d3d_device",hr,p->BackBufferWidth,p->BackBufferHeight);
 if(SUCCEEDED(hr)){auto**old=*(void***)*out;auto**v=(void**)VirtualAlloc(nullptr,97*sizeof(void*),MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);memcpy(v,old,97*sizeof(void*));realPresent=(Present)v[15];v[15]=(void*)present;
  (*out)->GetBackBuffer(0,D3DBACKBUFFER_TYPE_MONO,&backBuffer);
  realTarget=(SetTarget)v[31];v[31]=(void*)setTarget;realBegin=(BeginScene)v[34];v[34]=(void*)beginScene;realClear=(Clear)v[36];v[36]=(void*)clear;
  realDraw=(Draw)v[70];v[70]=(void*)draw;realDrawIndexed=(DrawIndexed)v[71];v[71]=(void*)drawIndexed;realDrawUP=(DrawUP)v[72];v[72]=(void*)drawUP;realDrawIndexedUP=(DrawIndexedUP)v[73];v[73]=(void*)drawIndexedUP;
  *(void***)*out=v;}return hr;
}
static IDirect3D8* WINAPI create8(UINT sdk){auto*d=realCreate8(sdk);event("d3d_interface",!!d);if(d){auto**old=*(void***)d;auto**v=(void**)VirtualAlloc(nullptr,16*sizeof(void*),MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);memcpy(v,old,16*sizeof(void*));realCreateDevice=(CreateDevice)v[15];v[15]=(void*)device;*(void***)d=v;}return d;}
typedef HRESULT(WINAPI*InputCreate)(HINSTANCE,DWORD,REFIID,LPVOID*,LPUNKNOWN);
typedef HRESULT(WINAPI*InputDevice)(IDirectInput8A*,REFGUID,LPDIRECTINPUTDEVICE8A*,LPUNKNOWN);
static InputCreate realInput=nullptr;static InputDevice realInputDevice=nullptr;
static HRESULT WINAPI inputState(IDirectInputDevice8A*,DWORD size,LPVOID out){BYTE vk[256];keyboard(vk);memset(out,0,size);BYTE*d=(BYTE*)out;const int keys[][2]={{'Z',DIK_Z},{VK_DOWN,DIK_DOWN},{VK_UP,DIK_UP},{VK_ESCAPE,DIK_ESCAPE},{VK_CONTROL,DIK_LCONTROL}};for(auto&k:keys)if((DWORD)k[1]<size)d[k[1]]=vk[k[0]];return DI_OK;}
static HRESULT WINAPI acquire(IDirectInputDevice8A*){return DI_OK;}
static HRESULT WINAPI inputDevice(IDirectInput8A*d,REFGUID g,LPDIRECTINPUTDEVICE8A*out,LPUNKNOWN u){auto hr=realInputDevice(d,g,out,u);if(SUCCEEDED(hr)&&g.Data1==0x6f1d2b61){auto**old=*(void***)*out;auto**v=(void**)VirtualAlloc(nullptr,32*sizeof(void*),MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);memcpy(v,old,32*sizeof(void*));v[7]=(void*)acquire;v[9]=(void*)inputState;v[25]=(void*)acquire;*(void***)*out=v;}return hr;}
static HRESULT WINAPI inputCreate(HINSTANCE i,DWORD v,REFIID id,LPVOID*out,LPUNKNOWN u){auto hr=realInput(i,v,id,out,u);if(SUCCEEDED(hr)){auto**old=*(void***)*out;auto**t=(void**)VirtualAlloc(nullptr,11*sizeof(void*),MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);memcpy(t,old,11*sizeof(void*));realInputDevice=(InputDevice)t[3];t[3]=(void*)inputDevice;*(void***)*out=t;}return hr;}
static void hook(const char*name,void*replacement,void**original=nullptr){
 auto*base=(BYTE*)GetModuleHandleA(nullptr);auto*nt=(IMAGE_NT_HEADERS32*)(base+((IMAGE_DOS_HEADER*)base)->e_lfanew);auto*desc=(IMAGE_IMPORT_DESCRIPTOR*)(base+nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT].VirtualAddress);
 for(;desc->Name;++desc){auto*n=(IMAGE_THUNK_DATA32*)(base+desc->OriginalFirstThunk);auto*s=(IMAGE_THUNK_DATA32*)(base+desc->FirstThunk);for(;n->u1.AddressOfData;++n,++s){if(IMAGE_SNAP_BY_ORDINAL32(n->u1.Ordinal))continue;auto*text=(IMAGE_IMPORT_BY_NAME*)(base+n->u1.AddressOfData);if(strcmp((char*)text->Name,name))continue;DWORD old;if(original)*original=(void*)(uintptr_t)s->u1.Function;VirtualProtect(&s->u1.Function,4,PAGE_READWRITE,&old);s->u1.Function=(DWORD)(uintptr_t)replacement;VirtualProtect(&s->u1.Function,4,old,&old);return;}}
}
extern "C" BOOL WINAPI DllMain(HINSTANCE i,DWORD reason,LPVOID){if(reason!=DLL_PROCESS_ATTACH)return TRUE;DisableThreadLibraryCalls(i);started=GetTickCount();events=fopen("observer-events.tsv","wb");event("observer_loaded",NATIVE_GAME);
 char scale[16]{};if(GetEnvironmentVariableA("NATIVE_REPLAY_CLOCK_SCALE",scale,sizeof(scale)))clockScale=atoi(scale);if(clockScale<1||clockScale>16)return FALSE;event("clock_scale",clockScale);
 char drawOption[8]{};skipDraw=GetEnvironmentVariableA("NATIVE_REPLAY_SKIP_DRAW",drawOption,sizeof(drawOption))&&drawOption[0]=='1';event("skip_main_draw",skipDraw);
 char probeOption[32]{};if(GetEnvironmentVariableA("NATIVE_REPLAY_PROBE_FRAMES",probeOption,sizeof(probeOption)))probeLimit=atoi(probeOption);if(probeLimit<0)return FALSE;
 hook("QueryPerformanceCounter",(void*)virtualQpc);hook("timeGetTime",(void*)virtualTime);hook("GetTickCount",(void*)virtualTick);hook("Sleep",(void*)virtualSleep);
 hook("CreateWindowExA",(void*)createWindow);hook("ShowWindow",(void*)show);hook("GetForegroundWindow",(void*)foreground);hook("SetForegroundWindow",(void*)setForeground);hook("ShowCursor",(void*)cursor);hook("GetKeyboardState",(void*)keyboard);hook("MessageBoxA",(void*)message);hook("Direct3DCreate8",(void*)create8,(void**)&realCreate8);hook("DirectInput8Create",(void*)inputCreate,(void**)&realInput);return TRUE;}
