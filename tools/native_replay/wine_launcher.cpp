// 在独立运行目录启动经校验的原版程序；只注入观察器，不修改磁盘程序。
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdio>
#include <cstring>
int main(int argc,char**argv){
 if(argc!=2){puts("replay-launcher.exe th08.exe");return 1;}
 STARTUPINFOA start{};start.cb=sizeof(start);start.dwFlags=STARTF_USESHOWWINDOW;start.wShowWindow=SW_HIDE;PROCESS_INFORMATION p{};
 if(!CreateProcessA(argv[1],nullptr,nullptr,nullptr,FALSE,CREATE_SUSPENDED,nullptr,nullptr,&start,&p))return 2;
 char dll[MAX_PATH];GetFullPathNameA("observer.dll",MAX_PATH,dll,nullptr);
 void*remote=VirtualAllocEx(p.hProcess,nullptr,strlen(dll)+1,MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);SIZE_T n;
 if(!remote||!WriteProcessMemory(p.hProcess,remote,dll,strlen(dll)+1,&n)){TerminateProcess(p.hProcess,3);return 3;}
 HANDLE t=CreateRemoteThread(p.hProcess,nullptr,0,(LPTHREAD_START_ROUTINE)GetProcAddress(GetModuleHandleA("kernel32.dll"),"LoadLibraryA"),remote,0,nullptr);
 if(!t||WaitForSingleObject(t,30000)!=WAIT_OBJECT_0){TerminateProcess(p.hProcess,4);return 4;}
 DWORD loaded=0;GetExitCodeThread(t,&loaded);CloseHandle(t);if(!loaded){TerminateProcess(p.hProcess,5);return 5;}
 printf("original PID %lu observer %lx\n",p.dwProcessId,loaded);fflush(stdout);ResumeThread(p.hThread);CloseHandle(p.hThread);
 if(WaitForSingleObject(p.hProcess,3600000)!=WAIT_OBJECT_0){TerminateProcess(p.hProcess,6);return 6;}
 DWORD result=0;GetExitCodeProcess(p.hProcess,&result);CloseHandle(p.hProcess);printf("original exit %lu\n",result);return result;
}
