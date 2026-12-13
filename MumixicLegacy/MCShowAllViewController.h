#import <UIKit/UIKit.h>
#import "MCYouTubeMusicClient.h"

NS_ASSUME_NONNULL_BEGIN

@interface MCShowAllViewController : UIViewController

- (instancetype)initWithTitle:(NSString *)title
                       tracks:(NSArray<MCTrack *> *)tracks
                     browseId:(nullable NSString *)browseId
                       params:(nullable NSString *)params;

- (instancetype)initWithTitle:(NSString *)title
                        items:(NSArray<MCBrowseItem *> *)items
                     isArtist:(BOOL)isArtist
                     browseId:(nullable NSString *)browseId
                       params:(nullable NSString *)params;

@end

NS_ASSUME_NONNULL_END
