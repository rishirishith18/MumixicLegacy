#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MCIconRenderer : NSObject

+ (UIImage *)homeIcon;
+ (UIImage *)playlistsIcon;
+ (UIImage *)searchIcon;
+ (UIImage *)playIconWithSize:(CGFloat)size;
+ (UIImage *)pauseIconWithSize:(CGFloat)size;
+ (UIImage *)previousIconWithSize:(CGFloat)size;
+ (UIImage *)nextIconWithSize:(CGFloat)size;
+ (UIImage *)shuffleIconWithSize:(CGFloat)size;
+ (UIImage *)repeatIconWithSize:(CGFloat)size;
+ (UIImage *)closeIconWithSize:(CGFloat)size;
+ (UIImage *)backIconWithSize:(CGFloat)size;
+ (UIImage *)plusIconWithSize:(CGFloat)size;
+ (UIImage *)moreIconWithSize:(CGFloat)size;
+ (UIImage *)chevronRightIconWithSize:(CGFloat)size;
+ (UIImage *)downloadIconWithSize:(CGFloat)size;
+ (UIImage *)downloadIconWithSize:(CGFloat)size color:(nullable UIColor *)color;
+ (UIImage *)checkmarkIconWithSize:(CGFloat)size;
+ (UIImage *)checkmarkIconWithSize:(CGFloat)size color:(nullable UIColor *)color;
+ (UIImage *)starIconWithSize:(CGFloat)size filled:(BOOL)filled;
+ (UIImage *)starIconWithSize:(CGFloat)size filled:(BOOL)filled color:(nullable UIColor *)color;
+ (UIImage *)lyricsIconWithSize:(CGFloat)size;
+ (UIImage *)gridIconWithSize:(CGFloat)size;
+ (UIImage *)listIconWithSize:(CGFloat)size;
+ (UIImage *)settingsIconWithSize:(CGFloat)size;

@end

NS_ASSUME_NONNULL_END
