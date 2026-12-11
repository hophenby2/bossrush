#include "std.hpp"
#include "bridge.h"
#include "hatoyama/engine/graphics_backend.h"

GRAPHICS_GEOMETRY_SDL GrpGeomSDL;
std::vector<BRSSG_DRAW> BRSSG_Draws;
int BRSSG_Layer = 0;
int BRSSG_EnemyTexture = 1;
static uint32_t color = 0xffffffff;
static int alpha = 255, additive = 0;
static int clip[4] = {128, 0, 512, 480};

static uint32_t rgba(int r, int g, int b, int a) {
    return (uint32_t(a) << 24) | (uint32_t(r) << 16) | (uint32_t(g) << 8) | uint32_t(b);
}
static BRSSG_DRAW& command(int kind, int blend = 0) {
    auto& c = BRSSG_Draws.emplace_back();
    c.kind = kind; c.layer = BRSSG_Layer; c.blend = blend;
    std::copy(std::begin(clip), std::end(clip), c.clip);
    return c;
}
void GrpBackend_SetClip(const WINDOW_LTRB& r) {
    clip[0] = r.left; clip[1] = r.top; clip[2] = r.right; clip[3] = r.bottom;
}
void GrpBackend_Clear(uint8_t,RGB col) {
    const auto old=color;color=rgba(col.r,col.g,col.b,255);
    GrpGeomSDL.DrawBox(128,0,512,480);color=old;
}
bool GrpSurface_Blit(WINDOW_POINT p, SURFACE_ID sid, const PIXEL_LTRB& r) {
    float l = p.x, t = p.y, rr = l + r.right - r.left, bb = t + r.bottom - r.top;
    if(rr <= clip[0] || l >= clip[2] || bb <= clip[1] || t >= clip[3]) return false;
    auto& c = command(0);
    c.texture = int(sid);
    if(sid == SURFACE_ID::ENEMY) c.texture = BRSSG_EnemyTexture;
    else if(sid == SURFACE_ID::MAPCHIP) c.texture = 100;
    else if(sid == SURFACE_ID::BOMBER) c.texture = 26;
    c.uv[0] = r.left; c.uv[1] = r.top; c.uv[2] = r.right; c.uv[3] = r.bottom;
    if(l < clip[0]) { c.uv[0] += clip[0] - l; l = clip[0]; }
    if(t < clip[1]) { c.uv[1] += clip[1] - t; t = clip[1]; }
    if(rr > clip[2]) { c.uv[2] -= rr - clip[2]; rr = clip[2]; }
    if(bb > clip[3]) { c.uv[3] -= bb - clip[3]; bb = clip[3]; }
    c.vertex[0] = {l,t,0xffffffff}; c.vertex[1] = {rr,t,0xffffffff};
    c.vertex[2] = {rr,bb,0xffffffff}; c.vertex[3] = {l,bb,0xffffffff};
    return true;
}
void GRAPHICS_GEOMETRY_SDL::SetColor(RGB216 c) {
    color = rgba(c.r * 50, c.g * 50, c.b * 50, 255);
}
void GRAPHICS_GEOMETRY_SDL::SetAlphaNorm(uint8_t a) { alpha = a; additive = 0; }
void GRAPHICS_GEOMETRY_SDL::SetAlphaOne() { alpha = 255; additive = 1; }
void GRAPHICS_GEOMETRY_SDL::DrawLine(int x, int y, int xx, int yy) {
    auto& c = command(1);
    c.vertex[0] = {float(x),float(y),color}; c.vertex[1] = {float(xx),float(yy),color};
}
void GRAPHICS_GEOMETRY_SDL::DrawLineStrip(VERTEX_XY_SPAN<> v) {
    for(size_t i = 1; i < v.size(); ++i) DrawLine(v[i-1].x,v[i-1].y,v[i].x,v[i].y);
}
static void triangles(TRIANGLE_PRIMITIVE mode, VERTEX_XY_SPAN<> v, VERTEX_RGBA_SPAN<> cols, bool a) {
    for(size_t i = 2; i < v.size(); ++i) {
        const size_t ids[3] = {mode == TRIANGLE_PRIMITIVE::FAN ? 0 : i-2, i-1, i};
        auto& c = command(2, a ? additive + 1 : 0);
        for(int j=0; j<3; ++j) {
            uint32_t col = a ? ((color & 0xffffff) | (uint32_t(alpha) << 24)) : color;
            if(!cols.empty()) { const auto& cc=cols[ids[j]]; col=rgba(cc.r*255,cc.g*255,cc.b*255,cc.a*255); }
            c.vertex[j] = {v[ids[j]].x,v[ids[j]].y,col};
        }
        c.vertex[3] = c.vertex[2];
    }
}
void GRAPHICS_GEOMETRY_SDL::DrawTriangles(TRIANGLE_PRIMITIVE m, VERTEX_XY_SPAN<> v, VERTEX_RGBA_SPAN<> c) { triangles(m,v,c,false); }
void GRAPHICS_GEOMETRY_SDL::DrawTrianglesA(TRIANGLE_PRIMITIVE m, VERTEX_XY_SPAN<> v, VERTEX_RGBA_SPAN<> c) { triangles(m,v,c,true); }
void GRAPHICS_GEOMETRY_SDL::DrawTriangleFan(VERTEX_XY_SPAN<> v) { triangles(TRIANGLE_PRIMITIVE::FAN,v,{},false); }
void GRAPHICS_GEOMETRY_SDL::DrawBox(int l,int t,int r,int b) {
    const VERTEX_XY v[]={{float(l),float(t)},{float(r),float(t)},{float(r),float(b)},{float(l),float(b)}};
    triangles(TRIANGLE_PRIMITIVE::FAN,v,{},false);
}
void GRAPHICS_GEOMETRY_SDL::DrawBoxA(int l,int t,int r,int b) {
    const VERTEX_XY v[]={{float(l),float(t)},{float(r),float(t)},{float(r),float(b)},{float(l),float(b)}};
    triangles(TRIANGLE_PRIMITIVE::FAN,v,{},true);
}
void GRAPHICS_GEOMETRY_SDL::DrawGrdLineEx(int x,int y,RGB a,int yy,RGB b) {
    auto& c=command(1);
    c.vertex[0]={float(x),float(y),rgba(a.r,a.g,a.b,255)};
    c.vertex[1]={float(x),float(yy),rgba(b.r,b.g,b.b,255)};
}
void GRAPHICS_GEOMETRY_SDL::DrawPoint(WINDOW_POINT p) { DrawLine(p.x,p.y,p.x,p.y); }
void GRAPHICS_GEOMETRY_SDL::DrawHLine(int x,int xx,int y) { DrawLine(x,y,xx,y); }
