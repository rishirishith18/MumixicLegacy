#import <Foundation/Foundation.h>
#import "MCTrack.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MCAudioQualityTier) {
    MCAudioQualityHighAAC = 0,
    MCAudioQualityLosslessFLAC = 1,
    MCAudioQualityDataSaver = 2
};

typedef NS_ENUM(NSInteger, MCStreamSourceMode) {
    MCStreamSourceAutoYTThenSaavn = 0,
    MCStreamSourceYouTubeOnly = 1,
    MCStreamSourceJioSaavnOnly = 2,
    MCStreamSourceSaavnPreferred = 3
};

@interface MCResolvedStream : NSObject
@property (nonatomic, strong) NSURL *streamURL;
@property (nonatomic, copy) NSString *userAgent;
@property (nonatomic, copy) NSString *codecLabel;
@property (nonatomic, copy) NSString *sourceName;
@property (nonatomic, assign) NSInteger bitrateKbps;
@property (nonatomic, assign) NSInteger sampleRateHz;
@property (nonatomic, assign) uint64_t indexRangeEnd;
@property (nonatomic, assign) uint64_t contentLength;
@property (nonatomic, assign) long long approxDurationMs;
@property (nonatomic, assign) BOOL isHLS;
@property (nonatomic, assign) BOOL isProgressiveMP4;
@end

@interface MCBrowseItem : NSObject
@property (nonatomic, copy) NSString *browseId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *artworkURLString;
@property (nonatomic, assign) BOOL isArtist;
@end

@interface MCArtistPage : NSObject
@property (nonatomic, copy) NSString *browseId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy, nullable) NSString *subscriberText;
@property (nonatomic, copy, nullable) NSString *artworkURLString;
@property (nonatomic, strong) NSArray<MCTrack *> *songs;
@property (nonatomic, copy, nullable) NSString *topSongsBrowseId;
@property (nonatomic, copy, nullable) NSString *topSongsParams;
@property (nonatomic, strong) NSArray<MCBrowseItem *> *albums;
@property (nonatomic, copy, nullable) NSString *albumsBrowseId;
@property (nonatomic, copy, nullable) NSString *albumsParams;
@property (nonatomic, strong) NSArray<MCBrowseItem *> *singles;
@property (nonatomic, copy, nullable) NSString *singlesBrowseId;
@property (nonatomic, copy, nullable) NSString *singlesParams;
@property (nonatomic, strong) NSArray<MCBrowseItem *> *featuredOn;
@property (nonatomic, copy, nullable) NSString *featuredOnBrowseId;
@property (nonatomic, copy, nullable) NSString *featuredOnParams;
@property (nonatomic, strong) NSArray<MCBrowseItem *> *relatedArtists;
@property (nonatomic, copy, nullable) NSString *relatedArtistsBrowseId;
@property (nonatomic, copy, nullable) NSString *relatedArtistsParams;
@property (nonatomic, copy, nullable) NSString *aboutText;
@end

@interface MCCommunityPlaylistPage : NSObject
@property (nonatomic, copy) NSString *browseId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *artworkURLString;
@property (nonatomic, strong) NSArray<MCTrack *> *tracks;
@end

@interface MCHomeSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) NSArray<MCTrack *> *tracks;
@property (nonatomic, strong) NSArray<MCBrowseItem *> *items;
@end

@interface MCYouTubeMusicClient : NSObject

+ (instancetype)sharedClient;

@property (nonatomic, assign) MCAudioQualityTier preferredAudioQuality;
@property (nonatomic, assign) MCStreamSourceMode streamSourceMode;

- (void)fetchHomeQuickPicksWithCompletion:(void (^)(NSArray<MCTrack *> * _Nullable tracks, NSError * _Nullable error))completion;
- (void)fetchHomeSectionsWithCompletion:(void (^)(NSArray<MCHomeSection *> * _Nullable sections, NSError * _Nullable error))completion;
- (void)fetchTrendingCommunityPlaylistsWithCompletion:(void (^)(NSArray<MCBrowseItem *> * _Nullable items, NSError * _Nullable error))completion;
- (void)searchTracksWithQuery:(NSString *)query completion:(void (^)(NSArray<MCTrack *> * _Nullable tracks, NSError * _Nullable error))completion;
- (void)searchBrowseItemsWithQuery:(NSString *)query isArtist:(BOOL)isArtist completion:(void (^)(NSArray<MCBrowseItem *> * _Nullable items, NSError * _Nullable error))completion;
- (void)fetchArtistWithBrowseId:(NSString *)browseId fallbackItem:(nullable MCBrowseItem *)fallback completion:(void (^)(MCArtistPage * _Nullable page, NSError * _Nullable error))completion;
- (void)fetchBrowseSectionTracksWithBrowseId:(NSString *)browseId params:(nullable NSString *)params completion:(void (^)(NSArray<MCTrack *> * _Nullable tracks, NSError * _Nullable error))completion;
- (void)fetchBrowseSectionItemsWithBrowseId:(NSString *)browseId params:(nullable NSString *)params isArtist:(BOOL)isArtist completion:(void (^)(NSArray<MCBrowseItem *> * _Nullable items, NSError * _Nullable error))completion;
- (void)fetchCommunityPlaylistWithBrowseId:(NSString *)browseId fallbackItem:(nullable MCBrowseItem *)fallback completion:(void (^)(MCCommunityPlaylistPage * _Nullable page, NSError * _Nullable error))completion;
- (void)fetchUpNextForVideoId:(NSString *)videoId completion:(void (^)(NSArray<MCTrack *> * _Nullable tracks, NSError * _Nullable error))completion;
- (void)fetchLyricsForVideoId:(NSString *)videoId completion:(void (^)(NSString * _Nullable lyricsText, NSString * _Nullable source, NSError * _Nullable error))completion;
- (void)resolveStreamForVideoId:(NSString *)videoId completion:(void (^)(MCResolvedStream * _Nullable stream, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
