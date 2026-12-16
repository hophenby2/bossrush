// 独立的 D3D11 回读与 XAudio2 队列测试。不读写存档，不需要游戏窗口。
#define NOMINMAX
#include <windows.h>
#include <xaudio2.h>
#include <cstdio>
#include "../native/six_graphics.hpp"
#include "../native/six_audio.hpp"

using namespace luastg::six;
static void expect(bool good,const char* message) {
    if (!good) throw std::runtime_error(message);
}
static void graphics() {
    ComPtr<ID3D11Device> d;
    ComPtr<ID3D11DeviceContext> c;
    HRESULT hr=D3D11CreateDevice(nullptr,D3D_DRIVER_TYPE_HARDWARE,nullptr,0,nullptr,0,D3D11_SDK_VERSION,
        d.GetAddressOf(),nullptr,c.GetAddressOf());
    if (FAILED(hr)) requireHR(D3D11CreateDevice(nullptr,D3D_DRIVER_TYPE_WARP,nullptr,0,nullptr,0,D3D11_SDK_VERSION,
        d.GetAddressOf(),nullptr,c.GetAddressOf()),"D3D11CreateDevice");
    D3D11_TEXTURE2D_DESC desc{};
    desc.Width=desc.Height=4;desc.MipLevels=desc.ArraySize=desc.SampleDesc.Count=1;
    desc.Format=DXGI_FORMAT_R8G8B8A8_UNORM;desc.BindFlags=D3D11_BIND_RENDER_TARGET;
    ComPtr<ID3D11Texture2D> target,readback;
    ComPtr<ID3D11RenderTargetView> rtv;
    requireHR(d->CreateTexture2D(&desc,nullptr,target.GetAddressOf()),"target");
    requireHR(d->CreateRenderTargetView(target.Get(),nullptr,rtv.GetAddressOf()),"rtv");
    desc.Usage=D3D11_USAGE_STAGING;desc.CPUAccessFlags=D3D11_CPU_ACCESS_READ;desc.BindFlags=0;
    requireHR(d->CreateTexture2D(&desc,nullptr,readback.GetAddressOf()),"staging");
    D3D11_VIEWPORT vp{0,0,4,4,0,1};
    D3D11_RECT rect{0,0,4,4};
    c->OMSetRenderTargets(1,rtv.GetAddressOf(),nullptr);c->RSSetViewports(1,&vp);c->RSSetScissorRects(1,&rect);
    float matrix[]={1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1};
    D3D11_BUFFER_DESC cb{};cb.ByteWidth=sizeof(matrix);cb.BindFlags=D3D11_BIND_CONSTANT_BUFFER;
    D3D11_SUBRESOURCE_DATA init{matrix,0,0};ComPtr<ID3D11Buffer> camera;
    requireHR(d->CreateBuffer(&cb,&init,camera.GetAddressOf()),"camera");
    c->VSSetConstantBuffers(0,1,camera.GetAddressOf());
    Vertex quad[]={{-1,1,0,0,0,255,255,255,255},{1,1,0,1,0,255,255,255,255},
                   {-1,-1,0,0,1,255,255,255,255},{1,-1,0,1,1,255,255,255,255}};
    Pipeline pipeline;
    Pixels image;
    uint32_t rgba[]={0xff0000ff,0xff00ff00,0xffff0000,0x00110000};
    auto upload=[&]{image.upload(d.Get(),c.Get(),2,2,rgba,sizeof(rgba));};
    auto draw=[&](int mode,Parameters params=Parameters{},bool point=true,int u=1,int v=1) {
        pipeline.draw(d.Get(),c.Get(),image.view.Get(),quad,4,D3D11_PRIMITIVE_TOPOLOGY_TRIANGLESTRIP,mode,point,u,v,0,params);
    };
    auto pixel=[&](int x,int y){
        c->CopyResource(readback.Get(),target.Get());
        D3D11_MAPPED_SUBRESOURCE m{};
        requireHR(c->Map(readback.Get(),0,D3D11_MAP_READ,0,&m),"readback");
        auto color=reinterpret_cast<uint32_t*>(static_cast<BYTE*>(m.pData)+y*m.RowPitch)[x];
        c->Unmap(readback.Get(),0);return color;
    };
    upload();draw(3);
    expect(pixel(0,0)==rgba[0] && pixel(3,0)==rgba[1] && pixel(0,3)==rgba[2] && pixel(3,3)==rgba[3],"RGBA/UV");
    rgba[0]=0x00000022;upload();draw(0);
    expect(pixel(0,0)==0xff0000ff,"Alpha test");
    draw(premultiplied);expect(pixel(3,3)==0x00220000,"PC98 additive");
    Parameters fog;fog.fog=1;fog.red=1;draw(3,fog);
    expect(pixel(3,0)==0xff0000ff,"fog");
    for (int mode=0;mode<10;++mode) {
        for (int point=0;point<2;++point) for (int u=0;u<3;++u) for (int v=0;v<3;++v) draw(mode,{},point!=0,u,v);
    }
    for (int depth=0;depth<3;++depth)
        pipeline.draw(d.Get(),c.Get(),image.view.Get(),quad,4,D3D11_PRIMITIVE_TOPOLOGY_LINESTRIP,3,true,1,1,depth);
    bool rejected=false;
    try { image.upload(d.Get(),c.Get(),2,2,rgba,15); } catch(const std::invalid_argument&) { rejected=true; }
    expect(rejected,"short RGBA");
    std::puts("D3D11 OK");
}
static void sound() {
    ComPtr<IXAudio2> engine;
    requireHR(XAudio2Create(engine.GetAddressOf(),0,XAUDIO2_DEFAULT_PROCESSOR),"XAudio2Create");
    IXAudio2MasteringVoice* master=nullptr;
    requireHR(engine->CreateMasteringVoice(&master),"CreateMasteringVoice");
    std::vector<int16_t> pcm(4800*2);
    Voice voice;voice.open(engine.Get(),master,48000);
    voice.playEffect(pcm,-1000,-400,true);voice.mix(-1000,400);
    Sleep(180);expect(voice.isPlaying(),"loop");
    voice.playEffect(pcm,0,0,false);
    Sleep(300);expect(!voice.isPlaying(),"stop");
    voice.close();voice.open(engine.Get(),master,48000);
    for (int i=0;i<12;++i) {
        expect(voice.queue(pcm.data(),pcm.size()*2),"queue");
        Sleep(100);
    }
    Sleep(300);expect(voice.getFreeBufferCount()==8,"drain");
    voice.close();master->DestroyVoice();
    std::puts("XAudio2 OK");
}
int main() {
    try {
        requireHR(CoInitializeEx(nullptr,COINIT_MULTITHREADED),"CoInitializeEx");
        graphics();sound();CoUninitialize();return 0;
    } catch(const std::exception& e) { std::fprintf(stderr,"%s\n",e.what());return 1; }
}
