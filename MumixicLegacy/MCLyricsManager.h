#import <Foundation/Foundation.h>
#import "MCTrack.h"

NS_ASSUME_NONNULL_BEGIN

@interface MCLyricLine : NSObject
@property (nonatomic, assign) NSTimeInterval time; // -1 if unsynced
@property (nonatomic, copy) NSString *text;
@end

@interface MCLyricsResult : NSObject
@property (nonatomic, strong) NSArray<MCLyricLine *> *lines;
@property (nonatomic, assign) BOOL isSynced;
@property (nonatomic, copy) NSString *sourceName;
@end

@interface MCLyricsManager : NSObject

+ (instancetype)sharedManager;

- (void)fetchLyricsForTrack:(MCTrack *)track
                 completion:(void (^)(MCLyricsResult * _Nullable result, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
