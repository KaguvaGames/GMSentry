// Apple only: the reason of an uncaught Objective-C exception, and (iOS) whether the player had left the game.
#include "crash.h"

#import <Foundation/Foundation.h>
#include <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
#endif

namespace gmsentry
{
namespace
{
NSUncaughtExceptionHandler* g_before = nullptr;

// The system stops the game right after this, and that is the crash sentry-native writes down
void on_exception(NSException* e)
{
    const std::string name = e.name ? e.name.UTF8String : "NSException";
    const std::string reason = e.reason ? e.reason.UTF8String : "";
    note("nsexception", name + ": " + reason);
    if (g_before) g_before(e);
}
} // namespace

void apple_start()
{
    static bool once = false;
    if (once) return;
    once = true;
    g_before = NSGetUncaughtExceptionHandler();
    NSSetUncaughtExceptionHandler(&on_exception);
#if TARGET_OS_IPHONE
    NSNotificationCenter* center = [NSNotificationCenter defaultCenter];
    [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification*) { set_background(true); }];
    [center addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:nil usingBlock:^(NSNotification*) { set_background(false); }];
#endif
}

void apple_crash()
{
    // not on the game's thread: GameMaker would catch it there and close the game quietly
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        [NSException raise:@"GMSentryTest" format:@"an Objective-C exception on purpose"];
    });
    [NSThread sleepForTimeInterval:3];
}

} // namespace gmsentry
