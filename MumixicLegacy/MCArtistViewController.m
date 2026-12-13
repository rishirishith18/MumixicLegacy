#import "MCArtistViewController.h"
#import "MCCommunityPlaylistViewController.h"
#import "MCShowAllViewController.h"
#import "MCPlayerEngine.h"
#import "MCPlaylistManager.h"
#import "MCDownloadManager.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCCompat.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const kArtistGridModeKey = @"mc_artist_grid_mode";

@interface MCArtistViewController ()
@property (nonatomic, strong) MCBrowseItem *browseItem;
@property (nonatomic, strong) MCArtistPage *artistPage;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UIButton *backBtn;
@property (nonatomic, strong) UIButton *viewModeBtn;
@property (nonatomic, assign) BOOL isGridMode;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation MCArtistViewController

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (instancetype)initWithBrowseItem:(MCBrowseItem *)item {
    self = [super init];
    if (self) {
        _browseItem = item;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.isGridMode = [[NSUserDefaults standardUserDefaults] boolForKey:kArtistGridModeKey];

    self.scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scrollView.backgroundColor = [UIColor blackColor];
    self.scrollView.contentInset = UIEdgeInsetsMake(0, 0, 120, 0);
    [self.view addSubview:self.scrollView];

    self.backBtn = [self circleButtonWithSize:34 icon:[MCIconRenderer backIconWithSize:18]];
    self.backBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.5];
    [self.backBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.backBtn];

    self.viewModeBtn = [self circleButtonWithSize:34 icon:[self viewModeIcon]];
    self.viewModeBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.5];
    [self.viewModeBtn addTarget:self action:@selector(toggleViewMode) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.viewModeBtn];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
    [self.spinner startAnimating];
    [self.view addSubview:self.spinner];

    [self layoutFloatingButtons];
    [self rebuildLayout];
    [self loadArtist];
}

- (UIImage *)viewModeIcon {
    return self.isGridMode ? [MCIconRenderer listIconWithSize:17] : [MCIconRenderer gridIconWithSize:17];
}

- (void)toggleViewMode {
    self.isGridMode = !self.isGridMode;
    [[NSUserDefaults standardUserDefaults] setBool:self.isGridMode forKey:kArtistGridModeKey];
    [self.viewModeBtn setImage:[self viewModeIcon] forState:UIControlStateNormal];
    [self rebuildLayout];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutFloatingButtons];
    if (fabs(self.view.bounds.size.width - self.lastLayoutWidth) > 0.5) {
        self.lastLayoutWidth = self.view.bounds.size.width;
        [self rebuildLayout];
    }
}

- (void)layoutFloatingButtons {
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat pad = MCIsIPad() ? 28.0 : 16.0;
    self.backBtn.frame = CGRectMake(pad, 26, 34, 34);
    self.viewModeBtn.frame = CGRectMake(w - pad - 34, 26, 34, 34);
    self.spinner.center = CGPointMake(w / 2.0, 310);
}

- (UIButton *)circleButtonWithSize:(CGFloat)size icon:(UIImage *)icon {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = CGRectMake(0, 0, size, size);
    btn.layer.cornerRadius = size / 2.0;
    btn.layer.borderWidth = 1.5;
    btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.88].CGColor;
    [btn setImage:icon forState:UIControlStateNormal];
    return btn;
}

- (void)loadArtist {
    [[MCYouTubeMusicClient sharedClient] fetchArtistWithBrowseId:self.browseItem.browseId
                                                      fallbackItem:self.browseItem
                                                        completion:^(MCArtistPage *page, NSError *error) {
        [self.spinner stopAnimating];
        if (page) {
            self.artistPage = page;
            [self rebuildLayout];
        }
    }];
}

- (void)rebuildLayout {
    for (UIView *sub in self.scrollView.subviews) {
        [sub removeFromSuperview];
    }

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat h = self.view.bounds.size.height;
    BOOL isPad = MCIsIPad();
    BOOL isLandscape = (w > h);
    CGFloat pad = isPad ? 32.0 : 18.0;

    // Edge-to-edge Hero Artwork Banner with Bottom Gradient & Overlaid Title + White Play/Shuffle Buttons
    CGFloat heroH = isPad ? 340.0 : (isLandscape ? 196.0 : 272.0);
    UIView *heroContainer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, heroH)];
    heroContainer.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1.0];
    heroContainer.clipsToBounds = YES;

    UIImageView *heroImage = [[UIImageView alloc] initWithFrame:heroContainer.bounds];
    heroImage.contentMode = UIViewContentModeScaleAspectFill;
    heroImage.clipsToBounds = YES;
    NSString *artURL = self.artistPage.artworkURLString ?: self.browseItem.artworkURLString;
    [MCImageLoader loadImageFromURLString:artURL intoImageView:heroImage];
    [heroContainer addSubview:heroImage];

    CAGradientLayer *scrim = [CAGradientLayer layer];
    scrim.frame = CGRectMake(0, heroH * 0.35, w, heroH * 0.65);
    scrim.colors = @[
        (id)[UIColor clearColor].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.55].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.95].CGColor
    ];
    [heroContainer.layer addSublayer:scrim];

    NSString *subText = self.artistPage.subscriberText ?: self.browseItem.subtitle;
    CGFloat rightBtnsW = 104.0;
    CGFloat titleY = subText.length > 0 ? (heroH - 64.0) : (heroH - 46.0);

    UILabel *nameLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, titleY, w - pad * 2.0 - rightBtnsW, 34)];
    nameLabel.backgroundColor = [UIColor clearColor];
    nameLabel.text = self.artistPage.name ?: self.browseItem.title ?: @"Artist";
    nameLabel.textColor = [UIColor whiteColor];
    nameLabel.font = MCFontMedium(isPad ? 30 : 24);
    [heroContainer addSubview:nameLabel];

    if (subText.length > 0) {
        UILabel *subLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, heroH - 30.0, w - pad * 2.0 - rightBtnsW, 18)];
        subLabel.backgroundColor = [UIColor clearColor];
        subLabel.text = subText;
        subLabel.textColor = [UIColor colorWithWhite:0.78 alpha:1.0];
        subLabel.font = MCFontLight(13);
        [heroContainer addSubview:subLabel];
    }

    UIButton *shuffleBtn = [self circleButtonWithSize:38 icon:[MCIconRenderer shuffleIconWithSize:17]];
    shuffleBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.45];
    shuffleBtn.center = CGPointMake(w - pad - 70.0, heroH - 34.0);
    [shuffleBtn addTarget:self action:@selector(shuffleTapped) forControlEvents:UIControlEventTouchUpInside];
    [heroContainer addSubview:shuffleBtn];

    UIButton *playBtn = [self circleButtonWithSize:44 icon:[MCIconRenderer playIconWithSize:19]];
    playBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];
    playBtn.center = CGPointMake(w - pad - 22.0, heroH - 34.0);
    [playBtn addTarget:self action:@selector(playAllTapped) forControlEvents:UIControlEventTouchUpInside];
    [heroContainer addSubview:playBtn];

    [self.scrollView addSubview:heroContainer];

    CGFloat y = heroH + 18.0;
    NSInteger cols = 2;
    if (isPad) cols = isLandscape ? 4 : 3;
    else if (isLandscape) cols = 3;
    CGFloat gap = isPad ? 16.0 : 12.0;
    CGFloat gridSq = floor((w - pad * 2.0 - gap * (cols - 1)) / cols);
    CGFloat sqItem = isPad ? 156.0 : (isLandscape ? 116.0 : 126.0);
    CGFloat sqArtist = isPad ? 140.0 : (isLandscape ? 104.0 : 114.0);

    // 1. Top Songs (List vs Grid)
    NSArray<MCTrack *> *songs = self.artistPage.songs ?: @[];
    if (songs.count > 0) {
        y = [self addSectionHeader:@"top songs" width:w y:y showAllSelector:@selector(showAllTopSongsTapped)];
        if (self.isGridMode) {
            NSUInteger visibleCount = MIN((NSUInteger)6, songs.count);
            CGFloat rowH = gridSq + 46.0;
            for (NSUInteger i = 0; i < visibleCount; i++) {
                NSInteger col = (NSInteger)(i % (NSUInteger)cols);
                NSInteger row = (NSInteger)(i / (NSUInteger)cols);
                UIView *card = [self buildSongGridCard:songs[i] index:(NSInteger)i size:gridSq];
                CGRect f = card.frame;
                f.origin = CGPointMake(pad + col * (gridSq + gap), y + row * rowH);
                card.frame = f;
                [self.scrollView addSubview:card];
            }
            NSInteger numRows = (NSInteger)((visibleCount + (NSUInteger)cols - 1) / (NSUInteger)cols);
            y += numRows * rowH + 10.0;
        } else {
            NSUInteger visibleCount = MIN((NSUInteger)5, songs.count);
            for (NSUInteger i = 0; i < visibleCount; i++) {
                y = [self addSongRowForTrack:songs[i] index:(NSInteger)i width:w y:y];
            }
            y += 14.0;
        }
    }

    // 2. Albums
    if (self.artistPage.albums.count > 0) {
        y = [self addSectionHeader:@"albums" width:w y:y showAllSelector:@selector(showAllAlbumsTapped)];
        y = self.isGridMode
            ? [self addBrowseGrid:self.artistPage.albums sectionTagBase:10000 cols:cols sq:gridSq gap:gap pad:pad circular:NO y:y]
            : [self addCarouselItems:self.artistPage.albums sectionTagBase:10000 squareSize:sqItem circular:NO width:w y:y];
    }

    // 3. Singles & EPs
    if (self.artistPage.singles.count > 0) {
        y = [self addSectionHeader:@"singles & eps" width:w y:y showAllSelector:@selector(showAllSinglesTapped)];
        y = self.isGridMode
            ? [self addBrowseGrid:self.artistPage.singles sectionTagBase:20000 cols:cols sq:gridSq gap:gap pad:pad circular:NO y:y]
            : [self addCarouselItems:self.artistPage.singles sectionTagBase:20000 squareSize:sqItem circular:NO width:w y:y];
    }

    // 4. Featured On
    if (self.artistPage.featuredOn.count > 0) {
        y = [self addSectionHeader:@"featured on" width:w y:y showAllSelector:@selector(showAllFeaturedTapped)];
        y = self.isGridMode
            ? [self addBrowseGrid:self.artistPage.featuredOn sectionTagBase:30000 cols:cols sq:gridSq gap:gap pad:pad circular:NO y:y]
            : [self addCarouselItems:self.artistPage.featuredOn sectionTagBase:30000 squareSize:sqItem circular:NO width:w y:y];
    }

    // 5. Fans might also like (Recommended Artists)
    if (self.artistPage.relatedArtists.count > 0) {
        y = [self addSectionHeader:@"fans might also like" width:w y:y showAllSelector:@selector(showAllRelatedTapped)];
        y = self.isGridMode
            ? [self addBrowseGrid:self.artistPage.relatedArtists sectionTagBase:40000 cols:cols sq:gridSq gap:gap pad:pad circular:NO y:y]
            : [self addCarouselItems:self.artistPage.relatedArtists sectionTagBase:40000 squareSize:sqArtist circular:YES width:w y:y];
    }

    // 6. About the Artist
    if (self.artistPage.aboutText.length > 0) {
        y = [self addSectionHeader:@"about the artist" width:w y:y showAllSelector:nil];
        UILabel *aboutLbl = [[UILabel alloc] init];
        aboutLbl.backgroundColor = [UIColor clearColor];
        aboutLbl.text = self.artistPage.aboutText;
        aboutLbl.textColor = [UIColor colorWithWhite:0.75 alpha:1.0];
        aboutLbl.font = MCFontLight(isPad ? 15 : 13);
        aboutLbl.numberOfLines = 0;
        CGSize maxSz = CGSizeMake(w - pad * 2.0, 4000.0);
        CGSize textSz = [aboutLbl.text sizeWithFont:aboutLbl.font constrainedToSize:maxSz lineBreakMode:NSLineBreakByWordWrapping];
        CGFloat textH = ceil(textSz.height) + 4.0;
        aboutLbl.frame = CGRectMake(pad, y, w - pad * 2.0, textH);
        [self.scrollView addSubview:aboutLbl];
        y += textH + 24.0;
    }

    self.scrollView.contentSize = CGSizeMake(w, MAX(h + 1.0, y + 16.0));
}

- (CGFloat)addSectionHeader:(NSString *)title width:(CGFloat)w y:(CGFloat)y showAllSelector:(nullable SEL)sel {
    CGFloat pad = MCIsIPad() ? 32.0 : 18.0;
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, w - pad * 2.0 - 80, 26)];
    lbl.backgroundColor = [UIColor clearColor];
    lbl.text = title;
    lbl.textColor = [UIColor whiteColor];
    lbl.font = MCFontLight(MCIsIPad() ? 22 : 20);
    [self.scrollView addSubview:lbl];

    if (sel) {
        UIButton *showAll = [UIButton buttonWithType:UIButtonTypeCustom];
        showAll.frame = CGRectMake(w - pad - 72, y, 72, 26);
        showAll.layer.cornerRadius = 13.0;
        showAll.layer.borderWidth = 1.0;
        showAll.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.65].CGColor;
        [showAll setTitle:@"see all" forState:UIControlStateNormal];
        [showAll setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        showAll.titleLabel.font = MCFontLight(11);
        [showAll addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
        [self.scrollView addSubview:showAll];
    }
    return y + 32.0;
}

- (UIView *)buildSongGridCard:(MCTrack *)track index:(NSInteger)idx size:(CGFloat)sq {
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0, 0, sq, sq + 42)];
    card.tag = idx;
    card.userInteractionEnabled = YES;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(songRowTapped:)];
    [card addGestureRecognizer:tap];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(songGridLongPressed:)];
    [card addGestureRecognizer:lp];

    UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, sq, sq)];
    art.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
    art.contentMode = UIViewContentModeScaleAspectFill;
    art.clipsToBounds = YES;
    [MCImageLoader loadArtworkForTrack:track intoImageView:art];
    [card addSubview:art];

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

- (CGFloat)addSongRowForTrack:(MCTrack *)track index:(NSInteger)idx width:(CGFloat)w y:(CGFloat)y {
    CGFloat pad = MCIsIPad() ? 32.0 : 18.0;
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(0, y, w, 62)];
    row.tag = idx;
    row.userInteractionEnabled = YES;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(songRowTapped:)];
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
    tLbl.font = MCFontRegular(15);
    [row addSubview:tLbl];

    UILabel *aLbl = [[UILabel alloc] initWithFrame:CGRectMake(pad + 58, 32, w - pad * 2.0 - 96, 18)];
    aLbl.backgroundColor = [UIColor clearColor];
    aLbl.text = track.artist;
    aLbl.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    aLbl.font = MCFontLight(12);
    [row addSubview:aLbl];

    UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    moreBtn.frame = CGRectMake(w - pad - 34, 14, 34, 34);
    [moreBtn setImage:[MCIconRenderer moreIconWithSize:18] forState:UIControlStateNormal];
    moreBtn.tag = idx;
    [moreBtn addTarget:self action:@selector(songMoreTapped:) forControlEvents:UIControlEventTouchUpInside];
    [row addSubview:moreBtn];

    [self.scrollView addSubview:row];
    return y + 62.0;
}

- (CGFloat)addBrowseGrid:(NSArray<MCBrowseItem *> *)items
          sectionTagBase:(NSInteger)tagBase
                    cols:(NSInteger)cols
                      sq:(CGFloat)sq
                     gap:(CGFloat)gap
                     pad:(CGFloat)pad
                circular:(BOOL)circular
                       y:(CGFloat)y {
    NSUInteger count = MIN((NSUInteger)6, items.count);
    CGFloat rowH = sq + 48.0;
    for (NSUInteger i = 0; i < count; i++) {
        NSInteger col = (NSInteger)(i % (NSUInteger)cols);
        NSInteger row = (NSInteger)(i / (NSUInteger)cols);
        UIView *card = [self buildBrowseCard:items[i] tag:(tagBase + (NSInteger)i) size:sq circular:circular];
        CGRect f = card.frame;
        f.origin = CGPointMake(pad + col * (sq + gap), y + row * rowH);
        card.frame = f;
        [self.scrollView addSubview:card];
    }
    NSInteger numRows = (NSInteger)((count + (NSUInteger)cols - 1) / (NSUInteger)cols);
    return y + numRows * rowH + 8.0;
}

- (UIView *)buildBrowseCard:(MCBrowseItem *)item tag:(NSInteger)tag size:(CGFloat)sq circular:(BOOL)circular {
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0, 0, sq, sq + 44)];
    card.tag = tag;
    card.userInteractionEnabled = YES;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(carouselItemTapped:)];
    [card addGestureRecognizer:tap];

    UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, sq, sq)];
    art.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
    art.contentMode = UIViewContentModeScaleAspectFill;
    art.clipsToBounds = YES;
    if (circular) art.layer.cornerRadius = sq / 2.0;
    [MCImageLoader loadImageFromURLString:item.artworkURLString intoImageView:art];
    [card addSubview:art];

    UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, sq + 5, sq, 18)];
    tLbl.backgroundColor = [UIColor clearColor];
    tLbl.text = item.title;
    tLbl.textColor = [UIColor whiteColor];
    tLbl.textAlignment = circular ? NSTextAlignmentCenter : NSTextAlignmentLeft;
    tLbl.font = MCFontRegular(13);
    [card addSubview:tLbl];

    UILabel *sLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, sq + 23, sq, 16)];
    sLbl.backgroundColor = [UIColor clearColor];
    sLbl.text = item.subtitle ?: @"";
    sLbl.textColor = [UIColor colorWithWhite:0.62 alpha:1.0];
    sLbl.textAlignment = circular ? NSTextAlignmentCenter : NSTextAlignmentLeft;
    sLbl.font = MCFontLight(11);
    [card addSubview:sLbl];
    return card;
}

- (CGFloat)addCarouselItems:(NSArray<MCBrowseItem *> *)items
             sectionTagBase:(NSInteger)tagBase
                 squareSize:(CGFloat)sq
                   circular:(BOOL)circular
                      width:(CGFloat)w
                          y:(CGFloat)y {
    CGFloat cardH = sq + 44.0;
    CGFloat pad = MCIsIPad() ? 32.0 : 18.0;
    UIScrollView *hScroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y, w, cardH)];
    hScroll.showsHorizontalScrollIndicator = NO;
    hScroll.alwaysBounceHorizontal = YES;

    CGFloat x = pad;
    CGFloat gap = MCIsIPad() ? 16.0 : 12.0;
    for (NSUInteger i = 0; i < items.count; i++) {
        UIView *card = [self buildBrowseCard:items[i] tag:(tagBase + (NSInteger)i) size:sq circular:circular];
        CGRect f = card.frame;
        f.origin = CGPointMake(x, 0);
        card.frame = f;
        [hScroll addSubview:card];
        x += sq + gap;
    }

    hScroll.contentSize = CGSizeMake(MAX(w, x + pad - gap), cardH);
    [self.scrollView addSubview:hScroll];
    return y + cardH + 16.0;
}

#pragma mark - Actions

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)playAllTapped {
    if (self.artistPage.songs.count > 0) {
        [[MCPlayerEngine sharedEngine] playTracks:self.artistPage.songs startAtIndex:0];
    }
}

- (void)shuffleTapped {
    if (self.artistPage.songs.count > 0) {
        [[MCPlayerEngine sharedEngine] playTracksShuffled:self.artistPage.songs];
    }
}

- (void)songRowTapped:(UITapGestureRecognizer *)gr {
    NSInteger idx = gr.view.tag;
    if (idx >= 0 && idx < (NSInteger)self.artistPage.songs.count) {
        [[MCPlayerEngine sharedEngine] playTracks:self.artistPage.songs startAtIndex:idx];
    }
}

- (void)songGridLongPressed:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    [self showOptionsForSongIndex:gr.view.tag sourceView:gr.view];
}

- (void)carouselItemTapped:(UITapGestureRecognizer *)gr {
    NSInteger tag = gr.view.tag;
    MCBrowseItem *item = nil;
    if (tag >= 40000) {
        NSInteger i = tag - 40000;
        if (i < (NSInteger)self.artistPage.relatedArtists.count) item = self.artistPage.relatedArtists[(NSUInteger)i];
    } else if (tag >= 30000) {
        NSInteger i = tag - 30000;
        if (i < (NSInteger)self.artistPage.featuredOn.count) item = self.artistPage.featuredOn[(NSUInteger)i];
    } else if (tag >= 20000) {
        NSInteger i = tag - 20000;
        if (i < (NSInteger)self.artistPage.singles.count) item = self.artistPage.singles[(NSUInteger)i];
    } else if (tag >= 10000) {
        NSInteger i = tag - 10000;
        if (i < (NSInteger)self.artistPage.albums.count) item = self.artistPage.albums[(NSUInteger)i];
    }
    if (!item) return;

    if (item.isArtist) {
        MCArtistViewController *vc = [[MCArtistViewController alloc] initWithBrowseItem:item];
        [self presentViewController:vc animated:YES completion:nil];
    } else {
        MCCommunityPlaylistViewController *vc = [[MCCommunityPlaylistViewController alloc] initWithBrowseItem:item];
        [self presentViewController:vc animated:YES completion:nil];
    }
}

- (void)showAllTopSongsTapped {
    MCShowAllViewController *vc = [[MCShowAllViewController alloc] initWithTitle:@"Top songs"
                                                                          tracks:self.artistPage.songs ?: @[]
                                                                        browseId:self.artistPage.topSongsBrowseId
                                                                          params:self.artistPage.topSongsParams];
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)showAllAlbumsTapped {
    MCShowAllViewController *vc = [[MCShowAllViewController alloc] initWithTitle:@"Albums"
                                                                           items:self.artistPage.albums ?: @[]
                                                                        isArtist:NO
                                                                        browseId:self.artistPage.albumsBrowseId
                                                                          params:self.artistPage.albumsParams];
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)showAllSinglesTapped {
    MCShowAllViewController *vc = [[MCShowAllViewController alloc] initWithTitle:@"Singles & EPs"
                                                                           items:self.artistPage.singles ?: @[]
                                                                        isArtist:NO
                                                                        browseId:self.artistPage.singlesBrowseId
                                                                          params:self.artistPage.singlesParams];
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)showAllFeaturedTapped {
    MCShowAllViewController *vc = [[MCShowAllViewController alloc] initWithTitle:@"Featured on"
                                                                           items:self.artistPage.featuredOn ?: @[]
                                                                        isArtist:NO
                                                                        browseId:self.artistPage.featuredOnBrowseId
                                                                          params:self.artistPage.featuredOnParams];
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)showAllRelatedTapped {
    MCShowAllViewController *vc = [[MCShowAllViewController alloc] initWithTitle:@"Fans might also like"
                                                                           items:self.artistPage.relatedArtists ?: @[]
                                                                        isArtist:YES
                                                                        browseId:self.artistPage.relatedArtistsBrowseId
                                                                          params:self.artistPage.relatedArtistsParams];
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)songMoreTapped:(UIButton *)sender {
    [self showOptionsForSongIndex:sender.tag sourceView:sender];
}

- (void)showOptionsForSongIndex:(NSInteger)row sourceView:(UIView *)sourceView {
    if (row < 0 || row >= (NSInteger)self.artistPage.songs.count) return;
    MCTrack *track = self.artistPage.songs[(NSUInteger)row];
    NSMutableArray<MCActionOption *> *opts = [NSMutableArray array];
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
    MCPresentActionSheet(self, track.title, track.artist, sourceView, opts);
}

@end
