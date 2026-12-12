// 默认只观察原版回放；IAT适配隐藏窗口、自动操作菜单并屏蔽真实键盘。
// 显式设置NATIVE_CONTROL_RANGE/PORT时才启用下一帧按键反馈实验。
// 两种模式都不替换ECL、自机移动、判定、伤害或随机数。
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <windows.h>
#include <d3d9.h>
#include <dinput.h>
#include <cstdio>
#include <cstring>
#include <cstdint>
#include <array>
#include <vector>
#include <cmath>

static FILE *logfile=nullptr,*trace=nullptr,*snapshots=nullptr;
static HWND hiddenWindow=nullptr;
static unsigned polls=0;
static int lastCounter=-1,lastStage=-1,lastMenu=-1;
static int finalDeclaredFrames=0;
static WNDPROC originalWindowProc=nullptr;
static LRESULT CALLBACK hiddenWindowProc(HWND win,UINT message,WPARAM wparam,LPARAM lparam){
 // 只隔离后台窗口的焦点状态；原版逻辑/输入仍来自回放管理器。
 if(message==WM_ACTIVATEAPP)wparam=TRUE;
 return CallWindowProcA(originalWindowProc,win,message,wparam,lparam);
}
static DWORD startTime=0;
template<class T>T& field(uintptr_t address){return *reinterpret_cast<T*>(address);}
static bool readable(uintptr_t p,size_t n){MEMORY_BASIC_INFORMATION m{};return p&&VirtualQuery((void*)p,&m,sizeof(m))&&m.State==MEM_COMMIT&&!(m.Protect&(PAGE_GUARD|PAGE_NOACCESS))&&p+n<=(uintptr_t)m.BaseAddress+m.RegionSize;}
static uintptr_t pointer(uintptr_t p){return readable(p,4)?field<uintptr_t>(p):0;}
static void event(const char*name,int a=0,int b=0,int c=0){if(logfile){fprintf(logfile,"%u\t%s\t%d\t%d\t%d\n",GetTickCount()-startTime,name,a,b,c);fflush(logfile);}}
#include "native_control.hpp"
#include "native_scene.hpp"
static void observe(){
 uintptr_t r=pointer(0x477838),p=pointer(0x477834),spell=pointer(0x4776f4);
 if(!readable(r,0x2d4)||field<int>(r+0x10)!=1||!readable(p,0x460)||strcmp((char*)(r+0x1d4),"th10_01.rpy"))return;
 int stage=field<int>(r+0x1d0),frame=field<int>(r+0x1c8);
 if(stage<1||stage>6)return;
 if(stage!=lastStage){lastCounter=-1;lastStage=stage;event("stage_started",stage,frame);}
 if(frame==lastCounter)return;
 if(frame!=lastCounter+1&&lastCounter>=0)event("frame_gap",lastCounter,frame);
 lastCounter=frame;
 nativeInitialCondition(stage,frame,p);
 int sid=readable(spell,0x379c)?field<int>(spell+0x3788):-1;
 unsigned flags=readable(spell,0x379c)?field<unsigned>(spell+0x378c):0;
 int bonus=readable(spell,0x379c)?field<int>(spell+0x3790):0;
 if(!trace){trace=fopen("native-replay.tsv","wb");fprintf(trace,"counter\tstage\tx100\ty100\tstate\tinput\tspell\tspell_flags\tbonus\n");event("replay_started",stage,frame);}
 fprintf(trace,"%d\t%d\t%d\t%d\t%d\t%u\t%d\t%u\t%d\n",frame,stage,field<int>(p+0x3cc),field<int>(p+0x3d0),field<int>(p+0x458),field<unsigned short>(0x474e5c),sid,flags,bonus);
 observeScene(stage,frame,p);rangeFinish(stage,frame);
 if(frame%300==0){fflush(trace);event("replay_progress",frame,sid,flags);}
 uintptr_t state=r+0xa0+stage*0x24,header=pointer(state+0x10);
 if(stage==6&&readable(header,12))finalDeclaredFrames=field<int>(header+4);
}
static BOOL WINAPI keyboard(PBYTE data){
 memset(data,0,256);++polls;observe();
 uintptr_t r=pointer(0x477838);
 if(readable(r,0x2d4)&&field<int>(r+0x10)==1){
  if(!strcmp((char*)(r+0x1d4),"th10_01.rpy")){data[VK_CONTROL]=0x80;return TRUE;}
  if(polls%16==0){data[VK_ESCAPE]=0x80;event("skip_demo");}return TRUE;
 }
 uintptr_t f=pointer(0x47784c);
 if(readable(f,0x2c4)){
  int screen=field<int>(f+0x1c),state=field<int>(f+0x20),cursor=field<int>(f+0x24);
  int menu=screen*100+state;if(menu!=lastMenu){event("menu",screen,state,cursor);lastMenu=menu;}
  // 原版会在输入区末尾之前返回菜单；以真实回放结束为准，不能等声明帧数。
  if(lastStage==6&&screen==12){
   if(trace){fflush(trace);fclose(trace);trace=nullptr;}
   if(sceneFile&&(fflush(sceneFile)||fflush(sceneFrames)||fflush(enemyFrames)||fflush(laserFrames)))ExitProcess(90);
   FILE*done=fopen("native-complete.json","wb");
   if(done){fprintf(done,"{\"stage\":6,\"last_observed_counter\":%d,\"declared_frames\":%d,\"termination\":\"returned_to_replay_menu\"}\n",lastCounter,finalDeclaredFrames);fclose(done);}
   event("replay_complete",lastCounter,finalDeclaredFrames);ExitProcess(0);
  }
  // 只设置菜单选择项；开始游戏后自机与输入均由原版录像管理器接管。
  if(screen==2&&state==2){field<int>(f+0x24)=3;cursor=3;}
  if(screen==12&&state==4){field<int>(f+0x24)=rangeStartStage-1;cursor=rangeStartStage-1;}
  if(polls%16<4){
   if(screen==1&&state==2)data['Z']=0x80;
   else if(screen==2&&state==2)data['Z']=0x80;
   else if(screen==12&&state==2)data['Z']=0x80;
   else if(screen==12&&state==4)data['Z']=0x80;
   event("menu_key",data['Z'],data[VK_DOWN],field<unsigned short>(0x474e36));
  }
 }
 return TRUE;
}
static HWND WINAPI createWindow(DWORD ex,LPCSTR cls,LPCSTR title,DWORD style,int x,int y,int w,int h,HWND parent,HMENU menu,HINSTANCE instance,LPVOID arg){
 HWND result=CreateWindowExA(ex&~WS_EX_TOPMOST,cls,title,style&~WS_VISIBLE,x,y,w,h,parent,menu,instance,arg);
 if(!parent){hiddenWindow=result;originalWindowProc=(WNDPROC)SetWindowLongPtrA(result,GWLP_WNDPROC,(LONG_PTR)hiddenWindowProc);
  SendMessageA(result,WM_ACTIVATEAPP,TRUE,0);event("hidden_window",!!result,style,IsWindowVisible(result));}
 return result;
}
static BOOL WINAPI show(HWND w,int mode){if(mode!=SW_HIDE)SendMessageA(w,WM_ACTIVATE,WA_ACTIVE,0);return FALSE;}
static BOOL WINAPI foreground(HWND w){SendMessageA(w,WM_ACTIVATEAPP,TRUE,0);SendMessageA(w,WM_ACTIVATE,WA_ACTIVE,0);return TRUE;}
static int WINAPI cursor(BOOL){return 0;}
static int WINAPI message(HWND,LPCSTR text,LPCSTR title,UINT flags){if(logfile){fprintf(logfile,"fatal_message\t%s\t%s\t%u\n",title?title:"",text?text:"",flags);fflush(logfile);}ExitProcess(81);return 0;}
static INT_PTR WINAPI dialog(HINSTANCE,LPCSTR,HWND,DLGPROC,LPARAM){event("window_mode_dialog");
#ifdef TH10_HEADLESS_WINDOWS
 return IDYES;
#else
 return IDNO;
#endif
}
#ifdef TH10_HEADLESS_WINDOWS
#include "headless_windows.hpp"
#else
typedef IDirect3D9*(WINAPI*Create9)(UINT);
typedef HRESULT(WINAPI*CreateDevice)(IDirect3D9*,UINT,D3DDEVTYPE,HWND,DWORD,D3DPRESENT_PARAMETERS*,IDirect3DDevice9**);
static Create9 realCreate9=nullptr;static CreateDevice realDevice=nullptr;
typedef HRESULT(WINAPI*Present)(IDirect3DDevice9*,const RECT*,const RECT*,HWND,const RGNDATA*);
static Present realPresent=nullptr;
static HRESULT WINAPI present(IDirect3DDevice9*o,const RECT*a,const RECT*b,HWND w,const RGNDATA*d){
 static unsigned n=0;++n;if(n==1||n%600==0)event("present",n,polls,pointer(0x47784c));
 uintptr_t r=pointer(0x477838),spell=pointer(0x4776f4);
 if(readable(r,0x2d4)&&field<int>(r+0x10)==1&&!strcmp((char*)(r+0x1d4),"th10_01.rpy")&&readable(spell,0x379c)){
  int stage=field<int>(r+0x1d0),frame=field<int>(r+0x1c8),sid=field<int>(spell+0x3788);unsigned flags=field<unsigned>(spell+0x378c);
  static int oldStage=-1,oldSpell=-1,begin=0,next=0;
  if(stage!=oldStage||sid!=oldSpell){oldStage=stage;oldSpell=sid;begin=frame;next=0;}
  bool focused=inScene(stage,frame)&&frame%120==0;
  if(focused||((flags&1)&&frame-begin>=next)){
   typedef HRESULT(WINAPI*Save)(LPCSTR,int,IDirect3DSurface9*,const PALETTEENTRY*,const RECT*);
   auto save=(Save)GetProcAddress(GetModuleHandleA("d3dx9_31.dll"),"D3DXSaveSurfaceToFileA");IDirect3DSurface9*s=nullptr;
   if(save&&SUCCEEDED(o->GetRenderTarget(0,&s))){
    char path[96];sprintf(path,"native-stage%d-spell%d-t%d.png",stage,sid,frame);HRESULT hr=save(path,3,s,nullptr,nullptr);s->Release();
    if(!snapshots){snapshots=fopen("native-snapshots.tsv","wb");fprintf(snapshots,"stage\tcounter\tspell\tflags\tage\thr\tfile\tname_cp932\n");}
    fprintf(snapshots,"%d\t%d\t%d\t%u\t%d\t%ld\t%s\t%s\n",stage,frame,sid,flags,frame-begin,hr,path,(char*)(spell+0x3748));fflush(snapshots);
   }
   if(!focused)next+=(stage==4||stage==6)?240:1200;
  }
 }
 return realPresent(o,a,b,w,d);
}
static HRESULT WINAPI device(IDirect3D9*o,UINT adapter,D3DDEVTYPE type,HWND window,DWORD behavior,D3DPRESENT_PARAMETERS*pp,IDirect3DDevice9**out){
 pp->Windowed=TRUE;pp->FullScreen_RefreshRateInHz=0;pp->PresentationInterval=D3DPRESENT_INTERVAL_IMMEDIATE;
 HRESULT hr=realDevice(o,adapter,type,window,behavior,pp,out);event("d3d_device",hr,pp->BackBufferWidth,pp->BackBufferHeight);
 if(SUCCEEDED(hr)){void**old=*(void***)*out;auto**v=(void**)VirtualAlloc(nullptr,119*sizeof(void*),MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);memcpy(v,old,119*sizeof(void*));realPresent=(Present)v[17];v[17]=(void*)present;*(void***)*out=v;}return hr;
}
static IDirect3D9* WINAPI create9(UINT sdk){auto*o=realCreate9(sdk);event("d3d_interface",!!o);if(o){void**old=*(void***)o;auto**v=(void**)VirtualAlloc(nullptr,17*sizeof(void*),MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);memcpy(v,old,17*sizeof(void*));realDevice=(CreateDevice)v[16];v[16]=(void*)device;*(void***)o=v;}return o;}
typedef HRESULT(WINAPI*InputCreate)(HINSTANCE,DWORD,REFIID,LPVOID*,LPUNKNOWN);
typedef HRESULT(WINAPI*InputDevice)(IDirectInput8A*,REFGUID,LPDIRECTINPUTDEVICE8A*,LPUNKNOWN);
static InputCreate realInput=nullptr;static InputDevice realInputDevice=nullptr;
static HRESULT WINAPI inputState(IDirectInputDevice8A*,DWORD size,LPVOID out){BYTE vk[256];keyboard(vk);memset(out,0,size);auto*d=(BYTE*)out;const int mapping[][2]={{'Z',DIK_Z},{VK_DOWN,DIK_DOWN},{VK_ESCAPE,DIK_ESCAPE},{VK_CONTROL,DIK_LCONTROL}};for(auto&m:mapping)if((DWORD)m[1]<size)d[m[1]]=vk[m[0]];
 if(vk['Z']||vk[VK_DOWN])event("key_packet",size,d[DIK_DOWN],field<unsigned>(0x474e30));return DI_OK;}
static HRESULT WINAPI acquire(IDirectInputDevice8A*){return DI_OK;}
static HRESULT WINAPI inputDevice(IDirectInput8A*o,REFGUID guid,LPDIRECTINPUTDEVICE8A*out,LPUNKNOWN unknown){auto hr=realInputDevice(o,guid,out,unknown);event("input_device",hr,guid.Data1);if(SUCCEEDED(hr)&&guid.Data1==0x6f1d2b61){void**old=*(void***)*out;auto**v=(void**)VirtualAlloc(nullptr,32*sizeof(void*),MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);memcpy(v,old,32*sizeof(void*));v[7]=(void*)acquire;v[9]=(void*)inputState;v[25]=(void*)acquire;*(void***)*out=v;}return hr;}
static HRESULT WINAPI inputCreate(HINSTANCE instance,DWORD version,REFIID iid,LPVOID*out,LPUNKNOWN unknown){auto hr=realInput(instance,version,iid,out,unknown);event("input_interface",hr);if(SUCCEEDED(hr)){void**old=*(void***)*out;auto**v=(void**)VirtualAlloc(nullptr,11*sizeof(void*),MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);memcpy(v,old,11*sizeof(void*));realInputDevice=(InputDevice)v[3];v[3]=(void*)inputDevice;*(void***)*out=v;}return hr;}
#endif
static void hook(const char*name,void*replacement,void**original=nullptr){
 auto*base=(unsigned char*)GetModuleHandleA(nullptr);auto*dos=(IMAGE_DOS_HEADER*)base;auto*nt=(IMAGE_NT_HEADERS32*)(base+dos->e_lfanew);
 auto*desc=(IMAGE_IMPORT_DESCRIPTOR*)(base+nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT].VirtualAddress);
 for(;desc->Name;++desc){auto*names=(IMAGE_THUNK_DATA32*)(base+desc->OriginalFirstThunk);auto*slots=(IMAGE_THUNK_DATA32*)(base+desc->FirstThunk);
  for(;names->u1.AddressOfData;++names,++slots){if(IMAGE_SNAP_BY_ORDINAL32(names->u1.Ordinal))continue;auto*n=(IMAGE_IMPORT_BY_NAME*)(base+names->u1.AddressOfData);if(strcmp((char*)n->Name,name))continue;
   DWORD protection;if(original)*original=(void*)(uintptr_t)slots->u1.Function;VirtualProtect(&slots->u1.Function,4,PAGE_READWRITE,&protection);slots->u1.Function=(DWORD)(uintptr_t)replacement;VirtualProtect(&slots->u1.Function,4,protection,&protection);event(name);return;
  }
 }event("missing_import");
}
extern "C" BOOL WINAPI DllMain(HINSTANCE instance,DWORD reason,LPVOID){if(reason!=DLL_PROCESS_ATTACH)return TRUE;DisableThreadLibraryCalls(instance);startTime=GetTickCount();logfile=fopen("observer-events.tsv","wb");event("observer_loaded");
 sceneConfig();controlConfig();
 hook("CreateWindowExA",(void*)createWindow);hook("ShowWindow",(void*)show);hook("SetForegroundWindow",(void*)foreground);hook("ShowCursor",(void*)cursor);hook("GetKeyboardState",(void*)keyboard);hook("MessageBoxA",(void*)message);hook("DialogBoxParamA",(void*)dialog);hook("Direct3DCreate9",(void*)create9,(void**)&realCreate9);hook("DirectInput8Create",(void*)inputCreate,(void**)&realInput);return TRUE;}
