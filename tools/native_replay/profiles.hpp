#pragma once
#ifndef NATIVE_GAME
#error NATIVE_GAME must identify a verified executable
#endif
struct NativeFrame {int counter,stage,state,spell,bonus;unsigned input,flags,rng;float x,y;};
