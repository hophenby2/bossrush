#pragma once
// TH16 和 PC-98 共用 Sub 当前的投影、视口和渲染目标。只在本次提交内改变管线状态。
#include <d3d11.h>
#include <d3dcompiler.h>
#include <wrl/client.h>
#include <cstdint>
#include <cstring>
#include <stdexcept>
#include <string>

namespace luastg::six {
using Microsoft::WRL::ComPtr;
inline void requireHR(HRESULT hr, const char* where) {
    if (FAILED(hr)) throw std::runtime_error(std::string(where)+" HRESULT="+std::to_string(hr));
}
struct Vertex {
    float x,y,z,u,v;
    uint8_t r,g,b,a;
};
struct Parameters {
    float nearZ=0, farZ=1, fog=0, test=1;
    float red=0, green=0, blue=0, unused=0;
};
static constexpr char shader[]=R"(
cbuffer Camera : register(b0) { float4x4 view_proj; };
cbuffer State : register(b1) { float4 options; float4 fogColor; };
Texture2D image : register(t0);
SamplerState imageSampler : register(s0);
struct Input { float3 pos:POSITION; float2 uv:TEXCOORD0; float4 color:COLOR0; };
struct Output { float4 pos:SV_POSITION; float2 uv:TEXCOORD0; float4 color:COLOR0; float fog:TEXCOORD1; };
Output vs_main(Input v) {
    Output o;
    o.pos=mul(view_proj,float4(v.pos,1));
    o.uv=v.uv;
    o.color=v.color;
    o.fog=options.z>0 ? saturate((options.y-o.pos.w)/(options.y-options.x)) : 1;
    return o;
}
float4 ps_main(Output v):SV_TARGET {
    float4 color=image.Sample(imageSampler,v.uv)*v.color;
    if (options.w>0) clip(color.a-1.0/255.0);
    color.rgb=lerp(fogColor.rgb,color.rgb,v.fog);
    return color;
}
)";

struct Pixels {
    ComPtr<ID3D11Texture2D> texture;
    ComPtr<ID3D11ShaderResourceView> view;
    UINT width{},height{};
    void upload(ID3D11Device* device, ID3D11DeviceContext* ctx, UINT w, UINT h, const void* rgba, size_t bytes) {
        if (!w || !h || w>16384 || h>16384 || bytes!=size_t(w)*h*4)
            throw std::invalid_argument("PC-98 RGBA 长度或尺寸不符");
        ComPtr<ID3D11Device> owner;
        if (texture) texture->GetDevice(owner.GetAddressOf());
        if (owner.Get()!=device || width!=w || height!=h || !view) {
            D3D11_TEXTURE2D_DESC desc{};
            desc.Width=w;desc.Height=h;desc.MipLevels=desc.ArraySize=desc.SampleDesc.Count=1;
            desc.Format=DXGI_FORMAT_R8G8B8A8_UNORM;
            desc.BindFlags=D3D11_BIND_SHADER_RESOURCE;
            requireHR(device->CreateTexture2D(&desc,nullptr,texture.ReleaseAndGetAddressOf()),"PC-98 CreateTexture2D");
            requireHR(device->CreateShaderResourceView(texture.Get(),nullptr,view.ReleaseAndGetAddressOf()),"PC-98 CreateShaderResourceView");
            width=w;height=h;
        }
        ctx->UpdateSubresource(texture.Get(),0,nullptr,rgba,w*4,0);
    }
};

// 0..9 对应 464F10。第 10 项用于战记预乘画面，保留 Alpha 为零时的加法光。
constexpr int premultiplied=10;
class Pipeline {
    ComPtr<ID3D11Device> owner;
    ComPtr<ID3D11VertexShader> vs;
    ComPtr<ID3D11PixelShader> ps;
    ComPtr<ID3D11InputLayout> layout;
    ComPtr<ID3D11Buffer> constants,vertices;
    ComPtr<ID3D11SamplerState> samplers[2][3][3];
    ComPtr<ID3D11BlendState> blends[11];
    ComPtr<ID3D11DepthStencilState> depths[3];
    ComPtr<ID3D11RasterizerState> raster;
    UINT capacity=0;
    void init(ID3D11Device* d) {
        auto compile=[](const char* entry,const char* profile) {
            ComPtr<ID3DBlob> result,error;
            HRESULT hr=D3DCompile(shader,sizeof(shader)-1,"BossRush.Original16",nullptr,nullptr,entry,profile,
                D3DCOMPILE_ENABLE_STRICTNESS|D3DCOMPILE_OPTIMIZATION_LEVEL3,0,result.GetAddressOf(),error.GetAddressOf());
            if (FAILED(hr) && error) throw std::runtime_error(static_cast<const char*>(error->GetBufferPointer()));
            requireHR(hr,"D3DCompile");
            return result;
        };
        auto v=compile("vs_main","vs_4_0"),p=compile("ps_main","ps_4_0");
        requireHR(d->CreateVertexShader(v->GetBufferPointer(),v->GetBufferSize(),nullptr,vs.GetAddressOf()),"CreateVertexShader");
        requireHR(d->CreatePixelShader(p->GetBufferPointer(),p->GetBufferSize(),nullptr,ps.GetAddressOf()),"CreatePixelShader");
        D3D11_INPUT_ELEMENT_DESC fields[]={
            {"POSITION",0,DXGI_FORMAT_R32G32B32_FLOAT,0,0,D3D11_INPUT_PER_VERTEX_DATA,0},
            {"TEXCOORD",0,DXGI_FORMAT_R32G32_FLOAT,0,12,D3D11_INPUT_PER_VERTEX_DATA,0},
            {"COLOR",0,DXGI_FORMAT_R8G8B8A8_UNORM,0,20,D3D11_INPUT_PER_VERTEX_DATA,0}
        };
        requireHR(d->CreateInputLayout(fields,3,v->GetBufferPointer(),v->GetBufferSize(),layout.GetAddressOf()),"CreateInputLayout");
        D3D11_BUFFER_DESC cb{};
        cb.ByteWidth=sizeof(Parameters);cb.BindFlags=D3D11_BIND_CONSTANT_BUFFER;
        requireHR(d->CreateBuffer(&cb,nullptr,constants.GetAddressOf()),"CreateBuffer");
        D3D11_RASTERIZER_DESC rs{};
        rs.FillMode=D3D11_FILL_SOLID;rs.CullMode=D3D11_CULL_NONE;rs.DepthClipEnable=rs.ScissorEnable=TRUE;
        requireHR(d->CreateRasterizerState(&rs,raster.GetAddressOf()),"CreateRasterizerState");
        for (int i=0;i<3;++i) {
            D3D11_DEPTH_STENCIL_DESC ds{};
            ds.DepthEnable=i!=0;ds.DepthWriteMask=i==2 ? D3D11_DEPTH_WRITE_MASK_ALL:D3D11_DEPTH_WRITE_MASK_ZERO;
            ds.DepthFunc=D3D11_COMPARISON_LESS_EQUAL;
            requireHR(d->CreateDepthStencilState(&ds,depths[i].GetAddressOf()),"CreateDepthStencilState");
        }
        struct Blend { D3D11_BLEND src,dst; D3D11_BLEND_OP op=D3D11_BLEND_OP_ADD; };
        constexpr Blend modes[]={
            {D3D11_BLEND_SRC_ALPHA,D3D11_BLEND_INV_SRC_ALPHA},
            {D3D11_BLEND_SRC_ALPHA,D3D11_BLEND_ONE},
            {D3D11_BLEND_SRC_ALPHA,D3D11_BLEND_ONE,D3D11_BLEND_OP_REV_SUBTRACT},
            {D3D11_BLEND_ONE,D3D11_BLEND_ZERO},
            {D3D11_BLEND_INV_DEST_COLOR,D3D11_BLEND_INV_SRC_COLOR},
            {D3D11_BLEND_DEST_COLOR,D3D11_BLEND_ZERO},
            {D3D11_BLEND_INV_SRC_COLOR,D3D11_BLEND_INV_SRC_ALPHA},
            {D3D11_BLEND_DEST_ALPHA,D3D11_BLEND_INV_DEST_ALPHA},
            {D3D11_BLEND_SRC_ALPHA,D3D11_BLEND_ONE,D3D11_BLEND_OP_MIN},
            {D3D11_BLEND_SRC_ALPHA,D3D11_BLEND_ONE,D3D11_BLEND_OP_MAX},
            {D3D11_BLEND_ONE,D3D11_BLEND_INV_SRC_ALPHA}
        };
        auto alpha=[](D3D11_BLEND f) {
            switch (f) {
                case D3D11_BLEND_INV_DEST_COLOR: return D3D11_BLEND_INV_DEST_ALPHA;
                case D3D11_BLEND_INV_SRC_COLOR: return D3D11_BLEND_INV_SRC_ALPHA;
                case D3D11_BLEND_DEST_COLOR: return D3D11_BLEND_DEST_ALPHA;
                default: return f;
            }
        };
        for (int i=0;i<=premultiplied;++i) {
            D3D11_BLEND_DESC desc{};auto& target=desc.RenderTarget[0];
            target.BlendEnable=TRUE;target.RenderTargetWriteMask=D3D11_COLOR_WRITE_ENABLE_ALL;
            target.SrcBlend=modes[i].src;target.DestBlend=modes[i].dst;
            target.SrcBlendAlpha=alpha(target.SrcBlend);target.DestBlendAlpha=alpha(target.DestBlend);
            target.BlendOp=target.BlendOpAlpha=modes[i].op;
            requireHR(d->CreateBlendState(&desc,blends[i].GetAddressOf()),"CreateBlendState");
        }
        owner=d;
    }
public:
    void draw(ID3D11Device* d,ID3D11DeviceContext* c,ID3D11ShaderResourceView* image,
              const Vertex* data,UINT count,D3D11_PRIMITIVE_TOPOLOGY kind,int mode,bool point,
              int u,int v,int depth,Parameters params={}) {
        if (!image || mode<0 || mode>premultiplied || u<0 || u>2 || v<0 || v>2 || depth<0 || depth>2 || count>196608)
            throw std::invalid_argument("原作渲染参数越界");
        if (!count) return;
        if (owner.Get()!=d) { *this=Pipeline{};init(d); }
        auto& sampler=samplers[point][u][v];
        if (!sampler) {
            constexpr D3D11_TEXTURE_ADDRESS_MODE addresses[]={D3D11_TEXTURE_ADDRESS_WRAP,D3D11_TEXTURE_ADDRESS_CLAMP,D3D11_TEXTURE_ADDRESS_MIRROR};
            D3D11_SAMPLER_DESC s{};
            s.Filter=point ? D3D11_FILTER_MIN_MAG_MIP_POINT : D3D11_FILTER_MIN_MAG_LINEAR_MIP_POINT;
            s.AddressU=addresses[u];s.AddressV=addresses[v];s.AddressW=D3D11_TEXTURE_ADDRESS_CLAMP;
            s.ComparisonFunc=D3D11_COMPARISON_NEVER;s.MaxAnisotropy=1;
            requireHR(d->CreateSamplerState(&s,sampler.GetAddressOf()),"CreateSamplerState");
        }
        if (count>capacity) {
            D3D11_BUFFER_DESC buf{};
            UINT next=count<256 ? 256:count;
            buf.ByteWidth=next*UINT(sizeof(Vertex));buf.Usage=D3D11_USAGE_DYNAMIC;
            buf.BindFlags=D3D11_BIND_VERTEX_BUFFER;buf.CPUAccessFlags=D3D11_CPU_ACCESS_WRITE;
            ComPtr<ID3D11Buffer> buffer;
            requireHR(d->CreateBuffer(&buf,nullptr,buffer.GetAddressOf()),"CreateBuffer");
            vertices=buffer;capacity=next;
        }
        D3D11_MAPPED_SUBRESOURCE mapped{};
        requireHR(c->Map(vertices.Get(),0,D3D11_MAP_WRITE_DISCARD,0,&mapped),"Map");
        std::memcpy(mapped.pData,data,count*sizeof(Vertex));c->Unmap(vertices.Get(),0);
        params.test=mode==3 || mode==premultiplied ? 0.f:1.f;
        c->UpdateSubresource(constants.Get(),0,nullptr,&params,0,0);
        UINT stride=sizeof(Vertex),offset=0;
        c->IASetInputLayout(layout.Get());c->IASetPrimitiveTopology(kind);
        c->IASetVertexBuffers(0,1,vertices.GetAddressOf(),&stride,&offset);
        c->VSSetShader(vs.Get(),nullptr,0);c->PSSetShader(ps.Get(),nullptr,0);
        c->VSSetConstantBuffers(1,1,constants.GetAddressOf());c->PSSetConstantBuffers(1,1,constants.GetAddressOf());
        c->PSSetShaderResources(0,1,&image);c->PSSetSamplers(0,1,sampler.GetAddressOf());
        c->OMSetBlendState(blends[mode].Get(),nullptr,0xffffffff);
        c->OMSetDepthStencilState(depths[depth].Get(),0);c->RSSetState(raster.Get());
        c->Draw(count,0);
    }
};
}
