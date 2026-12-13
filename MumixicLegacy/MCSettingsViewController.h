#import <UIKit/UIKit.h>

extern NSString *const MCPlaybackStatsSettingDidChangeNotification;

@interface MCSettingsViewController : UIViewController
+ (BOOL)showsPlaybackStats;
+ (void)setShowsPlaybackStats:(BOOL)show;
@end
