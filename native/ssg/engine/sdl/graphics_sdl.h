#pragma once
#include "engine/graphics_backend.h"

// 保留原绘制函数的调用顺序，提交到宿主的纹理和顶点接口。
class GRAPHICS_GEOMETRY_SDL : public GRAPHICS_GEOMETRY {
public:
    void Lock() final {}
    void Unlock() final {}
    void SetColor(RGB216) final;
    void SetAlphaNorm(uint8_t) final;
    void SetAlphaOne() final;
    void DrawLine(int, int, int, int) final;
    void DrawBox(int, int, int, int) final;
    void DrawBoxA(int, int, int, int) final;
    void DrawTriangleFan(VERTEX_XY_SPAN<>) final;
    void DrawLineStrip(VERTEX_XY_SPAN<>);
    void DrawTriangles(TRIANGLE_PRIMITIVE, VERTEX_XY_SPAN<>, VERTEX_RGBA_SPAN<> = {});
    void DrawTrianglesA(TRIANGLE_PRIMITIVE, VERTEX_XY_SPAN<>, VERTEX_RGBA_SPAN<> = {});
    void DrawGrdLineEx(int, int, RGB, int, RGB);
    void DrawPoint(WINDOW_POINT);
    void DrawHLine(int, int, int);
};
extern GRAPHICS_GEOMETRY_SDL GrpGeomSDL;
#define GrpGeom (&GrpGeomSDL)
inline GRAPHICS_GEOMETRY_SDL* GrpGeom_Poly() { return &GrpGeomSDL; }
inline GRAPHICS_GEOMETRY_SDL* GrpGeom_FB() { return nullptr; }
