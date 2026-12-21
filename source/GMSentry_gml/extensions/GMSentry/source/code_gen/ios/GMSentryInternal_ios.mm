// ##### extgen :: Auto-generated file do not edit!! #####

#import "GMSentryInternal_ios.h"
#import "native/GMSentryInternal_exports.h"
#import <objc/runtime.h>


extern "C" const char* extOptGetString(char* _ext, char* _opt);

// Adapter: matches const signature expected by the C++ API
static const char* ExtOptGetString(const char* ext, const char* opt)
{
    return extOptGetString(const_cast<char*>(ext), const_cast<char*>(opt));
}

static BOOL GMIsSubclassOf(Class cls, Class base)
{
    for (Class c = cls; c != Nil; c = class_getSuperclass(c)) {
        if (c == base) return YES;
    }
    return NO;
}

static void GMInjectSelectorsIntoSubclass(Class subclass, Class base)
{
    // Build set of methods already defined on subclass
    unsigned subCount = 0;
    Method *subList = class_copyMethodList(subclass, &subCount);

    CFMutableSetRef owned = CFSetCreateMutable(kCFAllocatorDefault, 0, NULL);
    for (unsigned i = 0; i < subCount; ++i) {
        CFSetAddValue(owned, method_getName(subList[i]));
    }

    // Walk base class methods
    unsigned baseCount = 0;
    Method *baseList = class_copyMethodList(base, &baseCount);

    for (unsigned i = 0; i < baseCount; ++i) {
        SEL sel = method_getName(baseList[i]);
        const char *name = sel_getName(sel);

        // Only inject extension selectors (methods prefixed with __EXT_NATIVE__)
        if (!name || strncmp(name, "__EXT_NATIVE__", 13) != 0) continue;

        // Add only if subclass doesn't already have it
        if (!CFSetContainsValue(owned, sel)) {
            IMP imp = method_getImplementation(baseList[i]);
            const char *types = method_getTypeEncoding(baseList[i]);
            if (class_addMethod(subclass, sel, imp, types)) {
                CFSetAddValue(owned, sel);
            }
        }
    }

    if (subList) free(subList);
    if (baseList) free(baseList);
    if (owned) CFRelease(owned);
}

@implementation GMSentryInternal

+ (void)load
{
    // Find all loaded classes
    int num = objc_getClassList(NULL, 0);
    if (num <= 0) return;

    Class *classes = (Class *)malloc(sizeof(Class) * (unsigned)num);
    num = objc_getClassList(classes, num);

    Class base = [GMSentryInternal class];

    for (int i = 0; i < num; ++i) {
        Class cls = classes[i];
        if (cls == base) continue;

        // We only care about direct or indirect subclasses
        if (GMIsSubclassOf(cls, base)) {
            GMInjectSelectorsIntoSubclass(cls, base);
        }
    }

    free(classes);

    gm::details::GMRTRunnerInterface ri{};
    ri.ExtOptGetString = &ExtOptGetString;
    GMExtensionInitialise(&ri, sizeof(ri));
}

- (double)__EXT_NATIVE____sentry_native_start:(char*)folder arg1:(double)hang_ms
{
    return __EXT_NATIVE____sentry_native_start(folder, hang_ms);
}
- (double)__EXT_NATIVE____sentry_native_stop
{
    return __EXT_NATIVE____sentry_native_stop();
}
- (double)__EXT_NATIVE____sentry_native_scope:(char*)json
{
    return __EXT_NATIVE____sentry_native_scope(json);
}
- (double)__EXT_NATIVE____sentry_native_breadcrumb:(char*)json
{
    return __EXT_NATIVE____sentry_native_breadcrumb(json);
}
- (double)__EXT_NATIVE____sentry_native_clear_breadcrumbs
{
    return __EXT_NATIVE____sentry_native_clear_breadcrumbs();
}
- (double)__EXT_NATIVE____sentry_native_beat
{
    return __EXT_NATIVE____sentry_native_beat();
}
- (char*)__EXT_NATIVE____sentry_native_next
{
    return __EXT_NATIVE____sentry_native_next();
}
- (double)__EXT_NATIVE____sentry_native_was_background:(char*)folder
{
    return __EXT_NATIVE____sentry_native_was_background(folder);
}
- (double)__EXT_NATIVE____sentry_native_crash:(char*)kind
{
    return __EXT_NATIVE____sentry_native_crash(kind);
}
- (char*)__EXT_NATIVE____sentry_native_uuid
{
    return __EXT_NATIVE____sentry_native_uuid();
}
- (char*)__EXT_NATIVE____sentry_native_info
{
    return __EXT_NATIVE____sentry_native_info();
}
- (double)__EXT_NATIVE____sentry_web_send:(char*)url arg1:(char*)base64 arg2:(double)last
{
    return __EXT_NATIVE____sentry_web_send(url, base64, last);
}
- (char*)__EXT_NATIVE____sentry_web_result:(double)id
{
    return __EXT_NATIVE____sentry_web_result(id);
}
- (double)__EXT_NATIVE____sentry_web_goodbye:(char*)url arg1:(char*)text
{
    return __EXT_NATIVE____sentry_web_goodbye(url, text);
}
@end

