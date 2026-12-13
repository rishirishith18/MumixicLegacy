#import <Foundation/Foundation.h>
#import "MCYouTubeMusicClient.h"

NS_ASSUME_NONNULL_BEGIN

@interface MCJioSaavnClient : NSObject

+ (instancetype)sharedClient;

- (void)resolveStreamForTrack:(MCTrack *)track
                   completion:(void (^)(MCResolvedStream * _Nullable stream, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
