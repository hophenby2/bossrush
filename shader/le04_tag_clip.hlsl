SamplerState screen_sampler : register(s4);
Texture2D screen_texture : register(t4);
SamplerState text_sampler : register(s0);
Texture2D texture0 : register(t0);
cbuffer engine_data : register(b1) { float4 screen_texture_size; float4 viewport; };
cbuffer user_data : register(b0) {
    float4 user_data_0; float4 user_data_1; float4 user_data_2; float4 user_data_3;
    float4 user_data_4; float4 user_data_5; float4 user_data_6; float4 user_data_7;
};
struct Input { float4 pos : SV_Position; float2 uv : TEXCOORD0; float4 color : COLOR0; };
bool inside(float2 p,float4 r) { return all(p>=r.xy)&&all(p<=r.zw); }
float4 main(Input input) : SV_Target
{
    float2 p=(input.uv*screen_texture_size.xy-viewport.xy)/(viewport.zw-viewport.xy);
    p.y=1-p.y;
    float3 tint;
    if(inside(p,user_data_0))tint=user_data_4.rgb;
    else if(inside(p,user_data_1))tint=user_data_5.rgb;
    else if(inside(p,user_data_2))tint=user_data_6.rgb;
    else if(inside(p,user_data_3))tint=user_data_7.rgb;
    else discard;
    float4 source=screen_texture.Sample(screen_sampler,input.uv);
    // 只按底图明度染色，白字和黑色描边从独立文字层覆盖。
    float value=max(source.r,max(source.g,source.b));
    float4 text=texture0.Sample(text_sampler,input.uv);
    return float4(text.rgb+value*tint*(1-text.a),text.a+source.a*(1-text.a));
}
