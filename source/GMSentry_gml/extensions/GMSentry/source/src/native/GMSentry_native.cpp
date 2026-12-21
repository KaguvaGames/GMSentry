// GMSentry extension: the functions of spec.gmidl (declarations generated in code_gen/native). The work is in src/core.
#include "GMSentry_native.h"

#include "crash.h"

#include <exception>
#include <string>

namespace
{
double yes(bool v) { return v ? 1.0 : 0.0; }
} // namespace

double __sentry_native_start(std::string_view folder, double hang_ms)
{
    try { return gmsentry::start(std::string(folder), hang_ms); }
    catch (const std::exception&) { return -9; }
}

double __sentry_native_stop() { gmsentry::stop(); return 0; }
double __sentry_native_scope(std::string_view json) { gmsentry::scope(std::string(json)); return 0; }
double __sentry_native_breadcrumb(std::string_view json) { gmsentry::breadcrumb(std::string(json)); return 0; }
double __sentry_native_clear_breadcrumbs() { gmsentry::clear_breadcrumbs(); return 0; }
double __sentry_native_beat() { gmsentry::beat(); return 0; }

std::string __sentry_native_next()
{
    try { return gmsentry::next(); }
    catch (const std::exception&) { return {}; }
}

double __sentry_native_was_background(std::string_view folder) { return yes(gmsentry::was_background(std::string(folder))); }
double __sentry_native_crash(std::string_view kind) { gmsentry::crash(std::string(kind)); return 0; }
std::string __sentry_native_uuid() { return gmsentry::uuid(); }
std::string __sentry_native_info() { return gmsentry::info(); }

// Browsers have these in GMSentry.js
double __sentry_web_send(std::string_view, std::string_view, double) { return -1; }
std::string __sentry_web_result(double) { return {}; }
double __sentry_web_goodbye(std::string_view, std::string_view) { return 0; }
