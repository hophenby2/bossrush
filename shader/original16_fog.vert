// 使用一致的highp接口，避免Metal将既有Fog_Liner的雾插值量编译为half。
precision highp float;
#if __VERSION__ >= 300
layout(location=0) in vec4 a_position;
layout(location=1) in vec4 a_color;
layout(location=2) in vec2 a_texCoord;
layout(std140, binding=0) uniform VSBlock {
    mat4 u_MVPMatrix;
    float u_fogStart;
    float u_fogEnd;
};
layout(location=0) out highp vec4 v_fragmentColor;
layout(location=1) out highp vec2 v_texCoord;
layout(location=2) out highp float v_fogFactor;
#else
attribute vec4 a_position;
attribute vec4 a_color;
attribute vec2 a_texCoord;
uniform mat4 u_MVPMatrix;
uniform float u_fogStart;
uniform float u_fogEnd;
varying highp vec4 v_fragmentColor;
varying highp vec2 v_texCoord;
varying highp float v_fogFactor;
#endif
void main() {
    gl_Position = u_MVPMatrix * a_position;
    v_fragmentColor = a_color;
    v_texCoord = a_texCoord;
    v_fogFactor = clamp((u_fogEnd - gl_Position.w) / (u_fogEnd - u_fogStart), 0.0, 1.0);
}
