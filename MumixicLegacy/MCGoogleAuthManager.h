#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const MCGoogleAuthDidChangeNotification;

@interface MCGoogleAuthManager : NSObject

+ (instancetype)sharedManager;

@property (nonatomic, readonly) BOOL isSignedIn;
@property (nonatomic, copy, nullable, readonly) NSString *accountLabel;
@property (nonatomic, copy, nullable, readonly) NSString *accountEmail;
@property (nonatomic, copy, nullable, readonly) NSString *accountAvatarURLString;
@property (nonatomic, copy, nullable, readonly) NSString *cookieHeader;

- (nullable NSString *)sapisidHashForOrigin:(NSString *)origin;
- (void)applyCookieString:(NSString *)cookieString accountLabel:(nullable NSString *)label;
- (void)refreshAccountProfile;
- (void)signOut;

- (void)presentSignInFromViewController:(UIViewController *)presenting;

@end

NS_ASSUME_NONNULL_END
