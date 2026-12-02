#pragma once
#include <string>
void addText(const char* text); // queues a console command
bool hasEnemyMode(const std::string& map);
std::string gameDvar(const char* name);
void modLog(const std::string& line);
void installMenu();
#ifdef COD4MOD_TEST
void installTestHooks();
void testCreate(void* d3d);
#endif
