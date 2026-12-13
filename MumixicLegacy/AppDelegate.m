#import "AppDelegate.h"
#import "MCMainTabBarController.h"
#import "MCLocalMediaProxy.h"
#import "MCDownloadManager.h"
#import "MCPlayerEngine.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [MCLocalMediaProxy sharedProxy];
    [MCDownloadManager sharedManager];
    [MCPlayerEngine sharedEngine];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [UIColor blackColor];
    if ([self.window respondsToSelector:@selector(setTintColor:)]) {
        self.window.tintColor = [UIColor whiteColor];
    }
    if ([UIView respondsToSelector:@selector(appearance)]) {
        UIView *app = [UIView appearance];
        if ([app respondsToSelector:@selector(setTintColor:)]) {
            app.tintColor = [UIColor whiteColor];
        }
    }
    self.window.rootViewController = [[MCMainTabBarController alloc] init];
    [self.window makeKeyAndVisible];
    [application beginReceivingRemoteControlEvents];
    [self becomeFirstResponder];
    return YES;
}

- (BOOL)canBecomeFirstResponder {
    return YES;
}

- (void)remoteControlReceivedWithEvent:(UIEvent *)event {
    [[MCPlayerEngine sharedEngine] handleRemoteControlEvent:event];
}

@end
