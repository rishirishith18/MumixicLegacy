#import "MCPlaylistDetailViewController.h"
#import "MCPlaylistManager.h"
#import "MCDownloadManager.h"
#import "MCPlayerEngine.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCCompat.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const kPlaylistDetailGridKey = @"mc_playlist_grid_mode";

@interface MCPlaylistDetailViewController () <UITableViewDataSource, UITableViewDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, copy) NSString *playlistId;
@property (nonatomic, assign) BOOL isFavoritesMode;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIScrollView *gridScrollView;
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UIButton *backBtn;
@property (nonatomic, strong) UIButton *viewModeBtn;
@property (nonatomic, strong) UIButton *coverBtn;
@property (nonatomic, strong) UIButton *playAllBtn;
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) CAGradientLayer *scrimLayer;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *countLabel;
@property (nonatomic, assign) BOOL isGridMode;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation MCPlaylistDetailViewController

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (instancetype)initWithPlaylistId:(NSString *)playlistId {
    self = [super init];
    if (self) {
        _playlistId = [playlistId copy];
    }
    return self;
}

- (instancetype)initAsFavorites {
    self = [super init];
    if (self) {
        _playlistId = @"__favorites__";
        _isFavoritesMode = YES;
    }
    return self;
}

- (NSArray<MCTrack *> *)activeTracks {
    if (self.isFavoritesMode) {
        return [MCPlaylistManager sharedManager].favoriteTracks;
    }
    return [self currentPlaylist].tracks ?: @[];
}

- (nullable MCPlaylist *)currentPlaylist {
    for (MCPlaylist *pl in [MCPlaylistManager sharedManager].playlists) {
        if ([pl.playlistId isEqualToString:self.playlistId]) return pl;
    }
    return nil;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.isGridMode = [[NSUserDefaults standardUserDefaults] boolForKey:kPlaylistDetailGridKey];
    [self setupUI];
    [self refreshHeader];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadAll) name:MCPlaylistsDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadAll) name:MCCustomCoversDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadAll) name:MCFavoritesDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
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
    self.coverView.userInteractionEnabled = YES;
    UITapGestureRecognizer *coverTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pickCoverTapped)];
    [self.coverView addGestureRecognizer:coverTap];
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
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = MCFontMedium(25);
    [self.headerView addSubview:self.titleLabel];

    self.countLabel = [[UILabel alloc] init];
    self.countLabel.backgroundColor = [UIColor clearColor];
    self.countLabel.textColor = [UIColor colorWithWhite:0.78 alpha:1.0];
    self.countLabel.font = MCFontLight(13);
    [self.headerView addSubview:self.countLabel];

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

    self.coverBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.coverBtn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.5];
    self.coverBtn.layer.cornerRadius = 15.0;
    self.coverBtn.layer.borderWidth = 1.2;
    self.coverBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.75].CGColor;
    [self.coverBtn setTitle:@"cover" forState:UIControlStateNormal];
    [self.coverBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.coverBtn.titleLabel.font = MCFontLight(12);
    [self.coverBtn addTarget:self action:@selector(pickCoverTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.coverBtn];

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
    self.viewModeBtn.frame = CGRectMake(w - pad - 34, 26, 34, 34);
    self.coverBtn.frame = CGRectMake(w - pad - 102, 28, 60, 30);

    self.headerView.frame = CGRectMake(0, 0, w, heroH);
    self.coverView.frame = self.headerView.bounds;
    self.scrimLayer.frame = CGRectMake(0, heroH * 0.35, w, heroH * 0.65);

    self.titleLabel.font = MCFontMedium(isPad ? 29 : 24);
    self.titleLabel.frame = CGRectMake(pad, heroH - 64.0, w - pad * 2.0 - 56.0, 32);
    self.countLabel.frame = CGRectMake(pad, heroH - 30.0, w - pad * 2.0 - 56.0, 18);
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
}

- (void)populateGridWithWidth:(CGFloat)w isPad:(BOOL)isPad isLandscape:(BOOL)isLandscape pad:(CGFloat)pad heroH:(CGFloat)heroH {
    for (UIView *sub in [self.gridScrollView.subviews copy]) {
        if (sub != self.headerView) [sub removeFromSuperview];
    }
    NSArray<MCTrack *> *tracks = [self activeTracks];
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

- (void)reloadAll {
    [self refreshHeader];
    [self layoutUI];
}

- (void)refreshHeader {
    NSArray<MCTrack *> *tracks = [self activeTracks];
    if (self.isFavoritesMode) {
        self.titleLabel.text = @"Favourites";
    } else {
        MCPlaylist *pl = [self currentPlaylist];
        self.titleLabel.text = pl.name ?: @"Playlist";
    }
    self.countLabel.text = [NSString stringWithFormat:@"%lu songs", (unsigned long)tracks.count];
    UIImage *custom = [[MCPlaylistManager sharedManager] customCoverImageForKey:self.playlistId];
    if (custom) {
        self.coverView.contentMode = UIViewContentModeScaleAspectFill;
        self.coverView.image = custom;
    } else if (tracks.firstObject) {
        self.coverView.contentMode = UIViewContentModeScaleAspectFill;
        [MCImageLoader loadArtworkForTrack:tracks.firstObject intoImageView:self.coverView];
    } else if (self.isFavoritesMode) {
        self.coverView.contentMode = UIViewContentModeCenter;
        self.coverView.image = [MCIconRenderer starIconWithSize:64 filled:YES color:[UIColor colorWithRed:1.0 green:0.82 blue:0.25 alpha:0.65]];
    } else {
        self.coverView.image = nil;
    }
}

- (void)closeTapped { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)playAllTapped {
    NSArray<MCTrack *> *tracks = [self activeTracks];
    if (tracks.count > 0) {
        [[MCPlayerEngine sharedEngine] playTracks:tracks startAtIndex:0];
    }
}

- (void)gridTrackTapped:(UITapGestureRecognizer *)gr {
    NSArray<MCTrack *> *tracks = [self activeTracks];
    if (gr.view.tag >= 0 && gr.view.tag < (NSInteger)tracks.count) {
        [[MCPlayerEngine sharedEngine] playTracks:tracks startAtIndex:gr.view.tag];
    }
}

- (void)pickCoverTapped {
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.delegate = self;
    picker.allowsEditing = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<NSString *,id> *)info {
    UIImage *img = info[UIImagePickerControllerEditedImage] ?: info[UIImagePickerControllerOriginalImage];
    if (img) {
        [[MCPlaylistManager sharedManager] setCustomCoverImage:img forKey:self.playlistId];
    }
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self activeTracks].count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 64.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PLTrackCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"PLTrackCell"];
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
    MCTrack *track = [self activeTracks][indexPath.row];
    cell.textLabel.text = track.title;
    cell.detailTextLabel.text = track.artist;
    cell.indentationLevel = 1;
    cell.indentationWidth = 58.0;

    UIImageView *art = (UIImageView *)[cell.contentView viewWithTag:101];
    [MCImageLoader loadArtworkForTrack:track intoImageView:art];

    BOOL isFav = [[MCPlaylistManager sharedManager] isFavoriteVideoId:track.videoId];
    UIColor *starColor = isFav ? [UIColor colorWithRed:1.0 green:0.82 blue:0.25 alpha:1.0] : [UIColor whiteColor];
    UIButton *starBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    starBtn.frame = CGRectMake(0, 0, 32, 32);
    [starBtn setImage:[MCIconRenderer starIconWithSize:18 filled:isFav color:starColor] forState:UIControlStateNormal];
    starBtn.tag = indexPath.row;
    [starBtn addTarget:self action:@selector(starRowTapped:) forControlEvents:UIControlEventTouchUpInside];
    cell.accessoryView = starBtn;
    return cell;
}

- (void)starRowTapped:(UIButton *)sender {
    NSArray<MCTrack *> *tracks = [self activeTracks];
    if (sender.tag >= 0 && sender.tag < (NSInteger)tracks.count) {
        [[MCPlaylistManager sharedManager] toggleFavoriteTrack:tracks[(NSUInteger)sender.tag]];
        [self.tableView reloadData];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<MCTrack *> *tracks = [self activeTracks];
    if (tracks.count > 0) {
        [[MCPlayerEngine sharedEngine] playTracks:tracks startAtIndex:indexPath.row];
    }
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        if (self.isFavoritesMode) {
            NSArray<MCTrack *> *tracks = [self activeTracks];
            if (indexPath.row >= 0 && indexPath.row < (NSInteger)tracks.count) {
                [[MCPlaylistManager sharedManager] toggleFavoriteTrack:tracks[(NSUInteger)indexPath.row]];
            }
        } else {
            [[MCPlaylistManager sharedManager] removeTrackAtIndex:indexPath.row fromPlaylistWithId:self.playlistId];
        }
    }
}

@end
