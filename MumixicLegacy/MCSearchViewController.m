#import "MCSearchViewController.h"
#import "MCYouTubeMusicClient.h"
#import "MCPlayerEngine.h"
#import "MCPlaylistManager.h"
#import "MCDownloadManager.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCArtistViewController.h"
#import "MCCommunityPlaylistViewController.h"
#import "MCCompat.h"

@interface MCSearchViewController () <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, strong) UILabel *headerLabel;
@property (nonatomic, strong) UISegmentedControl *filterControl;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<MCTrack *> *songResults;
@property (nonatomic, strong) NSArray<MCBrowseItem *> *browseResults;
@property (nonatomic, assign) NSUInteger searchGeneration;
@end

@implementation MCSearchViewController

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.navigationController.navigationBarHidden = YES;

    self.headerLabel = [[UILabel alloc] init];
    self.headerLabel.backgroundColor = [UIColor clearColor];
    self.headerLabel.text = @"search";
    self.headerLabel.textColor = [UIColor whiteColor];
    self.headerLabel.font = MCFontLight(MCIsIPad() ? 46 : 38);
    [self.view addSubview:self.headerLabel];

    self.filterControl = [[UISegmentedControl alloc] initWithItems:@[@"songs", @"artists", @"playlists"]];
    self.filterControl.selectedSegmentIndex = 0;
    self.filterControl.tintColor = [UIColor whiteColor];
    [self.filterControl addTarget:self action:@selector(filterChanged) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.filterControl];

    self.searchBar = [[UISearchBar alloc] init];
    if ([self.searchBar respondsToSelector:@selector(setSearchBarStyle:)]) {
        self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    }
    self.searchBar.barStyle = UIBarStyleBlack;
    self.searchBar.placeholder = @"Songs, artists, community playlists...";
    self.searchBar.delegate = self;
    [self.view addSubview:self.searchBar];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.backgroundColor = [UIColor blackColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    if ([self.tableView respondsToSelector:@selector(setKeyboardDismissMode:)]) {
        self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    }
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 120, 0);
    [self.view addSubview:self.tableView];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    BOOL isPad = MCIsIPad();
    BOOL isLandscape = (w > h);
    CGFloat pad = isPad ? 32.0 : 16.0;

    if (isLandscape && !isPad) {
        self.headerLabel.frame = CGRectMake(pad, 10, 140, 36);
        self.headerLabel.font = MCFontLight(28);
        self.filterControl.frame = CGRectMake(w - pad - 260, 14, 260, 28);
        self.searchBar.frame = CGRectMake(pad - 6, 48, w - (pad - 6) * 2.0, 42);
        self.tableView.frame = CGRectMake(0, 92, w, MAX(80, h - 92));
    } else {
        self.headerLabel.font = MCFontLight(isPad ? 46 : 38);
        self.headerLabel.frame = CGRectMake(pad + 2, 24, 260, isPad ? 52 : 44);
        self.filterControl.frame = CGRectMake(pad, isPad ? 82 : 72, w - pad * 2.0, 30);
        self.searchBar.frame = CGRectMake(pad - 6, isPad ? 118 : 106, w - (pad - 6) * 2.0, 44);
        CGFloat top = isPad ? 166 : 154;
        self.tableView.frame = CGRectMake(0, top, w, MAX(100, h - top));
    }
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    if (self.searchBar.isFirstResponder) {
        [self.searchBar resignFirstResponder];
    }
}

- (void)filterChanged {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runSearch) object:nil];
    if ((self.searchBar.text ?: @"").length > 0) {
        [self runSearch];
    } else {
        self.songResults = @[];
        self.browseResults = @[];
        [self.tableView reloadData];
    }
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runSearch) object:nil];
    self.searchGeneration += 1;
    NSString *trimmed = [searchText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        self.songResults = @[];
        self.browseResults = @[];
        [self.tableView reloadData];
        return;
    }
    [self performSelector:@selector(runSearch) withObject:nil afterDelay:0.28];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runSearch) object:nil];
    [searchBar resignFirstResponder];
    [self runSearch];
}

- (void)runSearch {
    NSString *query = [self.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (query.length == 0) return;

    self.searchGeneration += 1;
    NSUInteger gen = self.searchGeneration;
    NSInteger mode = self.filterControl.selectedSegmentIndex;
    if (mode == 0) {
        [[MCYouTubeMusicClient sharedClient] searchTracksWithQuery:query completion:^(NSArray<MCTrack *> *tracks, NSError *error) {
            if (gen != self.searchGeneration || self.filterControl.selectedSegmentIndex != 0) return;
            self.songResults = tracks ?: @[];
            self.browseResults = @[];
            [self.tableView reloadData];
        }];
    } else {
        BOOL isArtist = (mode == 1);
        [[MCYouTubeMusicClient sharedClient] searchBrowseItemsWithQuery:query isArtist:isArtist completion:^(NSArray<MCBrowseItem *> *items, NSError *error) {
            if (gen != self.searchGeneration || self.filterControl.selectedSegmentIndex != mode) return;
            self.browseResults = items ?: @[];
            self.songResults = @[];
            [self.tableView reloadData];
        }];
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (self.filterControl.selectedSegmentIndex == 0) ? self.songResults.count : self.browseResults.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 66.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SearchCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"SearchCell"];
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

    if (self.filterControl.selectedSegmentIndex == 0) {
        MCTrack *track = self.songResults[indexPath.row];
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
        MCBrowseItem *item = self.browseResults[indexPath.row];
        cell.textLabel.text = item.title;
        cell.detailTextLabel.text = item.subtitle ?: (item.isArtist ? @"Artist" : @"Community Playlist");
        art.layer.cornerRadius = item.isArtist ? 24.0 : 0.0;
        [MCImageLoader loadImageFromURLString:item.artworkURLString intoImageView:art];

        UIImageView *chev = [[UIImageView alloc] initWithImage:[MCIconRenderer chevronRightIconWithSize:18]];
        cell.accessoryView = chev;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [self.searchBar resignFirstResponder];
    if (self.filterControl.selectedSegmentIndex == 0) {
        MCTrack *track = self.songResults[indexPath.row];
        [[MCPlayerEngine sharedEngine] playTrackAndSeedRadio:track];
    } else {
        MCBrowseItem *item = self.browseResults[indexPath.row];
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
    NSInteger row = sender.tag;
    if (row < 0 || row >= (NSInteger)self.songResults.count) return;
    MCTrack *track = self.songResults[row];
    __weak typeof(self) weakSelf = self;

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
    [opts addObject:[MCActionOption optionWithTitle:@"Add to Playlist" destructive:NO handler:^{
        [weakSelf presentAddToPlaylistForTrack:track sourceView:sender];
    }]];
    MCPresentActionSheet(self, track.title, track.artist, sender, opts);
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
