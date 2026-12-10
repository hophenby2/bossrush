// TH16 SupervisorSetup：ALPHAREF=1、GREATEREQUAL；像素颜色保留直通RGBA。
precision highp float;
precision highp sampler2D;
#if __VERSION__ >= 300
layout(binding=2) uniform sampler2D u_texture;
layout(location=0) in highp vec4 v_fragmentColor;
layout(location=1) in highp vec2 v_texCoord;
layout(location=0) out vec4 cc_FragColor;
#else
uniform sampler2D u_texture;
varying highp vec4 v_fragmentColor;
varying highp vec2 v_texCoord;
#endif
void main() {
#if __VERSION__ >= 300
    vec4 color = texture(u_texture, v_texCoord) * v_fragmentColor;
#else
    vec4 color = texture2D(u_texture, v_texCoord) * v_fragmentColor;
#endif
    if (color.a < (1.0 / 255.0)) discard;
#if __VERSION__ >= 300
    cc_FragColor = color;
#else
    gl_FragColor = color;
#endif
}
