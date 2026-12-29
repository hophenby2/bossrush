// Compile the shared stage host against the ph3sx compiler and VM, in a separate namespace.
#define BR_PH3SX 1
#define bsm sapphire
#define BRBSM_Open BRSP_Open
#define BRBSM_Start BRSP_Start
#define BRBSM_Step BRSP_Step
#define BRBSM_Read BRSP_Read
#define BRBSM_Targets BRSP_Targets
#define BRBSM_Render BRSP_Render
#define BRBSM_Sound BRSP_Sound
#define BRBSM_Hit BRSP_Hit
#define BRBSM_Cancel BRSP_Cancel
#define BRBSM_Modifier BRSP_Modifier
#define BRBSM_Stop BRSP_Stop
#include "script.cpp"
#include "api.cpp"
#include "world.cpp"
#include "bridge.cpp"
