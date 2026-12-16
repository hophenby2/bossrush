#pragma once
// 与 Sub 共用 XAudio2 及其音量总线。头文件由宿主先引入，正式构建使用 xaudio2redist.h。
#include <array>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <stdexcept>
#include <vector>

namespace luastg::six {
class Voice {
    IXAudio2SourceVoice* voice=nullptr;
    std::array<std::vector<BYTE>,8> buffers;
    size_t next=0;
    static void check(HRESULT hr) {
        if (FAILED(hr)) throw std::runtime_error("原作 XAudio2 声源操作失败");
    }
public:
    Voice()=default;
    Voice(const Voice&)=delete;
    Voice& operator=(const Voice&)=delete;
    ~Voice() { close(); }
    void close() {
        if (voice) { voice->DestroyVoice();voice=nullptr; }
        next=0;
    }
    void open(IXAudio2* factory,IXAudio2Voice* channel,UINT32 rate) {
        if (voice || !factory || !channel) return;
        WAVEFORMATEX format{WAVE_FORMAT_PCM,2,rate,rate*4,4,16,0};
        XAUDIO2_SEND_DESCRIPTOR send{0,channel};
        XAUDIO2_VOICE_SENDS sends{1,&send};
        check(factory->CreateSourceVoice(&voice,&format,0,XAUDIO2_DEFAULT_FREQ_RATIO,nullptr,&sends));
    }
    UINT32 queued() const {
        XAUDIO2_VOICE_STATE state{};
        if (voice) voice->GetState(&state,XAUDIO2_VOICE_NOSAMPLESPLAYED);
        return state.BuffersQueued;
    }
    bool isPlaying() const { return queued()!=0; }
    size_t getFreeBufferCount() const { return buffers.size()-queued(); }
    void mix(float db,float pan) {
        pan=std::clamp(pan,-10000.f,10000.f);
        const float gains[]={
            std::pow(10.f,(db-std::max(pan,0.f))/2000.f),
            std::pow(10.f,(db+std::min(pan,0.f))/2000.f)
        };
        if (voice) check(voice->SetChannelVolumes(2,gains));
    }
    void playEffect(const std::vector<int16_t>& pcm,float db,float pan,bool loop) {
        if (!voice) return;
        check(voice->Stop());check(voice->FlushSourceBuffers());
        mix(db,pan);
        XAUDIO2_BUFFER b{};
        b.pAudioData=reinterpret_cast<const BYTE*>(pcm.data());
        b.AudioBytes=UINT32(pcm.size()*sizeof(int16_t));
        b.Flags=XAUDIO2_END_OF_STREAM;
        b.LoopCount=loop ? XAUDIO2_LOOP_INFINITE:0;
        check(voice->SubmitSourceBuffer(&b));check(voice->Start());
    }
    // XAudio2 只借用数据指针。缓冲按提交顺序归还，播放完成前不覆盖。
    bool queue(const void* data,size_t bytes) {
        if (!voice) return true; // 与 Sub 的无音频端点行为一致，PMD 仍继续推进。
        if (!getFreeBufferCount() || !bytes || bytes%4 || bytes>XAUDIO2_MAX_BUFFER_BYTES) return false;
        auto& pcm=buffers[next];pcm.resize(bytes);std::memcpy(pcm.data(),data,bytes);
        XAUDIO2_BUFFER b{};
        b.pAudioData=pcm.data();b.AudioBytes=UINT32(bytes);
        check(voice->SubmitSourceBuffer(&b));
        next=(next+1)%buffers.size();
        check(voice->Start());
        return true;
    }
};
}
