#pragma once
#include <string>
void addText(const char* text); // queues a console command
bool hasMode(const char* folder, const std::string& map); // folder: "enemy" or "survival"
std::string gameDvar(const char* name);
void* gameAsset(int type, const char* name); // the game's DB_FindXAssetHeader (main thread only)
void loadScreenAssets();
void survivalCompass(bool on);
void survivalEndMenu(int mode); // pause menu: 0 as it was, 1 Survival's rows, 2 the end screen's Play Again / Main Menu (menu.cpp)
void survivalMarkers(const char* s);
void survivalFrame();
void survivalArmoryRow(const char* s); // "armrow <i> name^cost^state^icon^description" (menu.cpp)
void survivalArmory(const char* s);    // "armory <a>|<cash>|<title>|<result>|<rows>": the armory menu (menu.cpp)
void survivalLabelPoints(const char* s); // "mml x y z ...": the 3D icons' points, their distance drawn under them (loadscreen.cpp)
void survivalTurnMark(); // test build: the script turned the view (minimap lag measurement) // per frame (Present): the minimap markers from the current view (menu.cpp) // the minimap instead of the compass strip (menu.cpp)
void modLog(const std::string& line);
void installMenu();
#ifdef COD4MOD_TEST
void installTestHooks();
#endif
