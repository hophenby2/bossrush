#include <windows.h>
#include <stdio.h>
#include <string>
#include <set>
static DWORD game;
static HWND scene;
static int responses;
static std::set<HWND> seen;
static std::wstring prompt;
static std::string utf8(const wchar_t *s){
 char buf[4096]={};WideCharToMultiByte(CP_UTF8,0,s,-1,buf,sizeof buf,0,0);return buf;
}
static BOOL CALLBACK readStatic(HWND h,LPARAM){
 wchar_t cls[120]={},text[1024]={};GetClassName(h,cls,119);
 if(!lstrcmpi(cls,L"Static")){DWORD_PTR n=0;SendMessageTimeout(h,WM_GETTEXT,1023,(LPARAM)text,SMTO_ABORTIFHUNG,100,&n);prompt+=text;}
 return TRUE;
}
static BOOL CALLBACK inspect(HWND h,LPARAM){
 DWORD pid=0;GetWindowThreadProcessId(h,&pid);if(pid!=game)return TRUE;
 wchar_t cls[128]={},text[512]={};
 GetClassName(h,cls,127);GetWindowText(h,text,511);
 RECT r{};GetClientRect(h,&r);
 if(!lstrcmp(cls,L"#32770")){
  prompt.clear();EnumChildWindows(h,readStatic,0);
  if(seen.insert(h).second){printf("dialog %s %s\n",utf8(text).c_str(),utf8(prompt.c_str()).c_str());fflush(stdout);}
  if(prompt.find(L"フルスクリーン")!=std::wstring::npos)PostMessage(h,WM_COMMAND,IDNO,0);
  return TRUE;
 }
 if(r.right>=320&&r.bottom>=200&&text[0]){
  if(seen.insert(h).second){printf("window %s %s size=%dx%d\n",utf8(cls).c_str(),utf8(text).c_str(),int(r.right),int(r.bottom));fflush(stdout);}
  scene=h;
  if(IsWindowVisible(h))ShowWindowAsync(h,SW_HIDE);
 }
 return TRUE;
}
int wmain(int argc,wchar_t **argv){
 if(argc==3 && !lstrcmp(argv[1],L"--scene-test")){
  game=wcstoul(argv[2],nullptr,16);
  if(!game)return 2;
  for(int i=0;i<4500;++i){
   Sleep(20);EnumWindows(inspect,0);
   if(scene&&!IsWindow(scene))return 0;
   if(!scene||IsWindowVisible(scene))continue;
   if(!(i%40)){
    PostMessage(scene,WM_ACTIVATEAPP,TRUE,0);
    PostMessage(scene,WM_ACTIVATE,WA_ACTIVE,0);
    PostMessage(scene,WM_SETFOCUS,0,0);
   }
   if(!(i%30))PostMessage(scene,WM_KEYDOWN,'Z',0x002c0001);
   if(i%30==10)PostMessage(scene,WM_KEYUP,'Z',0xc02c0001);
  }
  return 4;
 }
 if(argc!=2)return 2;
 STARTUPINFOW si{};si.cb=sizeof(si);si.dwFlags=STARTF_USESHOWWINDOW;si.wShowWindow=SW_HIDE;
 PROCESS_INFORMATION pi={};
 if(!CreateProcess(argv[1],NULL,NULL,NULL,FALSE,0,NULL,NULL,&si,&pi)){printf("start error %lu\n",GetLastError());return 3;}
 game=pi.dwProcessId;
 for(int i=0;i<2450&&WaitForSingleObject(pi.hProcess,15)==WAIT_TIMEOUT;i++){
   EnumWindows(inspect,0);
   if(scene&&IsWindow(scene)&&!IsWindowVisible(scene)){
     // DxLib stops drawing in the background. Only address this child's hidden window.
     if(i==380||i==720||i==1150){
       PostMessage(scene,WM_ACTIVATEAPP,TRUE,0);
       PostMessage(scene,WM_ACTIVATE,WA_ACTIVE,0);
       PostMessage(scene,WM_SETFOCUS,0,0);
     }
     if(i>500&&i<2160){
       if(i%135==0)PostMessage(scene,WM_KEYDOWN,'Z',0x002c0001);
       if(i%135==10)PostMessage(scene,WM_KEYUP,'Z',0xc02c0001);
     }
   }
   if(i%175==0&&scene&&IsWindow(scene)){DWORD_PTR out;if(SendMessageTimeout(scene,WM_NULL,0,0,SMTO_ABORTIFHUNG,500,&out))++responses;printf("responses=%d\n",responses);fflush(stdout);}
 }
 DWORD status=0;GetExitCodeProcess(pi.hProcess,&status);
 printf("last status=%lu\n",status);fflush(stdout);
 if(status==STILL_ACTIVE){if(scene)PostMessage(scene,WM_CLOSE,0,0);if(WaitForSingleObject(pi.hProcess,2000)==WAIT_TIMEOUT)TerminateProcess(pi.hProcess,0);}
 CloseHandle(pi.hThread);CloseHandle(pi.hProcess);
 return scene&&responses>=2&&status==STILL_ACTIVE?0:4;
}
