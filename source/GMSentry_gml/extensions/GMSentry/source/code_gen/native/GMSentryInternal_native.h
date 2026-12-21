// ##### extgen :: Auto-generated file do not edit!! #####

#pragma once
#include <cstdint>
#include <string_view>
#include <vector>
#include <array>
#include <optional>
#include "core/GMExtWire.h"

namespace gm_consts
{
}


namespace gm_enums
{
}


namespace gm_structs
{

}

namespace gm::wire::codec
{
}

namespace gm::wire::details
{
}

double __sentry_native_start(std::string_view folder, double hang_ms);
double __sentry_native_stop();
double __sentry_native_scope(std::string_view json);
double __sentry_native_breadcrumb(std::string_view json);
double __sentry_native_clear_breadcrumbs();
double __sentry_native_beat();
std::string __sentry_native_next();
double __sentry_native_was_background(std::string_view folder);
double __sentry_native_crash(std::string_view kind);
std::string __sentry_native_uuid();
std::string __sentry_native_info();
double __sentry_web_send(std::string_view url, std::string_view base64, double last);
std::string __sentry_web_result(double id);
double __sentry_web_goodbye(std::string_view url, std::string_view text);
