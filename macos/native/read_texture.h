#pragma once
#include "cocos2d.h"
bool bossrushMacReadTexture(cocos2d::Texture2D*,size_t,size_t,size_t,size_t,bool,cocos2d::Image*);
struct GLFWwindow;
GLFWwindow* bossrushMacGetWindow();
void bossrushMacSyncDisplay(int&,int&);
