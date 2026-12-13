#import "MCHomeViewController.h"
#import "MCYouTubeMusicClient.h"
#import "MCPlayerEngine.h"
#import "MCPlaylistManager.h"
#import "MCDownloadManager.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCArtistViewController.h"
#import "MCCommunityPlaylistViewController.h"
#import "MCCompat.h"

static NSString *const kHomeGridModeDefaultsKey = @"mc_home_grid_mode";

@interface MCHomeViewController ()
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong, nullable) id refreshControl;
@property (nonatomic, strong) UILabel *brandLabel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *viewModeButton;
@property (nonatomic, strong) NSArray<MCHomeSection *> *sections;
@property (nonatomic, assign) BOOL isGridMode;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation MCHomeViewController

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.navigationController.navigationBarHidden = YES;
    self.isGridMode = [[NSUserDefaults standardUserDefaults] boolForKey:kHomeGridModeDefaultsKey];

    [self setupUI];
    [self loadHome];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuildContent) name:MCRecentlyPlayedDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuildContent) name:MCDownloadsDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuildContent) name:MCCustomCoversDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupUI {
    self.scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scrollView.backgroundColor = [UIColor blackColor];
    self.scrollView.alwaysBounceVertical = YES;
    self.scrollView.contentInset = UIEdgeInsetsMake(0, 0, 128, 0);
    [self.view addSubview:self.scrollView];

    Class rcClass = NSClassFromString(@"UIRefreshControl");
    if (rcClass) {
        UIRefreshControl *rc = [[rcClass alloc] init];
        rc.tintColor = [UIColor whiteColor];
        [rc addTarget:self action:@selector(loadHome) forControlEvents:UIControlEventValueChanged];
        [self.scrollView addSubview:rc];
        self.refreshControl = rc;
    }

    self.brandLabel = [[UILabel alloc] init];
    self.brandLabel.backgroundColor = [UIColor clearColor];
    self.brandLabel.text = @"mumixic";
    self.brandLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1.0];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.backgroundColor = [UIColor clearColor];
    self.titleLabel.text = @"home";
    self.titleLabel.textColor = [UIColor whiteColor];

    self.viewModeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.viewModeButton.layer.cornerRadius = 17.0;
    self.viewModeButton.layer.borderWidth = 1.4;
    self.viewModeButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    [self.viewModeButton addTarget:self action:@selector(toggleViewMode) forControlEvents:UIControlEventTouchUpInside];
    [self updateViewModeIcon];

    [self rebuildContent];
}

- (void)updateViewModeIcon {
    UIImage *img = self.isGridMode ? [MCIconRenderer listIconWithSize:17] : [MCIconRenderer gridIconWithSize:17];
    [self.viewModeButton setImage:img forState:UIControlStateNormal];
}

- (void)toggleViewMode {
    self.isGridMode = !self.isGridMode;
    [[NSUserDefaults standardUserDefaults] setBool:self.isGridMode forKey:kHomeGridModeDefaultsKey];
    [self updateViewModeIcon];
    [self rebuildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (fabs(self.view.bounds.size.width - self.lastLayoutWidth) > 0.5) {
        self.lastLayoutWidth = self.view.bounds.size.width;
        [self rebuildContent];
    }
}

- (void)loadHome {
    [[MCYouTubeMusicClient sharedClient] fetchHomeSectionsWithCompletion:^(NSArray<MCHomeSection *> *sections, NSError *error) {
        if ([self.refreshControl respondsToSelector:@selector(endRefreshing)]) {
            [self.refreshControl performSelector:@selector(endRefreshing)];
        }
        if (sections.count > 0) {
            self.sections = sections;
            [self rebuildContent];
        }
    }];
}

- (void)rebuildContent {
    for (UIView *sub in [self.scrollView.subviews copy]) {
        if (sub != self.refreshControl) {
            [sub removeFromSuperview];
        }
    }

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat h = self.view.bounds.size.height;
    BOOL isPad = MCIsIPad();
    BOOL isLandscape = (w > h);
    CGFloat pad = isPad ? 32.0 : 18.0;
    CGFloat topPad = (isLandscape && !isPad) ? 14.0 : 24.0;

    self.brandLabel.font = MCFontLight(isPad ? 19 : 17);
    self.brandLabel.frame = CGRectMake(pad, topPad, 200, 22);
    [self.scrollView addSubview:self.brandLabel];

    self.titleLabel.font = MCFontLight(isPad ? 50 : 42);
    self.titleLabel.frame = CGRectMake(pad, topPad + 20.0, 220, isPad ? 54 : 46);
    [self.scrollView addSubview:self.titleLabel];

    self.viewModeButton.frame = CGRectMake(w - pad - 34.0, topPad + 26.0, 34.0, 34.0);
    [self.scrollView addSubview:self.viewModeButton];

    CGFloat y = topPad + (isPad ? 84.0 : 78.0);

    NSInteger cols = 2;
    if (isPad) cols = isLandscape ? 4 : 3;
    else if (isLandscape) cols = 3;
    CGFloat gap = isPad ? 16.0 : 12.0;
    CGFloat gridSq = floor((w - pad * 2.0 - gap * (cols - 1)) / cols);

    // 1. Recently Played
    NSArray<MCTrack *> *recent = [MCPlaylistManager sharedManager].recentlyPlayedTracks;
    if (recent.count > 0) {
        y = [self addSectionHeader:@"recently played" pad:pad width:w y:y];
        if (self.isGridMode) {
            y = [self addTrackGrid:recent sectionIndex:-1 cols:cols sq:gridSq gap:gap pad:pad y:y];
        } else {
            CGFloat sq = isPad ? 144.0 : (isLandscape ? 104.0 : 114.0);
            y = [self addTrackCarousel:recent sectionIndex:-1 sq:sq pad:pad width:w y:y];
        }
    }

    // 2. YouTube Music Home & Explore Sections
    for (NSUInteger sIdx = 0; sIdx < self.sections.count; sIdx++) {
        MCHomeSection *sec = self.sections[sIdx];
        if (sec.tracks.count == 0 && sec.items.count == 0) continue;

        y = [self addSectionHeader:[sec.title lowercaseString] pad:pad width:w y:y];

        if (sec.tracks.count > 0) {
            if (self.isGridMode) {
                y = [self addTrackGrid:sec.tracks sectionIndex:(NSInteger)sIdx cols:cols sq:gridSq gap:gap pad:pad y:y];
            } else if (sIdx == 0) {
                CGFloat sq = isPad ? 160.0 : (isLandscape ? 116.0 : 128.0);
                y = [self addTrackCarousel:sec.tracks sectionIndex:(NSInteger)sIdx sq:sq pad:pad width:w y:y];
            } else {
                NSUInteger limit = MIN((NSUInteger)6, sec.tracks.count);
                for (NSUInteger i = 0; i < limit; i++) {
                    y = [self addTrackRow:sec.tracks[i] sectionIndex:(NSInteger)sIdx row:(NSInteger)i pad:pad width:w y:y];
                }
                y += 12.0;
            }
        }

        if (sec.items.count > 0) {
            if (self.isGridMode) {
                y = [self addBrowseGrid:sec.items sectionIndex:(NSInteger)sIdx cols:cols sq:gridSq gap:gap pad:pad y:y];
            } else {
                CGFloat sq = isPad ? 156.0 : (isLandscape ? 116.0 : 128.0);
                y = [self addBrowseCarousel:sec.items sectionIndex:(NSInteger)sIdx sq:sq pad:pad width:w y:y];
            }
        }
    }

    self.scrollView.contentSize = CGSizeMake(w, MAX(h + 1.0, y + 16.0));
}

- (CGFloat)addSectionHeader:(NSString *)title pad:(CGFloat)pad width:(CGFloat)w y:(CGFloat)y {
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, w - pad * 2.0, 26)];
    lbl.backgroundColor = [UIColor clearColor];
    lbl.text = title;
    lbl.textColor = [UIColor whiteColor];
    lbl.font = MCFontLight(MCIsIPad() ? 22 : 20);
    [self.scrollView addSubview:lbl];
    return y + 32.0;
}

- (UIView *)buildTrackCard:(MCTrack *)track tag:(NSInteger)encodedTag size:(CGFloat)sq {
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0, 0, sq, sq + 42)];
    card.backgroundColor = [UIColor blackColor];
    card.tag = encodedTag;
    card.userInteractionEnabled = YES;

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(trackCardTapped:)];
    [card addGestureRecognizer:tap];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(trackCardLongPressed:)];
    [card addGestureRecognizer:lp];

    UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, sq, sq)];
    art.backgroundColor = [UIColor colorWithWhite:0.14 alpha:1.0];
    art.contentMode = UIViewContentModeScaleAspectFill;
    art.clipsToBounds = YES;
    [MCImageLoader loadArtworkForTrack:track intoImageView:art];
    [card addSubview:art];

    if ([[MCDownloadManager sharedManager] isDownloadedVideoId:track.videoId]) {
        UIView *badge = [[UIView alloc] initWithFrame:CGRectMake(sq - 22, sq - 22, 18, 18)];
        badge.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.7];
        badge.layer.cornerRadius = 9.0;
        UIImageView *chk = [[UIImageView alloc] initWithFrame:CGRectMake(2, 2, 14, 14)];
        chk.image = [MCIconRenderer checkmarkIconWithSize:14 color:[UIColor colorWithRed:0.35 green:0.85 blue:0.55 alpha:1.0]];
        [badge addSubview:chk];
        [card addSubview:badge];
    }

    UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, sq + 5, sq, 18)];
    tLbl.backgroundColor = [UIColor clearColor];
    tLbl.text = track.title;
    tLbl.textColor = [UIColor whiteColor];
    tLbl.font = MCFontRegular(13);
    [card addSubview:tLbl];

    UILabel *aLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, sq + 23, sq, 16)];
    aLbl.backgroundColor = [UIColor clearColor];
    aLbl.text = track.artist;
    aLbl.textColor = [UIColor colorWithWhite:0.62 alpha:1.0];
    aLbl.font = MCFontLight(11);
    [card addSubview:aLbl];

    return card;
}

- (CGFloat)addTrackCarousel:(NSArray<MCTrack *> *)tracks sectionIndex:(NSInteger)sIdx sq:(CGFloat)sq pad:(CGFloat)pad width:(CGFloat)w y:(CGFloat)y {
    CGFloat cardH = sq + 44.0;
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y, w, cardH)];
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.alwaysBounceHorizontal = YES;
    CGFloat x = pad;
    CGFloat gap = MCIsIPad() ? 16.0 : 12.0;
    NSInteger base = (sIdx + 1) * 10000;
    for (NSUInteger i = 0; i < tracks.count; i++) {
        UIView *card = [self buildTrackCard:tracks[i] tag:(base + (NSInteger)i) size:sq];
        CGRect f = card.frame;
        f.origin = CGPointMake(x, 0);
        card.frame = f;
        [scroll addSubview:card];
        x += sq + gap;
    }
    scroll.contentSize = CGSizeMake(MAX(w, x + pad - gap), cardH);
    [self.scrollView addSubview:scroll];
    return y + cardH + 14.0;
}

- (CGFloat)addTrackGrid:(NSArray<MCTrack *> *)tracks sectionIndex:(NSInteger)sIdx cols:(NSInteger)cols sq:(CGFloat)sq gap:(CGFloat)gap pad:(CGFloat)pad y:(CGFloat)y {
    NSInteger base = (sIdx + 1) * 10000;
    NSUInteger count = MIN((NSUInteger)8, tracks.count);
    CGFloat rowH = sq + 48.0;
    for (NSUInteger i = 0; i < count; i++) {
        NSInteger col = (NSInteger)(i % (NSUInteger)cols);
        NSInteger row = (NSInteger)(i / (NSUInteger)cols);
        UIView *card = [self buildTrackCard:tracks[i] tag:(base + (NSInteger)i) size:sq];
        CGRect f = card.frame;
        f.origin = CGPointMake(pad + col * (sq + gap), y + row * rowH);
        card.frame = f;
        [self.scrollView addSubview:card];
    }
    NSInteger numRows = (NSInteger)((count + (NSUInteger)cols - 1) / (NSUInteger)cols);
    return y + numRows * rowH + 8.0;
}

- (CGFloat)addBrowseCarousel:(NSArray<MCBrowseItem *> *)items sectionIndex:(NSInteger)sIdx sq:(CGFloat)sq pad:(CGFloat)pad width:(CGFloat)w y:(CGFloat)y {
    CGFloat cardH = sq + 44.0;
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y, w, cardH)];
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.alwaysBounceHorizontal = YES;
    CGFloat x = pad;
    CGFloat gap = MCIsIPad() ? 16.0 : 12.0;
    NSInteger base = 1000000 + sIdx * 10000;
    for (NSUInteger i = 0; i < items.count; i++) {
        UIView *card = [self buildBrowseCard:items[i] tag:(base + (NSInteger)i) size:sq];
        CGRect f = card.frame;
        f.origin = CGPointMake(x, 0);
        card.frame = f;
        [scroll addSubview:card];
        x += sq + gap;
    }
    scroll.contentSize = CGSizeMake(MAX(w, x + pad - gap), cardH);
    [self.scrollView addSubview:scroll];
    return y + cardH + 14.0;
}

- (CGFloat)addBrowseGrid:(NSArray<MCBrowseItem *> *)items sectionIndex:(NSInteger)sIdx cols:(NSInteger)cols sq:(CGFloat)sq gap:(CGFloat)gap pad:(CGFloat)pad y:(CGFloat)y {
    NSInteger base = 1000000 + sIdx * 10000;
    NSUInteger count = MIN((NSUInteger)8, items.count);
    CGFloat rowH = sq + 48.0;
    for (NSUInteger i = 0; i < count; i++) {
        NSInteger col = (NSInteger)(i % (NSUInteger)cols);
        NSInteger row = (NSInteger)(i / (NSUInteger)cols);
        UIView *card = [self buildBrowseCard:items[i] tag:(base + (NSInteger)i) size:sq];
        CGRect f = card.frame;
        f.origin = CGPointMake(pad + col * (sq + gap), y + row * rowH);
        card.frame = f;
        [self.scrollView addSubview:card];
    }
    NSInteger numRows = (NSInteger)((count + (NSUInteger)cols - 1) / (NSUInteger)cols);
    return y + numRows * rowH + 8.0;
}

- (UIView *)buildBrowseCard:(MCBrowseItem *)item tag:(NSInteger)encodedTag size:(CGFloat)sq {
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0, 0, sq, sq + 42)];
    card.backgroundColor = [UIColor blackColor];
    card.tag = encodedTag;
    card.userInteractionEnabled = YES;

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(browseCardTapped:)];
    [card addGestureRecognizer:tap];

    UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, sq, sq)];
    art.backgroundColor = [UIColor colorWithWhite:0.14 alpha:1.0];
    art.contentMode = UIViewContentModeScaleAspectFill;
    art.clipsToBounds = YES;
    if (item.isArtist) art.layer.cornerRadius = sq / 2.0;
    [MCImageLoader loadImageFromURLString:item.artworkURLString intoImageView:art];
    [card addSubview:art];

    UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, sq + 5, sq, 18)];
    tLbl.backgroundColor = [UIColor clearColor];
    tLbl.text = item.title;
    tLbl.textColor = [UIColor whiteColor];
    tLbl.font = MCFontRegular(13);
    [card addSubview:tLbl];

    UILabel *sLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, sq + 23, sq, 16)];
    sLbl.backgroundColor = [UIColor clearColor];
    sLbl.text = item.subtitle ?: (item.isArtist ? @"Artist" : @"Playlist");
    sLbl.textColor = [UIColor colorWithWhite:0.62 alpha:1.0];
    sLbl.font = MCFontLight(11);
    [card addSubview:sLbl];

    return card;
}

- (CGFloat)addTrackRow:(MCTrack *)track sectionIndex:(NSInteger)sIdx row:(NSInteger)rowIdx pad:(CGFloat)pad width:(CGFloat)w y:(CGFloat)y {
    NSInteger encoded = (sIdx + 1) * 10000 + rowIdx;
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(0, y, w, 62)];
    row.tag = encoded;
    row.userInteractionEnabled = YES;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(trackCardTapped:)];
    [row addGestureRecognizer:tap];

    UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(pad, 7, 48, 48)];
    art.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
    art.contentMode = UIViewContentModeScaleAspectFill;
    art.clipsToBounds = YES;
    [MCImageLoader loadArtworkForTrack:track intoImageView:art];
    [row addSubview:art];

    UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(pad + 58, 10, w - pad * 2.0 - 96, 21)];
    tLbl.backgroundColor = [UIColor clearColor];
    tLbl.text = track.title;
    tLbl.textColor = [UIColor whiteColor];
    tLbl.font = MCFontRegular(16);
    [row addSubview:tLbl];

    UILabel *aLbl = [[UILabel alloc] initWithFrame:CGRectMake(pad + 58, 32, w - pad * 2.0 - 96, 18)];
    aLbl.backgroundColor = [UIColor clearColor];
    aLbl.text = track.artist;
    aLbl.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    aLbl.font = MCFontLight(13);
    [row addSubview:aLbl];

    UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    moreBtn.frame = CGRectMake(w - pad - 34, 14, 34, 34);
    [moreBtn setImage:[MCIconRenderer moreIconWithSize:18] forState:UIControlStateNormal];
    moreBtn.tag = encoded;
    [moreBtn addTarget:self action:@selector(rowMoreTapped:) forControlEvents:UIControlEventTouchUpInside];
    [row addSubview:moreBtn];

    [self.scrollView addSubview:row];
    return y + 62.0;
}

#pragma mark - Tag Resolution & Actions

- (nullable MCTrack *)trackForTag:(NSInteger)tag {
    NSInteger bucket = tag / 10000;
    NSInteger idx = tag % 10000;
    if (bucket == 0) {
        NSArray<MCTrack *> *recent = [MCPlaylistManager sharedManager].recentlyPlayedTracks;
        if (idx >= 0 && idx < (NSInteger)recent.count) return recent[(NSUInteger)idx];
    } else {
        NSInteger sIdx = bucket - 1;
        if (sIdx >= 0 && sIdx < (NSInteger)self.sections.count) {
            NSArray<MCTrack *> *tracks = self.sections[(NSUInteger)sIdx].tracks;
            if (idx >= 0 && idx < (NSInteger)tracks.count) return tracks[(NSUInteger)idx];
        }
    }
    return nil;
}

- (nullable MCBrowseItem *)browseItemForTag:(NSInteger)tag {
    NSInteger rel = tag - 1000000;
    if (rel < 0) return nil;
    NSInteger sIdx = rel / 10000;
    NSInteger idx = rel % 10000;
    if (sIdx >= 0 && sIdx < (NSInteger)self.sections.count) {
        NSArray<MCBrowseItem *> *items = self.sections[(NSUInteger)sIdx].items;
        if (idx >= 0 && idx < (NSInteger)items.count) return items[(NSUInteger)idx];
    }
    return nil;
}

- (void)trackCardTapped:(UITapGestureRecognizer *)gr {
    MCTrack *track = [self trackForTag:gr.view.tag];
    if (track) {
        [[MCPlayerEngine sharedEngine] playTrackAndSeedRadio:track];
    }
}

- (void)trackCardLongPressed:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    MCTrack *track = [self trackForTag:gr.view.tag];
    if (track) [self showOptionsForTrack:track sourceView:gr.view];
}

- (void)rowMoreTapped:(UIButton *)sender {
    MCTrack *track = [self trackForTag:sender.tag];
    if (track) [self showOptionsForTrack:track sourceView:sender];
}

- (void)browseCardTapped:(UITapGestureRecognizer *)gr {
    MCBrowseItem *item = [self browseItemForTag:gr.view.tag];
    if (!item) return;
    if (item.isArtist) {
        MCArtistViewController *vc = [[MCArtistViewController alloc] initWithBrowseItem:item];
        [self presentViewController:vc animated:YES completion:nil];
    } else {
        MCCommunityPlaylistViewController *vc = [[MCCommunityPlaylistViewController alloc] initWithBrowseItem:item];
        [self presentViewController:vc animated:YES completion:nil];
    }
}

- (void)showOptionsForTrack:(MCTrack *)track sourceView:(UIView *)sourceView {
    NSMutableArray<MCActionOption *> *opts = [NSMutableArray array];
    __weak typeof(self) weakSelf = self;
    BOOL isFav = [[MCPlaylistManager sharedManager] isFavoriteVideoId:track.videoId];
    [opts addObject:[MCActionOption optionWithTitle:(isFav ? @"Remove from Favourites" : @"Add to Favourites") destructive:NO handler:^{
        [[MCPlaylistManager sharedManager] toggleFavoriteTrack:track];
    }]];
    [opts addObject:[MCActionOption optionWithTitle:@"Play Next" destructive:NO handler:^{
        [[MCPlayerEngine sharedEngine] playNext:track];
    }]];
    [opts addObject:[MCActionOption optionWithTitle:@"Add to Up Next" destructive:NO handler:^{
        [[MCPlayerEngine sharedEngine] addToQueue:track];
    }]];
    MCDownloadManager *dm = [MCDownloadManager sharedManager];
    if ([dm isDownloadedVideoId:track.videoId]) {
        [opts addObject:[MCActionOption optionWithTitle:@"Remove Offline Download" destructive:YES handler:^{
            [dm removeDownloadForVideoId:track.videoId];
        }]];
    } else if (![dm isDownloadingVideoId:track.videoId]) {
        [opts addObject:[MCActionOption optionWithTitle:@"Download for Offline" destructive:NO handler:^{
            [dm downloadTrack:track];
        }]];
    }
    [opts addObject:[MCActionOption optionWithTitle:@"Add to Playlist" destructive:NO handler:^{
        [weakSelf presentAddToPlaylistForTrack:track sourceView:sourceView];
    }]];
    MCPresentActionSheet(self, track.title, track.artist, sourceView, opts);
}

- (void)presentAddToPlaylistForTrack:(MCTrack *)track sourceView:(UIView *)sourceView {
    NSMutableArray<MCActionOption *> *opts = [NSMutableArray array];
    __weak typeof(self) weakSelf = self;
    for (MCPlaylist *pl in [MCPlaylistManager sharedManager].playlists) {
        [opts addObject:[MCActionOption optionWithTitle:pl.name destructive:NO handler:^{
            [[MCPlaylistManager sharedManager] addTrack:track toPlaylistWithId:pl.playlistId];
        }]];
    }
    [opts addObject:[MCActionOption optionWithTitle:@"+ New Playlist" destructive:NO handler:^{
        MCPresentTextPrompt(weakSelf, @"New Playlist", nil, @"Playlist name", @"Create & Add", ^(NSString *name) {
            MCPlaylist *created = [[MCPlaylistManager sharedManager] createPlaylistWithName:(name.length > 0 ? name : @"New Playlist")];
            [[MCPlaylistManager sharedManager] addTrack:track toPlaylistWithId:created.playlistId];
        });
    }]];
    MCPresentActionSheet(self, @"Add to Playlist", track.title, sourceView, opts);
}

@end
