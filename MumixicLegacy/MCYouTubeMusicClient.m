#import "MCYouTubeMusicClient.h"
#import "MCGoogleAuthManager.h"
#import "MCCompat.h"

@implementation MCResolvedStream
@end

@implementation MCBrowseItem
@end

@implementation MCArtistPage
@end

@implementation MCCommunityPlaylistPage
@end

@implementation MCHomeSection
@end

static NSString *const kMusicInnerTubeBase = @"https://music.youtube.com/youtubei/v1";
static NSString *const kYouTubePlayerURL = @"https://www.youtube.com/youtubei/v1/player?prettyPrint=false";
static NSString *const kIOSUserAgent = @"com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X)";

@interface MCYouTubeMusicClient ()
@property (nonatomic, copy, nullable) NSString *visitorData;
@end

@implementation MCYouTubeMusicClient

+ (instancetype)sharedClient {
    static MCYouTubeMusicClient *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[MCYouTubeMusicClient alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _preferredAudioQuality = (MCAudioQualityTier)[[NSUserDefaults standardUserDefaults] integerForKey:@"mc_audio_quality"];
        _streamSourceMode = (MCStreamSourceMode)[[NSUserDefaults standardUserDefaults] integerForKey:@"mc_stream_source_mode"];
    }
    return self;
}

- (void)setPreferredAudioQuality:(MCAudioQualityTier)preferredAudioQuality {
    _preferredAudioQuality = preferredAudioQuality;
    [[NSUserDefaults standardUserDefaults] setInteger:preferredAudioQuality forKey:@"mc_audio_quality"];
}

- (void)setStreamSourceMode:(MCStreamSourceMode)streamSourceMode {
    _streamSourceMode = streamSourceMode;
    [[NSUserDefaults standardUserDefaults] setInteger:streamSourceMode forKey:@"mc_stream_source_mode"];
}

- (NSDictionary *)webRemixContext {
    NSMutableDictionary *client = [@{
        @"clientName": @"WEB_REMIX",
        @"clientVersion": @"1.20261020.01.00",
        @"hl": @"en",
        @"gl": @"US"
    } mutableCopy];
    if (self.visitorData.length > 0) {
        client[@"visitorData"] = self.visitorData;
    }
    return @{@"client": client};
}

- (NSDictionary *)iosPlayerContext {
    NSMutableDictionary *client = [@{
        @"clientName": @"IOS",
        @"clientVersion": @"20.10.4",
        @"deviceMake": @"Apple",
        @"deviceModel": @"iPhone16,2",
        @"osName": @"iOS",
        @"osVersion": @"18.3.2.22D82",
        @"hl": @"en",
        @"gl": @"US"
    } mutableCopy];
    if (self.visitorData.length > 0) {
        client[@"visitorData"] = self.visitorData;
    }
    return @{@"client": client};
}

- (void)ensureVisitorDataWithCompletion:(void (^)(NSString * _Nullable visitorData))completion {
    if (self.visitorData.length > 0) {
        completion(self.visitorData);
        return;
    }
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/visitor_id?prettyPrint=false", kMusicInnerTubeBase]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"https://music.youtube.com" forHTTPHeaderField:@"Origin"];
    req.timeoutInterval = 20.0;
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{@"context": [self webRemixContext]} options:0 error:nil];

    MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        if (data) {
            id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSString *v = obj[@"responseContext"][@"visitorData"];
                if ([v isKindOfClass:[NSString class]] && v.length > 0) {
                    self.visitorData = v;
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(self.visitorData);
        });
    });
}

- (void)postMusicPath:(NSString *)path
                 body:(NSDictionary *)body
           completion:(void (^)(NSDictionary * _Nullable json, NSError * _Nullable error))completion {
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/%@?prettyPrint=false", kMusicInnerTubeBase, path]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"https://music.youtube.com" forHTTPHeaderField:@"Origin"];
    [req setValue:@"https://music.youtube.com/" forHTTPHeaderField:@"Referer"];
    if (self.visitorData.length > 0) {
        [req setValue:self.visitorData forHTTPHeaderField:@"X-Goog-Visitor-Id"];
    }
    MCGoogleAuthManager *auth = [MCGoogleAuthManager sharedManager];
    if (auth.isSignedIn) {
        NSString *hash = [auth sapisidHashForOrigin:@"https://music.youtube.com"];
        if (hash.length > 0) {
            [req setValue:hash forHTTPHeaderField:@"Authorization"];
        }
        if (auth.cookieHeader.length > 0) {
            [req setValue:auth.cookieHeader forHTTPHeaderField:@"Cookie"];
        }
        [req setValue:@"0" forHTTPHeaderField:@"X-Goog-AuthUser"];
    }

    NSError *jsonError = nil;
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:&jsonError];
    if (jsonError) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, jsonError); });
        return;
    }

    req.timeoutInterval = 20.0;
    MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        if (error || !data) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, error); });
            return;
        }
        NSError *parseErr = nil;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&parseErr];
        if ([obj isKindOfClass:[NSDictionary class]]) {
            NSString *v = obj[@"responseContext"][@"visitorData"];
            if ([v isKindOfClass:[NSString class]] && v.length > 0 && self.visitorData.length == 0) {
                self.visitorData = v;
            }
            dispatch_async(dispatch_get_main_queue(), ^{ completion((NSDictionary *)obj, nil); });
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, parseErr); });
        }
    });
}

#pragma mark - Home, Community Playlists & Search

- (void)fetchHomeQuickPicksWithCompletion:(void (^)(NSArray<MCTrack *> * _Nullable, NSError * _Nullable))completion {
    [self ensureVisitorDataWithCompletion:^(NSString * _Nullable visitorData) {
        NSString *browseId = [MCGoogleAuthManager sharedManager].isSignedIn
            ? @"FEmusic_home"
            : @"VLPL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i";
        NSDictionary *body = @{
            @"context": [self webRemixContext],
            @"browseId": browseId
        };
        [self postMusicPath:@"browse" body:body completion:^(NSDictionary *json, NSError *error) {
            NSArray<MCTrack *> *tracks = json ? [self parseTracksFromJSON:json] : @[];
            if (tracks.count > 0) {
                completion(tracks, nil);
            } else if (![browseId isEqualToString:@"VLPL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i"]) {
                [self postMusicPath:@"browse" body:@{@"context": [self webRemixContext], @"browseId": @"VLPL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i"} completion:^(NSDictionary *fbJson, NSError *fbErr) {
                    NSArray<MCTrack *> *fbTracks = fbJson ? [self parseTracksFromJSON:fbJson] : @[];
                    if (fbTracks.count > 0) {
                        completion(fbTracks, nil);
                    } else {
                        [self searchTracksWithQuery:@"Top Hits" completion:completion];
                    }
                }];
            } else {
                [self searchTracksWithQuery:@"Top Hits" completion:completion];
            }
        }];
    }];
}

- (void)fetchHomeSectionsWithCompletion:(void (^)(NSArray<MCHomeSection *> * _Nullable, NSError * _Nullable))completion {
    [self ensureVisitorDataWithCompletion:^(NSString * _Nullable visitorData) {
        __block NSDictionary *homeJson = nil;
        __block NSDictionary *exploreJson = nil;
        __block NSDictionary *chartsTracksJson = nil;

        dispatch_group_t grp = dispatch_group_create();

        dispatch_group_enter(grp);
        [self postMusicPath:@"browse" body:@{@"context": [self webRemixContext], @"browseId": @"FEmusic_home"} completion:^(NSDictionary *json, NSError *err) {
            homeJson = json;
            dispatch_group_leave(grp);
        }];

        dispatch_group_enter(grp);
        [self postMusicPath:@"browse" body:@{@"context": [self webRemixContext], @"browseId": @"FEmusic_explore"} completion:^(NSDictionary *json, NSError *err) {
            exploreJson = json;
            dispatch_group_leave(grp);
        }];

        dispatch_group_enter(grp);
        [self postMusicPath:@"browse" body:@{@"context": [self webRemixContext], @"browseId": @"VLPL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i"} completion:^(NSDictionary *json, NSError *err) {
            chartsTracksJson = json;
            dispatch_group_leave(grp);
        }];

        dispatch_group_notify(grp, dispatch_get_main_queue(), ^{
#if !OS_OBJECT_USE_OBJC
            dispatch_release(grp);
#endif
            NSMutableArray<MCHomeSection *> *sections = [NSMutableArray array];
            NSMutableSet<NSString *> *seenTitles = [NSMutableSet set];

            if (homeJson) {
                [self collectHomeSectionsFromObject:homeJson intoArray:sections seenTitles:seenTitles];
            }
            if (exploreJson) {
                [self collectHomeSectionsFromObject:exploreJson intoArray:sections seenTitles:seenTitles];
            }

            // Guarantee playable Quick Picks / Top Songs track section even if FEmusic_home only returned playlists
            BOOL hasPlayableSongSection = NO;
            for (MCHomeSection *s in sections) {
                if (s.tracks.count > 0) { hasPlayableSongSection = YES; break; }
            }
            if (!hasPlayableSongSection && chartsTracksJson) {
                NSArray<MCTrack *> *fallbackTracks = [self parseTracksFromJSON:chartsTracksJson];
                if (fallbackTracks.count > 0) {
                    MCHomeSection *qp = [[MCHomeSection alloc] init];
                    qp.title = @"quick picks";
                    qp.tracks = [fallbackTracks subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)12, fallbackTracks.count))];
                    qp.items = @[];
                    [sections insertObject:qp atIndex:0];
                }
            }

            completion(sections, nil);
        });
    }];
}

- (void)collectHomeSectionsFromObject:(id)obj
                            intoArray:(NSMutableArray<MCHomeSection *> *)sections
                           seenTitles:(NSMutableSet<NSString *> *)seenTitles {
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id it in (NSArray *)obj) {
            [self collectHomeSectionsFromObject:it intoArray:sections seenTitles:seenTitles];
        }
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;

        NSDictionary *carousel = dict[@"musicCarouselShelfRenderer"];
        if ([carousel isKindOfClass:[NSDictionary class]]) {
            NSDictionary *hdr = carousel[@"header"][@"musicCarouselShelfBasicHeaderRenderer"];
            NSString *rawTitle = [self joinedRunsFromTextDict:hdr[@"title"]];
            NSString *secTitle = [rawTitle stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (secTitle.length > 0 && ![seenTitles containsObject:[secTitle lowercaseString]]) {
                NSMutableArray<MCTrack *> *secTracks = [NSMutableArray array];
                NSMutableArray<MCBrowseItem *> *secItems = [NSMutableArray array];
                NSMutableSet<NSString *> *seenVideoIds = [NSMutableSet set];
                NSMutableSet<NSString *> *seenBrowseIds = [NSMutableSet set];

                NSArray *contents = carousel[@"contents"];
                if ([contents isKindOfClass:[NSArray class]]) {
                    for (id entry in contents) {
                        if (![entry isKindOfClass:[NSDictionary class]]) continue;
                        NSDictionary *twoRow = entry[@"musicTwoRowItemRenderer"];
                        if ([twoRow isKindOfClass:[NSDictionary class]]) {
                            NSDictionary *nav = twoRow[@"navigationEndpoint"];
                            NSString *vid = [nav[@"watchEndpoint"] isKindOfClass:[NSDictionary class]] ? nav[@"watchEndpoint"][@"videoId"] : nil;
                            NSString *bid = [nav[@"browseEndpoint"] isKindOfClass:[NSDictionary class]] ? nav[@"browseEndpoint"][@"browseId"] : nil;
                            NSString *itTitle = [self joinedRunsFromTextDict:twoRow[@"title"]] ?: @"";
                            NSString *itSub = [self joinedRunsFromTextDict:twoRow[@"subtitle"]] ?: @"";
                            NSString *artURL = [self thumbnailURLFromRenderer:twoRow];

                            if ([vid isKindOfClass:[NSString class]] && vid.length > 0 && itTitle.length > 0 && ![seenVideoIds containsObject:vid]) {
                                [seenVideoIds addObject:vid];
                                NSString *artist = [[itSub componentsSeparatedByString:@" • "] firstObject] ?: itSub;
                                MCTrack *t = [[MCTrack alloc] initWithVideoId:vid title:itTitle artist:artist album:nil artworkURLString:artURL durationText:nil];
                                [secTracks addObject:t];
                            } else if ([bid isKindOfClass:[NSString class]] && bid.length > 0 && itTitle.length > 0 &&
                                       ![bid hasPrefix:@"FEmusic_"] && ![seenBrowseIds containsObject:bid]) {
                                [seenBrowseIds addObject:bid];
                                MCBrowseItem *bi = [[MCBrowseItem alloc] init];
                                bi.browseId = bid;
                                bi.title = itTitle;
                                bi.subtitle = itSub;
                                bi.artworkURLString = artURL;
                                bi.isArtist = [bid hasPrefix:@"UC"];
                                [secItems addObject:bi];
                            }
                        } else if ([entry[@"musicResponsiveListItemRenderer"] isKindOfClass:[NSDictionary class]]) {
                            [self visitSearchObject:entry intoArray:secTracks seenIds:seenVideoIds];
                        }
                    }
                }

                if (secTracks.count > 0 || secItems.count > 0) {
                    [seenTitles addObject:[secTitle lowercaseString]];
                    MCHomeSection *sec = [[MCHomeSection alloc] init];
                    sec.title = secTitle;
                    sec.tracks = secTracks;
                    sec.items = secItems;
                    [sections addObject:sec];
                }
            }
        }

        NSDictionary *shelf = dict[@"musicShelfRenderer"];
        if ([shelf isKindOfClass:[NSDictionary class]]) {
            NSString *rawTitle = [self joinedRunsFromTextDict:shelf[@"title"]];
            NSString *secTitle = [rawTitle stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (secTitle.length > 0 && ![seenTitles containsObject:[secTitle lowercaseString]]) {
                NSMutableArray<MCTrack *> *secTracks = [NSMutableArray array];
                NSMutableSet<NSString *> *seenVideoIds = [NSMutableSet set];
                [self visitSearchObject:shelf intoArray:secTracks seenIds:seenVideoIds];
                if (secTracks.count > 0) {
                    [seenTitles addObject:[secTitle lowercaseString]];
                    MCHomeSection *sec = [[MCHomeSection alloc] init];
                    sec.title = secTitle;
                    sec.tracks = secTracks;
                    sec.items = @[];
                    [sections addObject:sec];
                }
            }
        }

        for (id val in dict.allValues) {
            [self collectHomeSectionsFromObject:val intoArray:sections seenTitles:seenTitles];
        }
    }
}

- (void)fetchTrendingCommunityPlaylistsWithCompletion:(void (^)(NSArray<MCBrowseItem *> * _Nullable, NSError * _Nullable))completion {
    [self searchBrowseItemsWithQuery:@"Top Hits" isArtist:NO completion:completion];
}

- (void)searchTracksWithQuery:(NSString *)query completion:(void (^)(NSArray<MCTrack *> * _Nullable, NSError * _Nullable))completion {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        completion(@[], nil);
        return;
    }

    NSDictionary *body = @{
        @"context": [self webRemixContext],
        @"query": trimmed,
        @"params": @"EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D"
    };

    [self postMusicPath:@"search" body:body completion:^(NSDictionary *json, NSError *error) {
        if (error || !json) {
            completion(nil, error);
            return;
        }
        NSArray<MCTrack *> *tracks = [self parseTracksFromJSON:json];
        completion(tracks, nil);
    }];
}

- (void)searchBrowseItemsWithQuery:(NSString *)query isArtist:(BOOL)isArtist completion:(void (^)(NSArray<MCBrowseItem *> * _Nullable, NSError * _Nullable))completion {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        completion(@[], nil);
        return;
    }

    NSString *params = isArtist ? @"EgWKAQIgAWoKEAkQBRAKEAMQBA%3D%3D" : @"EgeKAQQoAEABagwQDhAKEAkQAxAEEAU%3D";
    NSDictionary *body = @{
        @"context": [self webRemixContext],
        @"query": trimmed,
        @"params": params
    };

    [self postMusicPath:@"search" body:body completion:^(NSDictionary *json, NSError *error) {
        if (error || !json) {
            completion(nil, error);
            return;
        }
        NSMutableArray<MCBrowseItem *> *items = [NSMutableArray array];
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        [self visitBrowseItemsFromObject:json intoArray:items seenIds:seen isArtist:isArtist];
        completion(items, nil);
    }];
}

- (void)fetchArtistWithBrowseId:(NSString *)browseId fallbackItem:(nullable MCBrowseItem *)fallback completion:(void (^)(MCArtistPage * _Nullable, NSError * _Nullable))completion {
    if (browseId.length == 0) {
        completion(nil, nil);
        return;
    }
    NSDictionary *body = @{
        @"context": [self webRemixContext],
        @"browseId": browseId
    };
    [self postMusicPath:@"browse" body:body completion:^(NSDictionary *json, NSError *error) {
        if (error || !json) {
            completion(nil, error);
            return;
        }
        MCArtistPage *page = [[MCArtistPage alloc] init];
        page.browseId = browseId;
        NSDictionary *header = json[@"header"][@"musicImmersiveHeaderRenderer"] ?: json[@"header"][@"musicVisualHeaderRenderer"];
        page.name = [self joinedRunsFromTextDict:header[@"title"]] ?: fallback.title ?: @"Artist";
        NSDictionary *subBtn = header[@"subscriptionButton"][@"subscribeButtonRenderer"];
        page.subscriberText = [self joinedRunsFromTextDict:subBtn[@"subscriberCountText"]] ?: fallback.subtitle;
        page.artworkURLString = [self thumbnailURLFromRenderer:header] ?: fallback.artworkURLString;
        page.songs = [self parseTracksFromJSON:json];
        [self populateArtistSectionsFromJSON:json intoPage:page];
        completion(page, nil);
    }];
}

- (void)populateArtistSectionsFromJSON:(id)obj intoPage:(MCArtistPage *)page {
    NSMutableArray<MCBrowseItem *> *albums = [NSMutableArray array];
    NSMutableArray<MCBrowseItem *> *singles = [NSMutableArray array];
    NSMutableArray<MCBrowseItem *> *featuredOn = [NSMutableArray array];
    NSMutableArray<MCBrowseItem *> *relatedArtists = [NSMutableArray array];

    [self walkArtistShelves:obj
                       page:page
                     albums:albums
                    singles:singles
                 featuredOn:featuredOn
             relatedArtists:relatedArtists];

    page.albums = albums;
    page.singles = singles;
    page.featuredOn = featuredOn;
    page.relatedArtists = relatedArtists;
}

- (void)walkArtistShelves:(id)obj
                     page:(MCArtistPage *)page
                   albums:(NSMutableArray<MCBrowseItem *> *)albums
                  singles:(NSMutableArray<MCBrowseItem *> *)singles
               featuredOn:(NSMutableArray<MCBrowseItem *> *)featuredOn
           relatedArtists:(NSMutableArray<MCBrowseItem *> *)relatedArtists {
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)obj) {
            [self walkArtistShelves:item page:page albums:albums singles:singles featuredOn:featuredOn relatedArtists:relatedArtists];
        }
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;

        NSDictionary *musicShelf = dict[@"musicShelfRenderer"];
        if ([musicShelf isKindOfClass:[NSDictionary class]]) {
            NSString *title = [[self joinedRunsFromTextDict:musicShelf[@"title"]] lowercaseString] ?: @"";
            if ([title mc_containsString:@"song"]) {
                NSDictionary *ep = musicShelf[@"bottomEndpoint"][@"browseEndpoint"];
                if ([ep isKindOfClass:[NSDictionary class]]) {
                    page.topSongsBrowseId = ep[@"browseId"];
                    page.topSongsParams = ep[@"params"];
                }
            }
        }

        NSDictionary *carousel = dict[@"musicCarouselShelfRenderer"];
        if ([carousel isKindOfClass:[NSDictionary class]]) {
            NSDictionary *hdr = carousel[@"header"][@"musicCarouselShelfBasicHeaderRenderer"];
            NSString *sectionTitle = [[self joinedRunsFromTextDict:hdr[@"title"]] lowercaseString] ?: @"";
            NSDictionary *moreEP = hdr[@"moreContentButton"][@"buttonRenderer"][@"navigationEndpoint"][@"browseEndpoint"];
            NSString *moreBrowseId = [moreEP isKindOfClass:[NSDictionary class]] ? moreEP[@"browseId"] : nil;
            NSString *moreParams = [moreEP isKindOfClass:[NSDictionary class]] ? moreEP[@"params"] : nil;

            BOOL isAlbums = [sectionTitle mc_containsString:@"album"];
            BOOL isSingles = [sectionTitle mc_containsString:@"single"];
            BOOL isFeatured = [sectionTitle mc_containsString:@"featured on"];
            BOOL isRelated = [sectionTitle mc_containsString:@"fans might also like"] || [sectionTitle mc_containsString:@"similar"];

            if (isAlbums || isSingles || isFeatured || isRelated) {
                if (isAlbums) {
                    page.albumsBrowseId = moreBrowseId;
                    page.albumsParams = moreParams;
                } else if (isSingles) {
                    page.singlesBrowseId = moreBrowseId;
                    page.singlesParams = moreParams;
                } else if (isFeatured) {
                    page.featuredOnBrowseId = moreBrowseId;
                    page.featuredOnParams = moreParams;
                } else if (isRelated) {
                    page.relatedArtistsBrowseId = moreBrowseId;
                    page.relatedArtistsParams = moreParams;
                }

                NSArray *contents = [carousel[@"contents"] isKindOfClass:[NSArray class]] ? carousel[@"contents"] : nil;
                for (NSDictionary *entry in contents) {
                    NSDictionary *twoRow = [entry isKindOfClass:[NSDictionary class]] ? entry[@"musicTwoRowItemRenderer"] : nil;
                    if (![twoRow isKindOfClass:[NSDictionary class]]) continue;
                    NSString *itemBrowseId = twoRow[@"navigationEndpoint"][@"browseEndpoint"][@"browseId"];
                    NSString *itemTitle = [self joinedRunsFromTextDict:twoRow[@"title"]];
                    if (itemBrowseId.length == 0 || itemTitle.length == 0) continue;

                    MCBrowseItem *bItem = [[MCBrowseItem alloc] init];
                    bItem.browseId = itemBrowseId;
                    bItem.title = itemTitle;
                    bItem.subtitle = [self joinedRunsFromTextDict:twoRow[@"subtitle"]];
                    bItem.artworkURLString = [self thumbnailURLFromRenderer:twoRow];
                    bItem.isArtist = isRelated;

                    if (isAlbums) [albums addObject:bItem];
                    else if (isSingles) [singles addObject:bItem];
                    else if (isFeatured) [featuredOn addObject:bItem];
                    else if (isRelated) [relatedArtists addObject:bItem];
                }
            }
        }

        NSDictionary *descShelf = dict[@"musicDescriptionShelfRenderer"];
        if ([descShelf isKindOfClass:[NSDictionary class]]) {
            NSString *desc = [self joinedRunsFromTextDict:descShelf[@"description"]];
            if (desc.length > 0 && page.aboutText.length == 0) {
                page.aboutText = desc;
            }
        }

        for (id val in dict.allValues) {
            [self walkArtistShelves:val page:page albums:albums singles:singles featuredOn:featuredOn relatedArtists:relatedArtists];
        }
    }
}

- (void)fetchBrowseSectionTracksWithBrowseId:(NSString *)browseId params:(nullable NSString *)params completion:(void (^)(NSArray<MCTrack *> * _Nullable, NSError * _Nullable))completion {
    if (browseId.length == 0) {
        completion(@[], nil);
        return;
    }
    NSMutableDictionary *body = [@{@"context": [self webRemixContext], @"browseId": browseId} mutableCopy];
    if (params.length > 0) body[@"params"] = params;
    [self postMusicPath:@"browse" body:body completion:^(NSDictionary *json, NSError *error) {
        if (error || !json) {
            completion(nil, error);
            return;
        }
        completion([self parseTracksFromJSON:json], nil);
    }];
}

- (void)fetchBrowseSectionItemsWithBrowseId:(NSString *)browseId params:(nullable NSString *)params isArtist:(BOOL)isArtist completion:(void (^)(NSArray<MCBrowseItem *> * _Nullable, NSError * _Nullable))completion {
    if (browseId.length == 0) {
        completion(@[], nil);
        return;
    }
    NSMutableDictionary *body = [@{@"context": [self webRemixContext], @"browseId": browseId} mutableCopy];
    if (params.length > 0) body[@"params"] = params;
    [self postMusicPath:@"browse" body:body completion:^(NSDictionary *json, NSError *error) {
        if (error || !json) {
            completion(nil, error);
            return;
        }
        NSMutableArray<MCBrowseItem *> *items = [NSMutableArray array];
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        [self visitBrowseItemsFromObject:json intoArray:items seenIds:seen isArtist:isArtist];
        completion(items, nil);
    }];
}

- (void)fetchCommunityPlaylistWithBrowseId:(NSString *)browseId fallbackItem:(nullable MCBrowseItem *)fallback completion:(void (^)(MCCommunityPlaylistPage * _Nullable, NSError * _Nullable))completion {
    if (browseId.length == 0) {
        completion(nil, nil);
        return;
    }
    NSDictionary *body = @{
        @"context": [self webRemixContext],
        @"browseId": browseId
    };
    [self postMusicPath:@"browse" body:body completion:^(NSDictionary *json, NSError *error) {
        if (error || !json) {
            completion(nil, error);
            return;
        }
        MCCommunityPlaylistPage *page = [[MCCommunityPlaylistPage alloc] init];
        page.browseId = browseId;
        NSDictionary *header = [self findFirstDictionaryForKey:@"musicResponsiveHeaderRenderer" inObject:json]
            ?: [self findFirstDictionaryForKey:@"musicDetailHeaderRenderer" inObject:json];
        page.title = [self joinedRunsFromTextDict:header[@"title"]] ?: fallback.title ?: @"Playlist";
        page.subtitle = [self joinedRunsFromTextDict:header[@"subtitle"]] ?: fallback.subtitle;
        page.artworkURLString = [self thumbnailURLFromRenderer:header] ?: fallback.artworkURLString;
        page.tracks = [self parseTracksFromJSON:json];
        completion(page, nil);
    }];
}

#pragma mark - Up Next Queue

- (void)fetchUpNextForVideoId:(NSString *)videoId completion:(void (^)(NSArray<MCTrack *> * _Nullable, NSError * _Nullable))completion {
    if (videoId.length == 0) {
        completion(@[], nil);
        return;
    }
    [self ensureVisitorDataWithCompletion:^(NSString * _Nullable visitorData) {
        NSDictionary *body = @{
            @"context": [self webRemixContext],
            @"videoId": videoId,
            @"playlistId": [NSString stringWithFormat:@"RDAMVM%@", videoId],
            @"isAudioOnly": @YES,
            @"tunerSettingValue": @"AUTOMIX_SETTING_NORMAL"
        };

        [self postMusicPath:@"next" body:body completion:^(NSDictionary *json, NSError *error) {
            if (error || !json) {
                completion(nil, error);
                return;
            }
            NSMutableArray<MCTrack *> *queueTracks = [NSMutableArray array];
            NSMutableSet<NSString *> *seenIds = [NSMutableSet set];
            [seenIds addObject:videoId];
            [self collectPlaylistPanelRenderersFromObject:json intoArray:queueTracks seenIds:seenIds];
            completion(queueTracks, nil);
        }];
    }];
}

- (void)fetchLyricsForVideoId:(NSString *)videoId completion:(void (^)(NSString * _Nullable, NSString * _Nullable, NSError * _Nullable))completion {
    if (videoId.length == 0) {
        completion(nil, nil, nil);
        return;
    }
    [self ensureVisitorDataWithCompletion:^(NSString * _Nullable visitorData) {
        NSDictionary *nextBody = @{
            @"context": [self webRemixContext],
            @"videoId": videoId
        };
        [self postMusicPath:@"next" body:nextBody completion:^(NSDictionary *nextJson, NSError *nextErr) {
            if (nextErr || !nextJson) {
                completion(nil, nil, nextErr);
                return;
            }
            NSString *lyricsBrowseId = [self findLyricsBrowseIdInObject:nextJson];
            if (lyricsBrowseId.length == 0) {
                completion(nil, nil, nil);
                return;
            }
            NSDictionary *browseBody = @{
                @"context": [self webRemixContext],
                @"browseId": lyricsBrowseId
            };
            [self postMusicPath:@"browse" body:browseBody completion:^(NSDictionary *browseJson, NSError *browseErr) {
                if (browseErr || !browseJson) {
                    completion(nil, nil, browseErr);
                    return;
                }
                NSDictionary *shelf = [self findFirstDictionaryForKey:@"musicDescriptionShelfRenderer" inObject:browseJson];
                NSString *lyrics = [self joinedRunsFromTextDict:shelf[@"description"]];
                NSString *footer = [self joinedRunsFromTextDict:shelf[@"footer"]];
                completion(lyrics, footer.length > 0 ? footer : @"YouTube Music", nil);
            }];
        }];
    }];
}

- (nullable NSString *)findLyricsBrowseIdInObject:(id)obj {
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)obj) {
            NSString *found = [self findLyricsBrowseIdInObject:item];
            if (found.length > 0) return found;
        }
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;
        NSString *bid = dict[@"browseId"];
        if ([bid isKindOfClass:[NSString class]] && [bid hasPrefix:@"MPLYt"]) {
            return bid;
        }
        for (id val in dict.allValues) {
            NSString *found = [self findLyricsBrowseIdInObject:val];
            if (found.length > 0) return found;
        }
    }
    return nil;
}

#pragma mark - Audio Stream Resolution (iOS 9.3.5 AAC/FLAC/HLS compatible)

- (void)resolveStreamForVideoId:(NSString *)videoId completion:(void (^)(MCResolvedStream * _Nullable, NSError * _Nullable))completion {
    [self ensureVisitorDataWithCompletion:^(NSString * _Nullable visitorData) {
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kYouTubePlayerURL]];
        req.HTTPMethod = @"POST";
        [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        [req setValue:kIOSUserAgent forHTTPHeaderField:@"User-Agent"];
        [req setValue:@"5" forHTTPHeaderField:@"X-YouTube-Client-Name"];
        [req setValue:@"20.10.4" forHTTPHeaderField:@"X-YouTube-Client-Version"];
        if (visitorData.length > 0) {
            [req setValue:visitorData forHTTPHeaderField:@"X-Goog-Visitor-Id"];
        }

        NSDictionary *body = @{
            @"context": [self iosPlayerContext],
            @"videoId": videoId,
            @"contentCheckOk": @YES,
            @"racyCheckOk": @YES
        };
        req.timeoutInterval = 20.0;
        req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];

        MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
            MCResolvedStream *stream = nil;
            if (data) {
                id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                if ([obj isKindOfClass:[NSDictionary class]]) {
                    stream = [self extractBestAudioStreamFromPlayerJSON:(NSDictionary *)obj];
                }
            }
            if (stream) {
                dispatch_async(dispatch_get_main_queue(), ^{ completion(stream, nil); });
                return;
            }

            // Fallback to music.youtube.com WEB_REMIX player
            NSDictionary *fallbackBody = @{
                @"context": [self webRemixContext],
                @"videoId": videoId,
                @"contentCheckOk": @YES,
                @"racyCheckOk": @YES
            };
            [self postMusicPath:@"player" body:fallbackBody completion:^(NSDictionary *fallbackJson, NSError *fallbackErr) {
                MCResolvedStream *fallbackStream = [self extractBestAudioStreamFromPlayerJSON:fallbackJson];
                if (fallbackStream) {
                    completion(fallbackStream, nil);
                } else {
                    NSString *reason = fallbackJson[@"playabilityStatus"][@"reason"] ?: @"Stream unavailable on this device.";
                    NSError *err = fallbackErr ?: [NSError errorWithDomain:@"MCYouTubeMusic" code:-1 userInfo:@{NSLocalizedDescriptionKey: reason}];
                    completion(nil, err);
                }
            }];
        });
    }];
}

- (nullable MCResolvedStream *)extractBestAudioStreamFromPlayerJSON:(nullable NSDictionary *)json {
    if (!json) return nil;
    NSDictionary *streamingData = json[@"streamingData"];
    if (![streamingData isKindOfClass:[NSDictionary class]]) return nil;

    NSArray *adaptiveFormats = streamingData[@"adaptiveFormats"];
    NSArray *formats = streamingData[@"formats"];

    NSDictionary *bestLossless = nil;
    NSInteger bestLosslessBitrate = -1;
    NSDictionary *bestAAC = nil;
    NSInteger bestAACBitrate = -1;
    NSDictionary *lowestAAC = nil;
    NSInteger lowestAACBitrate = NSIntegerMax;

    for (NSDictionary *fmt in adaptiveFormats) {
        if (![fmt isKindOfClass:[NSDictionary class]]) continue;
        NSString *mime = fmt[@"mimeType"];
        NSString *urlStr = fmt[@"url"];
        if (![mime isKindOfClass:[NSString class]] || ![urlStr isKindOfClass:[NSString class]]) continue;

        NSInteger bitrate = [fmt[@"bitrate"] integerValue];
        NSString *lowerMime = [mime lowercaseString];

        if ([lowerMime mc_containsString:@"flac"] || [lowerMime mc_containsString:@"alac"]) {
            if (bitrate > bestLosslessBitrate) {
                bestLosslessBitrate = bitrate;
                bestLossless = fmt;
            }
        } else if ([lowerMime hasPrefix:@"audio/mp4"]) {
            if (bitrate > bestAACBitrate) {
                bestAACBitrate = bitrate;
                bestAAC = fmt;
            }
            if (bitrate > 0 && bitrate < lowestAACBitrate) {
                lowestAACBitrate = bitrate;
                lowestAAC = fmt;
            }
        }
    }

    NSDictionary *chosen = nil;
    NSInteger chosenBitrate = 0;
    BOOL isLossless = NO;

    if (self.preferredAudioQuality == MCAudioQualityDataSaver && lowestAAC != nil) {
        chosen = lowestAAC;
        chosenBitrate = lowestAACBitrate;
    } else if (self.preferredAudioQuality == MCAudioQualityLosslessFLAC && bestLossless != nil) {
        chosen = bestLossless;
        chosenBitrate = bestLosslessBitrate;
        isLossless = YES;
    } else if (bestAAC != nil) {
        chosen = bestAAC;
        chosenBitrate = bestAACBitrate;
    } else if (bestLossless != nil) {
        chosen = bestLossless;
        chosenBitrate = bestLosslessBitrate;
        isLossless = YES;
    }

    // Fallback to muxed MP4 format if adaptive audio/mp4 has no direct url
    if (!chosen) {
        for (NSDictionary *fmt in formats) {
            if (![fmt isKindOfClass:[NSDictionary class]]) continue;
            NSString *mime = fmt[@"mimeType"];
            NSString *urlStr = fmt[@"url"];
            if ([mime isKindOfClass:[NSString class]] && [urlStr isKindOfClass:[NSString class]] && [[mime lowercaseString] mc_containsString:@"mp4"]) {
                chosen = fmt;
                chosenBitrate = [fmt[@"bitrate"] integerValue];
                break;
            }
        }
    }

    if (chosen) {
        NSURL *streamURL = [NSURL URLWithString:chosen[@"url"]];
        if (streamURL) {
            NSInteger sampleRate = [chosen[@"audioSampleRate"] integerValue];
            if (sampleRate <= 0) sampleRate = 44100;

            MCResolvedStream *result = [[MCResolvedStream alloc] init];
            result.streamURL = streamURL;
            result.userAgent = kIOSUserAgent;
            result.sourceName = @"YouTube";
            result.bitrateKbps = MAX(64, chosenBitrate / 1000);
            result.sampleRateHz = sampleRate;
            NSDictionary *indexRange = [chosen[@"indexRange"] isKindOfClass:[NSDictionary class]] ? chosen[@"indexRange"] : nil;
            result.indexRangeEnd = (uint64_t)[indexRange[@"end"] longLongValue];
            result.contentLength = (uint64_t)[chosen[@"contentLength"] longLongValue];
            long long durMs = [chosen[@"approxDurationMs"] longLongValue];
            if (durMs <= 0) {
                durMs = [json[@"videoDetails"][@"lengthSeconds"] longLongValue] * 1000LL;
            }
            result.approxDurationMs = durMs;
            if (isLossless) {
                NSString *lower = [chosen[@"mimeType"] lowercaseString];
                NSString *tag = [lower mc_containsString:@"alac"] ? @"ALAC" : @"FLAC";
                result.codecLabel = [NSString stringWithFormat:@"YouTube · %@ Lossless · %.1f kHz", tag, sampleRate / 1000.0];
            } else {
                result.codecLabel = [NSString stringWithFormat:@"YouTube · AAC %ld kbps · %.1f kHz", (long)result.bitrateKbps, sampleRate / 1000.0];
            }
            return result;
        }
    }

    // Final fallback: HLS manifest URL (natively supported by AVPlayer on iOS 9.3.5)
    NSString *hls = streamingData[@"hlsManifestUrl"];
    if ([hls isKindOfClass:[NSString class]] && hls.length > 0) {
        NSURL *hlsURL = [NSURL URLWithString:hls];
        if (hlsURL) {
            MCResolvedStream *result = [[MCResolvedStream alloc] init];
            result.streamURL = hlsURL;
            result.userAgent = kIOSUserAgent;
            result.sourceName = @"YouTube";
            result.bitrateKbps = 128;
            result.sampleRateHz = 44100;
            result.isHLS = YES;
            result.codecLabel = @"YouTube · AAC HLS";
            return result;
        }
    }
    return nil;
}

#pragma mark - JSON Parsers

- (NSArray<MCTrack *> *)parseTracksFromJSON:(NSDictionary *)json {
    NSMutableArray<MCTrack *> *tracks = [NSMutableArray array];
    NSMutableSet<NSString *> *seenIds = [NSMutableSet set];
    [self visitSearchObject:json intoArray:tracks seenIds:seenIds];
    return tracks;
}

- (void)visitSearchObject:(id)obj intoArray:(NSMutableArray<MCTrack *> *)tracks seenIds:(NSMutableSet<NSString *> *)seenIds {
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)obj) {
            [self visitSearchObject:item intoArray:tracks seenIds:seenIds];
        }
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;
        NSDictionary *renderer = dict[@"musicResponsiveListItemRenderer"];
        if ([renderer isKindOfClass:[NSDictionary class]]) {
            NSDictionary *playlistData = renderer[@"playlistItemData"];
            NSString *videoId = [playlistData isKindOfClass:[NSDictionary class]] ? playlistData[@"videoId"] : nil;
            if ([videoId isKindOfClass:[NSString class]] && videoId.length > 0 && ![seenIds containsObject:videoId]) {
                NSArray *flexColumns = renderer[@"flexColumns"];
                NSString *title = [self textFromFlexColumn:flexColumns index:0] ?: @"Unknown Track";
                NSString *subtitle = [self textFromFlexColumn:flexColumns index:1] ?: @"Unknown Artist";
                NSString *artist = [[subtitle componentsSeparatedByString:@" • "] firstObject] ?: subtitle;
                NSString *artURL = [self thumbnailURLFromRenderer:renderer];
                [seenIds addObject:videoId];
                MCTrack *track = [[MCTrack alloc] initWithVideoId:videoId title:title artist:artist album:nil artworkURLString:artURL durationText:nil];
                [tracks addObject:track];
            }
        }
        for (id val in dict.allValues) {
            [self visitSearchObject:val intoArray:tracks seenIds:seenIds];
        }
    }
}

- (void)visitBrowseItemsFromObject:(id)obj intoArray:(NSMutableArray<MCBrowseItem *> *)items seenIds:(NSMutableSet<NSString *> *)seen isArtist:(BOOL)isArtist {
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)obj) {
            [self visitBrowseItemsFromObject:item intoArray:items seenIds:seen isArtist:isArtist];
        }
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;
        NSDictionary *twoRow = dict[@"musicTwoRowItemRenderer"];
        if ([twoRow isKindOfClass:[NSDictionary class]]) {
            NSString *browseId = twoRow[@"navigationEndpoint"][@"browseEndpoint"][@"browseId"];
            if ([browseId isKindOfClass:[NSString class]] && browseId.length > 0 && ![seen containsObject:browseId]) {
                NSString *title = [self joinedRunsFromTextDict:twoRow[@"title"]];
                NSString *subtitle = [self joinedRunsFromTextDict:twoRow[@"subtitle"]];
                if (title.length > 0) {
                    [seen addObject:browseId];
                    MCBrowseItem *item = [[MCBrowseItem alloc] init];
                    item.browseId = browseId;
                    item.title = title;
                    item.subtitle = subtitle;
                    item.artworkURLString = [self thumbnailURLFromRenderer:twoRow];
                    item.isArtist = isArtist;
                    [items addObject:item];
                }
            }
        }
        NSDictionary *renderer = dict[@"musicResponsiveListItemRenderer"];
        if ([renderer isKindOfClass:[NSDictionary class]]) {
            NSString *browseId = renderer[@"navigationEndpoint"][@"browseEndpoint"][@"browseId"];
            if ([browseId isKindOfClass:[NSString class]] && browseId.length > 0 && ![seen containsObject:browseId]) {
                NSArray *flexColumns = renderer[@"flexColumns"];
                NSString *title = [self textFromFlexColumn:flexColumns index:0];
                NSString *subtitle = [self textFromFlexColumn:flexColumns index:1];
                if (title.length > 0) {
                    [seen addObject:browseId];
                    MCBrowseItem *item = [[MCBrowseItem alloc] init];
                    item.browseId = browseId;
                    item.title = title;
                    item.subtitle = subtitle;
                    item.artworkURLString = [self thumbnailURLFromRenderer:renderer];
                    item.isArtist = isArtist;
                    [items addObject:item];
                }
            }
        }
        for (id val in dict.allValues) {
            [self visitBrowseItemsFromObject:val intoArray:items seenIds:seen isArtist:isArtist];
        }
    }
}

- (nullable NSDictionary *)findFirstDictionaryForKey:(NSString *)key inObject:(id)obj {
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)obj) {
            NSDictionary *found = [self findFirstDictionaryForKey:key inObject:item];
            if (found) return found;
        }
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;
        if ([dict[key] isKindOfClass:[NSDictionary class]]) return dict[key];
        for (id val in dict.allValues) {
            NSDictionary *found = [self findFirstDictionaryForKey:key inObject:val];
            if (found) return found;
        }
    }
    return nil;
}

- (void)collectPlaylistPanelRenderersFromObject:(id)obj intoArray:(NSMutableArray<MCTrack *> *)tracks seenIds:(NSMutableSet<NSString *> *)seenIds {
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)obj) {
            [self collectPlaylistPanelRenderersFromObject:item intoArray:tracks seenIds:seenIds];
        }
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;
        NSDictionary *panel = dict[@"playlistPanelVideoRenderer"];
        if ([panel isKindOfClass:[NSDictionary class]]) {
            NSString *videoId = panel[@"videoId"];
            if ([videoId isKindOfClass:[NSString class]] && videoId.length > 0 && ![seenIds containsObject:videoId]) {
                [seenIds addObject:videoId];
                NSString *title = [self joinedRunsFromTextDict:panel[@"title"]] ?: @"Unknown Track";
                NSString *byline = [self joinedRunsFromTextDict:panel[@"longBylineText"]] ?: @"";
                NSString *artist = [[byline componentsSeparatedByString:@" • "] firstObject] ?: byline;
                NSString *duration = [self joinedRunsFromTextDict:panel[@"lengthText"]];
                NSString *artURL = [self thumbnailURLFromRenderer:panel];
                MCTrack *track = [[MCTrack alloc] initWithVideoId:videoId title:title artist:artist album:nil artworkURLString:artURL durationText:duration];
                track.queueTier = MCQueueTierAutoplay;
                [tracks addObject:track];
            }
        }
        for (id val in dict.allValues) {
            [self collectPlaylistPanelRenderersFromObject:val intoArray:tracks seenIds:seenIds];
        }
    }
}

- (nullable NSString *)textFromFlexColumn:(NSArray *)columns index:(NSUInteger)idx {
    if (![columns isKindOfClass:[NSArray class]] || idx >= columns.count) return nil;
    NSDictionary *col = columns[idx];
    NSDictionary *inner = [col isKindOfClass:[NSDictionary class]] ? col[@"musicResponsiveListItemFlexColumnRenderer"] : nil;
    NSDictionary *textDict = [inner isKindOfClass:[NSDictionary class]] ? inner[@"text"] : nil;
    return [self joinedRunsFromTextDict:textDict];
}

- (nullable NSString *)joinedRunsFromTextDict:(nullable NSDictionary *)textDict {
    if (![textDict isKindOfClass:[NSDictionary class]]) return nil;
    NSArray *runs = textDict[@"runs"];
    if (![runs isKindOfClass:[NSArray class]]) return nil;
    NSMutableString *out = [NSMutableString string];
    for (NSDictionary *run in runs) {
        if ([run isKindOfClass:[NSDictionary class]] && [run[@"text"] isKindOfClass:[NSString class]]) {
            [out appendString:run[@"text"]];
        }
    }
    return out.length > 0 ? out : nil;
}

- (nullable NSString *)thumbnailURLFromRenderer:(NSDictionary *)renderer {
    if (![renderer isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary *thumb = renderer[@"thumbnailRenderer"] ?: renderer[@"thumbnail"];
    NSDictionary *musicThumb = [thumb isKindOfClass:[NSDictionary class]] ? thumb[@"musicThumbnailRenderer"] : nil;
    NSDictionary *inner = [musicThumb isKindOfClass:[NSDictionary class]] ? musicThumb[@"thumbnail"] : thumb;
    NSArray *thumbnails = [inner isKindOfClass:[NSDictionary class]] ? inner[@"thumbnails"] : nil;
    NSDictionary *last = [thumbnails isKindOfClass:[NSArray class]] ? [thumbnails lastObject] : nil;
    NSString *url = [last isKindOfClass:[NSDictionary class]] ? last[@"url"] : nil;
    if (![url isKindOfClass:[NSString class]] || url.length == 0) return nil;
    if ([url hasPrefix:@"http://"]) {
        url = [@"https://" stringByAppendingString:[url substringFromIndex:7]];
    }
    if ([url mc_containsString:@"googleusercontent.com"]) {
        NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:@"=w\\d+-h\\d+[^\\s]*" options:0 error:nil];
        if ([rx numberOfMatchesInString:url options:0 range:NSMakeRange(0, url.length)] > 0) {
            url = [rx stringByReplacingMatchesInString:url options:0 range:NSMakeRange(0, url.length) withTemplate:@"=w544-h544-l90-rj"];
        }
    }
    return url;
}

@end
