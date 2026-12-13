#import <UIKit/UIKit.h>
#import "MCTrack.h"

NS_ASSUME_NONNULL_BEGIN

@interface MCImageLoader : NSObject
+ (void)loadImageFromURLString:(nullable NSString *)urlString intoImageView:(UIImageView *)imageView;
+ (void)loadArtworkForTrack:(nullable MCTrack *)track intoImageView:(UIImageView *)imageView;
@end

NS_ASSUME_NONNULL_END
