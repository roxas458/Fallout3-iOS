#include "TouchInput.h"
#include "input.h"
#include <math.h>
#include <string.h>

static int movement[4], actions[FO3_ACTION_COUNT], menuMode;
static double residualX,residualY;
static const int movementCodes[4]={0x11,0x1f,0x1e,0x20};
static const int menuCodes[4]={0xc8,0xd0,0xcb,0xcd}; // W S A D
static const int actionCodes[FO3_ACTION_COUNT]={0x12,0x39,0x13,0x1d,0x0f,0x2f,0x01,-1,-2};
static float bounded(float v,float limit) {
    return isfinite(v)?fmaxf(-limit,fminf(limit,v)):0;
}
static void setMovement(unsigned i,float magnitude) {
    int down=magnitude>(movement[i]?0.30f:0.45f);
    if (down!=movement[i]) { movement[i]=down; input_key(menuMode?menuCodes[i]:movementCodes[i],down); }
}
void fo3_touch_move(float x,float y) {
    x=bounded(x,1);y=bounded(y,1);
    setMovement(0,-y);setMovement(1,y);setMovement(2,-x);setMovement(3,x);
}
void fo3_touch_look(float dx,float dy,float sensitivity) {
    float scale=fmaxf(0.25f,fminf(4.0f,bounded(sensitivity,4)));
    residualX+=bounded(dx,512)*scale; residualY+=bounded(dy,512)*scale;
    int x=(int)residualX,y=(int)residualY;
    residualX-=x;residualY-=y;
    if (x||y) input_mouse_move(x,y);
}
void fo3_touch_action(FO3Action action,int pressed) {
    if ((unsigned)action>=FO3_ACTION_COUNT) return;
    pressed=!!pressed;
    if(actions[action]==pressed) return;
    actions[action]=pressed;
    int code=menuMode&&action==FO3_INTERACT?0x1c:actionCodes[action];
    if (code<0) input_mouse_button(-code-1,pressed);
    else input_key(code,pressed);
}
void fo3_touch_reset(void) {
    fo3_touch_move(0,0);
    for(unsigned i=0;i<FO3_ACTION_COUNT;i++) fo3_touch_action((FO3Action)i,0);
    residualX=residualY=0;
    input_discard_motion();
}
void fo3_touch_menu_mode(int enabled){
    if(menuMode!=!!enabled){fo3_touch_reset();menuMode=!!enabled;}
}
int fo3_touch_selftest(void) {
    uint8_t keys[256],buttons[8];int32_t x,y,z;
    int passed=0;
    fo3_touch_menu_mode(0);fo3_touch_reset();
    input_mouse_state(&x,&y,&z,buttons);
    fo3_touch_move(0.8f,-0.8f);input_keyboard_state(keys);
    passed+=!!(keys[0x11]&&keys[0x20]&&!keys[0x1f]&&!keys[0x1e]);
    fo3_touch_move(0.35f,0);input_keyboard_state(keys);
    passed+=!!(keys[0x20]&&!keys[0x11]);
    fo3_touch_move(0.1f,0);input_keyboard_state(keys);
    passed+=!keys[0x20];
    fo3_touch_look(0.6f,-0.6f,1);fo3_touch_look(0.6f,-0.6f,1);
    input_mouse_state(&x,&y,&z,buttons);passed+=(x==1&&y==-1);
    fo3_touch_action(FO3_INTERACT,1);fo3_touch_action(FO3_PRIMARY,1);
    input_keyboard_state(keys);input_mouse_buttons(buttons);passed+=!!(keys[0x12]&&buttons[0]);
    fo3_touch_reset();input_keyboard_state(keys);input_mouse_buttons(buttons);
    passed+=!keys[0x12]&&!buttons[0];
    uint32_t ofs,data;
    for(int dev=0;dev<2;dev++)while(input_pop_event(dev,&ofs,&data,-1)){}
    return passed;
}
