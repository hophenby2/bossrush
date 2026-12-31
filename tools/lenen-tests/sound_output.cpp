// Offline DirectSound endpoint for the verified 1.20a and 1.21a test clients.
// Reuse the project's PCM writer. No streaming, music, or host sound devices.
#include "../sp-tests/wave.cpp"
#include <cstdarg>
namespace {
void note(const char *fmt,...) {
    auto* f=std::fopen("out/audio.txt","a");
    if(!f)return;
    va_list args;va_start(args,fmt);std::vfprintf(f,fmt,args);va_end(args);std::fclose(f);
}
struct Effect : Wave {
    unsigned id;
    Effect(LPCDSBUFFERDESC d,unsigned index):Wave(d),id(index){}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid,void **out) override {
        if (iid==IID_IDirectSoundBuffer || iid==IID_IUnknown) {
            AddRef();*out=static_cast<IDirectSoundBuffer*>(this);return S_OK;
        }
        return Wave::QueryInterface(iid,out);
    }
    HRESULT STDMETHODCALLTYPE Play(DWORD,DWORD,DWORD) override {return S_OK;}
    HRESULT STDMETHODCALLTYPE Unlock(void*,DWORD len,void*,DWORD) override {
        note("effect %u %lu %u %lu %u %zu\n",id,len,fmt.nChannels,fmt.nSamplesPerSec,fmt.wBitsPerSample,pcm.size());
        char game[2]={};
        GetEnvironmentVariableA("BR_LE_OUTPUT",game,sizeof(game));
        unsigned end=game[0]=='3'?179:164; // three copies of 58 or 53 short SEs
        if(id>=5 && id<end && len==pcm.size() && fmt.nAvgBytesPerSec && len<fmt.nAvgBytesPerSec*20 && fmt.wFormatTag==WAVE_FORMAT_PCM){
            char name[64];std::snprintf(name,sizeof(name),"out/effect%u.pcm",id);
            if(auto* f=std::fopen(name,"wb")) {
                std::fwrite(pcm.data(),1,pcm.size(),f);
                std::fclose(f);
            }
        }
        return S_OK;
    }
};
struct Output : Device {
    HRESULT STDMETHODCALLTYPE Initialize(LPCGUID) override {note("start device\n");return S_OK;}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid,void **out) override {
        if (iid==IID_IDirectSound8 || iid==IID_IDirectSound || iid==IID_IUnknown) {
            AddRef();*out=static_cast<IDirectSound8*>(this);return S_OK;
        }
        return Device::QueryInterface(iid,out);
    }
    HRESULT STDMETHODCALLTYPE CreateSoundBuffer(LPCDSBUFFERDESC d,LPDIRECTSOUNDBUFFER* out,IUnknown*) override {
        if(!d||!out||d->dwBufferBytes>32*1024*1024)return E_INVALIDARG;
        auto id=sequence++;
        note("buffer %u flags=%lx bytes=%lu\n",id,d->dwFlags,d->dwBufferBytes);
        *out=new Effect(d,id);
        return S_OK;
    }
};
struct Factory : Ref<IClassFactory> {
    HRESULT STDMETHODCALLTYPE LockServer(BOOL) override {return S_OK;}
    HRESULT STDMETHODCALLTYPE CreateInstance(IUnknown*,REFIID iid, void **out) override {
        note("instance %lx\n",iid.Data1);
        auto *d=new Output;
        auto hr=d->QueryInterface(iid,out);
        d->Release();
        return hr;
    }
};
}
extern "C" HRESULT WINAPI DllGetClassObject(REFCLSID cls, REFIID iid, LPVOID* out) {
    note("device %lx %lx\n",cls.Data1,iid.Data1);
    char mode[8]={};
    if(!out||GetEnvironmentVariableA("BR_LE_OUTPUT",mode,sizeof(mode))!=1||(mode[0]!='1'&&mode[0]!='3')
        ||(cls!=CLSID_DirectSound && cls!=CLSID_DirectSound8)||iid!=IID_IClassFactory)
        return CLASS_E_CLASSNOTAVAILABLE;
    *out=static_cast<IClassFactory*>(new Factory);
    return S_OK;
}
extern "C" HRESULT WINAPI DirectSoundEnumerateW(LPDSENUMCALLBACKW cb, LPVOID user) {
    wchar_t name[]=L"Offline",driver[]=L"";
    cb(nullptr,name,driver,user);
    return S_OK;
}
