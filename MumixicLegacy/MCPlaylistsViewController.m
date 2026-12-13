#import "MCPlaylistsViewController.h"
#import "MCPlaylistDetailViewController.h"
#import "MCCommunityPlaylistViewController.h"
#import "MCYouTubeMusicClient.h"
#import "MCPlaylistManager.h"
#import "MCDownloadManager.h"
#import "MCPlayerEngine.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCCompat.h"

static NSString *const kPlaylistsTabGridKey = @"mc_playlists_tab_grid_mode";

@interface MCPlaylistsViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UILabel *brandLabel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *addBtn;
@property (nonatomic, strong) UIButton *viewModeBtn;
@property (nonatomic, strong) UISegmentedControl *modeControl;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIScrollView *gridScrollView;
@property (nonatomic, strong) NSArray<MCBrowseItem *> *communityPlaylists;
@property (nonatomic, assign) BOOL isGridMode;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation MCPlaylistsViewController

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.navigationController.navigationBarHidden = YES;
    self.isGridMode = [[NSUserDefaults standardUserDefaults] boolForKey:kPlaylistsTabGridKey];

    [self setupUI];
    [self loadCommunityPlaylists];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData) name:MCPlaylistsDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData) name:MCCustomCoversDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData) name:MCFavoritesDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData) name:MCDownloadsDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData) name:MCDownloadProgressDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(downloadFailed:) name:MCDownloadFailedNotification object:nil];
}

- (void)downloadFailed:(NSNotification *)note {
    NSString *reason = note.userInfo[@"reason"] ?: @"Download failed";
    if (self.view.window) {
        MCPresentAlertMessage(self, @"Download Failed", reason);
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupUI {
    self.headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, MAX(320.0, self.view.bounds.size.width), 146)];
    self.headerView.backgroundColor = [UIColor blackColor];

    self.brandLabel = [[UILabel alloc] init];
    self.brandLabel.backgroundColor = [UIColor clearColor];
    self.brandLabel.text = @"mumixic";
    self.brandLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1.0];
    self.brandLabel.font = MCFontLight(17);
    [self.headerView addSubview:self.brandLabel];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.backgroundColor = [UIColor clearColor];
    self.titleLabel.text = @"playlists";
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = MCFontLight(40);
    [self.headerView addSubview:self.titleLabel];

    self.addBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.addBtn.layer.cornerRadius = 18.0;
    self.addBtn.layer.borderWidth = 1.5;
    self.addBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    [self.addBtn setImage:[MCIconRenderer plusIconWithSize:18] forState:UIControlStateNormal];
    [self.addBtn addTarget:self action:@selector(createPlaylistTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.headerView addSubview:self.addBtn];

    self.viewModeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.viewModeBtn.layer.cornerRadius = 18.0;
    self.viewModeBtn.layer.borderWidth = 1.5;
    self.viewModeBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    [self.viewModeBtn setImage:[self viewModeIcon] forState:UIControlStateNormal];
    [self.viewModeBtn addTarget:self action:@selector(toggleViewMode) forControlEvents:UIControlEventTouchUpInside];
    [self.headerView addSubview:self.viewModeBtn];

    self.modeControl = [[UISegmentedControl alloc] initWithItems:@[@"my", @"community", @"downloads"]];
    self.modeControl.selectedSegmentIndex = 0;
    self.modeControl.tintColor = [UIColor whiteColor];
    [self.modeControl addTarget:self action:@selector(reloadData) forControlEvents:UIControlEventValueChanged];
    [self.headerView addSubview:self.modeControl];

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

    [self layoutHeader];
}

- (UIImage *)viewModeIcon {
    return self.isGridMode ? [MCIconRenderer listIconWithSize:17] : [MCIconRenderer gridIconWithSize:17];
}

- (void)toggleViewMode {
    self.isGridMode = !self.isGridMode;
    [[NSUserDefaults standardUserDefaults] setBool:self.isGridMode forKey:kPlaylistsTabGridKey];
    [self.viewModeBtn setImage:[self viewModeIcon] forState:UIControlStateNormal];
    [self layoutHeader];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (fabs(self.view.bounds.size.width - self.lastLayoutWidth) > 0.5) {
        self.lastLayoutWidth = self.view.bounds.size.width;
        [self layoutHeader];
    }
}

- (void)layoutHeader {
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat h = self.view.bounds.size.height;
    BOOL isPad = MCIsIPad();
    BOOL isLandscape = (w > h);
    CGFloat pad = isPad ? 32.0 : 18.0;
    CGFloat topPad = (isLandscape && !isPad) ? 12.0 : 24.0;

    self.brandLabel.frame = CGRectMake(pad, topPad, 200, 22);
    self.brandLabel.font = MCFontLight(isPad ? 19 : 17);
    self.titleLabel.frame = CGRectMake(pad, topPad + 20.0, 220, isPad ? 52 : 46);
    self.titleLabel.font = MCFontLight(isPad ? 48 : 40);
    self.addBtn.frame = CGRectMake(w - pad - 36.0, topPad + 26.0, 36.0, 36.0);
    self.viewModeBtn.frame = CGRectMake(w - pad - 80.0, topPad + 26.0, 36.0, 36.0);
    self.modeControl.frame = CGRectMake(pad, topPad + (isPad ? 82 : 76), w - pad * 2.0, 28.0);
    self.headerView.frame = CGRectMake(0, 0, w, CGRectGetMaxY(self.modeControl.frame) + 14.0);

    if (self.isGridMode) {
        self.tableView.tableHeaderView = nil;
        self.tableView.hidden = YES;
        self.gridScrollView.hidden = NO;
        [self.headerView removeFromSuperview];
        [self.gridScrollView addSubview:self.headerView];
        [self populateGrid];
    } else {
        self.gridScrollView.hidden = YES;
        self.tableView.hidden = NO;
        self.tableView.tableHeaderView = nil;
        [self.headerView removeFromSuperview];
        self.tableView.tableHeaderView = self.headerView;
        [self.tableView reloadData];
    }
}

- (void)populateGrid {
    for (UIView *sub in [self.gridScrollView.subviews copy]) {
        if (sub != self.headerView) [sub removeFromSuperview];
    }

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat h = self.view.bounds.size.height;
    BOOL isPad = MCIsIPad();
    BOOL isLandscape = (w > h);
    CGFloat pad = isPad ? 32.0 : 18.0;
    NSInteger cols = 2;
    if (isPad) cols = isLandscape ? 4 : 3;
    else if (isLandscape) cols = 3;
    CGFloat gap = isPad ? 16.0 : 12.0;
    CGFloat sq = floor((w - pad * 2.0 - gap * (cols - 1)) / cols);
    CGFloat rowH = sq + 48.0;
    CGFloat y = CGRectGetHeight(self.headerView.frame) + 8.0;

    NSInteger seg = self.modeControl.selectedSegmentIndex;
    NSInteger count = 0;
    if (seg == 0) count = 1 + (NSInteger)[MCPlaylistManager sharedManager].playlists.count;
    else if (seg == 1) count = (NSInteger)self.communityPlaylists.count;
    else count = (NSInteger)[MCDownloadManager sharedManager].activeDownloadTracks.count + (NSInteger)[MCDownloadManager sharedManager].downloadedTracks.count;

    for (NSInteger i = 0; i < count; i++) {
        NSInteger col = i % cols;
        NSInteger row = i / cols;
        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(pad + col * (sq + gap), y + row * rowH, sq, sq + 42)];
        card.tag = i;
        card.userInteractionEnabled = YES;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(gridItemTapped:)];
        [card addGestureRecognizer:tap];

        UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, sq, sq)];
        art.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
        art.contentMode = UIViewContentModeScaleAspectFill;
        art.clipsToBounds = YES;
        [card addSubview:art];

        UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, sq + 5, sq, 18)];
        tLbl.backgroundColor = [UIColor clearColor];
        tLbl.textColor = [UIColor whiteColor];
        tLbl.font = MCFontRegular(13);
        [card addSubview:tLbl];

        UILabel *sLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, sq + 23, sq, 16)];
        sLbl.backgroundColor = [UIColor clearColor];
        sLbl.textColor = [UIColor colorWithWhite:0.62 alpha:1.0];
        sLbl.font = MCFontLight(11);
        [card addSubview:sLbl];

        if (seg == 0) {
            if (i == 0) {
                NSArray<MCTrack *> *favs = [MCPlaylistManager sharedManager].favoriteTracks;
                tLbl.text = @"Favourites";
                sLbl.text = [NSString stringWithFormat:@"%lu songs", (unsigned long)favs.count];
                UIImage *custom = [[MCPlaylistManager sharedManager] customCoverImageForKey:@"__favorites__"];
                if (custom) {
                    art.image = custom;
                } else {
                    art.image = [MCIconRenderer starIconWithSize:38 filled:YES color:[UIColor colorWithRed:1.0 green:0.82 blue:0.25 alpha:1.0]];
                    art.contentMode = UIViewContentModeCenter;
                }
            } else {
                MCPlaylist *pl = [MCPlaylistManager sharedManager].playlists[(NSUInteger)(i - 1)];
                tLbl.text = pl.name;
                sLbl.text = [NSString stringWithFormat:@"%lu songs", (unsigned long)pl.tracks.count];
                UIImage *custom = [[MCPlaylistManager sharedManager] customCoverImageForKey:pl.playlistId];
                if (custom) art.image = custom;
                else if (pl.tracks.firstObject) [MCImageLoader loadArtworkForTrack:pl.tracks.firstObject intoImageView:art];
            }
        } else if (seg == 1) {
            MCBrowseItem *item = self.communityPlaylists[(NSUInteger)i];
            tLbl.text = item.title;
            sLbl.text = item.subtitle ?: @"Community Playlist";
            [MCImageLoader loadImageFromURLString:item.artworkURLString intoImageView:art];
        } else {
            NSArray<MCTrack *> *active = [MCDownloadManager sharedManager].activeDownloadTracks;
            NSArray<MCTrack *> *done = [MCDownloadManager sharedManager].downloadedTracks;
            if (i < (NSInteger)active.count) {
                MCTrack *track = active[(NSUInteger)i];
                float p = [[MCDownloadManager sharedManager] progressForVideoId:track.videoId];
                tLbl.text = track.title;
                sLbl.text = [NSString stringWithFormat:@"Downloading %d%%", (int)(p * 100)];
                [MCImageLoader loadArtworkForTrack:track intoImageView:art];
            } else {
                MCTrack *track = done[(NSUInteger)(i - (NSInteger)active.count)];
                tLbl.text = track.title;
                sLbl.text = track.artist ?: @"Offline";
                [MCImageLoader loadArtworkForTrack:track intoImageView:art];
            }
        }
        [self.gridScrollView addSubview:card];
    }
    NSInteger numRows = (count + cols - 1) / cols;
    self.gridScrollView.contentSize = CGSizeMake(w, MAX(h + 1.0, y + numRows * rowH + 16.0));
}

- (void)gridItemTapped:(UITapGestureRecognizer *)gr {
    [self tableView:self.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:gr.view.tag inSection:0]];
}

- (void)loadCommunityPlaylists {
    [[MCYouTubeMusicClient sharedClient] fetchTrendingCommunityPlaylistsWithCompletion:^(NSArray<MCBrowseItem *> *items, NSError *error) {
        if (items.count > 0) {
            self.communityPlaylists = items;
            if (self.modeControl.selectedSegmentIndex == 1) {
                [self reloadData];
            }
        }
    }];
}

- (void)reloadData {
    if (self.isGridMode) {
        [self populateGrid];
    } else {
        [self.tableView reloadData];
    }
}

- (void)createPlaylistTapped {
    MCPresentTextPrompt(self, @"New Playlist", @"Enter a name for your playlist", @"Playlist name", @"Create", ^(NSString *name) {
        [[MCPlaylistManager sharedManager] createPlaylistWithName:(name.length > 0 ? name : @"New Playlist")];
    });
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger seg = self.modeControl.selectedSegmentIndex;
    if (seg == 0) return 1 + [MCPlaylistManager sharedManager].playlists.count;
    if (seg == 1) return self.communityPlaylists.count;
    return [MCDownloadManager sharedManager].activeDownloadTracks.count + [MCDownloadManager sharedManager].downloadedTracks.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 72.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PlaylistCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"PlaylistCell"];
        cell.backgroundColor = [UIColor blackColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.textLabel.textColor = [UIColor whiteColor];
        cell.textLabel.font = MCFontRegular(17);
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
        cell.detailTextLabel.font = MCFontLight(13);

        UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(18, 10, 52, 52)];
        art.tag = 101;
        art.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
        art.contentMode = UIViewContentModeScaleAspectFill;
        art.clipsToBounds = YES;
        [cell.contentView addSubview:art];
    }

    UIImageView *art = (UIImageView *)[cell.contentView viewWithTag:101];
    cell.indentationLevel = 1;
    cell.indentationWidth = 62.0;

    if (self.modeControl.selectedSegmentIndex == 0) {
        if (indexPath.row == 0) {
            NSArray<MCTrack *> *favs = [MCPlaylistManager sharedManager].favoriteTracks;
            cell.textLabel.text = @"Favourites";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu songs", (unsigned long)favs.count];
            UIImage *custom = [[MCPlaylistManager sharedManager] customCoverImageForKey:@"__favorites__"];
            UIColor *gold = [UIColor colorWithRed:1.0 green:0.82 blue:0.25 alpha:1.0];
            if (custom) {
                art.image = custom;
                art.contentMode = UIViewContentModeScaleAspectFill;
            } else {
                art.image = [MCIconRenderer starIconWithSize:26 filled:YES color:gold];
                art.contentMode = UIViewContentModeCenter;
            }
            UIImageView *starAcc = [[UIImageView alloc] initWithImage:[MCIconRenderer starIconWithSize:18 filled:YES color:gold]];
            cell.accessoryView = starAcc;
        } else {
            art.contentMode = UIViewContentModeScaleAspectFill;
            MCPlaylist *pl = [MCPlaylistManager sharedManager].playlists[(NSUInteger)(indexPath.row - 1)];
            cell.textLabel.text = pl.name;
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu songs", (unsigned long)pl.tracks.count];
            UIImage *custom = [[MCPlaylistManager sharedManager] customCoverImageForKey:pl.playlistId];
            if (custom) {
                art.image = custom;
            } else if (pl.tracks.firstObject) {
                [MCImageLoader loadArtworkForTrack:pl.tracks.firstObject intoImageView:art];
            } else {
                art.image = nil;
            }
            cell.accessoryView = nil;
        }
    } else if (self.modeControl.selectedSegmentIndex == 1) {
        art.contentMode = UIViewContentModeScaleAspectFill;
        MCBrowseItem *item = self.communityPlaylists[indexPath.row];
        cell.textLabel.text = item.title;
        cell.detailTextLabel.text = item.subtitle ?: @"Community Playlist";
        [MCImageLoader loadImageFromURLString:item.artworkURLString intoImageView:art];
        UIImageView *chev = [[UIImageView alloc] initWithImage:[MCIconRenderer chevronRightIconWithSize:18]];
        cell.accessoryView = chev;
    } else {
        art.contentMode = UIViewContentModeScaleAspectFill;
        NSArray<MCTrack *> *active = [MCDownloadManager sharedManager].activeDownloadTracks;
        NSArray<MCTrack *> *done = [MCDownloadManager sharedManager].downloadedTracks;
        if (indexPath.row < (NSInteger)active.count) {
            MCTrack *track = active[(NSUInteger)indexPath.row];
            float p = [[MCDownloadManager sharedManager] progressForVideoId:track.videoId];
            cell.textLabel.text = track.title;
            cell.detailTextLabel.text = [NSString stringWithFormat:@"Downloading %d%% · %@", (int)(p * 100), track.artist ?: @""];
            [MCImageLoader loadArtworkForTrack:track intoImageView:art];
            UIImageView *dl = [[UIImageView alloc] initWithImage:[MCIconRenderer downloadIconWithSize:18 color:[UIColor whiteColor]]];
            cell.accessoryView = dl;
        } else {
            NSInteger idx = indexPath.row - (NSInteger)active.count;
            MCTrack *track = done[(NSUInteger)idx];
            cell.textLabel.text = track.title;
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · Offline AAC", track.artist ?: @""];
            [MCImageLoader loadArtworkForTrack:track intoImageView:art];
            UIImageView *chk = [[UIImageView alloc] initWithImage:[MCIconRenderer checkmarkIconWithSize:18 color:[UIColor colorWithRed:0.35 green:0.85 blue:0.55 alpha:1.0]]];
            cell.accessoryView = chk;
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.modeControl.selectedSegmentIndex == 0) {
        MCPlaylistDetailViewController *detail = nil;
        if (indexPath.row == 0) {
            detail = [[MCPlaylistDetailViewController alloc] initAsFavorites];
        } else {
            MCPlaylist *pl = [MCPlaylistManager sharedManager].playlists[(NSUInteger)(indexPath.row - 1)];
            detail = [[MCPlaylistDetailViewController alloc] initWithPlaylistId:pl.playlistId];
        }
        [self presentViewController:detail animated:YES completion:nil];
    } else if (self.modeControl.selectedSegmentIndex == 1) {
        MCBrowseItem *item = self.communityPlaylists[indexPath.row];
        MCCommunityPlaylistViewController *cp = [[MCCommunityPlaylistViewController alloc] initWithBrowseItem:item];
        [self presentViewController:cp animated:YES completion:nil];
    } else {
        NSInteger activeCount = (NSInteger)[MCDownloadManager sharedManager].activeDownloadTracks.count;
        if (indexPath.row < activeCount) return;
        NSArray<MCTrack *> *dls = [MCDownloadManager sharedManager].downloadedTracks;
        [[MCPlayerEngine sharedEngine] playTracks:dls startAtIndex:(indexPath.row - activeCount)];
    }
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.modeControl.selectedSegmentIndex == 0) return indexPath.row > 0;
    if (self.modeControl.selectedSegmentIndex == 2) {
        return indexPath.row >= (NSInteger)[MCDownloadManager sharedManager].activeDownloadTracks.count;
    }
    return NO;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        if (self.modeControl.selectedSegmentIndex == 0 && indexPath.row > 0) {
            MCPlaylist *pl = [MCPlaylistManager sharedManager].playlists[(NSUInteger)(indexPath.row - 1)];
            [[MCPlaylistManager sharedManager] deletePlaylistWithId:pl.playlistId];
        } else if (self.modeControl.selectedSegmentIndex == 2) {
            NSInteger activeCount = (NSInteger)[MCDownloadManager sharedManager].activeDownloadTracks.count;
            if (indexPath.row >= activeCount) {
                MCTrack *track = [MCDownloadManager sharedManager].downloadedTracks[(NSUInteger)(indexPath.row - activeCount)];
                [[MCDownloadManager sharedManager] removeDownloadForVideoId:track.videoId];
            }
        }
    }
}

@end
