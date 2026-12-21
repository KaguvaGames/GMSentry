// ##### extgen :: Auto-generated file do not edit!! #####

#include "GMSentryInternal_native.h"
#include "GMSentryInternal_exports.h"

using namespace gm_structs;
using namespace gm::wire::codec;

GMEXPORT double __EXT_NATIVE____sentry_native_start(char* folder, double hang_ms)
{
    auto&& __result = __sentry_native_start(folder, static_cast<double>(hang_ms));
    return static_cast<double>(__result);
}

GMEXPORT double __EXT_NATIVE____sentry_native_stop()
{
    auto&& __result = __sentry_native_stop();
    return static_cast<double>(__result);
}

GMEXPORT double __EXT_NATIVE____sentry_native_scope(char* json)
{
    auto&& __result = __sentry_native_scope(json);
    return static_cast<double>(__result);
}

GMEXPORT double __EXT_NATIVE____sentry_native_breadcrumb(char* json)
{
    auto&& __result = __sentry_native_breadcrumb(json);
    return static_cast<double>(__result);
}

GMEXPORT double __EXT_NATIVE____sentry_native_clear_breadcrumbs()
{
    auto&& __result = __sentry_native_clear_breadcrumbs();
    return static_cast<double>(__result);
}

GMEXPORT double __EXT_NATIVE____sentry_native_beat()
{
    auto&& __result = __sentry_native_beat();
    return static_cast<double>(__result);
}

GMEXPORT char* __EXT_NATIVE____sentry_native_next()
{
    static std::string __result;
    __result = __sentry_native_next();
    return (char*)__result.c_str();
}

GMEXPORT double __EXT_NATIVE____sentry_native_was_background(char* folder)
{
    auto&& __result = __sentry_native_was_background(folder);
    return static_cast<double>(__result);
}

GMEXPORT double __EXT_NATIVE____sentry_native_crash(char* kind)
{
    auto&& __result = __sentry_native_crash(kind);
    return static_cast<double>(__result);
}

GMEXPORT char* __EXT_NATIVE____sentry_native_uuid()
{
    static std::string __result;
    __result = __sentry_native_uuid();
    return (char*)__result.c_str();
}

GMEXPORT char* __EXT_NATIVE____sentry_native_info()
{
    static std::string __result;
    __result = __sentry_native_info();
    return (char*)__result.c_str();
}

GMEXPORT double __EXT_NATIVE____sentry_web_send(char* url, char* base64, double last)
{
    auto&& __result = __sentry_web_send(url, base64, static_cast<double>(last));
    return static_cast<double>(__result);
}

GMEXPORT char* __EXT_NATIVE____sentry_web_result(double id)
{
    static std::string __result;
    __result = __sentry_web_result(static_cast<double>(id));
    return (char*)__result.c_str();
}

GMEXPORT double __EXT_NATIVE____sentry_web_goodbye(char* url, char* text)
{
    auto&& __result = __sentry_web_goodbye(url, text);
    return static_cast<double>(__result);
}

