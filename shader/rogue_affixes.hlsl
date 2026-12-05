// 0：完整场景；1：矩形区域反色；2：弹层黑白化，y指定颜色，亮度保留轮廓和弹雾透明度。
SamplerState screen_sampler : register(s4);
Texture2D screen_texture : register(t4);
cbuffer engine_data : register(b1) { float4 screen_texture_size; float4 viewport; };
cbuffer user_data : register(b0) { float4 user_data_0; float4 user_data_1; };
struct Input { float4 pos : SV_Position; float2 uv : TEXCOORD0; float4 color : COLOR0; };
float4 main(Input input) : SV_Target
{
    float4 c=screen_texture.Sample(screen_sampler,input.uv);
    if(user_data_1.x>1.5) {
        float coverage=saturate(max(c.r,max(c.g,c.b)));
        // 后处理以ONE混合源RGB；白色同样必须乘轮廓透明度，空白区域才能保持透明。
        return float4(user_data_1.yyy*coverage,coverage);
    }
    if(user_data_1.x<.5) return float4(c.rgb,1);
    float2 p=(input.uv*screen_texture_size.xy-viewport.xy)/(viewport.zw-viewport.xy);
    p.y=1-p.y; // D3D的纹理/视口原点在左上，词条边界采用屏幕左下原点。
    bool inside=all(p>=user_data_0.xy)&&all(p<=user_data_0.zw);
    return float4(inside?1-c.rgb:c.rgb,1);
}
