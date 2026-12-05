// 与发行版及Windows的动态天空取样、星点和云阈值一致。
precision highp float;
uniform sampler2D u_texture;
uniform sampler2D texture0;
uniform sampler2D texture1;
uniform vec4 user_data_0;
uniform vec4 user_data_1;
uniform vec4 user_data_2;
uniform vec4 user_data_3;
varying vec2 v_texCoord;
vec4 noiseSample(vec2 uv,int i){
    vec2 tile=vec2(float(i-i/3*3),float(i/3));
    return texture2D(texture0,(tile*1026.0+1.0+fract(vec2(uv.x,1.0-uv.y))*1024.0)/vec2(3078.0,2052.0));
}
void main(){
    vec2 uv=vec2(v_texCoord.x,1.0-v_texCoord.y);
    vec3 sky=texture2D(texture1,v_texCoord).rgb;
    float t=user_data_0.x;
    vec3 stars=pow(noiseSample(uv,4).a,60.0)*vec3(3.0,3.0,4.0)*noiseSample(uv+t*.1,4).a
        +pow(noiseSample(uv+vec2(.4,.6),4).a,60.0)*vec3(4.0,4.0,3.0)*noiseSample(uv+t*.15,4).a;
    float q=t/20.0*user_data_0.y;
    vec4 n=vec4(0.0);
    for(int i=0;i<4;++i)n+=noiseSample(uv+vec2(user_data_1[i],user_data_2[i])*q*(1.0+float(i)*.5),i)*(.5/pow(2.0,float(i)));
    n=(min(max(n,user_data_0.z),user_data_0.w)-user_data_0.z)/(user_data_0.w-user_data_0.z);
    float cloud=dot(max(n-vec4(0.0,.2,.4,.6),vec4(0.0)),vec4(.25));
    vec3 rgb=(.8*(1.0-cloud)+cloud*sky)*user_data_3.rgb;
    float alpha=clamp(cloud*user_data_3.a*1.5,0.0,1.0);
    gl_FragColor=vec4(mix(sky+stars,rgb,alpha),1.0);
}
