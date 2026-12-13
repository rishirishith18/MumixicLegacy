#import <Foundation/Foundation.h>
#import "MCTrack.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString *const MCPlayerEngineStateDidChangeNotification;
extern NSString *const MCPlayerEngineProgressDidChangeNotification;

@interface MCPlayerEngine : NSObject

+ (instancetype)sharedEngine;

@property (nonatomic, strong, readonly, nullable) MCTrack *currentTrack;
@property (nonatomic, strong, readonly) NSArray<MCTrack *> *queue;
@property (nonatomic, assign, readonly) NSInteger currentIndex;
@property (nonatomic, assign, readonly) BOOL isPlaying;
@property (nonatomic, assign, readonly) BOOL isLoading;
@property (nonatomic, assign, readonly) NSTimeInterval currentTime;
@property (nonatomic, assign, readonly) NSTimeInterval duration;
@property (nonatomic, copy, readonly, nullable) NSString *codecLabel;
@property (nonatomic, assign, getter=isShuffleEnabled) BOOL shuffleEnabled;
@property (nonatomic, assign, getter=isRepeatOne) BOOL repeatOne;

- (void)playTrackAndSeedRadio:(MCTrack *)track;
- (void)playTracks:(NSArray<MCTrack *> *)tracks startAtIndex:(NSInteger)index;
- (void)playTracksShuffled:(NSArray<MCTrack *> *)tracks;
- (void)playNext:(MCTrack *)track;
- (void)addToQueue:(MCTrack *)track;
- (void)skipToIndex:(NSInteger)index;
- (void)removeTrackAtIndex:(NSInteger)index;
- (void)togglePlayPause;
- (void)nextTrack;
- (void)previousTrack;
- (void)seekToSeconds:(NSTimeInterval)seconds;
- (void)handleRemoteControlEvent:(id)event;

@end

NS_ASSUME_NONNULL_END
