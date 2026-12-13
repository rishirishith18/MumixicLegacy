#import <UIKit/UIKit.h>
#import "MCTrack.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString *const MCPlaylistsDidChangeNotification;
extern NSString *const MCCustomCoversDidChangeNotification;
extern NSString *const MCRecentlyPlayedDidChangeNotification;
extern NSString *const MCFavoritesDidChangeNotification;

@interface MCPlaylist : NSObject
@property (nonatomic, copy) NSString *playlistId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSMutableArray<MCTrack *> *tracks;
@end

@interface MCPlaylistManager : NSObject

+ (instancetype)sharedManager;

@property (nonatomic, strong, readonly) NSArray<MCPlaylist *> *playlists;
@property (nonatomic, strong, readonly) NSArray<MCTrack *> *recentlyPlayedTracks;
@property (nonatomic, strong, readonly) NSArray<MCTrack *> *favoriteTracks;

- (MCPlaylist *)createPlaylistWithName:(NSString *)name;
- (void)deletePlaylistWithId:(NSString *)playlistId;
- (void)addTrack:(MCTrack *)track toPlaylistWithId:(NSString *)playlistId;
- (void)removeTrackAtIndex:(NSInteger)index fromPlaylistWithId:(NSString *)playlistId;

- (BOOL)isFavoriteVideoId:(NSString *)videoId;
- (void)toggleFavoriteTrack:(MCTrack *)track;

- (void)recordRecentlyPlayedTrack:(MCTrack *)track;

// Custom cover images (for playlistId or track videoId)
- (void)setCustomCoverImage:(nullable UIImage *)image forKey:(NSString *)key;
- (nullable UIImage *)customCoverImageForKey:(NSString *)key;

@end

NS_ASSUME_NONNULL_END
