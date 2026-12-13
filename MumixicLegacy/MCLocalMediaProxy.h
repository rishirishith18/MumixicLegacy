#import <Foundation/Foundation.h>
#import "MCYouTubeMusicClient.h"

NS_ASSUME_NONNULL_BEGIN

@interface MCLocalMediaProxy : NSObject

+ (instancetype)sharedProxy;

// Returns a local http://127.0.0.1:<port>/stream/<token>/playlist.m3u8 URL (or stream.streamURL if already HLS)
- (nullable NSURL *)proxiedPlayableURLForStream:(MCResolvedStream *)stream;
- (void)prewarmStream:(MCResolvedStream *)stream;

@end

NS_ASSUME_NONNULL_END
