#import "MCPlayerEngine.h"
#import "MCYouTubeMusicClient.h"
#import "MCJioSaavnClient.h"
#import "MCLocalMediaProxy.h"
#import "MCDownloadManager.h"
#import "MCPlaylistManager.h"
#import "MCCompat.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#include <dlfcn.h>

static NSString * _Nullable MCNamedSymbolString(const char *symName) {
    NSString * __unsafe_unretained *ptr = (NSString * __unsafe_unretained *)dlsym(RTLD_DEFAULT, symName);
    return ptr ? *ptr : nil;
}

NSString *const MCPlayerEngineStateDidChangeNotification = @"MCPlayerEngineStateDidChangeNotification";
NSString *const MCPlayerEngineProgressDidChangeNotification = @"MCPlayerEngineProgressDidChangeNotification";

@interface MCPlayerEngine ()
@property (nonatomic, strong, nullable) AVPlayer *player;
@property (nonatomic, strong, nullable) AVPlayerItem *observedItem;
@property (nonatomic, strong, nullable) id timeObserver;
@property (nonatomic, strong, nullable) MCTrack *currentTrack;
@property (nonatomic, strong) NSMutableArray<MCTrack *> *mutableQueue;
@property (nonatomic, assign) NSInteger currentIndex;
@property (nonatomic, assign) BOOL isPlaying;
@property (nonatomic, assign) BOOL isLoading;
@property (nonatomic, assign) NSTimeInterval currentTime;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, copy, nullable) NSString *codecLabel;
@property (nonatomic, assign) NSUInteger playGeneration;
@property (nonatomic, assign) BOOL triedYouTube;
@property (nonatomic, assign) BOOL triedJioSaavn;
@property (nonatomic, strong, nullable) MCResolvedStream *pendingSaavnStream;
@property (nonatomic, assign) BOOL triedSaavnProxy;
@property (nonatomic, strong, nullable) UIImage *lockScreenArtworkImage;
@property (nonatomic, copy, nullable) NSString *lockScreenArtworkVideoId;
@property (nonatomic, copy, nullable) NSString *fetchingArtworkVideoId;
@property (nonatomic, assign) UIBackgroundTaskIdentifier transitionBgTask;
@property (nonatomic, assign) BOOL resumeAfterInterruption;
@property (nonatomic, assign) BOOL usesRemoteCommandCenter;
@property (nonatomic, assign) NSTimeInterval lastRemoteToggleTime;
@property (nonatomic, assign) NSTimeInterval lastRemoteSkipTime;
@property (nonatomic, strong) NSMutableDictionary<NSString *, MCResolvedStream *> *streamCache;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDate *> *streamCacheTime;
@property (nonatomic, strong) NSMutableSet<NSString *> *prewarmingVideoIds;
@end

@implementation MCPlayerEngine

+ (instancetype)sharedEngine {
    static MCPlayerEngine *engine = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        engine = [[MCPlayerEngine alloc] init];
    });
    return engine;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _mutableQueue = [NSMutableArray array];
        _currentIndex = -1;
        _transitionBgTask = UIBackgroundTaskInvalid;
        _streamCache = [NSMutableDictionary dictionary];
        _streamCacheTime = [NSMutableDictionary dictionary];
        _prewarmingVideoIds = [NSMutableSet set];
        [self configureAudioSession];
        [self configureRemoteCommands];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(updateNowPlayingInfo)
                                                     name:MCCustomCoversDidChangeNotification
                                                   object:nil];
        NSString *interruptionNote = MCNamedSymbolString("AVAudioSessionInterruptionNotification");
        if (interruptionNote.length > 0) {
            [[NSNotificationCenter defaultCenter] addObserver:self
                                                     selector:@selector(handleAudioInterruption:)
                                                         name:interruptionNote
                                                       object:nil];
        }
        NSString *routeNote = MCNamedSymbolString("AVAudioSessionRouteChangeNotification");
        if (routeNote.length > 0) {
            [[NSNotificationCenter defaultCenter] addObserver:self
                                                     selector:@selector(handleAudioRouteChange:)
                                                         name:routeNote
                                                       object:nil];
        }
    }
    return self;
}

- (void)beginBackgroundTransitionTask {
    if (self.transitionBgTask != UIBackgroundTaskInvalid) return;
    __weak typeof(self) weakSelf = self;
    self.transitionBgTask = [[UIApplication sharedApplication] beginBackgroundTaskWithExpirationHandler:^{
        [weakSelf endBackgroundTransitionTask];
    }];
}

- (void)endBackgroundTransitionTask {
    if (self.transitionBgTask != UIBackgroundTaskInvalid) {
        UIBackgroundTaskIdentifier tid = self.transitionBgTask;
        self.transitionBgTask = UIBackgroundTaskInvalid;
        [[UIApplication sharedApplication] endBackgroundTask:tid];
    }
}

- (void)handleAudioInterruption:(NSNotification *)note {
    NSString *typeKey = MCNamedSymbolString("AVAudioSessionInterruptionTypeKey");
    NSString *optKey = MCNamedSymbolString("AVAudioSessionInterruptionOptionKey");
    NSInteger type = typeKey ? [note.userInfo[typeKey] integerValue] : -1;
    if (type == 1) {
        self.resumeAfterInterruption = self.isPlaying;
    } else if (type == 0) {
        [self configureAudioSession];
        NSUInteger opts = optKey ? [note.userInfo[optKey] unsignedIntegerValue] : 0;
        if (self.resumeAfterInterruption && ((opts & 1) || self.player)) {
            [self.player play];
            self.isPlaying = YES;
            [self updateNowPlayingInfo];
            [self postStateChange];
        }
        self.resumeAfterInterruption = NO;
    }
}

- (void)handleAudioRouteChange:(NSNotification *)note {
    NSString *reasonKey = MCNamedSymbolString("AVAudioSessionRouteChangeReasonKey");
    NSInteger reason = reasonKey ? [note.userInfo[reasonKey] integerValue] : 0;
    if (reason == 2) {
        if (self.isPlaying && self.player) {
            [self.player pause];
            self.isPlaying = NO;
            [self updateNowPlayingInfo];
            [self postStateChange];
        }
    } else if (self.isPlaying && self.player) {
        [self configureAudioSession];
        if (self.player.rate == 0.0f) {
            [self.player play];
        }
    }
}

- (NSArray<MCTrack *> *)queue {
    return [self.mutableQueue copy];
}

- (void)configureAudioSession {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSError *err = nil;
    [session setCategory:AVAudioSessionCategoryPlayback error:&err];
    [session setActive:YES error:&err];
}

- (void)configureRemoteCommands {
    Class rccClass = NSClassFromString(@"MPRemoteCommandCenter");
    if (!rccClass || ![rccClass respondsToSelector:@selector(sharedCommandCenter)]) {
        self.usesRemoteCommandCenter = NO;
        return;
    }
    self.usesRemoteCommandCenter = YES;
    MPRemoteCommandCenter *center = [rccClass performSelector:@selector(sharedCommandCenter)];

    __weak typeof(self) weakSelf = self;
    center.togglePlayPauseCommand.enabled = YES;
    [center.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weakSelf performDebouncedRemoteToggle];
        return 0;
    }];

    center.playCommand.enabled = YES;
    [center.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weakSelf performRemotePlay];
        return 0;
    }];

    center.pauseCommand.enabled = YES;
    [center.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weakSelf performRemotePause];
        return 0;
    }];

    center.nextTrackCommand.enabled = YES;
    [center.nextTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weakSelf performDebouncedRemoteSkipNext:YES];
        return 0;
    }];

    center.previousTrackCommand.enabled = YES;
    [center.previousTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weakSelf performDebouncedRemoteSkipNext:NO];
        return 0;
    }];
}

- (void)performDebouncedRemoteToggle {
    void (^work)(void) = ^{
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        if (now - self.lastRemoteToggleTime < 0.22) return;
        self.lastRemoteToggleTime = now;
        [self togglePlayPause];
    };
    if ([NSThread isMainThread]) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}

- (void)performRemotePlay {
    void (^work)(void) = ^{
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        if (now - self.lastRemoteToggleTime < 0.22) return;
        self.lastRemoteToggleTime = now;
        if (!self.isPlaying && !(self.player && self.player.rate > 0.0f)) {
            [self togglePlayPause];
        }
    };
    if ([NSThread isMainThread]) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}

- (void)performRemotePause {
    void (^work)(void) = ^{
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        if (now - self.lastRemoteToggleTime < 0.22) return;
        self.lastRemoteToggleTime = now;
        if (self.isPlaying || (self.player && self.player.rate > 0.0f)) {
            [self togglePlayPause];
        }
    };
    if ([NSThread isMainThread]) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}

- (void)performDebouncedRemoteSkipNext:(BOOL)isNext {
    void (^work)(void) = ^{
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        if (now - self.lastRemoteSkipTime < 0.25) return;
        self.lastRemoteSkipTime = now;
        if (isNext) [self nextTrack];
        else [self previousTrack];
    };
    if ([NSThread isMainThread]) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}

- (void)handleRemoteControlEvent:(id)eventObj {
    if (self.usesRemoteCommandCenter) return;
    if (![eventObj isKindOfClass:[UIEvent class]]) return;
    UIEvent *event = (UIEvent *)eventObj;
    if (event.type != UIEventTypeRemoteControl) return;
    switch (event.subtype) {
        case UIEventSubtypeRemoteControlTogglePlayPause:
            [self performDebouncedRemoteToggle];
            break;
        case UIEventSubtypeRemoteControlPlay:
            [self performRemotePlay];
            break;
        case UIEventSubtypeRemoteControlPause:
        case UIEventSubtypeRemoteControlStop:
            [self performRemotePause];
            break;
        case UIEventSubtypeRemoteControlNextTrack:
            [self performDebouncedRemoteSkipNext:YES];
            break;
        case UIEventSubtypeRemoteControlPreviousTrack:
            [self performDebouncedRemoteSkipNext:NO];
            break;
        default:
            break;
    }
}

#pragma mark - Queue & Playback

- (void)setShuffleEnabled:(BOOL)shuffleEnabled {
    _shuffleEnabled = shuffleEnabled;
    if (shuffleEnabled && self.currentIndex >= 0 && self.currentIndex + 1 < (NSInteger)self.mutableQueue.count) {
        [self shuffleUpcomingAfterCurrent];
        [self postStateChange];
    }
}

- (void)shuffleUpcomingAfterCurrent {
    NSInteger start = self.currentIndex + 1;
    NSInteger end = (NSInteger)self.mutableQueue.count - 1;
    for (NSInteger i = end; i > start; i--) {
        NSInteger span = i - start + 1;
        NSInteger j = start + (NSInteger)arc4random_uniform((uint32_t)span);
        [self.mutableQueue exchangeObjectAtIndex:(NSUInteger)i withObjectAtIndex:(NSUInteger)j];
    }
}

- (void)playTrackAndSeedRadio:(MCTrack *)track {
    if (!track) return;
    _shuffleEnabled = NO;
    [self.mutableQueue removeAllObjects];
    [self.mutableQueue addObject:track];
    self.currentIndex = 0;
    [self startPlayingCurrentIndex];

    NSString *seedId = track.videoId;
    [[MCYouTubeMusicClient sharedClient] fetchUpNextForVideoId:seedId completion:^(NSArray<MCTrack *> *upNext, NSError *error) {
        if (upNext.count == 0) return;
        if (self.currentIndex >= 0 && self.currentIndex < (NSInteger)self.mutableQueue.count) {
            MCTrack *current = self.mutableQueue[self.currentIndex];
            if (![current.videoId isEqualToString:seedId]) return;
        }
        NSMutableSet<NSString *> *existingIds = [NSMutableSet set];
        for (MCTrack *q in self.mutableQueue) {
            if (q.videoId) [existingIds addObject:q.videoId];
        }
        for (MCTrack *t in upNext) {
            if (t.videoId.length > 0 && ![existingIds containsObject:t.videoId]) {
                [existingIds addObject:t.videoId];
                [self.mutableQueue addObject:t];
            }
        }
        [self postStateChange];
        [self prewarmNextTrackInQueue];
    }];
}

- (void)playTracks:(NSArray<MCTrack *> *)tracks startAtIndex:(NSInteger)index {
    if (tracks.count == 0 || index < 0 || index >= (NSInteger)tracks.count) return;
    _shuffleEnabled = NO;
    [self.mutableQueue removeAllObjects];
    [self.mutableQueue addObjectsFromArray:tracks];
    self.currentIndex = index;
    [self startPlayingCurrentIndex];

    // If only a single track was provided (or near end), seed radio Up Next automatically
    if (tracks.count <= 2) {
        MCTrack *seed = tracks[index];
        NSString *seedId = seed.videoId;
        [[MCYouTubeMusicClient sharedClient] fetchUpNextForVideoId:seedId completion:^(NSArray<MCTrack *> *upNext, NSError *error) {
            if (upNext.count == 0) return;
            NSMutableSet<NSString *> *existingIds = [NSMutableSet set];
            for (MCTrack *q in self.mutableQueue) {
                if (q.videoId) [existingIds addObject:q.videoId];
            }
            for (MCTrack *t in upNext) {
                if (t.videoId.length > 0 && ![existingIds containsObject:t.videoId]) {
                    [existingIds addObject:t.videoId];
                    [self.mutableQueue addObject:t];
                }
            }
            [self postStateChange];
            [self prewarmNextTrackInQueue];
        }];
    }
}

- (void)playTracksShuffled:(NSArray<MCTrack *> *)tracks {
    if (tracks.count == 0) return;
    NSMutableArray<MCTrack *> *pool = [tracks mutableCopy];
    for (NSInteger i = (NSInteger)pool.count - 1; i > 0; i--) {
        NSInteger j = (NSInteger)arc4random_uniform((uint32_t)(i + 1));
        [pool exchangeObjectAtIndex:(NSUInteger)i withObjectAtIndex:(NSUInteger)j];
    }
    _shuffleEnabled = YES;
    [self.mutableQueue removeAllObjects];
    [self.mutableQueue addObjectsFromArray:pool];
    self.currentIndex = 0;
    [self startPlayingCurrentIndex];
}

- (void)playNext:(MCTrack *)track {
    if (!track) return;
    track.queueTier = MCQueueTierUser;
    if (self.currentIndex < 0 || self.mutableQueue.count == 0) {
        [self playTrackAndSeedRadio:track];
        return;
    }
    NSInteger insertIdx = MIN(self.currentIndex + 1, (NSInteger)self.mutableQueue.count);
    [self.mutableQueue insertObject:track atIndex:insertIdx];
    [self postStateChange];
}

- (void)addToQueue:(MCTrack *)track {
    if (!track) return;
    track.queueTier = MCQueueTierUser;
    if (self.currentIndex < 0 || self.mutableQueue.count == 0) {
        [self playTrackAndSeedRadio:track];
        return;
    }
    [self.mutableQueue addObject:track];
    [self postStateChange];
}

- (void)skipToIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.mutableQueue.count) return;
    self.currentIndex = index;
    [self startPlayingCurrentIndex];
}

- (void)removeTrackAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.mutableQueue.count || index == self.currentIndex) return;
    [self.mutableQueue removeObjectAtIndex:index];
    if (index < self.currentIndex) {
        self.currentIndex -= 1;
    }
    [self postStateChange];
}

- (void)startPlayingCurrentIndex {
    if (self.currentIndex < 0 || self.currentIndex >= (NSInteger)self.mutableQueue.count) return;
    MCTrack *track = self.mutableQueue[self.currentIndex];
    self.currentTrack = track;
    [[MCPlaylistManager sharedManager] recordRecentlyPlayedTrack:track];

    [self beginBackgroundTransitionTask];
    [self configureAudioSession];

    self.isLoading = YES;
    self.isPlaying = NO;
    self.currentTime = 0;
    self.duration = 0;
    self.codecLabel = nil;
    self.triedYouTube = NO;
    self.triedJioSaavn = NO;
    self.pendingSaavnStream = nil;
    self.triedSaavnProxy = NO;
    self.playGeneration += 1;
    NSUInteger gen = self.playGeneration;

    [self teardownPlayer];
    [self postStateChange];

    // Play locally if downloaded offline
    NSURL *localURL = [[MCDownloadManager sharedManager] localAudioURLForVideoId:track.videoId];
    if (localURL) {
        self.isLoading = NO;
        self.codecLabel = @"Offline · AAC";
        [self beginPlaybackWithURL:localURL];
        return;
    }

    // Use pre-warmed stream cache for instant track switches
    MCResolvedStream *cached = [self validCachedStreamForVideoId:track.videoId];
    if (cached) {
        [self startStream:cached generation:gen];
        return;
    }

    MCStreamSourceMode srcMode = [MCYouTubeMusicClient sharedClient].streamSourceMode;
    if (srcMode == MCStreamSourceSaavnPreferred || srcMode == MCStreamSourceJioSaavnOnly) {
        [self resolveViaJioSaavnForTrack:track generation:gen];
    } else {
        [self resolveViaYouTubeForTrack:track generation:gen];
    }
}

- (nullable MCResolvedStream *)validCachedStreamForVideoId:(NSString *)videoId {
    if (videoId.length == 0) return nil;
    MCResolvedStream *stream = self.streamCache[videoId];
    NSDate *ts = self.streamCacheTime[videoId];
    if (stream && ts && [[NSDate date] timeIntervalSinceDate:ts] < 1200.0) {
        return stream;
    }
    [self.streamCache removeObjectForKey:videoId];
    [self.streamCacheTime removeObjectForKey:videoId];
    return nil;
}

- (void)cacheResolvedStream:(MCResolvedStream *)stream forVideoId:(NSString *)videoId {
    if (!stream || videoId.length == 0) return;
    self.streamCache[videoId] = stream;
    self.streamCacheTime[videoId] = [NSDate date];
    [[MCLocalMediaProxy sharedProxy] prewarmStream:stream];
}

- (void)prewarmNextTrackInQueue {
    NSInteger nextIdx = self.currentIndex + 1;
    if (nextIdx < 0 || nextIdx >= (NSInteger)self.mutableQueue.count) return;
    MCTrack *nextTrack = self.mutableQueue[(NSUInteger)nextIdx];
    NSString *vid = nextTrack.videoId;
    if (vid.length == 0) return;
    if ([[MCDownloadManager sharedManager] isDownloadedVideoId:vid]) return;
    if ([self validCachedStreamForVideoId:vid]) return;
    if ([self.prewarmingVideoIds containsObject:vid]) return;

    [self.prewarmingVideoIds addObject:vid];
    MCStreamSourceMode srcMode = [MCYouTubeMusicClient sharedClient].streamSourceMode;
    __weak typeof(self) weakSelf = self;
    void (^store)(MCResolvedStream *) = ^(MCResolvedStream *s) {
        [weakSelf.prewarmingVideoIds removeObject:vid];
        if (s) [weakSelf cacheResolvedStream:s forVideoId:vid];
    };

    if (srcMode == MCStreamSourceSaavnPreferred || srcMode == MCStreamSourceJioSaavnOnly) {
        [[MCJioSaavnClient sharedClient] resolveStreamForTrack:nextTrack completion:^(MCResolvedStream *saavnStream, NSError *err) {
            if (saavnStream || srcMode == MCStreamSourceJioSaavnOnly) {
                store(saavnStream);
            } else {
                [[MCYouTubeMusicClient sharedClient] resolveStreamForVideoId:vid completion:^(MCResolvedStream *ytStream, NSError *ytErr) {
                    store(ytStream);
                }];
            }
        }];
    } else {
        [[MCYouTubeMusicClient sharedClient] resolveStreamForVideoId:vid completion:^(MCResolvedStream *ytStream, NSError *err) {
            if (ytStream || srcMode == MCStreamSourceYouTubeOnly) {
                store(ytStream);
            } else {
                [[MCJioSaavnClient sharedClient] resolveStreamForTrack:nextTrack completion:^(MCResolvedStream *saavnStream, NSError *sErr) {
                    store(saavnStream);
                }];
            }
        }];
    }
}

- (void)resolveViaYouTubeForTrack:(MCTrack *)track generation:(NSUInteger)gen {
    if (gen != self.playGeneration) return;
    self.triedYouTube = YES;
    self.isLoading = YES;
    [self postStateChange];

    [[MCYouTubeMusicClient sharedClient] resolveStreamForVideoId:track.videoId completion:^(MCResolvedStream *stream, NSError *error) {
        if (gen != self.playGeneration) return;
        if (!stream || error) {
            MCStreamSourceMode srcMode = [MCYouTubeMusicClient sharedClient].streamSourceMode;
            if (!self.triedJioSaavn && srcMode != MCStreamSourceYouTubeOnly) {
                [self resolveViaJioSaavnForTrack:track generation:gen];
            } else {
                self.isLoading = NO;
                self.codecLabel = error.localizedDescription ?: @"YouTube stream unavailable";
                [self postStateChange];
            }
            return;
        }
        [self cacheResolvedStream:stream forVideoId:track.videoId];
        [self startStream:stream generation:gen];
    }];
}

- (void)resolveViaJioSaavnForTrack:(MCTrack *)track generation:(NSUInteger)gen {
    if (gen != self.playGeneration) return;
    self.triedJioSaavn = YES;
    self.isLoading = YES;
    self.codecLabel = @"Searching JioSaavn...";
    [self postStateChange];

    [[MCJioSaavnClient sharedClient] resolveStreamForTrack:track completion:^(MCResolvedStream *stream, NSError *error) {
        if (gen != self.playGeneration) return;
        if (!stream || error) {
            MCStreamSourceMode srcMode = [MCYouTubeMusicClient sharedClient].streamSourceMode;
            if (!self.triedYouTube && srcMode != MCStreamSourceJioSaavnOnly) {
                [self resolveViaYouTubeForTrack:track generation:gen];
            } else {
                self.isLoading = NO;
                self.codecLabel = error.localizedDescription ?: @"JioSaavn stream unavailable";
                [self postStateChange];
            }
            return;
        }
        [self cacheResolvedStream:stream forVideoId:track.videoId];
        [self startStream:stream generation:gen];
    }];
}

- (void)startStream:(MCResolvedStream *)stream generation:(NSUInteger)gen {
    if (gen != self.playGeneration) return;
    self.isLoading = NO;
    self.codecLabel = stream.codecLabel;
    if (stream.approxDurationMs > 0) {
        self.duration = (NSTimeInterval)stream.approxDurationMs / 1000.0;
    }
    if (stream.isProgressiveMP4) {
        self.pendingSaavnStream = stream;
        if (!self.triedSaavnProxy) {
            // Try direct HTTPS progressive MP4 first on iOS 9.3.5 (DigiCert Global Root G3)
            [self beginPlaybackWithURL:stream.streamURL];
            return;
        }
    }
    NSURL *playableURL = [[MCLocalMediaProxy sharedProxy] proxiedPlayableURLForStream:stream] ?: stream.streamURL;
    [self beginPlaybackWithURL:playableURL];
}

- (void)beginPlaybackWithURL:(NSURL *)url {
    [self configureAudioSession];
    NSDictionary *opts = @{ AVURLAssetPreferPreciseDurationAndTimingKey: @NO };
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:opts];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    self.observedItem = item;
    [item addObserver:self forKeyPath:@"status" options:NSKeyValueObservingOptionNew context:nil];
    self.player = [AVPlayer playerWithPlayerItem:item];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(playerItemDidReachEnd:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:item];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(playerItemFailed:)
                                                 name:AVPlayerItemFailedToPlayToEndTimeNotification
                                               object:item];
    NSString *stalledNote = MCNamedSymbolString("AVPlayerItemPlaybackStalledNotification");
    if (stalledNote.length > 0) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(playerItemStalled:)
                                                     name:stalledNote
                                                   object:item];
    }

    __weak typeof(self) weakSelf = self;
    self.timeObserver = [self.player addPeriodicTimeObserverForInterval:CMTimeMakeWithSeconds(0.5, NSEC_PER_SEC)
                                                                   queue:dispatch_get_main_queue()
                                                              usingBlock:^(CMTime time) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.currentTime = CMTimeGetSeconds(time);
        CMTime dur = strongSelf.player.currentItem.duration;
        if (CMTIME_IS_VALID(dur) && !CMTIME_IS_INDEFINITE(dur) && CMTimeGetSeconds(dur) > 0) {
            strongSelf.duration = CMTimeGetSeconds(dur);
        }
        [strongSelf updateNowPlayingInfo];
        [[NSNotificationCenter defaultCenter] postNotificationName:MCPlayerEngineProgressDidChangeNotification object:strongSelf];
    }];

    [self.player play];
    self.isPlaying = YES;
    [self updateNowPlayingInfo];
    [self postStateChange];
}

- (void)handlePlaybackFailureWithError:(nullable NSError *)err {
    [self teardownPlayer];
    self.isPlaying = NO;
    // If direct JioSaavn HTTPS failed, retry through local loopback proxy once
    if (self.pendingSaavnStream && !self.triedSaavnProxy) {
        self.triedSaavnProxy = YES;
        NSURL *proxyURL = [[MCLocalMediaProxy sharedProxy] proxiedPlayableURLForStream:self.pendingSaavnStream];
        if (proxyURL) {
            self.isLoading = YES;
            [self beginPlaybackWithURL:proxyURL];
            return;
        }
    }
    MCStreamSourceMode srcMode = [MCYouTubeMusicClient sharedClient].streamSourceMode;
    if (self.currentTrack && !self.triedJioSaavn && srcMode != MCStreamSourceYouTubeOnly) {
        [self resolveViaJioSaavnForTrack:self.currentTrack generation:self.playGeneration];
        return;
    }
    if (self.currentTrack && !self.triedYouTube && srcMode != MCStreamSourceJioSaavnOnly) {
        [self resolveViaYouTubeForTrack:self.currentTrack generation:self.playGeneration];
        return;
    }
    self.isLoading = NO;
    [self endBackgroundTransitionTask];
    if (err) {
        self.codecLabel = [NSString stringWithFormat:@"%@ (%ld): %@",
                           err.domain ?: @"Err", (long)err.code, err.localizedDescription ?: @"Playback failed"];
    } else {
        self.codecLabel = @"Playback failed";
    }
    [self postStateChange];
}

- (void)playerItemStalled:(NSNotification *)note {
    if (!self.isPlaying || !self.player) return;
    [self beginBackgroundTransitionTask];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s.isPlaying || !s.player) return;
        [s configureAudioSession];
        [s.player play];
        [s endBackgroundTransitionTask];
    });
}

- (void)playerItemFailed:(NSNotification *)note {
    NSError *err = note.userInfo[AVPlayerItemFailedToPlayToEndTimeErrorKey];
    [self handlePlaybackFailureWithError:err];
}

- (void)playerItemDidReachEnd:(NSNotification *)note {
    if (self.isRepeatOne) {
        [self seekToSeconds:0];
        [self.player play];
        self.isPlaying = YES;
        [self postStateChange];
    } else {
        [self nextTrack];
    }
}

- (void)togglePlayPause {
    if (!self.player) return;
    BOOL currentlyPlaying = self.isPlaying || (self.player.rate > 0.0f);
    if (currentlyPlaying) {
        [self.player pause];
        self.isPlaying = NO;
    } else {
        [self configureAudioSession];
        [self.player play];
        self.isPlaying = YES;
    }
    [self updateNowPlayingInfo];
    [self postStateChange];
}

- (void)nextTrack {
    if (self.mutableQueue.count == 0) return;
    if (self.currentIndex + 1 < (NSInteger)self.mutableQueue.count) {
        self.currentIndex += 1;
        [self startPlayingCurrentIndex];
    } else {
        // Seed more Up Next songs from the last track automatically
        MCTrack *last = [self.mutableQueue lastObject];
        if (last) {
            NSInteger expectedLastIndex = self.currentIndex;
            [[MCYouTubeMusicClient sharedClient] fetchUpNextForVideoId:last.videoId completion:^(NSArray<MCTrack *> *tracks, NSError *error) {
                if (self.currentIndex != expectedLastIndex || tracks.count == 0) return;
                NSMutableSet<NSString *> *existingIds = [NSMutableSet set];
                for (MCTrack *q in self.mutableQueue) {
                    if (q.videoId) [existingIds addObject:q.videoId];
                }
                BOOL added = NO;
                for (MCTrack *t in tracks) {
                    if (t.videoId.length > 0 && ![existingIds containsObject:t.videoId]) {
                        [existingIds addObject:t.videoId];
                        [self.mutableQueue addObject:t];
                        added = YES;
                    }
                }
                if (added && self.currentIndex + 1 < (NSInteger)self.mutableQueue.count) {
                    self.currentIndex += 1;
                    [self startPlayingCurrentIndex];
                }
            }];
        }
    }
}

- (void)previousTrack {
    if (self.currentTime > 3.0) {
        [self seekToSeconds:0];
        return;
    }
    if (self.currentIndex > 0) {
        self.currentIndex -= 1;
        [self startPlayingCurrentIndex];
    } else {
        [self seekToSeconds:0];
    }
}

- (void)seekToSeconds:(NSTimeInterval)seconds {
    if (!self.player) return;
    CMTime target = CMTimeMakeWithSeconds(MAX(0, seconds), NSEC_PER_SEC);
    [self.player seekToTime:target];
    self.currentTime = seconds;
    [self updateNowPlayingInfo];
}

- (void)teardownPlayer {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:AVPlayerItemDidPlayToEndTimeNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:AVPlayerItemFailedToPlayToEndTimeNotification object:nil];
    NSString *stalledNote = MCNamedSymbolString("AVPlayerItemPlaybackStalledNotification");
    if (stalledNote.length > 0) {
        [[NSNotificationCenter defaultCenter] removeObserver:self name:stalledNote object:nil];
    }
    if (self.observedItem) {
        @try { [self.observedItem removeObserver:self forKeyPath:@"status"]; } @catch (NSException *ignored) {}
        self.observedItem = nil;
    }
    if (self.timeObserver && self.player) {
        [self.player removeTimeObserver:self.timeObserver];
        self.timeObserver = nil;
    }
    [self.player pause];
    self.player = nil;
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSString *,id> *)change context:(void *)context {
    if ([keyPath isEqualToString:@"status"] && object == self.observedItem) {
        AVPlayerItem *item = (AVPlayerItem *)object;
        if (item.status == AVPlayerItemStatusReadyToPlay) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (item == self.observedItem) {
                    if (self.isPlaying && self.player.rate == 0.0f) {
                        [self configureAudioSession];
                        [self.player play];
                    }
                    [self updateNowPlayingInfo];
                    [self endBackgroundTransitionTask];
                    [self prewarmNextTrackInQueue];
                }
            });
        } else if (item.status == AVPlayerItemStatusFailed) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (item == self.observedItem) {
                    [self handlePlaybackFailureWithError:item.error];
                }
            });
        }
    }
}

- (void)updateNowPlayingInfo {
    MCTrack *track = self.currentTrack;
    if (!track) return;
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = track.title ?: @"";
    info[MPMediaItemPropertyArtist] = track.artist ?: @"";
    if (track.album.length > 0) {
        info[MPMediaItemPropertyAlbumTitle] = track.album;
    }
    if (self.duration > 0) {
        info[MPMediaItemPropertyPlaybackDuration] = @(self.duration);
    }
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(self.currentTime);
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(self.isPlaying ? 1.0 : 0.0);

    UIImage *artImage = [[MCPlaylistManager sharedManager] customCoverImageForKey:track.videoId];
    if (!artImage && [self.lockScreenArtworkVideoId isEqualToString:track.videoId]) {
        artImage = self.lockScreenArtworkImage;
    }
    if (artImage) {
        info[MPMediaItemPropertyArtwork] = [[MPMediaItemArtwork alloc] initWithImage:artImage];
    } else if (track.artworkURLString.length > 0 && ![self.fetchingArtworkVideoId isEqualToString:track.videoId]) {
        NSString *vid = track.videoId;
        self.fetchingArtworkVideoId = vid;
        NSURL *url = [NSURL URLWithString:track.artworkURLString];
        if (url) {
            NSURLRequest *req = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReturnCacheDataElseLoad timeoutInterval:12.0];
            MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *resp, NSError *err) {
                UIImage *img = data ? [UIImage imageWithData:data] : nil;
                dispatch_async(dispatch_get_main_queue(), ^{
                    if ([self.fetchingArtworkVideoId isEqualToString:vid]) {
                        self.fetchingArtworkVideoId = nil;
                    }
                    if (img) {
                        self.lockScreenArtworkVideoId = vid;
                        self.lockScreenArtworkImage = img;
                        if ([self.currentTrack.videoId isEqualToString:vid]) {
                            [self updateNowPlayingInfo];
                        }
                    }
                });
            });
        }
    }

    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
}

- (void)postStateChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:MCPlayerEngineStateDidChangeNotification object:self];
}

@end
