SamplerState screen_sampler : register(s4);
Texture2D screen_texture : register(t4);
cbuffer engine_data : register(b1) { float4 screen_texture_size; float4 viewport; };
cbuffer user_data : register(b0) { float4 user_data_0; float4 user_data_1; float4 user_data_2; float4 user_data_3; };
struct Input { float4 pos : SV_Position; float2 uv : TEXCOORD0; float4 color : COLOR0; };
bool inside(float2 p,float4 r) { return all(p>=r.xy)&&all(p<=r.zw); }
float4 main(Input input) : SV_Target
{
    float2 p=(input.uv*screen_texture_size.xy-viewport.xy)/(viewport.zw-viewport.xy);
    p.y=1-p.y;
    if(!(inside(p,user_data_0)||inside(p,user_data_1)||inside(p,user_data_2)||inside(p,user_data_3)))discard;
    return screen_texture.Sample(screen_sampler,input.uv);
}
