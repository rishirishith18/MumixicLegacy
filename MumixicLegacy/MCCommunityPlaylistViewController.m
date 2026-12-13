#import "MCCommunityPlaylistViewController.h"
#import "MCPlayerEngine.h"
#import "MCPlaylistManager.h"
#import "MCDownloadManager.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCCompat.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const kPlaylistDetailGridKey = @"mc_playlist_grid_mode";

@interface MCCommunityPlaylistViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) MCBrowseItem *browseItem;
@property (nonatomic, strong) MCCommunityPlaylistPage *playlistPage;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIScrollView *gridScrollView;
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) CAGradientLayer *scrimLayer;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIButton *playAllBtn;
@property (nonatomic, strong) UIButton *backBtn;
@property (nonatomic, strong) UIButton *saveBtn;
@property (nonatomic, strong) UIButton *viewModeBtn;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, assign) BOOL isGridMode;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation MCCommunityPlaylistViewController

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
    self.isGridMode = [[NSUserDefaults standardUserDefaults] boolForKey:kPlaylistDetailGridKey];
    [self setupUI];
    [self loadPlaylist];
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

- (void)setupUI {
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    self.headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 268)];
    self.headerView.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1.0];
    self.headerView.clipsToBounds = YES;

    self.coverView = [[UIImageView alloc] init];
    self.coverView.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
    self.coverView.contentMode = UIViewContentModeScaleAspectFill;
    self.coverView.clipsToBounds = YES;
    [MCImageLoader loadImageFromURLString:self.browseItem.artworkURLString intoImageView:self.coverView];
    [self.headerView addSubview:self.coverView];

    self.scrimLayer = [CAGradientLayer layer];
    self.scrimLayer.colors = @[
        (id)[UIColor clearColor].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.55].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.95].CGColor
    ];
    [self.headerView.layer addSublayer:self.scrimLayer];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.backgroundColor = [UIColor clearColor];
    self.titleLabel.text = self.browseItem.title;
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = MCFontMedium(24);
    [self.headerView addSubview:self.titleLabel];

    self.subtitleLabel = [[UILabel alloc] init];
    self.subtitleLabel.backgroundColor = [UIColor clearColor];
    self.subtitleLabel.text = self.browseItem.subtitle ?: @"Community Playlist";
    self.subtitleLabel.textColor = [UIColor colorWithWhite:0.78 alpha:1.0];
    self.subtitleLabel.font = MCFontLight(13);
    [self.headerView addSubview:self.subtitleLabel];

    self.playAllBtn = [self circleButtonWithSize:44 icon:[MCIconRenderer playIconWithSize:19]];
    self.playAllBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];
    [self.playAllBtn addTarget:self action:@selector(playAllTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.headerView addSubview:self.playAllBtn];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundColor = [UIColor blackColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 120, 0);
    [self.view addSubview:self.tableView];

    self.gridScrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.gridScrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.gridScrollView.backgroundColor = [UIColor blackColor];
    self.gridScrollView.alwaysBounceVertical = YES;
    self.gridScrollView.contentInset = UIEdgeInsetsMake(0, 0, 120, 0);
    [self.view addSubview:self.gridScrollView];

    self.backBtn = [self circleButtonWithSize:34 icon:[MCIconRenderer backIconWithSize:18]];
    self.backBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.5];
    [self.backBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.backBtn];

    self.viewModeBtn = [self circleButtonWithSize:34 icon:[self viewModeIcon]];
    self.viewModeBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.5];
    [self.viewModeBtn addTarget:self action:@selector(toggleViewMode) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.viewModeBtn];

    self.saveBtn = [self circleButtonWithSize:34 icon:[MCIconRenderer plusIconWithSize:18]];
    self.saveBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.5];
    [self.saveBtn addTarget:self action:@selector(saveToLibraryTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.saveBtn];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
    [self.spinner startAnimating];
    [self.view addSubview:self.spinner];

    [self layoutUI];
}

- (UIImage *)viewModeIcon {
    return self.isGridMode ? [MCIconRenderer listIconWithSize:17] : [MCIconRenderer gridIconWithSize:17];
}

- (void)toggleViewMode {
    self.isGridMode = !self.isGridMode;
    [[NSUserDefaults standardUserDefaults] setBool:self.isGridMode forKey:kPlaylistDetailGridKey];
    [self.viewModeBtn setImage:[self viewModeIcon] forState:UIControlStateNormal];
    [self layoutUI];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (fabs(self.view.bounds.size.width - self.lastLayoutWidth) > 0.5) {
        self.lastLayoutWidth = self.view.bounds.size.width;
        [self layoutUI];
    }
}

- (void)layoutUI {
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat h = self.view.bounds.size.height;
    BOOL isPad = MCIsIPad();
    BOOL isLandscape = (w > h);
    CGFloat pad = isPad ? 32.0 : 18.0;
    CGFloat heroH = isPad ? 320.0 : (isLandscape ? 186.0 : 256.0);

    self.backBtn.frame = CGRectMake(pad, 26, 34, 34);
    self.saveBtn.frame = CGRectMake(w - pad - 34, 26, 34, 34);
    self.viewModeBtn.frame = CGRectMake(w - pad - 76, 26, 34, 34);

    self.headerView.frame = CGRectMake(0, 0, w, heroH);
    self.coverView.frame = self.headerView.bounds;
    self.scrimLayer.frame = CGRectMake(0, heroH * 0.35, w, heroH * 0.65);

    self.titleLabel.font = MCFontMedium(isPad ? 28 : 23);
    self.titleLabel.frame = CGRectMake(pad, heroH - 64.0, w - pad * 2.0 - 56.0, 32);
    self.subtitleLabel.frame = CGRectMake(pad, heroH - 30.0, w - pad * 2.0 - 56.0, 18);
    self.playAllBtn.frame = CGRectMake(w - pad - 44.0, heroH - 56.0, 44.0, 44.0);

    if (self.isGridMode) {
        self.tableView.tableHeaderView = nil;
        self.tableView.hidden = YES;
        self.gridScrollView.hidden = NO;
        [self.headerView removeFromSuperview];
        [self.gridScrollView addSubview:self.headerView];
        [self populateGridWithWidth:w isPad:isPad isLandscape:isLandscape pad:pad heroH:heroH];
    } else {
        self.gridScrollView.hidden = YES;
        self.tableView.hidden = NO;
        self.tableView.tableHeaderView = nil;
        [self.headerView removeFromSuperview];
        self.tableView.tableHeaderView = self.headerView;
        [self.tableView reloadData];
    }

    self.spinner.center = CGPointMake(w / 2.0, MIN(h * 0.78, heroH + 44.0));
}

- (void)populateGridWithWidth:(CGFloat)w isPad:(BOOL)isPad isLandscape:(BOOL)isLandscape pad:(CGFloat)pad heroH:(CGFloat)heroH {
    for (UIView *sub in [self.gridScrollView.subviews copy]) {
        if (sub != self.headerView) [sub removeFromSuperview];
    }
    NSArray<MCTrack *> *tracks = self.playlistPage.tracks ?: @[];
    NSInteger cols = 2;
    if (isPad) cols = isLandscape ? 4 : 3;
    else if (isLandscape) cols = 3;
    CGFloat gap = isPad ? 16.0 : 12.0;
    CGFloat sq = floor((w - pad * 2.0 - gap * (cols - 1)) / cols);
    CGFloat rowH = sq + 48.0;
    CGFloat y = heroH + 16.0;

    for (NSUInteger i = 0; i < tracks.count; i++) {
        MCTrack *track = tracks[i];
        NSInteger col = (NSInteger)(i % (NSUInteger)cols);
        NSInteger row = (NSInteger)(i / (NSUInteger)cols);

        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(pad + col * (sq + gap), y + row * rowH, sq, sq + 42)];
        card.tag = (NSInteger)i;
        card.userInteractionEnabled = YES;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(gridTrackTapped:)];
        [card addGestureRecognizer:tap];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(gridTrackLongPressed:)];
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

        [self.gridScrollView addSubview:card];
    }
    NSInteger numRows = (NSInteger)((tracks.count + (NSUInteger)cols - 1) / (NSUInteger)cols);
    self.gridScrollView.contentSize = CGSizeMake(w, MAX(self.view.bounds.size.height + 1.0, y + numRows * rowH + 16.0));
}

- (void)loadPlaylist {
    [[MCYouTubeMusicClient sharedClient] fetchCommunityPlaylistWithBrowseId:self.browseItem.browseId
                                                                 fallbackItem:self.browseItem
                                                                   completion:^(MCCommunityPlaylistPage *page, NSError *error) {
        [self.spinner stopAnimating];
        if (page) {
            self.playlistPage = page;
            self.titleLabel.text = page.title;
            self.subtitleLabel.text = [NSString stringWithFormat:@"%@ · %lu songs", page.subtitle ?: @"Community", (unsigned long)page.tracks.count];
            [MCImageLoader loadImageFromURLString:page.artworkURLString intoImageView:self.coverView];
            [self layoutUI];
        }
    }];
}

- (void)closeTapped { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)playAllTapped {
    if (self.playlistPage.tracks.count > 0) {
        [[MCPlayerEngine sharedEngine] playTracks:self.playlistPage.tracks startAtIndex:0];
    }
}

- (void)saveToLibraryTapped {
    if (self.playlistPage.tracks.count == 0) return;
    MCPlaylist *saved = [[MCPlaylistManager sharedManager] createPlaylistWithName:self.playlistPage.title ?: self.browseItem.title];
    for (MCTrack *t in self.playlistPage.tracks) {
        [[MCPlaylistManager sharedManager] addTrack:t toPlaylistWithId:saved.playlistId];
    }
    MCPresentAlertMessage(self, @"Saved", @"Playlist saved to your Playlists tab.");
}

- (void)gridTrackTapped:(UITapGestureRecognizer *)gr {
    if (gr.view.tag >= 0 && gr.view.tag < (NSInteger)self.playlistPage.tracks.count) {
        [[MCPlayerEngine sharedEngine] playTracks:self.playlistPage.tracks startAtIndex:gr.view.tag];
    }
}

- (void)gridTrackLongPressed:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    [self showOptionsForIndex:gr.view.tag sourceView:gr.view];
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.playlistPage.tracks.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 64.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"CPTrackCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"CPTrackCell"];
        cell.backgroundColor = [UIColor blackColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.textLabel.textColor = [UIColor whiteColor];
        cell.textLabel.font = MCFontRegular(16);
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
        cell.detailTextLabel.font = MCFontLight(13);

        UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(18, 8, 48, 48)];
        art.tag = 101;
        art.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
        art.contentMode = UIViewContentModeScaleAspectFill;
        art.clipsToBounds = YES;
        [cell.contentView addSubview:art];
    }
    MCTrack *track = self.playlistPage.tracks[indexPath.row];
    cell.textLabel.text = track.title;
    cell.detailTextLabel.text = track.artist;
    cell.indentationLevel = 1;
    cell.indentationWidth = 58.0;
    UIImageView *art = (UIImageView *)[cell.contentView viewWithTag:101];
    [MCImageLoader loadArtworkForTrack:track intoImageView:art];

    UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    moreBtn.frame = CGRectMake(0, 0, 34, 34);
    [moreBtn setImage:[MCIconRenderer moreIconWithSize:18] forState:UIControlStateNormal];
    moreBtn.tag = indexPath.row;
    [moreBtn addTarget:self action:@selector(trackMoreTapped:) forControlEvents:UIControlEventTouchUpInside];
    cell.accessoryView = moreBtn;
    return cell;
}

- (void)trackMoreTapped:(UIButton *)sender {
    [self showOptionsForIndex:sender.tag sourceView:sender];
}

- (void)showOptionsForIndex:(NSInteger)row sourceView:(UIView *)sourceView {
    if (row < 0 || row >= (NSInteger)self.playlistPage.tracks.count) return;
    MCTrack *track = self.playlistPage.tracks[(NSUInteger)row];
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

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.playlistPage.tracks.count > 0) {
        [[MCPlayerEngine sharedEngine] playTracks:self.playlistPage.tracks startAtIndex:indexPath.row];
    }
}

@end
