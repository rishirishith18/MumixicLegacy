#import "MCTrack.h"

@implementation MCTrack

- (instancetype)initWithVideoId:(NSString *)videoId
                          title:(NSString *)title
                         artist:(NSString *)artist
                          album:(nullable NSString *)album
               artworkURLString:(nullable NSString *)artworkURLString
                   durationText:(nullable NSString *)durationText {
    self = [super init];
    if (self) {
        _videoId = [videoId copy];
        _title = [title copy];
        _artist = [artist copy];
        _album = [album copy];
        _artworkURLString = [artworkURLString copy];
        _durationText = [durationText copy];
        _queueTier = MCQueueTierContext;
    }
    return self;
}

@end
