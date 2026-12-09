// 在隔离目录启动原版进程并加载观察器；不修改原版磁盘文件或代码段。
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdio>
#include <cstring>
int main(){
 STARTUPINFOA start{};start.cb=sizeof(start);start.dwFlags=STARTF_USESHOWWINDOW;start.wShowWindow=SW_HIDE;PROCESS_INFORMATION process{};
 char command[]="th10.exe";
 if(!CreateProcessA(nullptr,command,nullptr,nullptr,FALSE,CREATE_SUSPENDED,nullptr,nullptr,&start,&process)){printf("create failed %lu\n",GetLastError());return 2;}
 char dll[MAX_PATH];GetFullPathNameA("observer.dll",MAX_PATH,dll,nullptr);void*remote=VirtualAllocEx(process.hProcess,nullptr,strlen(dll)+1,MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);SIZE_T written;
 if(!remote||!WriteProcessMemory(process.hProcess,remote,dll,strlen(dll)+1,&written)){TerminateProcess(process.hProcess,3);return 3;}
 HANDLE thread=CreateRemoteThread(process.hProcess,nullptr,0,(LPTHREAD_START_ROUTINE)GetProcAddress(GetModuleHandleA("kernel32.dll"),"LoadLibraryA"),remote,0,nullptr);
 if(!thread||WaitForSingleObject(thread,30000)!=WAIT_OBJECT_0){printf("observer injection timed out\n");TerminateProcess(process.hProcess,4);return 4;}
 DWORD loaded=0;GetExitCodeThread(thread,&loaded);CloseHandle(thread);if(!loaded){printf("observer load failed\n");TerminateProcess(process.hProcess,5);return 5;}
 printf("original PID %lu, observer %lx\n",process.dwProcessId,loaded);fflush(stdout);ResumeThread(process.hThread);CloseHandle(process.hThread);
 DWORD waited=WaitForSingleObject(process.hProcess,1200000);if(waited!=WAIT_OBJECT_0){TerminateProcess(process.hProcess,6);printf("replay timeout\n");return 6;}
 DWORD code;GetExitCodeProcess(process.hProcess,&code);CloseHandle(process.hProcess);printf("original exit %lu\n",code);return (int)code;
}
