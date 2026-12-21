// ##### extgen :: Auto-generated file do not edit!! #####

#import <Foundation/Foundation.h>

@interface GMSentryInternal : NSObject
- (double)__EXT_NATIVE____sentry_native_start:(char*)folder arg1:(double)hang_ms;
- (double)__EXT_NATIVE____sentry_native_stop;
- (double)__EXT_NATIVE____sentry_native_scope:(char*)json;
- (double)__EXT_NATIVE____sentry_native_breadcrumb:(char*)json;
- (double)__EXT_NATIVE____sentry_native_clear_breadcrumbs;
- (double)__EXT_NATIVE____sentry_native_beat;
- (char*)__EXT_NATIVE____sentry_native_next;
- (double)__EXT_NATIVE____sentry_native_was_background:(char*)folder;
- (double)__EXT_NATIVE____sentry_native_crash:(char*)kind;
- (char*)__EXT_NATIVE____sentry_native_uuid;
- (char*)__EXT_NATIVE____sentry_native_info;
- (double)__EXT_NATIVE____sentry_web_send:(char*)url arg1:(char*)base64 arg2:(double)last;
- (char*)__EXT_NATIVE____sentry_web_result:(double)id;
- (double)__EXT_NATIVE____sentry_web_goodbye:(char*)url arg1:(char*)text;
@end

