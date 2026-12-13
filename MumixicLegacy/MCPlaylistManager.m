#import "MCPlaylistManager.h"
#import "MCCompat.h"

NSString *const MCPlaylistsDidChangeNotification = @"MCPlaylistsDidChangeNotification";
NSString *const MCCustomCoversDidChangeNotification = @"MCCustomCoversDidChangeNotification";
NSString *const MCRecentlyPlayedDidChangeNotification = @"MCRecentlyPlayedDidChangeNotification";
NSString *const MCFavoritesDidChangeNotification = @"MCFavoritesDidChangeNotification";

static NSString *const kRecentlyPlayedDefaultsKey = @"mc_recently_played_v1";
static NSString *const kFavoritesDefaultsKey = @"mc_favorites_v1";

@implementation MCPlaylist
- (instancetype)init {
    self = [super init];
    if (self) {
        _tracks = [NSMutableArray array];
    }
    return self;
}
@end

@interface MCPlaylistManager ()
@property (nonatomic, strong) NSMutableArray<MCPlaylist *> *mutablePlaylists;
@property (nonatomic, strong) NSMutableArray<MCTrack *> *mutableRecentlyPlayed;
@property (nonatomic, strong) NSMutableArray<MCTrack *> *mutableFavorites;
@property (nonatomic, strong) NSCache<NSString *, UIImage *> *coverCache;
@end

@implementation MCPlaylistManager

+ (instancetype)sharedManager {
    static MCPlaylistManager *mgr = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        mgr = [[MCPlaylistManager alloc] init];
    });
    return mgr;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _mutablePlaylists = [NSMutableArray array];
        _mutableRecentlyPlayed = [NSMutableArray array];
        _mutableFavorites = [NSMutableArray array];
        _coverCache = [[NSCache alloc] init];
        [self loadPlaylists];
        [self loadRecentlyPlayed];
        [self loadFavorites];
    }
    return self;
}

- (NSArray<MCPlaylist *> *)playlists {
    return [self.mutablePlaylists copy];
}

- (NSString *)playlistsFilePath {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"playlists.json"];
}

- (NSString *)coversDirectoryPath {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"custom_covers"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)coverPathForKey:(NSString *)key {
    NSString *safe = [[key stringByReplacingOccurrencesOfString:@"/" withString:@"_"] stringByReplacingOccurrencesOfString:@":" withString:@"_"];
    return [[self coversDirectoryPath] stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.jpg", safe]];
}

#pragma mark - Playlists CRUD

- (MCPlaylist *)createPlaylistWithName:(NSString *)name {
    NSString *trimmed = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    MCPlaylist *pl = [[MCPlaylist alloc] init];
    pl.playlistId = MCUUIDString();
    pl.name = trimmed.length > 0 ? trimmed : @"New Playlist";
    [self.mutablePlaylists insertObject:pl atIndex:0];
    [self savePlaylists];
    [[NSNotificationCenter defaultCenter] postNotificationName:MCPlaylistsDidChangeNotification object:self];
    return pl;
}

- (void)deletePlaylistWithId:(NSString *)playlistId {
    NSInteger idx = [self indexOfPlaylistId:playlistId];
    if (idx == NSNotFound) return;
    [self.mutablePlaylists removeObjectAtIndex:idx];
    [self setCustomCoverImage:nil forKey:playlistId];
    [self savePlaylists];
    [[NSNotificationCenter defaultCenter] postNotificationName:MCPlaylistsDidChangeNotification object:self];
}

- (void)addTrack:(MCTrack *)track toPlaylistWithId:(NSString *)playlistId {
    NSInteger idx = [self indexOfPlaylistId:playlistId];
    if (idx == NSNotFound || !track) return;
    MCPlaylist *pl = self.mutablePlaylists[idx];
    [pl.tracks addObject:track];
    [self savePlaylists];
    [[NSNotificationCenter defaultCenter] postNotificationName:MCPlaylistsDidChangeNotification object:self];
}

- (void)removeTrackAtIndex:(NSInteger)index fromPlaylistWithId:(NSString *)playlistId {
    NSInteger idx = [self indexOfPlaylistId:playlistId];
    if (idx == NSNotFound) return;
    MCPlaylist *pl = self.mutablePlaylists[idx];
    if (index < 0 || index >= (NSInteger)pl.tracks.count) return;
    [pl.tracks removeObjectAtIndex:index];
    [self savePlaylists];
    [[NSNotificationCenter defaultCenter] postNotificationName:MCPlaylistsDidChangeNotification object:self];
}

- (NSInteger)indexOfPlaylistId:(NSString *)playlistId {
    for (NSInteger i = 0; i < (NSInteger)self.mutablePlaylists.count; i++) {
        if ([self.mutablePlaylists[i].playlistId isEqualToString:playlistId]) return i;
    }
    return NSNotFound;
}

#pragma mark - Persistence

- (void)savePlaylists {
    NSMutableArray *arr = [NSMutableArray array];
    for (MCPlaylist *pl in self.mutablePlaylists) {
        NSMutableArray *tArr = [NSMutableArray array];
        for (MCTrack *t in pl.tracks) {
            [tArr addObject:@{
                @"videoId": t.videoId ?: @"",
                @"title": t.title ?: @"",
                @"artist": t.artist ?: @"",
                @"album": t.album ?: @"",
                @"artworkURLString": t.artworkURLString ?: @"",
                @"durationText": t.durationText ?: @""
            }];
        }
        [arr addObject:@{
            @"playlistId": pl.playlistId ?: @"",
            @"name": pl.name ?: @"",
            @"tracks": tArr
        }];
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:arr options:0 error:nil];
    if (data) {
        [data writeToFile:[self playlistsFilePath] atomically:YES];
    }
}

- (void)loadPlaylists {
    NSData *data = [NSData dataWithContentsOfFile:[self playlistsFilePath]];
    if (!data) return;
    NSArray *arr = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![arr isKindOfClass:[NSArray class]]) return;
    [self.mutablePlaylists removeAllObjects];

    for (NSDictionary *dict in arr) {
        if (![dict isKindOfClass:[NSDictionary class]]) continue;
        MCPlaylist *pl = [[MCPlaylist alloc] init];
        pl.playlistId = dict[@"playlistId"] ?: MCUUIDString();
        pl.name = dict[@"name"] ?: @"Playlist";
        NSArray *tArr = dict[@"tracks"];
        if ([tArr isKindOfClass:[NSArray class]]) {
            for (NSDictionary *td in tArr) {
                if (![td isKindOfClass:[NSDictionary class]]) continue;
                NSString *vid = td[@"videoId"];
                if (vid.length == 0) continue;
                NSString *album = [td[@"album"] length] > 0 ? td[@"album"] : nil;
                NSString *art = [td[@"artworkURLString"] length] > 0 ? td[@"artworkURLString"] : nil;
                NSString *dur = [td[@"durationText"] length] > 0 ? td[@"durationText"] : nil;
                MCTrack *t = [[MCTrack alloc] initWithVideoId:vid
                                                        title:td[@"title"] ?: @"Unknown"
                                                       artist:td[@"artist"] ?: @"Unknown"
                                                        album:album
                                             artworkURLString:art
                                                 durationText:dur];
                [pl.tracks addObject:t];
            }
        }
        [self.mutablePlaylists addObject:pl];
    }
}

#pragma mark - Custom Covers

- (void)setCustomCoverImage:(nullable UIImage *)image forKey:(NSString *)key {
    if (key.length == 0) return;
    NSString *path = [self coverPathForKey:key];
    if (image) {
        [self.coverCache setObject:image forKey:key];
        NSData *jpeg = UIImageJPEGRepresentation(image, 0.85);
        [jpeg writeToFile:path atomically:YES];
    } else {
        [self.coverCache removeObjectForKey:key];
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:MCCustomCoversDidChangeNotification object:self];
}

- (nullable UIImage *)customCoverImageForKey:(NSString *)key {
    if (key.length == 0) return nil;
    UIImage *cached = [self.coverCache objectForKey:key];
    if (cached) return cached;
    NSString *path = [self coverPathForKey:key];
    UIImage *disk = [UIImage imageWithContentsOfFile:path];
    if (disk) [self.coverCache setObject:disk forKey:key];
    return disk;
}

#pragma mark - Recently Played

- (NSArray<MCTrack *> *)recentlyPlayedTracks {
    return [self.mutableRecentlyPlayed copy];
}

- (void)recordRecentlyPlayedTrack:(MCTrack *)track {
    if (!track || track.videoId.length == 0) return;
    NSMutableIndexSet *dups = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < self.mutableRecentlyPlayed.count; i++) {
        if ([self.mutableRecentlyPlayed[i].videoId isEqualToString:track.videoId]) {
            [dups addIndex:i];
        }
    }
    [self.mutableRecentlyPlayed removeObjectsAtIndexes:dups];
    [self.mutableRecentlyPlayed insertObject:track atIndex:0];
    while (self.mutableRecentlyPlayed.count > 20) {
        [self.mutableRecentlyPlayed removeLastObject];
    }
    [self saveRecentlyPlayed];
    [[NSNotificationCenter defaultCenter] postNotificationName:MCRecentlyPlayedDidChangeNotification object:self];
}

- (void)saveRecentlyPlayed {
    NSMutableArray *arr = [NSMutableArray array];
    for (MCTrack *t in self.mutableRecentlyPlayed) {
        [arr addObject:@{
            @"videoId": t.videoId ?: @"",
            @"title": t.title ?: @"",
            @"artist": t.artist ?: @"",
            @"album": t.album ?: @"",
            @"artworkURLString": t.artworkURLString ?: @"",
            @"durationText": t.durationText ?: @""
        }];
    }
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:kRecentlyPlayedDefaultsKey];
}

- (void)loadRecentlyPlayed {
    NSArray *arr = [[NSUserDefaults standardUserDefaults] arrayForKey:kRecentlyPlayedDefaultsKey];
    if (![arr isKindOfClass:[NSArray class]]) return;
    [self.mutableRecentlyPlayed removeAllObjects];
    for (NSDictionary *td in arr) {
        if (![td isKindOfClass:[NSDictionary class]]) continue;
        NSString *vid = td[@"videoId"];
        if (![vid isKindOfClass:[NSString class]] || vid.length == 0) continue;
        MCTrack *t = [[MCTrack alloc] initWithVideoId:vid
                                                title:td[@"title"] ?: @"Unknown"
                                               artist:td[@"artist"] ?: @"Unknown"
                                                album:([td[@"album"] length] > 0 ? td[@"album"] : nil)
                                     artworkURLString:([td[@"artworkURLString"] length] > 0 ? td[@"artworkURLString"] : nil)
                                         durationText:([td[@"durationText"] length] > 0 ? td[@"durationText"] : nil)];
        [self.mutableRecentlyPlayed addObject:t];
    }
}

#pragma mark - Favourites

- (NSArray<MCTrack *> *)favoriteTracks {
    return [self.mutableFavorites copy];
}

- (BOOL)isFavoriteVideoId:(NSString *)videoId {
    if (videoId.length == 0) return NO;
    for (MCTrack *t in self.mutableFavorites) {
        if ([t.videoId isEqualToString:videoId]) return YES;
    }
    return NO;
}

- (void)toggleFavoriteTrack:(MCTrack *)track {
    if (!track || track.videoId.length == 0) return;
    NSInteger foundIdx = NSNotFound;
    for (NSInteger i = 0; i < (NSInteger)self.mutableFavorites.count; i++) {
        if ([self.mutableFavorites[(NSUInteger)i].videoId isEqualToString:track.videoId]) {
            foundIdx = i;
            break;
        }
    }
    if (foundIdx != NSNotFound) {
        [self.mutableFavorites removeObjectAtIndex:(NSUInteger)foundIdx];
    } else {
        [self.mutableFavorites insertObject:track atIndex:0];
    }
    [self saveFavorites];
    [[NSNotificationCenter defaultCenter] postNotificationName:MCFavoritesDidChangeNotification object:self];
}

- (void)saveFavorites {
    NSMutableArray *arr = [NSMutableArray array];
    for (MCTrack *t in self.mutableFavorites) {
        [arr addObject:@{
            @"videoId": t.videoId ?: @"",
            @"title": t.title ?: @"",
            @"artist": t.artist ?: @"",
            @"album": t.album ?: @"",
            @"artworkURLString": t.artworkURLString ?: @"",
            @"durationText": t.durationText ?: @""
        }];
    }
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:kFavoritesDefaultsKey];
}

- (void)loadFavorites {
    NSArray *arr = [[NSUserDefaults standardUserDefaults] arrayForKey:kFavoritesDefaultsKey];
    if (![arr isKindOfClass:[NSArray class]]) return;
    [self.mutableFavorites removeAllObjects];
    for (NSDictionary *td in arr) {
        if (![td isKindOfClass:[NSDictionary class]]) continue;
        NSString *vid = td[@"videoId"];
        if (![vid isKindOfClass:[NSString class]] || vid.length == 0) continue;
        MCTrack *t = [[MCTrack alloc] initWithVideoId:vid
                                                title:td[@"title"] ?: @"Unknown"
                                               artist:td[@"artist"] ?: @"Unknown"
                                                album:([td[@"album"] length] > 0 ? td[@"album"] : nil)
                                     artworkURLString:([td[@"artworkURLString"] length] > 0 ? td[@"artworkURLString"] : nil)
                                         durationText:([td[@"durationText"] length] > 0 ? td[@"durationText"] : nil)];
        [self.mutableFavorites addObject:t];
    }
}

@end
