#import <Foundation/Foundation.h>
#import "MCTrack.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString *const MCDownloadsDidChangeNotification;
extern NSString *const MCDownloadProgressDidChangeNotification;
extern NSString *const MCDownloadFailedNotification;

@interface MCDownloadManager : NSObject

+ (instancetype)sharedManager;

@property (nonatomic, strong, readonly) NSArray<MCTrack *> *downloadedTracks;
@property (nonatomic, strong, readonly) NSArray<MCTrack *> *activeDownloadTracks;

- (BOOL)isDownloadedVideoId:(NSString *)videoId;
- (BOOL)isDownloadingVideoId:(NSString *)videoId;
- (float)progressForVideoId:(NSString *)videoId;
- (nullable NSURL *)localAudioURLForVideoId:(NSString *)videoId;

- (void)downloadTrack:(MCTrack *)track;
- (void)removeDownloadForVideoId:(NSString *)videoId;

@end

NS_ASSUME_NONNULL_END
