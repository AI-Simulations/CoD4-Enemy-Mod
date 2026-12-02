// The game's menu structures (32-bit), as far as the mod needs them.
#pragma once
namespace ui {
struct Rect { float x, y, w, h; int horzAlign, vertAlign; };
struct Window {
    const char* name; Rect rect, rectClient; const char* group;
    int style, border, ownerDraw, ownerDrawFlags; float borderSize; unsigned staticFlags, dynamicFlags; int nextTime;
    float foreColor[4], backColor[4], borderColor[4], outlineColor[4]; void* background;
};
static_assert(sizeof(Window) == 0x9C);
struct Statement { int count; void** entries; };
struct Menu;
struct Item {
    Window window; Rect textRect;
    int type, dataType, alignment, font, textAlign; float textAlignX, textAlignY, textScale; int textStyle, msgIndex, msgMode;
    const char* text; unsigned itemFlags; Menu* parent;
    const char *mouseEnterText, *mouseExitText, *mouseEnter, *mouseExit, *action, *onAccept, *onFocus, *leaveFocus, *dvar, *dvarTest;
    void* onKey; const char* enableDvar; int dvarFlags; void* focusSound; float special; int cursorPos; void *typeData; int imageTrack;
    Statement visible, textExp, material, rectX, rectY, rectW, rectH, foreColorA;
};
static_assert(sizeof(Item) == 0x174);
struct Menu {
    Window window; const char* font; int fullScreen, itemCount, fontIndex, cursorItem, fadeCycle; float fadeClamp, fadeAmount, fadeInAmount, blurRadius;
    const char *onOpen, *onClose, *onEsc; void* onKey; Statement visible; const char *allowedBinding, *soundName; int imageTrack;
    float focusColor[4], disableColor[4]; Statement rectX, rectY; Item** items;
};
static_assert(sizeof(Menu) == 0x11C);
}
