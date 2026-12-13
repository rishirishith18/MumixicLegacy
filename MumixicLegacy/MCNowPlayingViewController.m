#import "MCNowPlayingViewController.h"
#import "MCPlayerEngine.h"
#import "MCYouTubeMusicClient.h"
#import "MCPlaylistManager.h"
#import "MCDownloadManager.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCLyricsManager.h"
#import "MCSettingsViewController.h"
#import "MCCompat.h"

typedef NS_ENUM(NSInteger, MCRightPaneMode) {
    MCRightPaneModeCover = 0,
    MCRightPaneModeLyrics = 1,
    MCRightPaneModeQueue = 2
};

@interface MCNowPlayingViewController () <UITableViewDataSource, UITableViewDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *dragHandleView;
@property (nonatomic, strong) UIButton *closeBtn;
@property (nonatomic, strong) UIButton *downloadBtn;
@property (nonatomic, strong) UIButton *favoriteBtn;
@property (nonatomic, strong) UIButton *menuBtn;
@property (nonatomic, strong) UIButton *modeToggleButton;
@property (nonatomic, strong) UIImageView *artworkView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UILabel *codecLabel;
@property (nonatomic, strong) UISlider *scrubber;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *remainingLabel;
@property (nonatomic, strong) UIButton *playPauseButton;
@property (nonatomic, strong) UIButton *prevButton;
@property (nonatomic, strong) UIButton *nextButton;
@property (nonatomic, strong) UIButton *shuffleButton;
@property (nonatomic, strong) UIButton *repeatButton;
@property (nonatomic, strong) UITableView *queueTable;
@property (nonatomic, strong) UIView *lyricsContainer;
@property (nonatomic, strong) UILabel *lyricsSourceLabel;
@property (nonatomic, strong) UITableView *lyricsTable;
@property (nonatomic, assign) MCRightPaneMode portraitMode;
@property (nonatomic, assign) BOOL landscapeShowsQueue;
@property (nonatomic, assign) BOOL isScrubbing;
@property (nonatomic, copy, nullable) NSString *lyricsVideoId;
@property (nonatomic, strong, nullable) MCLyricsResult *lyricsResult;
@property (nonatomic, assign) BOOL loadingLyrics;
@property (nonatomic, assign) NSInteger activeLyricIndex;
@end

@implementation MCNowPlayingViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.06 green:0.06 blue:0.08 alpha:1.0];
    self.portraitMode = self.showQueueInitially ? MCRightPaneModeQueue : MCRightPaneModeCover;
    self.landscapeShowsQueue = self.showQueueInitially;
    self.activeLyricIndex = -1;

    [self buildUI];
    [self refreshAll];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshAll) name:MCPlayerEngineStateDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshProgress) name:MCPlayerEngineProgressDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshAll) name:MCCustomCoversDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshFavoriteState) name:MCFavoritesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshDownloadState) name:MCDownloadsDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshDownloadState) name:MCDownloadProgressDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshStatsVisibility) name:MCPlaybackStatsSettingDidChangeNotification object:nil];

    UIPanGestureRecognizer *dismissPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleDismissPan:)];
    dismissPan.delegate = self;
    [self.view addGestureRecognizer:dismissPan];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (UIButton *)circleIconButtonWithSize:(CGFloat)size icon:(UIImage *)icon {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = CGRectMake(0, 0, size, size);
    btn.layer.cornerRadius = size / 2.0;
    btn.layer.borderWidth = 1.5;
    btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    [btn setImage:icon forState:UIControlStateNormal];
    return btn;
}

- (void)buildUI {
    BOOL isPad = MCIsIPad();

    self.dragHandleView = [[UIView alloc] init];
    self.dragHandleView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.35];
    self.dragHandleView.layer.cornerRadius = 2.0;
    [self.view addSubview:self.dragHandleView];

    self.closeBtn = [self circleIconButtonWithSize:32 icon:[MCIconRenderer closeIconWithSize:16]];
    [self.closeBtn addTarget:self action:@selector(dismissSelf) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.closeBtn];

    self.modeToggleButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.modeToggleButton.layer.cornerRadius = 16;
    self.modeToggleButton.layer.borderWidth = 1.4;
    self.modeToggleButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    [self.modeToggleButton setTitle:@"cover" forState:UIControlStateNormal];
    [self.modeToggleButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.modeToggleButton.titleLabel.font = MCFontLight(13);
    [self.modeToggleButton addTarget:self action:@selector(cycleModeTapped) forControlEvents:UIControlEventTouchUpInside];
    UILongPressGestureRecognizer *modeLP = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(modeButtonLongPressed:)];
    modeLP.minimumPressDuration = 0.35;
    [self.modeToggleButton addGestureRecognizer:modeLP];
    [self.view addSubview:self.modeToggleButton];

    self.downloadBtn = [self circleIconButtonWithSize:32 icon:[MCIconRenderer downloadIconWithSize:16]];
    [self.downloadBtn addTarget:self action:@selector(downloadTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.downloadBtn];

    self.menuBtn = [self circleIconButtonWithSize:32 icon:[MCIconRenderer moreIconWithSize:18]];
    [self.menuBtn addTarget:self action:@selector(menuTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.menuBtn];

    self.artworkView = [[UIImageView alloc] init];
    self.artworkView.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1.0];
    self.artworkView.contentMode = UIViewContentModeScaleAspectFit;
    self.artworkView.clipsToBounds = YES;
    self.artworkView.userInteractionEnabled = YES;
    UITapGestureRecognizer *artTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pickCustomCover)];
    [self.artworkView addGestureRecognizer:artTap];
    [self.view addSubview:self.artworkView];

    self.queueTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.queueTable.backgroundColor = [UIColor clearColor];
    self.queueTable.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.queueTable.dataSource = self;
    self.queueTable.delegate = self;
    [self.view addSubview:self.queueTable];

    self.lyricsContainer = [[UIView alloc] init];
    self.lyricsContainer.backgroundColor = [UIColor clearColor];
    [self.view addSubview:self.lyricsContainer];

    self.lyricsSourceLabel = [[UILabel alloc] init];
    self.lyricsSourceLabel.backgroundColor = [UIColor clearColor];
    self.lyricsSourceLabel.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    self.lyricsSourceLabel.font = MCFontRegular(isPad ? 12 : 11);
    self.lyricsSourceLabel.textAlignment = NSTextAlignmentCenter;
    [self.lyricsContainer addSubview:self.lyricsSourceLabel];

    self.lyricsTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.lyricsTable.backgroundColor = [UIColor clearColor];
    self.lyricsTable.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.lyricsTable.dataSource = self;
    self.lyricsTable.delegate = self;
    [self.lyricsContainer addSubview:self.lyricsTable];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.backgroundColor = [UIColor clearColor];
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = MCFontLight(isPad ? 25 : 20);
    [self.view addSubview:self.titleLabel];

    self.favoriteBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.favoriteBtn setImage:[MCIconRenderer starIconWithSize:22 filled:NO color:[UIColor colorWithWhite:0.75 alpha:1.0]] forState:UIControlStateNormal];
    [self.favoriteBtn addTarget:self action:@selector(favoriteTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.favoriteBtn];

    self.artistLabel = [[UILabel alloc] init];
    self.artistLabel.backgroundColor = [UIColor clearColor];
    self.artistLabel.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    self.artistLabel.font = MCFontLight(isPad ? 17 : 15);
    [self.view addSubview:self.artistLabel];

    self.codecLabel = [[UILabel alloc] init];
    self.codecLabel.backgroundColor = [UIColor clearColor];
    self.codecLabel.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
    self.codecLabel.font = MCFontRegular(isPad ? 12 : 11);
    [self.view addSubview:self.codecLabel];

    self.scrubber = [[UISlider alloc] init];
    self.scrubber.minimumTrackTintColor = [UIColor whiteColor];
    self.scrubber.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.25];
    [self.scrubber addTarget:self action:@selector(scrubberDown) forControlEvents:UIControlEventTouchDown];
    [self.scrubber addTarget:self action:@selector(scrubberReleased) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [self.view addSubview:self.scrubber];

    self.elapsedLabel = [[UILabel alloc] init];
    self.elapsedLabel.backgroundColor = [UIColor clearColor];
    self.elapsedLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    self.elapsedLabel.font = MCFontRegular(11);
    [self.view addSubview:self.elapsedLabel];

    self.remainingLabel = [[UILabel alloc] init];
    self.remainingLabel.backgroundColor = [UIColor clearColor];
    self.remainingLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    self.remainingLabel.textAlignment = NSTextAlignmentRight;
    self.remainingLabel.font = MCFontRegular(11);
    [self.view addSubview:self.remainingLabel];

    CGFloat playSize = isPad ? 68.0 : 56.0;
    CGFloat skipSize = isPad ? 50.0 : 42.0;
    self.playPauseButton = [self circleIconButtonWithSize:playSize icon:[MCIconRenderer playIconWithSize:(isPad ? 30 : 25)]];
    [self.playPauseButton addTarget:self action:@selector(playPauseTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.playPauseButton];

    self.prevButton = [self circleIconButtonWithSize:skipSize icon:[MCIconRenderer previousIconWithSize:(isPad ? 22 : 19)]];
    [self.prevButton addTarget:self action:@selector(prevTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.prevButton];

    self.nextButton = [self circleIconButtonWithSize:skipSize icon:[MCIconRenderer nextIconWithSize:(isPad ? 22 : 19)]];
    [self.nextButton addTarget:self action:@selector(nextTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.nextButton];

    self.shuffleButton = [self circleIconButtonWithSize:34 icon:[MCIconRenderer shuffleIconWithSize:16]];
    [self.shuffleButton addTarget:self action:@selector(shuffleTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.shuffleButton];

    self.repeatButton = [self circleIconButtonWithSize:34 icon:[MCIconRenderer repeatIconWithSize:16]];
    [self.repeatButton addTarget:self action:@selector(repeatTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.repeatButton];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    BOOL isLandscape = (w > h);
    BOOL isPad = MCIsIPad();
    BOOL isCompact = (h <= 340.0 || (!isLandscape && h <= 490.0));

    CGFloat topY = isLandscape ? 16.0 : 26.0;
    self.dragHandleView.frame = CGRectMake((w - 38.0) / 2.0, 8.0, 38.0, 4.0);
    self.dragHandleView.hidden = isLandscape;
    self.closeBtn.frame = CGRectMake(18.0, topY, 32.0, 32.0);

    self.modeToggleButton.frame = CGRectMake(w - 110.0, topY, 92.0, 32.0);
    self.menuBtn.frame = CGRectMake(w - 150.0, topY, 32.0, 32.0);
    self.downloadBtn.frame = CGRectMake(w - 190.0, topY, 32.0, 32.0);

    BOOL showStats = [MCSettingsViewController showsPlaybackStats];
    self.codecLabel.hidden = !showStats;

    if (isLandscape) {
        // Two-column split layout: Left = Artwork + Track Metadata, Right = Lyrics / Up Next + Controls
        CGFloat leftPad = isPad ? 36.0 : 20.0;
        CGFloat colGap = isPad ? 32.0 : 18.0;
        CGFloat leftW = floor((w - leftPad * 2.0 - colGap) * (isPad ? 0.44 : 0.41));
        CGFloat rightX = leftPad + leftW + colGap;
        CGFloat rightW = w - rightX - leftPad;

        CGFloat contentTop = topY + 42.0;
        CGFloat metaH = isPad ? 82.0 : 66.0;
        CGFloat maxArt = MIN(leftW, h - contentTop - metaH - 16.0);
        CGFloat artSize = MAX(96.0, maxArt);
        CGFloat artX = leftPad + (leftW - artSize) / 2.0;
        CGFloat artY = contentTop + MAX(0.0, (h - contentTop - metaH - 16.0 - artSize) / 2.0);
        self.artworkView.frame = CGRectMake(artX, artY, artSize, artSize);

        CGFloat infoY = CGRectGetMaxY(self.artworkView.frame) + 10.0;
        self.titleLabel.frame = CGRectMake(leftPad, infoY, leftW - 40.0, isPad ? 28.0 : 22.0);
        self.favoriteBtn.frame = CGRectMake(leftPad + leftW - 34.0, infoY - 3.0, 34.0, 34.0);
        self.artistLabel.frame = CGRectMake(leftPad, infoY + (isPad ? 28.0 : 22.0), leftW - 40.0, 18.0);
        self.codecLabel.frame = CGRectMake(leftPad, infoY + (isPad ? 48.0 : 41.0), leftW, 15.0);

        // Right column: upper pane for Lyrics / Up Next, lower pane for Scrubber + Controls
        CGFloat controlsH = isPad ? 136.0 : (isCompact ? 98.0 : 112.0);
        CGFloat paneH = MAX(80.0, h - contentTop - controlsH - 12.0);
        CGRect rightPane = CGRectMake(rightX, contentTop, rightW, paneH);
        self.queueTable.frame = rightPane;
        self.lyricsContainer.frame = rightPane;
        self.lyricsSourceLabel.frame = CGRectMake(0, 0, rightW, 18.0);
        self.lyricsTable.frame = CGRectMake(0, 20.0, rightW, MAX(40.0, paneH - 20.0));

        CGFloat scrubY = h - controlsH;
        self.scrubber.frame = CGRectMake(rightX, scrubY, rightW, 24.0);
        self.elapsedLabel.frame = CGRectMake(rightX, scrubY + 23.0, 70.0, 14.0);
        self.remainingLabel.frame = CGRectMake(rightX + rightW - 70.0, scrubY + 23.0, 70.0, 14.0);

        CGFloat btnCenterY = scrubY + (isPad ? 76.0 : (isCompact ? 62.0 : 68.0));
        CGFloat spacing = MIN(80.0, rightW * 0.24);
        CGFloat centerX = rightX + rightW / 2.0;
        self.playPauseButton.center = CGPointMake(centerX, btnCenterY);
        self.prevButton.center = CGPointMake(centerX - spacing, btnCenterY);
        self.nextButton.center = CGPointMake(centerX + spacing, btnCenterY);
        self.shuffleButton.center = CGPointMake(rightX + 20.0, btnCenterY);
        self.repeatButton.center = CGPointMake(rightX + rightW - 20.0, btnCenterY);
    } else {
        // Portrait layout (scales smoothly from 320x480 iPhone 4 to 768x1024 iPad)
        CGFloat sidePad = isPad ? 64.0 : 24.0;
        CGFloat controlsHeight = isPad ? 228.0 : (isCompact ? 174.0 : 196.0);
        CGFloat infoY = h - controlsHeight - (isCompact ? 10.0 : 16.0);
        CGFloat availableArtH = MAX(120.0, infoY - (topY + 46.0));
        CGFloat maxArtW = isPad ? MIN(w - sidePad * 2.0, 440.0) : (w - 56.0);
        CGFloat artSize = MIN(maxArtW, availableArtH);
        CGFloat artY = (topY + 42.0) + (availableArtH - artSize) / 2.0;

        self.artworkView.frame = CGRectMake((w - artSize) / 2.0, artY, artSize, artSize);
        CGRect centerPane = CGRectMake(sidePad - (isPad ? 16.0 : 8.0), topY + 44.0, w - 2.0 * (sidePad - (isPad ? 16.0 : 8.0)), infoY - (topY + 52.0));
        self.queueTable.frame = centerPane;
        self.lyricsContainer.frame = centerPane;
        self.lyricsSourceLabel.frame = CGRectMake(0, 0, centerPane.size.width, 18.0);
        self.lyricsTable.frame = CGRectMake(0, 22.0, centerPane.size.width, MAX(40.0, centerPane.size.height - 22.0));

        self.titleLabel.frame = CGRectMake(sidePad, infoY, w - sidePad * 2.0 - 40.0, isPad ? 30.0 : 26.0);
        self.favoriteBtn.frame = CGRectMake(w - sidePad - 34.0, infoY + 1, 34.0, 34.0);
        self.artistLabel.frame = CGRectMake(sidePad, infoY + (isPad ? 30.0 : 26.0), w - sidePad * 2.0 - 40.0, 20.0);
        self.codecLabel.frame = CGRectMake(sidePad, infoY + (isPad ? 52.0 : 48.0), w - sidePad * 2.0, 16.0);

        self.scrubber.frame = CGRectMake(sidePad - 2.0, infoY + (isPad ? 76.0 : 68.0), w - (sidePad - 2.0) * 2.0, 24.0);
        self.elapsedLabel.frame = CGRectMake(sidePad, infoY + (isPad ? 102.0 : 92.0), 80.0, 16.0);
        self.remainingLabel.frame = CGRectMake(w - sidePad - 80.0, infoY + (isPad ? 102.0 : 92.0), 80.0, 16.0);

        CGFloat btnCenterY = infoY + (isPad ? 162.0 : (isCompact ? 136.0 : 146.0));
        CGFloat skipOffset = isPad ? 96.0 : 74.0;
        self.playPauseButton.center = CGPointMake(w / 2.0, btnCenterY);
        self.prevButton.center = CGPointMake(w / 2.0 - skipOffset, btnCenterY);
        self.nextButton.center = CGPointMake(w / 2.0 + skipOffset, btnCenterY);
        self.shuffleButton.center = CGPointMake(sidePad + 14.0, btnCenterY);
        self.repeatButton.center = CGPointMake(w - sidePad - 14.0, btnCenterY);
    }

    [self applyVisiblePanes];
}

- (void)applyVisiblePanes {
    BOOL isLandscape = (self.view.bounds.size.width > self.view.bounds.size.height);
    if (isLandscape) {
        self.artworkView.hidden = NO;
        self.queueTable.hidden = !self.landscapeShowsQueue;
        self.lyricsContainer.hidden = self.landscapeShowsQueue;
        [self.modeToggleButton setTitle:(self.landscapeShowsQueue ? @"up next" : @"lyrics") forState:UIControlStateNormal];
    } else {
        BOOL showCover = (self.portraitMode == MCRightPaneModeCover);
        BOOL showLyrics = (self.portraitMode == MCRightPaneModeLyrics);
        BOOL showQueue = (self.portraitMode == MCRightPaneModeQueue);

        self.artworkView.hidden = !showCover;
        self.lyricsContainer.hidden = !showLyrics;
        self.queueTable.hidden = !showQueue;

        NSString *label = @"cover";
        if (showLyrics) label = @"lyrics";
        else if (showQueue) label = @"up next";
        [self.modeToggleButton setTitle:label forState:UIControlStateNormal];
    }
    [self.modeToggleButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.modeToggleButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
}

- (void)dismissSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    CGPoint pt = [gestureRecognizer locationInView:self.view];
    if (CGRectContainsPoint(CGRectInset(self.scrubber.frame, -12, -16), pt)) return NO;
    if (!self.queueTable.hidden && CGRectContainsPoint(self.queueTable.frame, pt) && self.queueTable.contentOffset.y > 2.0) {
        return NO;
    }
    if (!self.lyricsContainer.hidden && CGRectContainsPoint(self.lyricsContainer.frame, pt) && self.lyricsTable.contentOffset.y > 2.0) {
        return NO;
    }
    if ([gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]]) {
        CGPoint vel = [(UIPanGestureRecognizer *)gestureRecognizer velocityInView:self.view];
        return vel.y > 0 && fabs(vel.y) > fabs(vel.x);
    }
    return YES;
}

- (void)handleDismissPan:(UIPanGestureRecognizer *)pan {
    CGPoint tr = [pan translationInView:self.view];
    CGPoint vel = [pan velocityInView:self.view];
    if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat dy = MAX(0.0, tr.y);
        self.view.transform = CGAffineTransformMakeTranslation(0, dy);
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        if (tr.y > 120.0 || vel.y > 550.0) {
            [UIView animateWithDuration:0.22 animations:^{
                self.view.transform = CGAffineTransformMakeTranslation(0, self.view.bounds.size.height);
            } completion:^(BOOL finished) {
                [self dismissViewControllerAnimated:NO completion:nil];
            }];
        } else {
            [UIView animateWithDuration:0.22 animations:^{
                self.view.transform = CGAffineTransformIdentity;
            }];
        }
    }
}

- (void)favoriteTapped {
    MCTrack *track = [MCPlayerEngine sharedEngine].currentTrack;
    if (!track) return;
    [[MCPlaylistManager sharedManager] toggleFavoriteTrack:track];
    [self refreshFavoriteState];
}

- (void)refreshFavoriteState {
    MCTrack *track = [MCPlayerEngine sharedEngine].currentTrack;
    BOOL isFav = track ? [[MCPlaylistManager sharedManager] isFavoriteVideoId:track.videoId] : NO;
    UIColor *col = isFav
        ? [UIColor colorWithRed:1.0 green:0.82 blue:0.25 alpha:1.0]
        : [UIColor colorWithWhite:0.75 alpha:1.0];
    [self.favoriteBtn setImage:[MCIconRenderer starIconWithSize:22 filled:isFav color:col] forState:UIControlStateNormal];
}

- (void)setActivePaneMode:(MCRightPaneMode)mode {
    BOOL isLandscape = (self.view.bounds.size.width > self.view.bounds.size.height);
    self.portraitMode = mode;
    if (isLandscape) {
        self.landscapeShowsQueue = (mode == MCRightPaneModeQueue);
    }
    [self applyVisiblePanes];
    if (mode == MCRightPaneModeLyrics || (isLandscape && !self.landscapeShowsQueue)) {
        [self loadLyricsIfNeeded];
        [self.lyricsTable reloadData];
    } else if (mode == MCRightPaneModeQueue) {
        [self.queueTable reloadData];
    }
}

- (void)cycleModeTapped {
    BOOL isLandscape = (self.view.bounds.size.width > self.view.bounds.size.height);
    if (isLandscape) {
        [self setActivePaneMode:(self.landscapeShowsQueue ? MCRightPaneModeLyrics : MCRightPaneModeQueue)];
        return;
    }
    if (self.portraitMode == MCRightPaneModeCover) {
        [self setActivePaneMode:MCRightPaneModeLyrics];
    } else if (self.portraitMode == MCRightPaneModeLyrics) {
        [self setActivePaneMode:MCRightPaneModeQueue];
    } else {
        [self setActivePaneMode:MCRightPaneModeCover];
    }
}

- (void)modeButtonLongPressed:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    __weak typeof(self) weakSelf = self;
    MCPresentActionSheet(self, @"Now Playing View", nil, self.modeToggleButton, @[
        [MCActionOption optionWithTitle:@"Cover Art" destructive:NO handler:^{
            [weakSelf setActivePaneMode:MCRightPaneModeCover];
        }],
        [MCActionOption optionWithTitle:@"Lyrics" destructive:NO handler:^{
            [weakSelf setActivePaneMode:MCRightPaneModeLyrics];
        }],
        [MCActionOption optionWithTitle:@"Up Next" destructive:NO handler:^{
            [weakSelf setActivePaneMode:MCRightPaneModeQueue];
        }]
    ]);
}

- (void)refreshStatsVisibility {
    BOOL show = [MCSettingsViewController showsPlaybackStats];
    self.codecLabel.hidden = !show;
}

- (void)loadLyricsIfNeeded {
    MCTrack *track = [MCPlayerEngine sharedEngine].currentTrack;
    if (!track || track.videoId.length == 0) {
        self.lyricsResult = nil;
        self.lyricsVideoId = nil;
        self.lyricsSourceLabel.text = @"";
        [self.lyricsTable reloadData];
        return;
    }
    if ([self.lyricsVideoId isEqualToString:track.videoId] && (self.lyricsResult || self.loadingLyrics)) {
        return;
    }

    NSString *vid = track.videoId;
    self.lyricsVideoId = vid;
    self.lyricsResult = nil;
    self.activeLyricIndex = -1;
    self.loadingLyrics = YES;
    self.lyricsSourceLabel.text = @"Searching lyrics...";
    [self.lyricsTable reloadData];

    __weak typeof(self) weakSelf = self;
    [[MCLyricsManager sharedManager] fetchLyricsForTrack:track completion:^(MCLyricsResult * _Nullable result, NSError * _Nullable error) {
        if (![weakSelf.lyricsVideoId isEqualToString:vid]) return;
        weakSelf.loadingLyrics = NO;
        weakSelf.lyricsResult = result;
        if (result && result.lines.count > 0) {
            weakSelf.lyricsSourceLabel.text = result.isSynced
                ? [NSString stringWithFormat:@"Synced · %@", result.sourceName ?: @"LRCLIB"]
                : (result.sourceName ?: @"Lyrics");
        } else {
            weakSelf.lyricsSourceLabel.text = @"No lyrics found";
        }
        [weakSelf updateActiveLyricLineForTime:[MCPlayerEngine sharedEngine].currentTime forceReload:YES];
    }];
}

- (void)updateActiveLyricLineForTime:(NSTimeInterval)pos forceReload:(BOOL)forceReload {
    MCLyricsResult *res = self.lyricsResult;
    if (!res || !res.isSynced || res.lines.count == 0) {
        if (forceReload) [self.lyricsTable reloadData];
        return;
    }

    NSInteger found = -1;
    for (NSInteger i = 0; i < (NSInteger)res.lines.count; i++) {
        NSTimeInterval t = res.lines[i].time;
        if (t >= 0 && t <= pos + 0.35) {
            found = i;
        } else if (t > pos + 0.35) {
            break;
        }
    }

    if (found != self.activeLyricIndex || forceReload) {
        self.activeLyricIndex = found;
        [self.lyricsTable reloadData];
        if (found >= 0 && !self.lyricsContainer.hidden && !self.lyricsTable.isDragging && !self.lyricsTable.isDecelerating) {
            NSIndexPath *ip = [NSIndexPath indexPathForRow:found inSection:0];
            [self.lyricsTable scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:!forceReload];
        }
    }
}

- (void)playPauseTapped { [[MCPlayerEngine sharedEngine] togglePlayPause]; }
- (void)prevTapped { [[MCPlayerEngine sharedEngine] previousTrack]; }
- (void)nextTapped { [[MCPlayerEngine sharedEngine] nextTrack]; }

- (void)shuffleTapped {
    MCPlayerEngine *engine = [MCPlayerEngine sharedEngine];
    engine.shuffleEnabled = !engine.isShuffleEnabled;
    self.shuffleButton.alpha = engine.isShuffleEnabled ? 1.0 : 0.45;
}

- (void)repeatTapped {
    MCPlayerEngine *engine = [MCPlayerEngine sharedEngine];
    engine.repeatOne = !engine.isRepeatOne;
    self.repeatButton.alpha = engine.isRepeatOne ? 1.0 : 0.45;
}

- (void)downloadTapped {
    MCTrack *track = [MCPlayerEngine sharedEngine].currentTrack;
    if (!track) return;
    MCDownloadManager *dm = [MCDownloadManager sharedManager];
    if ([dm isDownloadedVideoId:track.videoId]) {
        MCPresentConfirmAlert(self,
                              @"Offline Download",
                              @"This track is saved offline. Remove download?",
                              @"Remove",
                              YES,
                              ^{ [dm removeDownloadForVideoId:track.videoId]; });
    } else if (![dm isDownloadingVideoId:track.videoId]) {
        [dm downloadTrack:track];
    }
}

- (void)refreshDownloadState {
    MCTrack *track = [MCPlayerEngine sharedEngine].currentTrack;
    if (!track) {
        self.downloadBtn.alpha = 0.3;
        return;
    }
    self.downloadBtn.alpha = 1.0;
    MCDownloadManager *dm = [MCDownloadManager sharedManager];
    if ([dm isDownloadedVideoId:track.videoId]) {
        UIColor *green = [UIColor colorWithRed:0.35 green:0.85 blue:0.55 alpha:1.0];
        [self.downloadBtn setImage:[MCIconRenderer checkmarkIconWithSize:16 color:green] forState:UIControlStateNormal];
        self.downloadBtn.layer.borderColor = green.CGColor;
    } else if ([dm isDownloadingVideoId:track.videoId]) {
        UIColor *white = [UIColor whiteColor];
        [self.downloadBtn setImage:[MCIconRenderer downloadIconWithSize:16 color:white] forState:UIControlStateNormal];
        float p = [dm progressForVideoId:track.videoId];
        self.downloadBtn.alpha = 0.4 + 0.6 * p;
        self.downloadBtn.layer.borderColor = white.CGColor;
    } else {
        [self.downloadBtn setImage:[MCIconRenderer downloadIconWithSize:16 color:[UIColor whiteColor]] forState:UIControlStateNormal];
        self.downloadBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    }
}

- (void)menuTapped {
    MCTrack *track = [MCPlayerEngine sharedEngine].currentTrack;
    NSMutableArray<MCActionOption *> *opts = [NSMutableArray array];
    __weak typeof(self) weakSelf = self;

    if (track) {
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
            [weakSelf presentAddToPlaylistForTrack:track];
        }]];
        [opts addObject:[MCActionOption optionWithTitle:@"Set Custom Cover" destructive:NO handler:^{
            [weakSelf pickCustomCover];
        }]];
        if ([[MCPlaylistManager sharedManager] customCoverImageForKey:track.videoId]) {
            [opts addObject:[MCActionOption optionWithTitle:@"Reset Custom Cover" destructive:YES handler:^{
                [[MCPlaylistManager sharedManager] setCustomCoverImage:nil forKey:track.videoId];
            }]];
        }
    }

    MCStreamSourceMode src = [MCYouTubeMusicClient sharedClient].streamSourceMode;
    NSString *bothTitle = (src == MCStreamSourceAutoYTThenSaavn) ? @"[Active] Source: Both (YT + JioSaavn)" : @"Source: Both (YT + JioSaavn)";
    NSString *ytOnlyTitle = (src == MCStreamSourceYouTubeOnly) ? @"[Active] Source: YouTube Only" : @"Source: YouTube Only";
    NSString *saavnOnlyTitle = (src == MCStreamSourceJioSaavnOnly) ? @"[Active] Source: JioSaavn Only (YT Recs)" : @"Source: JioSaavn Only (YT Recs)";
    NSString *saavnFirstTitle = (src == MCStreamSourceSaavnPreferred) ? @"[Active] Source: JioSaavn First (+ YT)" : @"Source: JioSaavn First (+ YT)";

    [opts addObject:[MCActionOption optionWithTitle:bothTitle destructive:NO handler:^{
        [MCYouTubeMusicClient sharedClient].streamSourceMode = MCStreamSourceAutoYTThenSaavn;
        MCPlayerEngine *eng = [MCPlayerEngine sharedEngine];
        if (eng.currentIndex >= 0) [eng skipToIndex:eng.currentIndex];
    }]];
    [opts addObject:[MCActionOption optionWithTitle:ytOnlyTitle destructive:NO handler:^{
        [MCYouTubeMusicClient sharedClient].streamSourceMode = MCStreamSourceYouTubeOnly;
        MCPlayerEngine *eng = [MCPlayerEngine sharedEngine];
        if (eng.currentIndex >= 0) [eng skipToIndex:eng.currentIndex];
    }]];
    [opts addObject:[MCActionOption optionWithTitle:saavnOnlyTitle destructive:NO handler:^{
        [MCYouTubeMusicClient sharedClient].streamSourceMode = MCStreamSourceJioSaavnOnly;
        MCPlayerEngine *eng = [MCPlayerEngine sharedEngine];
        if (eng.currentIndex >= 0) [eng skipToIndex:eng.currentIndex];
    }]];
    [opts addObject:[MCActionOption optionWithTitle:saavnFirstTitle destructive:NO handler:^{
        [MCYouTubeMusicClient sharedClient].streamSourceMode = MCStreamSourceSaavnPreferred;
        MCPlayerEngine *eng = [MCPlayerEngine sharedEngine];
        if (eng.currentIndex >= 0) [eng skipToIndex:eng.currentIndex];
    }]];

    MCAudioQualityTier q = [MCYouTubeMusicClient sharedClient].preferredAudioQuality;
    NSString *aacTitle = (q == MCAudioQualityHighAAC) ? @"[Active] Audio: High AAC" : @"Audio: High AAC";
    NSString *flacTitle = (q == MCAudioQualityLosslessFLAC) ? @"[Active] Audio: Lossless FLAC/ALAC" : @"Audio: Lossless FLAC/ALAC";
    [opts addObject:[MCActionOption optionWithTitle:aacTitle destructive:NO handler:^{
        [MCYouTubeMusicClient sharedClient].preferredAudioQuality = MCAudioQualityHighAAC;
    }]];
    [opts addObject:[MCActionOption optionWithTitle:flacTitle destructive:NO handler:^{
        [MCYouTubeMusicClient sharedClient].preferredAudioQuality = MCAudioQualityLosslessFLAC;
    }]];

    MCPresentActionSheet(self, track.title ?: @"Options", track.artist, self.menuBtn, opts);
}

- (void)presentAddToPlaylistForTrack:(MCTrack *)track {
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
    MCPresentActionSheet(self, @"Add to Playlist", track.title, self.menuBtn, opts);
}

- (void)pickCustomCover {
    if (![MCPlayerEngine sharedEngine].currentTrack) return;
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.delegate = self;
    picker.allowsEditing = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<NSString *,id> *)info {
    UIImage *img = info[UIImagePickerControllerEditedImage] ?: info[UIImagePickerControllerOriginalImage];
    MCTrack *track = [MCPlayerEngine sharedEngine].currentTrack;
    if (img && track) {
        [[MCPlaylistManager sharedManager] setCustomCoverImage:img forKey:track.videoId];
    }
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)scrubberDown { self.isScrubbing = YES; }
- (void)scrubberReleased {
    self.isScrubbing = NO;
    MCPlayerEngine *engine = [MCPlayerEngine sharedEngine];
    if (engine.duration > 0) {
        [engine seekToSeconds:self.scrubber.value * engine.duration];
    }
}

- (void)refreshAll {
    MCPlayerEngine *engine = [MCPlayerEngine sharedEngine];
    MCTrack *track = engine.currentTrack;
    self.titleLabel.text = track.title ?: @"Not Playing";
    self.artistLabel.text = track.artist ?: @"";
    self.codecLabel.text = engine.codecLabel ?: (engine.isLoading ? @"Resolving stream..." : @"");
    [MCImageLoader loadArtworkForTrack:track intoImageView:self.artworkView];

    UIImage *playImg = engine.isPlaying ? [MCIconRenderer pauseIconWithSize:26] : [MCIconRenderer playIconWithSize:26];
    [self.playPauseButton setImage:playImg forState:UIControlStateNormal];
    self.shuffleButton.alpha = engine.isShuffleEnabled ? 1.0 : 0.45;
    self.repeatButton.alpha = engine.isRepeatOne ? 1.0 : 0.45;
    [self refreshProgress];
    [self refreshDownloadState];
    [self refreshFavoriteState];
    [self refreshStatsVisibility];
    [self.queueTable reloadData];
    [self loadLyricsIfNeeded];
}

- (void)refreshProgress {
    if (self.isScrubbing) return;
    MCPlayerEngine *engine = [MCPlayerEngine sharedEngine];
    NSTimeInterval dur = engine.duration;
    NSTimeInterval pos = engine.currentTime;
    self.scrubber.value = (dur > 0) ? (float)(pos / dur) : 0.0f;
    self.elapsedLabel.text = [self formatSeconds:pos];
    self.remainingLabel.text = (dur > 0) ? [NSString stringWithFormat:@"-%@", [self formatSeconds:MAX(0, dur - pos)]] : @"0:00";
    [self updateActiveLyricLineForTime:pos forceReload:NO];
}

- (NSString *)formatSeconds:(NSTimeInterval)sec {
    NSInteger total = (NSInteger)MAX(0, sec);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

#pragma mark - Table DataSource & Delegate (Queue & Lyrics)

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (tableView == self.lyricsTable) {
        if (self.loadingLyrics) return 1;
        return MAX((NSInteger)self.lyricsResult.lines.count, (NSInteger)1);
    }
    return [MCPlayerEngine sharedEngine].queue.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView == self.lyricsTable) {
        BOOL isPad = MCIsIPad();
        if (self.loadingLyrics || self.lyricsResult.lines.count == 0) return 60.0;
        MCLyricLine *line = self.lyricsResult.lines[indexPath.row];
        if (line.text.length == 0) return 18.0;
        CGFloat maxW = MAX(180.0, tableView.bounds.size.width - 24.0);
        BOOL isActive = (self.lyricsResult.isSynced && indexPath.row == self.activeLyricIndex);
        UIFont *font = isActive ? MCFontRegular(isPad ? 22 : 18) : MCFontLight(isPad ? 19 : 16);
        CGSize sz = [line.text sizeWithFont:font constrainedToSize:CGSizeMake(maxW, 400.0) lineBreakMode:NSLineBreakByWordWrapping];
        return MAX(30.0, ceil(sz.height) + 12.0);
    }
    return 56.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView == self.lyricsTable) {
        BOOL isPad = MCIsIPad();
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LyricCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"LyricCell"];
            cell.backgroundColor = [UIColor clearColor];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.backgroundColor = [UIColor clearColor];
            cell.textLabel.numberOfLines = 0;
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
        }

        if (self.loadingLyrics) {
            cell.textLabel.text = @"Loading lyrics...";
            cell.textLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1.0];
            cell.textLabel.font = MCFontLight(isPad ? 18 : 15);
            return cell;
        }
        if (self.lyricsResult.lines.count == 0) {
            cell.textLabel.text = @"Lyrics unavailable for this song";
            cell.textLabel.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
            cell.textLabel.font = MCFontLight(isPad ? 18 : 15);
            return cell;
        }

        MCLyricLine *line = self.lyricsResult.lines[indexPath.row];
        BOOL isActive = (self.lyricsResult.isSynced && indexPath.row == self.activeLyricIndex);
        cell.textLabel.text = line.text;
        if (!self.lyricsResult.isSynced) {
            cell.textLabel.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
            cell.textLabel.font = MCFontLight(isPad ? 19 : 16);
        } else if (isActive) {
            cell.textLabel.textColor = [UIColor whiteColor];
            cell.textLabel.font = MCFontRegular(isPad ? 22 : 18);
        } else {
            cell.textLabel.textColor = [UIColor colorWithWhite:0.45 alpha:1.0];
            cell.textLabel.font = MCFontLight(isPad ? 19 : 16);
        }
        return cell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"QueueCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"QueueCell"];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
        cell.textLabel.font = MCFontRegular(15);
        cell.detailTextLabel.font = MCFontLight(12);
    }

    MCPlayerEngine *engine = [MCPlayerEngine sharedEngine];
    MCTrack *track = engine.queue[indexPath.row];
    BOOL isCurrent = (indexPath.row == engine.currentIndex);

    cell.textLabel.text = track.title;
    cell.textLabel.textColor = isCurrent ? [UIColor whiteColor] : [UIColor colorWithWhite:0.85 alpha:1.0];
    cell.textLabel.font = isCurrent ? MCFontMedium(15) : MCFontRegular(15);
    cell.detailTextLabel.text = track.artist;
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView == self.lyricsTable) {
        if (self.lyricsResult.isSynced && indexPath.row < (NSInteger)self.lyricsResult.lines.count) {
            MCLyricLine *line = self.lyricsResult.lines[indexPath.row];
            if (line.time >= 0) {
                [[MCPlayerEngine sharedEngine] seekToSeconds:line.time];
            }
        }
        return;
    }
    [[MCPlayerEngine sharedEngine] skipToIndex:indexPath.row];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView == self.lyricsTable) return NO;
    return indexPath.row != [MCPlayerEngine sharedEngine].currentIndex;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView == self.queueTable && editingStyle == UITableViewCellEditingStyleDelete) {
        [[MCPlayerEngine sharedEngine] removeTrackAtIndex:indexPath.row];
    }
}

@end
