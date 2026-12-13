#import "MCDownloadManager.h"
#import "MCYouTubeMusicClient.h"
#import "MCJioSaavnClient.h"
#import "MCFMP4Converter.h"
#import "MCCompat.h"
#import <UIKit/UIKit.h>

NSString *const MCDownloadsDidChangeNotification = @"MCDownloadsDidChangeNotification";
NSString *const MCDownloadProgressDidChangeNotification = @"MCDownloadProgressDidChangeNotification";
NSString *const MCDownloadFailedNotification = @"MCDownloadFailedNotification";

static NSString *const kDownloadedTracksDefaultsKey = @"mc_downloaded_tracks_v1";

@interface MCDownloadManager ()
@property (nonatomic, strong) NSMutableArray<MCTrack *> *mutableDownloads;
@property (nonatomic, strong) NSMutableArray<MCTrack *> *mutableActiveTracks;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *activeProgress;
@property (nonatomic, assign) dispatch_queue_t downloadQueue;
@end

@implementation MCDownloadManager

+ (instancetype)sharedManager {
    static MCDownloadManager *mgr = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        mgr = [[MCDownloadManager alloc] init];
    });
    return mgr;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _mutableDownloads = [NSMutableArray array];
        _mutableActiveTracks = [NSMutableArray array];
        _activeProgress = [NSMutableDictionary dictionary];
        _downloadQueue = dispatch_queue_create("com.music.bitchord.downloads", DISPATCH_QUEUE_SERIAL);

        [self loadIndex];
    }
    return self;
}

- (NSArray<MCTrack *> *)downloadedTracks {
    @synchronized(self) {
        return [self.mutableDownloads copy];
    }
}

- (NSArray<MCTrack *> *)activeDownloadTracks {
    @synchronized(self) {
        return [self.mutableActiveTracks copy];
    }
}

- (NSString *)downloadsDirectory {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"Downloads"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:@{NSFileProtectionKey: NSFileProtectionNone}
                                                    error:nil];
    return dir;
}

- (NSString *)audioFilePathForVideoId:(NSString *)videoId extension:(NSString *)ext {
    NSString *safe = [[videoId stringByReplacingOccurrencesOfString:@"/" withString:@"_"] stringByReplacingOccurrencesOfString:@":" withString:@"_"];
    return [[self downloadsDirectory] stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", safe, ext]];
}

- (nullable NSString *)existingAudioFilePathForVideoId:(NSString *)videoId {
    if (videoId.length == 0) return nil;
    for (NSString *ext in @[@"m4a", @"aac"]) {
        NSString *p = [self audioFilePathForVideoId:videoId extension:ext];
        if ([[NSFileManager defaultManager] fileExistsAtPath:p]) return p;
    }
    return nil;
}

- (BOOL)isDownloadedVideoId:(NSString *)videoId {
    return [self existingAudioFilePathForVideoId:videoId] != nil;
}

- (BOOL)isDownloadingVideoId:(NSString *)videoId {
    if (videoId.length == 0) return NO;
    @synchronized(self) {
        return self.activeProgress[videoId] != nil;
    }
}

- (float)progressForVideoId:(NSString *)videoId {
    if (videoId.length == 0) return 0.0f;
    @synchronized(self) {
        return self.activeProgress[videoId].floatValue;
    }
}

- (nullable NSURL *)localAudioURLForVideoId:(NSString *)videoId {
    NSString *path = [self existingAudioFilePathForVideoId:videoId];
    return path ? [NSURL fileURLWithPath:path] : nil;
}

- (void)downloadTrack:(MCTrack *)track {
    if (!track || track.videoId.length == 0) return;
    if ([self isDownloadedVideoId:track.videoId] || [self isDownloadingVideoId:track.videoId]) return;

    NSString *vid = track.videoId;
    @synchronized(self) {
        self.activeProgress[vid] = @(0.02f);
        [self.mutableActiveTracks insertObject:track atIndex:0];
    }
    [self postProgressForVideoId:vid progress:0.02f];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:MCDownloadsDidChangeNotification object:self];
    });

    MCStreamSourceMode srcMode = [MCYouTubeMusicClient sharedClient].streamSourceMode;
    if (srcMode == MCStreamSourceSaavnPreferred || srcMode == MCStreamSourceJioSaavnOnly) {
        [[MCJioSaavnClient sharedClient] resolveStreamForTrack:track completion:^(MCResolvedStream *saavnStream, NSError *saavnErr) {
            if (saavnStream) {
                [self performDownloadForTrack:track stream:saavnStream allowFallback:NO];
            } else if (srcMode == MCStreamSourceSaavnPreferred) {
                [[MCYouTubeMusicClient sharedClient] resolveStreamForVideoId:vid completion:^(MCResolvedStream *ytStream, NSError *ytErr) {
                    if (ytStream) {
                        [self performDownloadForTrack:track stream:ytStream allowFallback:NO];
                    } else {
                        [self finishFailureForVideoId:vid reason:ytErr.localizedDescription ?: @"No playable stream"];
                    }
                }];
            } else {
                [self finishFailureForVideoId:vid reason:saavnErr.localizedDescription ?: @"No JioSaavn match"];
            }
        }];
    } else {
        [[MCYouTubeMusicClient sharedClient] resolveStreamForVideoId:vid completion:^(MCResolvedStream *stream, NSError *error) {
            if (stream && !error) {
                [self performDownloadForTrack:track stream:stream allowFallback:(srcMode == MCStreamSourceAutoYTThenSaavn)];
            } else if (srcMode == MCStreamSourceAutoYTThenSaavn) {
                [[MCJioSaavnClient sharedClient] resolveStreamForTrack:track completion:^(MCResolvedStream *saavnStream, NSError *saavnErr) {
                    if (saavnStream) {
                        [self performDownloadForTrack:track stream:saavnStream allowFallback:NO];
                    } else {
                        [self finishFailureForVideoId:vid reason:saavnErr.localizedDescription ?: @"Download failed"];
                    }
                }];
            } else {
                [self finishFailureForVideoId:vid reason:error.localizedDescription ?: @"YouTube stream unavailable"];
            }
        }];
    }
}

- (void)performDownloadForTrack:(MCTrack *)track stream:(MCResolvedStream *)stream allowFallback:(BOOL)allowFallback {
    if (stream.isProgressiveMP4) {
        [self startProgressiveFileDownloadForTrack:track stream:stream];
        return;
    }

    dispatch_async(self.downloadQueue, ^{
        __block UIBackgroundTaskIdentifier bgTask = UIBackgroundTaskInvalid;
        bgTask = [[UIApplication sharedApplication] beginBackgroundTaskWithExpirationHandler:^{
            if (bgTask != UIBackgroundTaskInvalid) {
                [[UIApplication sharedApplication] endBackgroundTask:bgTask];
                bgTask = UIBackgroundTaskInvalid;
            }
        }];

        NSString *vid = track.videoId;
        uint64_t initEnd = MAX(stream.indexRangeEnd, 32767ULL);
        NSData *initData = [self syncDownloadRangeStart:0 end:initEnd url:stream.streamURL userAgent:stream.userAgent];
        if (initData.length < 32) {
            [self endBgTask:bgTask];
            if (allowFallback) [self fallbackToJioSaavnDownloadForTrack:track];
            else [self finishFailureForVideoId:vid reason:@"Could not fetch stream header"];
            return;
        }

        MCAudioConfig cfg = [MCFMP4Converter parseAudioConfigFromInitData:initData];
        NSArray<MCSidxSegment *> *segs = [MCFMP4Converter parseSidxSegmentsFromData:initData];
        if (segs.count == 0 && initEnd < 65535ULL) {
            NSData *bigger = [self syncDownloadRangeStart:0 end:65535ULL url:stream.streamURL userAgent:stream.userAgent];
            if (bigger.length > initData.length) {
                cfg = [MCFMP4Converter parseAudioConfigFromInitData:bigger];
                segs = [MCFMP4Converter parseSidxSegmentsFromData:bigger];
            }
        }

        if (segs.count == 0) {
            [self endBgTask:bgTask];
            if (allowFallback) [self fallbackToJioSaavnDownloadForTrack:track];
            else [self finishFailureForVideoId:vid reason:@"No audio segments found"];
            return;
        }

        NSString *destPath = [self audioFilePathForVideoId:vid extension:@"aac"];
        NSString *partPath = [destPath stringByAppendingString:@".part"];
        [[NSFileManager defaultManager] removeItemAtPath:partPath error:nil];
        [[NSFileManager defaultManager] createFileAtPath:partPath contents:nil attributes:@{NSFileProtectionKey: NSFileProtectionNone}];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:partPath];
        if (!fh) {
            [self endBgTask:bgTask];
            [self finishFailureForVideoId:vid reason:@"Could not open destination file"];
            return;
        }

        BOOL failed = NO;
        for (NSUInteger i = 0; i < segs.count; i++) {
            MCSidxSegment *seg = segs[i];
            uint64_t end = seg.offset + seg.size - 1;
            NSData *raw = [self syncDownloadRangeStart:seg.offset end:end url:stream.streamURL userAgent:stream.userAgent];
            if (!raw || raw.length == 0) {
                raw = [self syncDownloadRangeStart:seg.offset end:end url:stream.streamURL userAgent:stream.userAgent];
            }
            NSData *aac = raw ? [MCFMP4Converter convertSegmentData:raw config:cfg] : nil;
            if (!aac || aac.length == 0) {
                failed = YES;
                break;
            }
            [fh writeData:aac];
            float p = (float)(i + 1) / (float)segs.count;
            @synchronized(self) {
                self.activeProgress[vid] = @(p);
            }
            [self postProgressForVideoId:vid progress:p];
        }
        [fh closeFile];

        if (failed) {
            [[NSFileManager defaultManager] removeItemAtPath:partPath error:nil];
            [self endBgTask:bgTask];
            if (allowFallback) [self fallbackToJioSaavnDownloadForTrack:track];
            else [self finishFailureForVideoId:vid reason:@"Audio segment failed"];
            return;
        }

        [[NSFileManager defaultManager] removeItemAtPath:destPath error:nil];
        NSError *moveErr = nil;
        [[NSFileManager defaultManager] moveItemAtPath:partPath toPath:destPath error:&moveErr];
        if (moveErr) {
            [[NSFileManager defaultManager] removeItemAtPath:partPath error:nil];
            [self endBgTask:bgTask];
            [self finishFailureForVideoId:vid reason:@"File save error"];
            return;
        }
        [[NSFileManager defaultManager] setAttributes:@{NSFileProtectionKey: NSFileProtectionNone} ofItemAtPath:destPath error:nil];

        [self endBgTask:bgTask];
        [self markTrackCompleted:track];
    });
}

- (void)startProgressiveFileDownloadForTrack:(MCTrack *)track stream:(MCResolvedStream *)stream {
    dispatch_async(self.downloadQueue, ^{
        __block UIBackgroundTaskIdentifier bgTask = UIBackgroundTaskInvalid;
        bgTask = [[UIApplication sharedApplication] beginBackgroundTaskWithExpirationHandler:^{
            if (bgTask != UIBackgroundTaskInvalid) {
                [[UIApplication sharedApplication] endBackgroundTask:bgTask];
                bgTask = UIBackgroundTaskInvalid;
            }
        }];

        NSString *vid = track.videoId;
        NSString *destPath = [self audioFilePathForVideoId:vid extension:@"m4a"];
        NSString *partPath = [destPath stringByAppendingString:@".part"];
        [[NSFileManager defaultManager] removeItemAtPath:partPath error:nil];
        [[NSFileManager defaultManager] createFileAtPath:partPath contents:nil attributes:@{NSFileProtectionKey: NSFileProtectionNone}];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:partPath];
        if (!fh) {
            [self endBgTask:bgTask];
            [self finishFailureForVideoId:vid reason:@"Could not open file"];
            return;
        }

        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:stream.streamURL];
        req.timeoutInterval = 45.0;
        if (stream.userAgent.length > 0) {
            [req setValue:stream.userAgent forHTTPHeaderField:@"User-Agent"];
        }

        __block long long expectedBytes = stream.contentLength > 0 ? (long long)stream.contentLength : -1;
        __block long long receivedBytes = 0;
        __block BOOL httpOK = YES;
        __block NSError *streamErr = nil;

        __block BOOL completed = NO;
        MCHTTPStreamSync(req, ^BOOL(NSHTTPURLResponse *resp) {
            if (resp && (resp.statusCode < 200 || resp.statusCode >= 400)) {
                httpOK = NO;
                return NO;
            }
            if (resp && resp.expectedContentLength > 0) {
                expectedBytes = resp.expectedContentLength;
            }
            return YES;
        }, ^BOOL(NSData *chunk) {
            if (chunk.length > 0) {
                [fh writeData:chunk];
                receivedBytes += (long long)chunk.length;
                if (expectedBytes > 0) {
                    float p = MIN(0.99f, (float)receivedBytes / (float)expectedBytes);
                    @synchronized(self) {
                        self.activeProgress[vid] = @(p);
                    }
                    [self postProgressForVideoId:vid progress:p];
                }
            }
            return YES;
        }, ^(NSError *error) {
            streamErr = error;
            completed = (error == nil);
        });

        [fh closeFile];

        if (!completed || !httpOK || receivedBytes < 1024) {
            [[NSFileManager defaultManager] removeItemAtPath:partPath error:nil];
            [self endBgTask:bgTask];
            [self finishFailureForVideoId:vid reason:streamErr.localizedDescription ?: @"Download failed"];
            return;
        }

        [[NSFileManager defaultManager] removeItemAtPath:destPath error:nil];
        NSError *moveErr = nil;
        [[NSFileManager defaultManager] moveItemAtPath:partPath toPath:destPath error:&moveErr];
        [self endBgTask:bgTask];
        if (!moveErr) {
            [[NSFileManager defaultManager] setAttributes:@{NSFileProtectionKey: NSFileProtectionNone} ofItemAtPath:destPath error:nil];
            [self markTrackCompleted:track];
        } else {
            [[NSFileManager defaultManager] removeItemAtPath:partPath error:nil];
            [self finishFailureForVideoId:vid reason:moveErr.localizedDescription ?: @"Save failed"];
        }
    });
}

- (void)fallbackToJioSaavnDownloadForTrack:(MCTrack *)track {
    [[MCJioSaavnClient sharedClient] resolveStreamForTrack:track completion:^(MCResolvedStream *saavnStream, NSError *err) {
        if (!saavnStream) {
            [self finishFailureForVideoId:track.videoId reason:err.localizedDescription ?: @"No JioSaavn stream"];
            return;
        }
        [self performDownloadForTrack:track stream:saavnStream allowFallback:NO];
    }];
}

- (void)markTrackCompleted:(MCTrack *)track {
    NSString *vid = track.videoId;
    @synchronized(self) {
        [self.activeProgress removeObjectForKey:vid];
        [self removeActiveTrackVideoId:vid];
        NSMutableIndexSet *toRemove = [NSMutableIndexSet indexSet];
        for (NSUInteger i = 0; i < self.mutableDownloads.count; i++) {
            if ([self.mutableDownloads[i].videoId isEqualToString:vid]) {
                [toRemove addIndex:i];
            }
        }
        [self.mutableDownloads removeObjectsAtIndexes:toRemove];
        [self.mutableDownloads insertObject:track atIndex:0];
        [self saveIndex];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:MCDownloadsDidChangeNotification object:self];
    });
}

- (void)finishFailureForVideoId:(NSString *)videoId reason:(NSString *)reason {
    @synchronized(self) {
        [self.activeProgress removeObjectForKey:videoId];
        [self removeActiveTrackVideoId:videoId];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:MCDownloadsDidChangeNotification object:self];
        [[NSNotificationCenter defaultCenter] postNotificationName:MCDownloadFailedNotification
                                                            object:self
                                                          userInfo:@{@"videoId": videoId ?: @"", @"reason": reason ?: @"Download failed"}];
    });
}

- (void)removeActiveTrackVideoId:(NSString *)vid {
    NSMutableIndexSet *rm = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < self.mutableActiveTracks.count; i++) {
        if ([self.mutableActiveTracks[i].videoId isEqualToString:vid]) {
            [rm addIndex:i];
        }
    }
    [self.mutableActiveTracks removeObjectsAtIndexes:rm];
}

- (void)postProgressForVideoId:(NSString *)videoId progress:(float)progress {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:MCDownloadProgressDidChangeNotification
                                                            object:self
                                                          userInfo:@{@"videoId": videoId, @"progress": @(progress)}];
    });
}

- (void)removeDownloadForVideoId:(NSString *)videoId {
    if (videoId.length == 0) return;
    [[NSFileManager defaultManager] removeItemAtPath:[self audioFilePathForVideoId:videoId extension:@"aac"] error:nil];
    [[NSFileManager defaultManager] removeItemAtPath:[self audioFilePathForVideoId:videoId extension:@"m4a"] error:nil];
    @synchronized(self) {
        NSMutableIndexSet *toRemove = [NSMutableIndexSet indexSet];
        for (NSUInteger i = 0; i < self.mutableDownloads.count; i++) {
            if ([self.mutableDownloads[i].videoId isEqualToString:videoId]) {
                [toRemove addIndex:i];
            }
        }
        [self.mutableDownloads removeObjectsAtIndexes:toRemove];
        [self saveIndex];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:MCDownloadsDidChangeNotification object:self];
    });
}

- (void)endBgTask:(UIBackgroundTaskIdentifier)bgTask {
    if (bgTask != UIBackgroundTaskInvalid) {
        [[UIApplication sharedApplication] endBackgroundTask:bgTask];
    }
}

- (nullable NSData *)syncDownloadRangeStart:(uint64_t)start end:(uint64_t)end url:(NSURL *)url userAgent:(NSString *)ua {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"GET";
    req.timeoutInterval = 30.0;
    [req setValue:[NSString stringWithFormat:@"bytes=%llu-%llu", start, end] forHTTPHeaderField:@"Range"];
    if (ua.length > 0) {
        [req setValue:ua forHTTPHeaderField:@"User-Agent"];
    }
    NSHTTPURLResponse *http = nil;
    NSError *err = nil;
    NSData *data = MCHTTPSyncRequest(req, &http, &err);
    if (!err && data.length > 0 && (!http || (http.statusCode >= 200 && http.statusCode < 300))) {
        return data;
    }
    return nil;
}

#pragma mark - Index Persistence

- (void)saveIndex {
    NSMutableArray *arr = [NSMutableArray array];
    for (MCTrack *t in self.mutableDownloads) {
        [arr addObject:@{
            @"videoId": t.videoId ?: @"",
            @"title": t.title ?: @"",
            @"artist": t.artist ?: @"",
            @"album": t.album ?: @"",
            @"artworkURLString": t.artworkURLString ?: @"",
            @"durationText": t.durationText ?: @""
        }];
    }
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:kDownloadedTracksDefaultsKey];
}

- (void)loadIndex {
    NSArray *arr = [[NSUserDefaults standardUserDefaults] arrayForKey:kDownloadedTracksDefaultsKey];
    if (![arr isKindOfClass:[NSArray class]]) return;
    [self.mutableDownloads removeAllObjects];
    for (NSDictionary *d in arr) {
        if (![d isKindOfClass:[NSDictionary class]]) continue;
        NSString *vid = d[@"videoId"];
        if (![vid isKindOfClass:[NSString class]] || vid.length == 0) continue;
        if (![self isDownloadedVideoId:vid]) continue;
        MCTrack *t = [[MCTrack alloc] initWithVideoId:vid
                                                title:d[@"title"] ?: @"Unknown"
                                               artist:d[@"artist"] ?: @"Unknown"
                                                album:([d[@"album"] length] > 0 ? d[@"album"] : nil)
                                     artworkURLString:([d[@"artworkURLString"] length] > 0 ? d[@"artworkURLString"] : nil)
                                         durationText:([d[@"durationText"] length] > 0 ? d[@"durationText"] : nil)];
        [self.mutableDownloads addObject:t];
    }
}

@end
