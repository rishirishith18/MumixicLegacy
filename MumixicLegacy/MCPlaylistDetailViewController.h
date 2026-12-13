#import <UIKit/UIKit.h>

@interface MCPlaylistDetailViewController : UIViewController
- (instancetype)initWithPlaylistId:(NSString *)playlistId;
- (instancetype)initAsFavorites;
@end
