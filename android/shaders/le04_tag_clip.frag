// 四行词条共享的原作擦入/擦除边界，坐标为屏幕左下原点。
precision highp float;
uniform sampler2D u_texture;
uniform vec4 SCREENSIZE;
uniform vec4 VIEWPORT;
uniform vec4 user_data_0;
uniform vec4 user_data_1;
uniform vec4 user_data_2;
uniform vec4 user_data_3;
varying vec2 v_texCoord;
bool inside(vec2 p,vec4 r){return all(greaterThanEqual(p,r.xy))&&all(lessThanEqual(p,r.zw));}
void main(){
    vec2 p=(v_texCoord*SCREENSIZE.zw-VIEWPORT.xy)/(VIEWPORT.zw-VIEWPORT.xy);
    if(!(inside(p,user_data_0)||inside(p,user_data_1)||inside(p,user_data_2)||inside(p,user_data_3)))discard;
    gl_FragColor=texture2D(u_texture,v_texCoord);
}
