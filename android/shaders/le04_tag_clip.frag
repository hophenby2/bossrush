// 四行词条共享的原作擦入/擦除边界，坐标为屏幕左下原点。
precision highp float;
uniform sampler2D u_texture;
uniform sampler2D texture0;
uniform vec4 SCREENSIZE;
uniform vec4 VIEWPORT;
uniform vec4 user_data_0;
uniform vec4 user_data_1;
uniform vec4 user_data_2;
uniform vec4 user_data_3;
uniform vec4 user_data_4;
uniform vec4 user_data_5;
uniform vec4 user_data_6;
uniform vec4 user_data_7;
varying vec2 v_texCoord;
bool inside(vec2 p,vec4 r){return all(greaterThanEqual(p,r.xy))&&all(lessThanEqual(p,r.zw));}
void main(){
    vec2 p=(v_texCoord*SCREENSIZE.zw-VIEWPORT.xy)/(VIEWPORT.zw-VIEWPORT.xy);
    if(user_data_4.w>.5)p.y=1.0-p.y;
    vec3 tint;
    if(inside(p,user_data_0))tint=user_data_4.rgb;
    else if(inside(p,user_data_1))tint=user_data_5.rgb;
    else if(inside(p,user_data_2))tint=user_data_6.rgb;
    else if(inside(p,user_data_3))tint=user_data_7.rgb;
    else discard;
    vec4 source=texture2D(u_texture,v_texCoord);
    float value=max(source.r,max(source.g,source.b));
    vec4 text=texture2D(texture0,v_texCoord);
    gl_FragColor=vec4(text.rgb+value*tint*(1.0-text.a),text.a+source.a*(1.0-text.a));
}
