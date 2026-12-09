#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
int main(int argc,char**argv){if(argc!=3)return 1;DWORD pid=strtoul(argv[1],nullptr,10);HANDLE process=OpenProcess(PROCESS_CREATE_THREAD|PROCESS_QUERY_INFORMATION|PROCESS_VM_OPERATION|PROCESS_VM_WRITE|PROCESS_VM_READ,FALSE,pid);if(!process)return 2;
 char path[MAX_PATH];GetFullPathNameA(argv[2],MAX_PATH,path,nullptr);auto remote=VirtualAllocEx(process,nullptr,strlen(path)+1,MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);SIZE_T n;if(!remote||!WriteProcessMemory(process,remote,path,strlen(path)+1,&n))return 3;
 HANDLE thread=CreateRemoteThread(process,nullptr,0,(LPTHREAD_START_ROUTINE)GetProcAddress(GetModuleHandleA("kernel32.dll"),"LoadLibraryA"),remote,0,nullptr);if(!thread||WaitForSingleObject(thread,30000)!=WAIT_OBJECT_0)return 4;DWORD result=0;GetExitCodeThread(thread,&result);printf("attached %s to %lu: %lx\n",path,pid,result);CloseHandle(thread);CloseHandle(process);return result?0:5;}
