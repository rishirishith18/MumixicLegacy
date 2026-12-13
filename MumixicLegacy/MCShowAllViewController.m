#import "MCShowAllViewController.h"
#import "MCPlayerEngine.h"
#import "MCPlaylistManager.h"
#import "MCDownloadManager.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCArtistViewController.h"
#import "MCCommunityPlaylistViewController.h"
#import "MCCompat.h"

@interface MCShowAllViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, copy) NSString *pageTitle;
@property (nonatomic, assign) BOOL isTrackMode;
@property (nonatomic, assign) BOOL isArtistItems;
@property (nonatomic, copy, nullable) NSString *browseId;
@property (nonatomic, copy, nullable) NSString *params;
@property (nonatomic, strong) NSArray<MCTrack *> *tracks;
@property (nonatomic, strong) NSArray<MCBrowseItem *> *items;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation MCShowAllViewController

- (instancetype)initWithTitle:(NSString *)title
                       tracks:(NSArray<MCTrack *> *)tracks
                     browseId:(nullable NSString *)browseId
                       params:(nullable NSString *)params {
    self = [super init];
    if (self) {
        _pageTitle = [title copy];
        _tracks = tracks ?: @[];
        _browseId = [browseId copy];
        _params = [params copy];
        _isTrackMode = YES;
    }
    return self;
}

- (instancetype)initWithTitle:(NSString *)title
                        items:(NSArray<MCBrowseItem *> *)items
                     isArtist:(BOOL)isArtist
                     browseId:(nullable NSString *)browseId
                       params:(nullable NSString *)params {
    self = [super init];
    if (self) {
        _pageTitle = [title copy];
        _items = items ?: @[];
        _isArtistItems = isArtist;
        _browseId = [browseId copy];
        _params = [params copy];
        _isTrackMode = NO;
    }
    return self;
}

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    [self setupUI];
    [self loadFullSectionIfNeeded];
}

- (void)setupUI {
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat pad = MCIsIPad() ? 32.0 : 18.0;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 92)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.backgroundColor = [UIColor blackColor];

    UIButton *backBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    backBtn.frame = CGRectMake(pad, 28, 34, 34);
    backBtn.layer.cornerRadius = 17.0;
    backBtn.layer.borderWidth = 1.5;
    backBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    [backBtn setImage:[MCIconRenderer backIconWithSize:18] forState:UIControlStateNormal];
    [backBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:backBtn];

    UILabel *titleLbl = [[UILabel alloc] initWithFrame:CGRectMake(pad + 46, 26, w - pad * 2.0 - 84, 42)];
    titleLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    titleLbl.backgroundColor = [UIColor clearColor];
    titleLbl.text = [self.pageTitle lowercaseString];
    titleLbl.textColor = [UIColor whiteColor];
    titleLbl.font = MCFontLight(26);
    [header addSubview:titleLbl];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundColor = [UIColor blackColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.tableHeaderView = header;
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 120, 0);
    [self.view addSubview:self.tableView];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
    self.spinner.center = CGPointMake(w - pad - 14, 45);
    self.spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [self.view addSubview:self.spinner];
}

- (void)loadFullSectionIfNeeded {
    if (self.browseId.length == 0) return;
    [self.spinner startAnimating];
    if (self.isTrackMode) {
        [[MCYouTubeMusicClient sharedClient] fetchBrowseSectionTracksWithBrowseId:self.browseId params:self.params completion:^(NSArray<MCTrack *> *tracks, NSError *error) {
            [self.spinner stopAnimating];
            if (tracks.count > 0) {
                self.tracks = tracks;
                [self.tableView reloadData];
            }
        }];
    } else {
        [[MCYouTubeMusicClient sharedClient] fetchBrowseSectionItemsWithBrowseId:self.browseId params:self.params isArtist:self.isArtistItems completion:^(NSArray<MCBrowseItem *> *items, NSError *error) {
            [self.spinner stopAnimating];
            if (items.count > 0) {
                self.items = items;
                [self.tableView reloadData];
            }
        }];
    }
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.isTrackMode ? (NSInteger)self.tracks.count : (NSInteger)self.items.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 66.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ShowAllCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"ShowAllCell"];
        cell.backgroundColor = [UIColor blackColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.textLabel.textColor = [UIColor whiteColor];
        cell.textLabel.font = MCFontRegular(16);
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
        cell.detailTextLabel.font = MCFontLight(13);

        UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(18, 9, 48, 48)];
        art.tag = 101;
        art.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
        art.contentMode = UIViewContentModeScaleAspectFill;
        art.clipsToBounds = YES;
        [cell.contentView addSubview:art];
    }

    UIImageView *art = (UIImageView *)[cell.contentView viewWithTag:101];
    cell.indentationLevel = 1;
    cell.indentationWidth = 58.0;

    if (self.isTrackMode) {
        MCTrack *track = self.tracks[(NSUInteger)indexPath.row];
        cell.textLabel.text = track.title;
        cell.detailTextLabel.text = track.artist;
        art.layer.cornerRadius = 0.0;
        [MCImageLoader loadArtworkForTrack:track intoImageView:art];

        UIButton *moreBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        moreBtn.frame = CGRectMake(0, 0, 34, 34);
        [moreBtn setImage:[MCIconRenderer moreIconWithSize:18] forState:UIControlStateNormal];
        moreBtn.tag = indexPath.row;
        [moreBtn addTarget:self action:@selector(moreTapped:) forControlEvents:UIControlEventTouchUpInside];
        cell.accessoryView = moreBtn;
    } else {
        MCBrowseItem *item = self.items[(NSUInteger)indexPath.row];
        cell.textLabel.text = item.title;
        cell.detailTextLabel.text = item.subtitle ?: (item.isArtist ? @"Artist" : @"");
        art.layer.cornerRadius = item.isArtist ? 24.0 : 0.0;
        [MCImageLoader loadImageFromURLString:item.artworkURLString intoImageView:art];

        UIImageView *chev = [[UIImageView alloc] initWithImage:[MCIconRenderer chevronRightIconWithSize:18]];
        cell.accessoryView = chev;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.isTrackMode) {
        [[MCPlayerEngine sharedEngine] playTracks:self.tracks startAtIndex:indexPath.row];
    } else {
        MCBrowseItem *item = self.items[(NSUInteger)indexPath.row];
        if (item.isArtist) {
            MCArtistViewController *vc = [[MCArtistViewController alloc] initWithBrowseItem:item];
            [self presentViewController:vc animated:YES completion:nil];
        } else {
            MCCommunityPlaylistViewController *vc = [[MCCommunityPlaylistViewController alloc] initWithBrowseItem:item];
            [self presentViewController:vc animated:YES completion:nil];
        }
    }
}

- (void)moreTapped:(UIButton *)sender {
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.tracks.count) return;
    MCTrack *track = self.tracks[(NSUInteger)sender.tag];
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
    MCPresentActionSheet(self, track.title, track.artist, sender, opts);
}

@end
