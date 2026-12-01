// 与Windows的三个画面分支一致；整屏合成时按屏幕归一化，方形边界从世界坐标投影。
precision highp float;
uniform sampler2D u_texture;
uniform vec4 SCREENSIZE;
uniform vec4 VIEWPORT;
uniform vec4 user_data_0;
uniform vec4 user_data_1;
varying vec2 v_texCoord;
void main() {
    vec4 c=texture2D(u_texture,v_texCoord);
    if(user_data_1.x>1.5){gl_FragColor=vec4(0.0,0.0,0.0,clamp(max(c.r,max(c.g,c.b)),0.0,1.0));return;}
    if(user_data_1.x<.5){gl_FragColor=vec4(c.rgb,1.0);return;}
    vec2 p=(v_texCoord*SCREENSIZE.zw-VIEWPORT.xy)/(VIEWPORT.zw-VIEWPORT.xy);
    bool inside=all(greaterThanEqual(p,user_data_0.xy))&&all(lessThanEqual(p,user_data_0.zw));
    gl_FragColor=vec4(inside?vec3(1.0)-c.rgb:c.rgb,1.0);
}
