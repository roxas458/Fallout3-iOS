#pragma once
#include <stdint.h>
typedef enum {
    FO3_INTERACT, FO3_JUMP, FO3_RELOAD, FO3_CROUCH,
    FO3_PIPBOY, FO3_VATS, FO3_PAUSE, FO3_PRIMARY, FO3_SECONDARY,
    FO3_ACTION_COUNT
} FO3Action;
// Single UI-thread producer. The upstream input API serializes consumer reads.
void fo3_touch_move(float x,float y);
void fo3_touch_look(float dx,float dy,float sensitivity);
void fo3_touch_action(FO3Action action,int pressed);
void fo3_touch_reset(void);
int fo3_touch_selftest(void);

// Switch to arrow keys and Enter for menu navigation, releasing previous controls.
void fo3_touch_menu_mode(int enabled);
