// 原作线性顶点雾；透明度测试在雾混色前执行，alpha不参与雾插值。
precision highp float;
precision highp sampler2D;
#if __VERSION__ >= 300
layout(std140, binding=1) uniform FSBlock {
    vec4 u_fogColor;
    float u_alphaTest;
};
layout(binding=2) uniform sampler2D u_texture;
layout(location=0) in highp vec4 v_fragmentColor;
layout(location=1) in highp vec2 v_texCoord;
layout(location=2) in highp float v_fogFactor;
layout(location=0) out vec4 cc_FragColor;
#else
uniform sampler2D u_texture;
uniform vec4 u_fogColor;
uniform float u_alphaTest;
varying highp vec4 v_fragmentColor;
varying highp vec2 v_texCoord;
varying highp float v_fogFactor;
#endif
void main() {
#if __VERSION__ >= 300
    vec4 color = texture(u_texture, v_texCoord) * v_fragmentColor;
#else
    vec4 color = texture2D(u_texture, v_texCoord) * v_fragmentColor;
#endif
    if (u_alphaTest > 0.5 && color.a < (1.0 / 255.0)) discard;
    color.rgb = mix(u_fogColor.rgb, color.rgb, v_fogFactor);
#if __VERSION__ >= 300
    cc_FragColor = color;
#else
    gl_FragColor = color;
#endif
}
