// Clouds/2D Dynamic Clouds发行版DXBC的两遍颜色合成；图集每片有一像素repeat边界。
Texture2D texture0:register(t0);Texture2D texture1:register(t1);
SamplerState noise_sampler:register(s0);SamplerState sky_sampler:register(s1);
cbuffer user_data:register(b0){float4 user_data_0;float4 user_data_1;float4 user_data_2;float4 user_data_3;};
struct Input{float4 pos:SV_Position;float2 uv:TEXCOORD0;float4 color:COLOR0;};
float4 noise(float2 uv,int i){
    float2 tile=float2(i%3,i/3);
    return texture0.Sample(noise_sampler,(tile*1026+1+frac(float2(uv.x,1-uv.y))*1024)/float2(3078,2052));
}
float4 main(Input input):SV_Target{
    float2 uv=float2(input.uv.x,1-input.uv.y);
    float3 sky=texture1.Sample(sky_sampler,input.uv).rgb;
    float t=user_data_0.x;
    float3 stars=pow(noise(uv,4).a,60)*float3(3,3,4)*noise(uv+t*.1,4).a
        +pow(noise(uv+float2(.4,.6),4).a,60)*float3(4,4,3)*noise(uv+t*.15,4).a;
    float q=t/20*user_data_0.y;
    float4 n=0;
    [unroll]for(int i=0;i<4;++i)n+=noise(uv+float2(user_data_1[i],user_data_2[i])*q*(1+i*.5),i)*(.5/pow(2,i));
    n=(min(max(n,user_data_0.z),user_data_0.w)-user_data_0.z)/(user_data_0.w-user_data_0.z);
    float cloud=dot(max(n-float4(0,.2,.4,.6),0),float4(.25,.25,.25,.25));
    float3 rgb=(.8*(1-cloud)+cloud*sky)*user_data_3.rgb;
    float alpha=saturate(cloud*user_data_3.a*1.5);
    return float4(lerp(sky+stars,rgb,alpha),1);
}
