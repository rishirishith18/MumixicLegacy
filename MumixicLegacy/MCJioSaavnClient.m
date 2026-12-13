#import "MCJioSaavnClient.h"
#import "MCCompat.h"
#import <CommonCrypto/CommonCryptor.h>

static NSString *const kJioSaavnBaseURL = @"https://www.jiosaavn.com/api.php";

@implementation MCJioSaavnClient

+ (instancetype)sharedClient {
    static MCJioSaavnClient *client = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        client = [[MCJioSaavnClient alloc] init];
    });
    return client;
}

- (instancetype)init {
    self = [super init];
    return self;
}

- (void)resolveStreamForTrack:(MCTrack *)track
                   completion:(void (^)(MCResolvedStream * _Nullable, NSError * _Nullable))completion {
    if (!track || track.title.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(nil, [NSError errorWithDomain:@"MCJioSaavn" code:-1 userInfo:@{NSLocalizedDescriptionKey: @"Missing track title"}]);
        });
        return;
    }

    NSString *cleanTitle = [self cleanQueryPart:track.title aggressive:NO];
    NSString *baseTitle = [self cleanQueryPart:track.title aggressive:YES];
    NSString *cleanArtist = [self cleanArtistName:track.artist ?: @""];
    NSString *fullQuery = cleanArtist.length > 0
        ? [NSString stringWithFormat:@"%@ %@", cleanTitle, cleanArtist]
        : cleanTitle;

    [self searchSongsWithQuery:fullQuery completion:^(NSArray<NSDictionary *> *results, NSError *error) {
        NSDictionary *best = [self bestCandidateFromResults:results targetTitle:track.title targetArtist:track.artist ?: @""];
        if (best) {
            [self resolvePlayableStreamFromSongDict:best completion:completion];
            return;
        }
        // Fallback pass: strip all parenthetical/dash suffixes and search title alone
        NSString *retryQ = baseTitle.length > 0 ? baseTitle : cleanTitle;
        if (retryQ.length > 0 && ![retryQ isEqualToString:fullQuery]) {
            [self searchSongsWithQuery:retryQ completion:^(NSArray<NSDictionary *> *retryResults, NSError *retryErr) {
                NSDictionary *bestRetry = [self bestCandidateFromResults:retryResults targetTitle:track.title targetArtist:track.artist ?: @""];
                if (bestRetry) {
                    [self resolvePlayableStreamFromSongDict:bestRetry completion:completion];
                } else {
                    NSError *err = retryErr ?: [NSError errorWithDomain:@"MCJioSaavn" code:-2 userInfo:@{NSLocalizedDescriptionKey: @"No matching JioSaavn song"}];
                    completion(nil, err);
                }
            }];
            return;
        }
        NSError *err = error ?: [NSError errorWithDomain:@"MCJioSaavn" code:-2 userInfo:@{NSLocalizedDescriptionKey: @"No matching JioSaavn song"}];
        completion(nil, err);
    }];
}

- (NSMutableURLRequest *)requestForEndpoint:(NSString *)endpoint params:(NSDictionary<NSString *, NSString *> *)extraParams {
    NSMutableDictionary<NSString *, NSString *> *params = [NSMutableDictionary dictionaryWithDictionary:@{
        @"__call": endpoint ?: @"",
        @"_format": @"json",
        @"_marker": @"0",
        @"api_version": @"4",
        @"ctx": @"web6dot0"
    }];
    if (extraParams) {
        [params addEntriesFromDictionary:extraParams];
    }
    NSURL *url = MCBuildURLWithQuery(kJioSaavnBaseURL, params);
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"GET";
    req.timeoutInterval = 12.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [req setValue:@"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36" forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"49.36.0.1" forHTTPHeaderField:@"X-Forwarded-For"];
    [req setValue:@"49.36.0.1" forHTTPHeaderField:@"X-Real-IP"];
    [req setValue:@"en-IN,en;q=0.9" forHTTPHeaderField:@"Accept-Language"];
    [req setValue:@"explicit_content=1" forHTTPHeaderField:@"Cookie"];
    return req;
}

- (void)searchSongsWithQuery:(NSString *)query
                  completion:(void (^)(NSArray<NSDictionary *> * _Nullable, NSError * _Nullable))completion {
    NSMutableURLRequest *req = [self requestForEndpoint:@"search.getResults" params:@{
        @"q": query ?: @"",
        @"p": @"1",
        @"n": @"10"
    }];

    MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        if (error || !data) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, error); });
            return;
        }
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *results = [obj isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)obj)[@"results"] : nil;
        if (![results isKindOfClass:[NSArray class]]) results = @[];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(results, nil); });
    });
}

- (void)fetchSongDetailsById:(NSString *)songId
                  completion:(void (^)(NSDictionary * _Nullable songDict))completion {
    if (songId.length == 0) {
        completion(nil);
        return;
    }
    NSMutableURLRequest *req = [self requestForEndpoint:@"song.getDetails" params:@{
        @"pids": songId
    }];
    MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        NSDictionary *found = nil;
        if (data && !error) {
            id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSDictionary *root = (NSDictionary *)obj;
                NSArray *songs = [root[@"songs"] isKindOfClass:[NSArray class]] ? root[@"songs"] : nil;
                if (songs.count > 0 && [songs.firstObject isKindOfClass:[NSDictionary class]]) {
                    found = songs.firstObject;
                } else if ([root[songId] isKindOfClass:[NSDictionary class]]) {
                    found = root[songId];
                } else {
                    for (id v in root.allValues) {
                        if ([v isKindOfClass:[NSDictionary class]] && ((NSDictionary *)v)[@"more_info"]) {
                            found = (NSDictionary *)v;
                            break;
                        }
                    }
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(found); });
    });
}

#pragma mark - DES URL Decryption & CDN Quality Probe

- (nullable NSString *)decryptMediaURL:(NSString *)encryptedBase64 {
    if (![encryptedBase64 isKindOfClass:[NSString class]] || encryptedBase64.length == 0) return nil;
    NSData *cipherData = MCDecodeBase64(encryptedBase64);
    if (cipherData.length == 0) return nil;

    const char keyBytes[kCCKeySizeDES] = {'3','8','3','4','6','5','9','1'};
    size_t bufferSize = cipherData.length + kCCBlockSizeDES;
    void *buffer = malloc(bufferSize);
    if (!buffer) return nil;

    size_t numBytesDecrypted = 0;
    CCCryptorStatus status = CCCrypt(kCCDecrypt,
                                     kCCAlgorithmDES,
                                     kCCOptionECBMode | kCCOptionPKCS7Padding,
                                     keyBytes,
                                     kCCKeySizeDES,
                                     NULL,
                                     cipherData.bytes,
                                     cipherData.length,
                                     buffer,
                                     bufferSize,
                                     &numBytesDecrypted);
    NSString *decrypted = nil;
    if (status == kCCSuccess && numBytesDecrypted > 0) {
        decrypted = [[NSString alloc] initWithBytes:buffer length:numBytesDecrypted encoding:NSUTF8StringEncoding];
        decrypted = [decrypted stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([decrypted hasPrefix:@"http://"]) {
            decrypted = [@"https://" stringByAppendingString:[decrypted substringFromIndex:7]];
        }
    }
    free(buffer);
    return decrypted;
}

- (void)resolvePlayableStreamFromSongDict:(NSDictionary *)song
                               completion:(void (^)(MCResolvedStream * _Nullable, NSError * _Nullable))completion {
    NSDictionary *moreInfo = [song[@"more_info"] isKindOfClass:[NSDictionary class]] ? song[@"more_info"] : nil;
    NSString *enc = [moreInfo[@"encrypted_media_url"] isKindOfClass:[NSString class]] ? moreInfo[@"encrypted_media_url"] : nil;
    if (enc.length > 0) {
        [self buildVerifiedStreamFromSongDict:song completion:completion];
        return;
    }

    NSString *songId = [song[@"id"] isKindOfClass:[NSString class]] ? song[@"id"] : nil;
    if (songId.length == 0) {
        completion(nil, [NSError errorWithDomain:@"MCJioSaavn" code:-3 userInfo:@{NSLocalizedDescriptionKey: @"Missing JioSaavn media URL"}]);
        return;
    }
    [self fetchSongDetailsById:songId completion:^(NSDictionary * _Nullable details) {
        if (details) {
            [self buildVerifiedStreamFromSongDict:details completion:completion];
        } else {
            completion(nil, [NSError errorWithDomain:@"MCJioSaavn" code:-3 userInfo:@{NSLocalizedDescriptionKey: @"JioSaavn song details unavailable"}]);
        }
    }];
}

- (void)buildVerifiedStreamFromSongDict:(NSDictionary *)song
                             completion:(void (^)(MCResolvedStream * _Nullable, NSError * _Nullable))completion {
    NSDictionary *moreInfo = [song[@"more_info"] isKindOfClass:[NSDictionary class]] ? song[@"more_info"] : nil;
    NSString *decrypted = [self decryptMediaURL:moreInfo[@"encrypted_media_url"]];
    if (decrypted.length == 0) {
        completion(nil, [NSError errorWithDomain:@"MCJioSaavn" code:-4 userInfo:@{NSLocalizedDescriptionKey: @"JioSaavn URL decrypt failed"}]);
        return;
    }

    NSString *has320 = [moreInfo[@"320kbps"] isKindOfClass:[NSString class]] ? moreInfo[@"320kbps"] : @"";
    BOOL supports320 = ([has320 caseInsensitiveCompare:@"true"] == NSOrderedSame);
    long long durSec = [moreInfo[@"duration"] longLongValue];

    // Match sumitkolhe/jiosaavn-api createDownloadLinks(): decryptedLink.replace('_96', quality)
    NSMutableArray<NSDictionary *> *candidates = [NSMutableArray array];
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"_(12|48|96|160|320)\\.(mp4|aac|mp3)(?=[?#]|$)"
                                                                           options:NSRegularExpressionCaseInsensitive
                                                                             error:nil];
    NSTextCheckingResult *match = [regex firstMatchInString:decrypted options:0 range:NSMakeRange(0, decrypted.length)];
    if (match && match.numberOfRanges >= 3) {
        NSString *ext = [decrypted substringWithRange:[match rangeAtIndex:2]];
        NSArray<NSNumber *> *tiers = nil;
        if ([MCYouTubeMusicClient sharedClient].preferredAudioQuality == MCAudioQualityDataSaver) {
            tiers = @[@96, @48, @160];
        } else {
            tiers = supports320 ? @[@320, @160, @96, @48] : @[@160, @96, @48];
        }
        for (NSNumber *kbps in tiers) {
            NSString *urlStr = [decrypted stringByReplacingCharactersInRange:match.range
                                                                  withString:[NSString stringWithFormat:@"_%ld.%@", (long)kbps.integerValue, ext]];
            [candidates addObject:@{@"url": urlStr, @"kbps": kbps}];
        }
    } else {
        [candidates addObject:@{@"url": decrypted, @"kbps": @96}];
    }

    [self probeCandidates:candidates index:0 durationSec:durSec completion:completion];
}

- (void)probeCandidates:(NSArray<NSDictionary *> *)candidates
                  index:(NSUInteger)idx
            durationSec:(long long)durSec
             completion:(void (^)(MCResolvedStream * _Nullable, NSError * _Nullable))completion {
    if (idx >= candidates.count) {
        completion(nil, [NSError errorWithDomain:@"MCJioSaavn" code:-5 userInfo:@{NSLocalizedDescriptionKey: @"JioSaavn CDN stream unreachable"}]);
        return;
    }

    NSDictionary *cand = candidates[idx];
    NSURL *url = [NSURL URLWithString:cand[@"url"]];
    NSInteger kbps = [cand[@"kbps"] integerValue];
    if (!url) {
        [self probeCandidates:candidates index:idx + 1 durationSec:durSec completion:completion];
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"HEAD";
    req.timeoutInterval = 12.0;
    MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *http, NSError *error) {
        if (!error && http && http.statusCode >= 200 && http.statusCode < 400) {
            MCResolvedStream *stream = [[MCResolvedStream alloc] init];
            stream.streamURL = url;
            stream.userAgent = @"Mozilla/5.0 (iPod touch; CPU iPhone OS 9_3_5 like Mac OS X)";
            stream.sourceName = @"JioSaavn";
            stream.bitrateKbps = kbps;
            stream.sampleRateHz = 44100;
            stream.contentLength = http.expectedContentLength > 0 ? (uint64_t)http.expectedContentLength : 0;
            stream.approxDurationMs = durSec > 0 ? (durSec * 1000LL) : 0;
            stream.isProgressiveMP4 = YES;
            stream.codecLabel = [NSString stringWithFormat:@"JioSaavn · AAC %ld kbps · 44.1 kHz", (long)kbps];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(stream, nil); });
        } else if (idx + 1 < candidates.count) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self probeCandidates:candidates index:idx + 1 durationSec:durSec completion:completion];
            });
        } else if (error) {
            // If HEAD itself failed due to transport error, report exact NSError
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, error); });
        } else {
            NSInteger code = http ? http.statusCode : -5;
            NSError *err = [NSError errorWithDomain:@"MCJioSaavn" code:code userInfo:@{
                NSLocalizedDescriptionKey: [NSString stringWithFormat:@"JioSaavn CDN HTTP %ld", (long)code]
            }];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, err); });
        }
    });
}

#pragma mark - Track Matching

- (nullable NSDictionary *)bestCandidateFromResults:(NSArray<NSDictionary *> *)results
                                        targetTitle:(NSString *)targetTitle
                                       targetArtist:(NSString *)targetArtist {
    if (results.count == 0) return nil;

    NSString *cleanedTarget = [self cleanQueryPart:targetTitle aggressive:YES];
    NSArray<NSString *> *targetTitleTokens = [self tokensFromString:cleanedTarget];
    NSArray<NSString *> *targetArtistTokens = [self tokensFromString:[self cleanArtistName:targetArtist]];
    NSString *normTargetTitle = [self normalizedString:cleanedTarget];

    NSDictionary *best = nil;
    double bestScore = -1000.0;

    for (NSDictionary *song in results) {
        if (![song isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *moreInfo = [song[@"more_info"] isKindOfClass:[NSDictionary class]] ? song[@"more_info"] : nil;
        NSString *enc = moreInfo[@"encrypted_media_url"];
        NSString *songId = song[@"id"];
        if ((![enc isKindOfClass:[NSString class]] || enc.length == 0) &&
            (![songId isKindOfClass:[NSString class]] || songId.length == 0)) {
            continue;
        }

        NSString *candRawTitle = [self decodeHTMLEntities:song[@"title"] ?: @""];
        NSString *candCleanTitle = [self cleanQueryPart:candRawTitle aggressive:YES];
        NSString *normCandTitle = [self normalizedString:candCleanTitle];
        NSArray<NSString *> *candTitleTokens = [self tokensFromString:candCleanTitle];

        double titleScore = [self overlapRatioBetween:targetTitleTokens and:candTitleTokens];
        if (normTargetTitle.length > 0 && [normCandTitle isEqualToString:normTargetTitle]) {
            titleScore += 1.0;
        } else if (normTargetTitle.length > 3 && normCandTitle.length > 3 &&
                   ([normCandTitle mc_containsString:normTargetTitle] || [normTargetTitle mc_containsString:normCandTitle])) {
            titleScore = MAX(titleScore, 0.75);
        }
        if (titleScore < 0.4) continue;

        NSMutableString *candArtistFull = [NSMutableString string];
        NSDictionary *artistMap = [moreInfo[@"artistMap"] isKindOfClass:[NSDictionary class]] ? moreInfo[@"artistMap"] : nil;
        NSArray *primaries = [artistMap[@"primary_artists"] isKindOfClass:[NSArray class]] ? artistMap[@"primary_artists"] : nil;
        for (NSDictionary *a in primaries) {
            if ([a isKindOfClass:[NSDictionary class]] && [a[@"name"] isKindOfClass:[NSString class]]) {
                [candArtistFull appendFormat:@" %@ ", [self decodeHTMLEntities:a[@"name"]]];
            }
        }
        if ([moreInfo[@"music"] isKindOfClass:[NSString class]]) {
            [candArtistFull appendFormat:@" %@ ", [self decodeHTMLEntities:moreInfo[@"music"]]];
        }
        if ([song[@"subtitle"] isKindOfClass:[NSString class]]) {
            [candArtistFull appendFormat:@" %@ ", [self decodeHTMLEntities:song[@"subtitle"]]];
        }
        NSArray<NSString *> *candArtistTokens = [self tokensFromString:candArtistFull];
        double artistScore = (targetArtistTokens.count > 0)
            ? [self overlapRatioBetween:targetArtistTokens and:candArtistTokens]
            : 0.25;

        double score = titleScore * 3.0 + artistScore * 2.5;

        NSString *lowerTarget = [targetTitle lowercaseString];
        NSString *lowerCand = [candRawTitle lowercaseString];
        for (NSString *variant in @[@"slowed", @"reverb", @"lofi", @"lo-fi", @"karaoke", @"instrumental", @"remix", @"cover", @"live"]) {
            if ([lowerCand mc_containsString:variant] && ![lowerTarget mc_containsString:variant]) {
                score -= 2.2;
            }
        }

        NSString *exp = [song[@"explicit_content"] isKindOfClass:[NSString class]] ? song[@"explicit_content"] : @"";
        if ([exp isEqualToString:@"1"] || [exp caseInsensitiveCompare:@"true"] == NSOrderedSame) {
            score += 0.35;
        }

        if (score > bestScore) {
            bestScore = score;
            best = song;
        }
    }

    return (bestScore > 0.75) ? best : nil;
}

- (double)overlapRatioBetween:(NSArray<NSString *> *)a and:(NSArray<NSString *> *)b {
    if (a.count == 0 || b.count == 0) return 0.0;
    NSSet<NSString *> *setB = [NSSet setWithArray:b];
    NSInteger hits = 0;
    for (NSString *tok in a) {
        if ([setB containsObject:tok]) hits++;
    }
    return (double)hits / (double)MAX(a.count, (NSUInteger)1);
}

- (NSString *)decodeHTMLEntities:(NSString *)str {
    NSString *s = [str stringByReplacingOccurrencesOfString:@"&quot;" withString:@"\""];
    s = [s stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
    s = [s stringByReplacingOccurrencesOfString:@"&#039;" withString:@"'"];
    s = [s stringByReplacingOccurrencesOfString:@"&apos;" withString:@"'"];
    return s;
}

- (NSString *)cleanArtistName:(NSString *)artist {
    NSString *s = [self decodeHTMLEntities:artist];
    s = [s stringByReplacingOccurrencesOfString:@" - Topic" withString:@"" options:NSCaseInsensitiveSearch range:NSMakeRange(0, s.length)];
    s = [s stringByReplacingOccurrencesOfString:@"&" withString:@" "];
    s = [s stringByReplacingOccurrencesOfString:@"," withString:@" "];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)cleanQueryPart:(NSString *)str aggressive:(BOOL)aggressive {
    NSString *s = [self decodeHTMLEntities:str];
    NSString *pattern = aggressive
        ? @"\\s*[\\(\\[][^\\)\\]]*[\\)\\]]"
        : @"\\s*[\\(\\[][^\\)\\]]*(feat\\.?|ft\\.?|official|video|audio|lyrics|remaster|version|from|promo)[^\\)\\]]*[\\)\\]]";
    NSRegularExpression *brackets = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                              options:NSRegularExpressionCaseInsensitive
                                                                                error:nil];
    s = [brackets stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@""];
    if (aggressive) {
        NSRange dash = [s rangeOfString:@" - "];
        if (dash.location != NSNotFound && dash.location > 2) {
            s = [s substringToIndex:dash.location];
        }
    }
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)normalizedString:(NSString *)str {
    NSMutableString *out = [NSMutableString string];
    NSString *lower = [str lowercaseString];
    NSCharacterSet *alnum = [NSCharacterSet alphanumericCharacterSet];
    for (NSUInteger i = 0; i < lower.length; i++) {
        unichar ch = [lower characterAtIndex:i];
        if ([alnum characterIsMember:ch]) {
            [out appendFormat:@"%C", ch];
        } else if (ch == ' ') {
            [out appendString:@" "];
        }
    }
    return [[out stringByReplacingOccurrencesOfString:@"  " withString:@" "]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSArray<NSString *> *)tokensFromString:(NSString *)str {
    NSString *norm = [self normalizedString:str];
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    for (NSString *part in [norm componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
        if (part.length > 0 && ![part isEqualToString:@"feat"] && ![part isEqualToString:@"ft"]) {
            [tokens addObject:part];
        }
    }
    return tokens;
}

@end
