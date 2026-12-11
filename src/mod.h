#pragma once
#include <string>
void addText(const char* text); // queues a console command
bool hasMode(const char* folder, const std::string& map); // folder: "enemy" or "survival"
std::string gameDvar(const char* name);
void modLog(const std::string& line);
void installMenu();
#ifdef COD4MOD_TEST
void installTestHooks();
void testCreate(void* d3d);
#endif
