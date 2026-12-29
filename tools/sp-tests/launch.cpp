// Start a temporary, script-only copy of the game without interacting with other windows.
#define NOMINMAX
#include <windows.h>
#include <cstdio>
#include <string>
static DWORD child;
static HWND window;
static bool failed;
static BOOL CALLBACK inspect(HWND w,LPARAM) {
    DWORD pid=0;
    GetWindowThreadProcessId(w,&pid);
    if(pid!=child)return TRUE;
    wchar_t cls[128]={};
    GetClassNameW(w,cls,128);
    if(!lstrcmpW(cls,L"#32770"))failed=true;
    if(lstrcmpW(cls,L"DirectGraphicsPrimaryWindow"))return TRUE;
    if(IsWindowVisible(w))ShowWindowAsync(w,SW_HIDE);
    window=w;
    return TRUE;
}
int main() {
    STARTUPINFOW si={};
    si.cb=sizeof(si);si.dwFlags=STARTF_USESHOWWINDOW;si.wShowWindow=SW_HIDE;
    PROCESS_INFORMATION pi={};
    if(!CreateProcessW(L".\\th_sp.exe",nullptr,nullptr,nullptr,FALSE,0,nullptr,nullptr,&si,&pi))
        return 2;
    child=pi.dwProcessId;
    for(int i=0;i<9000 && WaitForSingleObject(pi.hProcess,200)==WAIT_TIMEOUT;++i){
        EnumWindows(inspect,0);
        if(failed)break;
        // ph3sx pauses while hidden. Send no input to the desktop or foreground application.
        if(window&&i%5==1){
            PostMessageW(window,WM_ACTIVATEAPP,TRUE,0);
            PostMessageW(window,WM_ACTIVATE,WA_ACTIVE,0);
            PostMessageW(window,WM_SETFOCUS,0,0);
        }
    }
    DWORD code=0;
    GetExitCodeProcess(pi.hProcess,&code);
    if(code==STILL_ACTIVE){
        if(window)PostMessageW(window,WM_CLOSE,0,0);
        if(WaitForSingleObject(pi.hProcess,3000)==WAIT_TIMEOUT)TerminateProcess(pi.hProcess,1);
        std::fprintf(stderr,failed?"ph3sx startup or script error\n":"ph3sx resource import timeout\n");
    }
    CloseHandle(pi.hThread);CloseHandle(pi.hProcess);
    return code==0&&!failed?0:3;
}
