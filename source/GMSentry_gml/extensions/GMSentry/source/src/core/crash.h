// Catches native crashes with sentry-native and leaves each report as a file. Sends nothing: the GML part does that at the next start.
#pragma once
#include <string>

namespace gmsentry
{

int start(const std::string& folder, double hang_ms);
void stop();
bool running();
void scope(const std::string& json);
void breadcrumb(const std::string& json);
void clear_breadcrumbs();
void beat();
std::string next();              // a finished report's path, "" = none
bool was_background(const std::string& folder);
void set_background(bool away);  // phones: the player left the game, or came back
void note(const char* key, const std::string& text); // one more line for a crash report
void crash(const std::string& kind);
std::string uuid();
const char* info();

void apple_start();              // apple.mm: uncaught Objective-C exceptions, background (iOS)
void apple_crash();              // throws one

} // namespace gmsentry
