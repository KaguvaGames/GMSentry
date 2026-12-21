// ##### extgen :: Auto-generated file do not edit!! #####

#pragma once
#include "core/GMExtUtils.h"

GMEXPORT double __EXT_NATIVE____sentry_native_start(char* folder, double hang_ms);
GMEXPORT double __EXT_NATIVE____sentry_native_stop();
GMEXPORT double __EXT_NATIVE____sentry_native_scope(char* json);
GMEXPORT double __EXT_NATIVE____sentry_native_breadcrumb(char* json);
GMEXPORT double __EXT_NATIVE____sentry_native_clear_breadcrumbs();
GMEXPORT double __EXT_NATIVE____sentry_native_beat();
GMEXPORT char* __EXT_NATIVE____sentry_native_next();
GMEXPORT double __EXT_NATIVE____sentry_native_was_background(char* folder);
GMEXPORT double __EXT_NATIVE____sentry_native_crash(char* kind);
GMEXPORT char* __EXT_NATIVE____sentry_native_uuid();
GMEXPORT char* __EXT_NATIVE____sentry_native_info();
GMEXPORT double __EXT_NATIVE____sentry_web_send(char* url, char* base64, double last);
GMEXPORT char* __EXT_NATIVE____sentry_web_result(double id);
GMEXPORT double __EXT_NATIVE____sentry_web_goodbye(char* url, char* text);

