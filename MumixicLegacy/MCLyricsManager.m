#import "MCLyricsManager.h"
#import "MCYouTubeMusicClient.h"
#import "MCCompat.h"

@implementation MCLyricLine
@end

@implementation MCLyricsResult
@end

@interface MCLyricsManager ()
@property (nonatomic, strong) NSCache<NSString *, MCLyricsResult *> *cache;
@end

@implementation MCLyricsManager

+ (instancetype)sharedManager {
    static MCLyricsManager *mgr = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        mgr = [[MCLyricsManager alloc] init];
    });
    return mgr;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _cache = [[NSCache alloc] init];
        _cache.countLimit = 40;
    }
    return self;
}

- (void)fetchLyricsForTrack:(MCTrack *)track
                 completion:(void (^)(MCLyricsResult * _Nullable, NSError * _Nullable))completion {
    if (!track || track.videoId.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, nil); });
        return;
    }

    MCLyricsResult *cached = [self.cache objectForKey:track.videoId];
    if (cached) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(cached, nil); });
        return;
    }

    NSString *cleanTitle = [self cleanTrackString:track.title ?: @""];
    NSString *cleanArtist = [self cleanTrackString:track.artist ?: @""];
    NSURL *url = MCBuildURLWithQuery(@"https://lrclib.net/api/get", @{
        @"track_name": cleanTitle,
        @"artist_name": cleanArtist
    });

    if (url) {
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
        req.timeoutInterval = 10.0;
        [req setValue:@"MumixicLegacy/1.0" forHTTPHeaderField:@"User-Agent"];
        MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *resp, NSError *error) {
            MCLyricsResult *res = nil;
            if (data && !error && (!resp || resp.statusCode == 200)) {
                id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                if ([obj isKindOfClass:[NSDictionary class]]) {
                    res = [self parseLRCLIBDict:(NSDictionary *)obj];
                }
            }
            if (res && res.lines.count > 0) {
                [self.cache setObject:res forKey:track.videoId];
                dispatch_async(dispatch_get_main_queue(), ^{ completion(res, nil); });
                return;
            }
            [self fetchYouTubeLyricsForTrack:track completion:completion];
        });
    } else {
        [self fetchYouTubeLyricsForTrack:track completion:completion];
    }
}

- (void)fetchYouTubeLyricsForTrack:(MCTrack *)track
                        completion:(void (^)(MCLyricsResult * _Nullable, NSError * _Nullable))completion {
    [[MCYouTubeMusicClient sharedClient] fetchLyricsForVideoId:track.videoId completion:^(NSString * _Nullable lyricsText, NSString * _Nullable source, NSError * _Nullable error) {
        if (lyricsText.length > 0) {
            MCLyricsResult *res = [self plainResultFromText:lyricsText source:(source.length > 0 ? source : @"YouTube Music")];
            if (res.lines.count > 0) {
                [self.cache setObject:res forKey:track.videoId];
                completion(res, nil);
                return;
            }
        }
        completion(nil, error);
    }];
}

- (nullable MCLyricsResult *)parseLRCLIBDict:(NSDictionary *)dict {
    NSString *synced = [dict[@"syncedLyrics"] isKindOfClass:[NSString class]] ? dict[@"syncedLyrics"] : nil;
    if (synced.length > 0) {
        NSMutableArray<MCLyricLine *> *lines = [NSMutableArray array];
        NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:@"^\\[(\\d{1,3}):(\\d{2}(?:\\.\\d{1,3})?)\\](.*)$"
                                                                           options:0
                                                                             error:nil];
        for (NSString *rawLine in [synced componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
            NSTextCheckingResult *m = [rx firstMatchInString:rawLine options:0 range:NSMakeRange(0, rawLine.length)];
            if (m && m.numberOfRanges >= 4) {
                double mins = [[rawLine substringWithRange:[m rangeAtIndex:1]] doubleValue];
                double secs = [[rawLine substringWithRange:[m rangeAtIndex:2]] doubleValue];
                NSString *txt = [[rawLine substringWithRange:[m rangeAtIndex:3]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (txt.length == 0) txt = @"...";
                MCLyricLine *line = [[MCLyricLine alloc] init];
                line.time = mins * 60.0 + secs;
                line.text = txt;
                [lines addObject:line];
            }
        }
        if (lines.count > 0) {
            MCLyricsResult *res = [[MCLyricsResult alloc] init];
            res.lines = lines;
            res.isSynced = YES;
            res.sourceName = @"LRCLIB · Synced";
            return res;
        }
    }

    NSString *plain = [dict[@"plainLyrics"] isKindOfClass:[NSString class]] ? dict[@"plainLyrics"] : nil;
    if (plain.length > 0) {
        return [self plainResultFromText:plain source:@"LRCLIB"];
    }
    return nil;
}

- (MCLyricsResult *)plainResultFromText:(NSString *)text source:(NSString *)source {
    NSMutableArray<MCLyricLine *> *lines = [NSMutableArray array];
    for (NSString *raw in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        MCLyricLine *line = [[MCLyricLine alloc] init];
        line.time = -1.0;
        line.text = trimmed.length > 0 ? trimmed : @" ";
        [lines addObject:line];
    }
    MCLyricsResult *res = [[MCLyricsResult alloc] init];
    res.lines = lines;
    res.isSynced = NO;
    res.sourceName = source;
    return res;
}

- (NSString *)cleanTrackString:(NSString *)str {
    NSRegularExpression *brackets = [NSRegularExpression regularExpressionWithPattern:@"\\s*[\\(\\[][^\\)\\]]*(feat\\.?|ft\\.?|official|video|audio|lyrics|remaster)[^\\)\\]]*[\\)\\]]"
                                                                              options:NSRegularExpressionCaseInsensitive
                                                                                error:nil];
    NSString *s = [brackets stringByReplacingMatchesInString:str options:0 range:NSMakeRange(0, str.length) withTemplate:@""];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@end
