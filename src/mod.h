#pragma once
#include <string>
void addText(const char* text); // queues a console command
bool hasMode(const char* folder, const std::string& map); // folder: "enemy" or "survival"
std::string gameDvar(const char* name);
void* gameAsset(int type, const char* name); // the game's DB_FindXAssetHeader (main thread only)
void loadScreenAssets();
void survivalCompass(bool on);
void survivalEndMenu(int mode); // pause menu: 0 as it was, 1 Survival's rows, 2 the end screen's Play Again / Main Menu (menu.cpp)
void survivalMarkers(const char* s); // the minimap instead of the compass strip (menu.cpp)
void modLog(const std::string& line);
void installMenu();
#ifdef COD4MOD_TEST
void installTestHooks();
#endif
