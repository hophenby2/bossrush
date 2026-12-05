// 与Windows的三个画面分支一致；整屏合成时按屏幕归一化，矩形边界从世界坐标投影。
precision highp float;
uniform sampler2D u_texture;
uniform vec4 SCREENSIZE;
uniform vec4 VIEWPORT;
uniform vec4 user_data_0;
uniform vec4 user_data_1;
varying vec2 v_texCoord;
void main() {
    vec4 c=texture2D(u_texture,v_texCoord);
    // Metal转换器把输出改为函数返回值，避免void提前return生成无返回值的MSL。
    vec4 result;
    if(user_data_1.x>1.5){
        float coverage=clamp(max(c.r,max(c.g,c.b)),0.0,1.0);
        // 与Sub后处理相同，输出预乘颜色；透明处不得留下白色RGB。
        result=vec4(vec3(user_data_1.y*coverage),coverage);
    }else if(user_data_1.x<.5){
        result=vec4(c.rgb,1.0);
    }else{
        vec2 p=(v_texCoord*SCREENSIZE.zw-VIEWPORT.xy)/(VIEWPORT.zw-VIEWPORT.xy);
        bool inside=all(greaterThanEqual(p,user_data_0.xy))&&all(lessThanEqual(p,user_data_0.zw));
        result=vec4(inside?vec3(1.0)-c.rgb:c.rgb,1.0);
    }
    gl_FragColor=result;
}
