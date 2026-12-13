#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, MCQueueTier) {
    MCQueueTierUser = 0,
    MCQueueTierContext = 1,
    MCQueueTierAutoplay = 2
};

@interface MCTrack : NSObject

@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy, nullable) NSString *album;
@property (nonatomic, copy, nullable) NSString *artworkURLString;
@property (nonatomic, copy, nullable) NSString *durationText;
@property (nonatomic, assign) MCQueueTier queueTier;

- (instancetype)initWithVideoId:(NSString *)videoId
                          title:(NSString *)title
                         artist:(NSString *)artist
                          album:(nullable NSString *)album
               artworkURLString:(nullable NSString *)artworkURLString
                   durationText:(nullable NSString *)durationText;

@end
