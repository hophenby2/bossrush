// Offline DirectSound output for the temporary Sapphire Panlogism SFX project.
// No audio capture, device registration or dependencies on the game process layout.
#define NOMINMAX
#include <windows.h>
#include <dsound.h>
#include <atomic>
#include <thread>
#include <vector>
#include <cstdio>
#include <cstring>
#include <algorithm>

namespace {
std::atomic<unsigned> sequence{0};

template<class Interface> class Ref : public Interface {
    std::atomic<ULONG> refs{1};
public:
    virtual ~Ref()=default;
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID,void** out) override {
        if(out)*out=nullptr;
        return E_NOINTERFACE;
    }
    ULONG STDMETHODCALLTYPE AddRef() override {return ++refs;}
    ULONG STDMETHODCALLTYPE Release() override {
        ULONG count=--refs;
        if(!count)delete this;
        return count;
    }
};

struct Notifications : Ref<IDirectSoundNotify> {
    std::vector<DSBPOSITIONNOTIFY> marks;
    HRESULT STDMETHODCALLTYPE SetNotificationPositions(DWORD n,LPCDSBPOSITIONNOTIFY list) override {
        marks.assign(list,list+n);

        return S_OK;
    }
    void signal(DWORD position) {
        for(const auto& mark:marks)if(mark.dwOffset==position)SetEvent(mark.hEventNotify);
    }
};

struct Wave : Ref<IDirectSoundBuffer> {
    Notifications* notes=new Notifications;
    std::vector<unsigned char> stream;
    int output=-1;
    std::atomic<bool> playing{false};
    std::thread clock;
    std::atomic<DWORD> pos{0};
    ~Wave() {playing=false;if(clock.joinable())clock.join();notes->Release();}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id,void** out) override {
        if(id==IID_IDirectSoundNotify&&out) {
            notes->AddRef();*out=static_cast<IDirectSoundNotify*>(notes);return S_OK;
        }
        return Ref::QueryInterface(id,out);
    }
    WAVEFORMATEX fmt{};
    DWORD frequency=0;
    LONG volume=0,pan=0;
    std::vector<unsigned char> pcm;
    explicit Wave(LPCDSBUFFERDESC desc) : pcm(desc->dwBufferBytes) {
        if(desc->lpwfxFormat)SetFormat(desc->lpwfxFormat);
    }
    HRESULT STDMETHODCALLTYPE SetFormat(LPCWAVEFORMATEX f) override {fmt=*f;frequency=f->nSamplesPerSec;return S_OK;}
    HRESULT STDMETHODCALLTYPE GetFormat(LPWAVEFORMATEX f,DWORD cap,DWORD* size) override {
        if(size)*size=sizeof(fmt);
        if(f&&cap>=sizeof(fmt))*f=fmt;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetCurrentPosition(DWORD* read,DWORD* write) override {
        if(read)*read=pos;
        if(write)*write=0;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE SetCurrentPosition(DWORD p) override {return p<=pcm.size()?S_OK:E_INVALIDARG;}
    HRESULT STDMETHODCALLTYPE GetCaps(LPDSBCAPS caps) override {caps->dwBufferBytes=DWORD(pcm.size());return S_OK;}
    HRESULT STDMETHODCALLTYPE GetVolume(LONG* v) override {*v=volume;return S_OK;}
    HRESULT STDMETHODCALLTYPE SetVolume(LONG v) override {volume=v;return S_OK;}
    HRESULT STDMETHODCALLTYPE GetPan(LONG* v) override {*v=pan;return S_OK;}
    HRESULT STDMETHODCALLTYPE SetPan(LONG v) override {pan=v;return S_OK;}
    HRESULT STDMETHODCALLTYPE GetFrequency(DWORD* v) override {*v=frequency;return S_OK;}
    HRESULT STDMETHODCALLTYPE SetFrequency(DWORD v) override {frequency=v;return S_OK;}
    HRESULT STDMETHODCALLTYPE GetStatus(DWORD* state) override {*state=playing?DSBSTATUS_PLAYING:0;return S_OK;}
    HRESULT STDMETHODCALLTYPE Initialize(LPDIRECTSOUND,LPCDSBUFFERDESC) override {return DSERR_ALREADYINITIALIZED;}
    HRESULT STDMETHODCALLTYPE Lock(DWORD pos,DWORD count,void** data,DWORD* n,void** tail,DWORD* t,DWORD flags) override {
        if(flags&DSBLOCK_ENTIREBUFFER){pos=0;count=DWORD(pcm.size());}
        if(pos>pcm.size()||count>pcm.size()-pos||!data||!n)return E_INVALIDARG;
        *data=pcm.data()+pos;*n=count;
        if(tail)*tail=nullptr;
        if(t)*t=0;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE Unlock(void* p,DWORD len,void*,DWORD) override {
        if(notes->marks.empty()&&!pcm.empty())return write(sequence++);

        if(output>=0 && !notes->marks.empty()){
            if(stream.size()+len>32*1024*1024)return E_FAIL;
            auto src=static_cast<unsigned char*>(p);
            stream.insert(stream.end(),src,src+len);
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE Play(DWORD,DWORD,DWORD) override {
        if(pcm.empty())return S_OK;
        if(!notes->marks.empty()){
            output=int(sequence++);
            stream.clear();
            playing=true;
            clock=std::thread([this]{
                for(int i=0;i<100&&playing;++i){
                    Sleep(30);if(!playing)return;
                    pos=(i%2)*fmt.nAvgBytesPerSec;
                    notes->signal(pos.load());
                }
            });
            return S_OK;
        }
        return S_OK;
    }
    HRESULT write(unsigned slot) {
        if(slot>=48||fmt.nBlockAlign==0||pcm.size()%fmt.nBlockAlign)return E_FAIL;
        char name[64];
        std::snprintf(name,sizeof(name),"out/se%u.wav",slot);
        FILE* out=std::fopen(name,"wb");
        if(!out)return E_FAIL;
        auto write32=[out](DWORD v){std::fwrite(&v,4,1,out);};
        std::fwrite("RIFF",1,4,out);
        write32(DWORD(36+pcm.size()));
        std::fwrite("WAVEfmt ",1,8,out);
        write32(16);
        std::fwrite(&fmt,1,16,out);
        std::fwrite("data",1,4,out);
        write32(DWORD(pcm.size()));
        size_t n=std::fwrite(pcm.data(),1,pcm.size(),out);
        return !std::fclose(out)&&n==pcm.size()?S_OK:E_FAIL;
    }
    HRESULT STDMETHODCALLTYPE Stop() override {
        if(output<0)return S_OK;

        playing=false;
        if(clock.joinable())clock.join();
        unsigned slot=output;output=-1;
        notes->signal(DSBPN_OFFSETSTOP);
        pcm.swap(stream);
        auto hr=write(slot);
        pcm.swap(stream);return hr;
    }
    HRESULT STDMETHODCALLTYPE Restore() override {return S_OK;}
};

struct Device : Ref<IDirectSound8> {
    HRESULT STDMETHODCALLTYPE CreateSoundBuffer(LPCDSBUFFERDESC d,LPDIRECTSOUNDBUFFER* out,IUnknown*) override {
        if(!d||!out||d->dwBufferBytes>32*1024*1024)return E_INVALIDARG;
        *out=new Wave(d);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetCaps(LPDSCAPS caps) override {
        *caps={};caps->dwSize=sizeof(*caps);
        caps->dwFlags=DSCAPS_PRIMARYSTEREO|DSCAPS_PRIMARY16BIT|DSCAPS_SECONDARYMONO|DSCAPS_SECONDARYSTEREO|DSCAPS_SECONDARY16BIT;
        caps->dwMinSecondarySampleRate=DSBFREQUENCY_MIN;
        caps->dwMaxSecondarySampleRate=DSBFREQUENCY_MAX;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE DuplicateSoundBuffer(LPDIRECTSOUNDBUFFER,LPDIRECTSOUNDBUFFER*) override {return E_NOTIMPL;}
    HRESULT STDMETHODCALLTYPE SetCooperativeLevel(HWND,DWORD) override {return S_OK;}
    HRESULT STDMETHODCALLTYPE Compact() override {return S_OK;}
    HRESULT STDMETHODCALLTYPE GetSpeakerConfig(DWORD* c) override {*c=DSSPEAKER_STEREO;return S_OK;}
    HRESULT STDMETHODCALLTYPE SetSpeakerConfig(DWORD) override {return E_NOTIMPL;}
    HRESULT STDMETHODCALLTYPE Initialize(LPCGUID) override {return DSERR_ALREADYINITIALIZED;}
    HRESULT STDMETHODCALLTYPE VerifyCertification(DWORD*) override {return E_NOTIMPL;}
};
}

extern "C" HRESULT WINAPI DirectSoundCreate8(LPCGUID,LPDIRECTSOUND8* out,LPUNKNOWN) {
    char mode[8]={};
    if(!out||GetEnvironmentVariableA("BR_SP_OFFLINE",mode,sizeof(mode))!=1||mode[0]!='1')
        return DSERR_NODRIVER;
    *out=new Device();
    return S_OK;
}
