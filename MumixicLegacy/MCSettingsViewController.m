#import "MCSettingsViewController.h"
#import "MCYouTubeMusicClient.h"
#import "MCGoogleAuthManager.h"
#import "MCDownloadManager.h"
#import "MCPlayerEngine.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCCompat.h"

NSString *const MCPlaybackStatsSettingDidChangeNotification = @"MCPlaybackStatsSettingDidChangeNotification";
static NSString *const kShowPlaybackStatsKey = @"mc_show_playback_stats";

@interface MCSettingsViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UILabel *brandLabel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation MCSettingsViewController

+ (BOOL)showsPlaybackStats {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:kShowPlaybackStatsKey] == nil) return YES;
    return [ud boolForKey:kShowPlaybackStatsKey];
}

+ (void)setShowsPlaybackStats:(BOOL)show {
    [[NSUserDefaults standardUserDefaults] setBool:show forKey:kShowPlaybackStatsKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:MCPlaybackStatsSettingDidChangeNotification object:nil];
}

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.navigationController.navigationBarHidden = YES;

    [self setupUI];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData) name:MCGoogleAuthDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadData) name:MCDownloadsDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupUI {
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    self.headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 108)];
    self.headerView.backgroundColor = [UIColor blackColor];

    self.brandLabel = [[UILabel alloc] init];
    self.brandLabel.backgroundColor = [UIColor clearColor];
    self.brandLabel.text = @"mumixic";
    self.brandLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1.0];
    self.brandLabel.font = MCFontLight(17);
    [self.headerView addSubview:self.brandLabel];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.backgroundColor = [UIColor clearColor];
    self.titleLabel.text = @"settings";
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = MCFontLight(42);
    [self.headerView addSubview:self.titleLabel];

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.backgroundView = nil;
    self.tableView.backgroundColor = [UIColor blackColor];
    self.tableView.separatorColor = [UIColor colorWithWhite:0.15 alpha:1.0];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 120, 0);
    [self.view addSubview:self.tableView];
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
    CGFloat topPad = (isLandscape && !isPad) ? 12.0 : 26.0;
    self.brandLabel.frame = CGRectMake(pad, topPad, 200, 22);
    self.brandLabel.font = MCFontLight(isPad ? 19 : 17);
    self.titleLabel.frame = CGRectMake(pad, topPad + 20.0, 260, isPad ? 54 : 48);
    self.titleLabel.font = MCFontLight(isPad ? 48 : 42);
    self.headerView.frame = CGRectMake(0, 0, w, topPad + (isPad ? 82 : 76));
    self.tableView.tableHeaderView = self.headerView;
}

- (void)reloadData {
    [self.tableView reloadData];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 5;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"ACCOUNT & RECOMMENDATIONS";
        case 1: return @"STREAM SOURCE";
        case 2: return @"AUDIO QUALITY";
        case 3: return @"NOW PLAYING";
        case 4: return @"STORAGE";
        default: return nil;
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 32.0;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    NSString *txt = [self tableView:tableView titleForHeaderInSection:section];
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, 32)];
    container.backgroundColor = [UIColor blackColor];
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(MCIsIPad() ? 32 : 18, 8, tableView.bounds.size.width - 36, 20)];
    lbl.backgroundColor = [UIColor clearColor];
    lbl.text = txt;
    lbl.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
    lbl.font = MCFontRegular(12);
    [container addSubview:lbl];
    return container;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 1;
        case 1: return 4;
        case 2: return 3;
        case 3: return 1;
        case 4: return 2;
        default: return 0;
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 && [MCGoogleAuthManager sharedManager].isSignedIn) {
        return 68.0;
    }
    return 52.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *accCell = [tableView dequeueReusableCellWithIdentifier:@"AccountCell"];
        if (!accCell) {
            accCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"AccountCell"];
            accCell.backgroundColor = [UIColor colorWithWhite:0.07 alpha:1.0];
            accCell.selectionStyle = UITableViewCellSelectionStyleNone;
            accCell.textLabel.backgroundColor = [UIColor clearColor];
            accCell.textLabel.textColor = [UIColor whiteColor];
            accCell.textLabel.font = MCFontRegular(15);
            accCell.detailTextLabel.backgroundColor = [UIColor clearColor];
            accCell.detailTextLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1.0];
            accCell.detailTextLabel.font = MCFontLight(12);

            UIImageView *avatar = [[UIImageView alloc] initWithFrame:CGRectMake(16, 12, 44, 44)];
            avatar.tag = 901;
            avatar.backgroundColor = [UIColor colorWithWhite:0.18 alpha:1.0];
            avatar.contentMode = UIViewContentModeScaleAspectFill;
            avatar.layer.cornerRadius = 22.0;
            avatar.clipsToBounds = YES;
            [accCell.contentView addSubview:avatar];
        }
        MCGoogleAuthManager *auth = [MCGoogleAuthManager sharedManager];
        UIImageView *avatar = (UIImageView *)[accCell.contentView viewWithTag:901];
        if (auth.isSignedIn) {
            avatar.hidden = NO;
            avatar.frame = CGRectMake(16, 12, 44, 44);
            accCell.indentationLevel = 1;
            accCell.indentationWidth = 54.0;
            accCell.textLabel.text = auth.accountLabel ?: @"YouTube Music Account";
            accCell.detailTextLabel.text = auth.accountEmail.length > 0 ? auth.accountEmail : @"Connected";
            if (auth.accountAvatarURLString.length > 0) {
                [MCImageLoader loadImageFromURLString:auth.accountAvatarURLString intoImageView:avatar];
            } else {
                avatar.image = nil;
            }
        } else {
            avatar.hidden = YES;
            accCell.indentationLevel = 0;
            accCell.textLabel.text = @"Sign in with Google";
            accCell.detailTextLabel.text = @"Connect YouTube Music for better recs";
        }
        accCell.accessoryView = [[UIImageView alloc] initWithImage:[MCIconRenderer chevronRightIconWithSize:16]];
        return accCell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SettingsCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"SettingsCell"];
        cell.backgroundColor = [UIColor colorWithWhite:0.07 alpha:1.0];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.textLabel.textColor = [UIColor whiteColor];
        cell.textLabel.font = MCFontLight(15);
        cell.detailTextLabel.backgroundColor = [UIColor clearColor];
        cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1.0];
        cell.detailTextLabel.font = MCFontLight(13);
    }

    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    cell.detailTextLabel.text = nil;

    if (indexPath.section == 1) {
        NSArray<NSString *> *titles = @[
            @"Both (YouTube + JioSaavn)",
            @"YouTube Music Only",
            @"JioSaavn Only (YT Recs)",
            @"JioSaavn First (+ YT Fallback)"
        ];
        NSArray<NSNumber *> *modes = @[
            @(MCStreamSourceAutoYTThenSaavn),
            @(MCStreamSourceYouTubeOnly),
            @(MCStreamSourceJioSaavnOnly),
            @(MCStreamSourceSaavnPreferred)
        ];
        cell.textLabel.text = titles[(NSUInteger)indexPath.row];
        MCStreamSourceMode cur = [MCYouTubeMusicClient sharedClient].streamSourceMode;
        if (cur == modes[(NSUInteger)indexPath.row].integerValue) {
            UIImageView *chk = [[UIImageView alloc] initWithImage:[MCIconRenderer checkmarkIconWithSize:18 color:[UIColor whiteColor]]];
            cell.accessoryView = chk;
        }
    } else if (indexPath.section == 2) {
        NSArray<NSString *> *titles = @[
            @"High AAC (Up to 320 kbps)",
            @"Lossless / Best Available",
            @"Data Saver (Low Bitrate)"
        ];
        NSArray<NSNumber *> *tiers = @[
            @(MCAudioQualityHighAAC),
            @(MCAudioQualityLosslessFLAC),
            @(MCAudioQualityDataSaver)
        ];
        cell.textLabel.text = titles[(NSUInteger)indexPath.row];
        MCAudioQualityTier cur = [MCYouTubeMusicClient sharedClient].preferredAudioQuality;
        if (cur == tiers[(NSUInteger)indexPath.row].integerValue) {
            UIImageView *chk = [[UIImageView alloc] initWithImage:[MCIconRenderer checkmarkIconWithSize:18 color:[UIColor whiteColor]]];
            cell.accessoryView = chk;
        }
    } else if (indexPath.section == 3) {
        cell.textLabel.text = @"Playback Stats";
        BOOL on = [MCSettingsViewController showsPlaybackStats];
        cell.detailTextLabel.text = on ? @"On" : @"Off";
    } else if (indexPath.section == 4) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Offline Downloads";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu songs", (unsigned long)[MCDownloadManager sharedManager].downloadedTracks.count];
        } else {
            cell.textLabel.text = @"Clear Image Cache";
            cell.detailTextLabel.text = @"Free memory";
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        if ([MCGoogleAuthManager sharedManager].isSignedIn) {
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
            __weak typeof(self) weakSelf = self;
            MCPresentActionSheet(self,
                                 @"Google Account",
                                 @"Signed in for YouTube Music personalized recommendations.",
                                 cell ?: self.view,
                                 @[
                [MCActionOption optionWithTitle:@"Sign Out" destructive:YES handler:^{
                    [[MCGoogleAuthManager sharedManager] signOut];
                }],
                [MCActionOption optionWithTitle:@"Re-authenticate" destructive:NO handler:^{
                    [[MCGoogleAuthManager sharedManager] presentSignInFromViewController:weakSelf];
                }]
            ]);
        } else {
            [[MCGoogleAuthManager sharedManager] presentSignInFromViewController:self];
        }
    } else if (indexPath.section == 1) {
        NSArray<NSNumber *> *modes = @[
            @(MCStreamSourceAutoYTThenSaavn),
            @(MCStreamSourceYouTubeOnly),
            @(MCStreamSourceJioSaavnOnly),
            @(MCStreamSourceSaavnPreferred)
        ];
        [MCYouTubeMusicClient sharedClient].streamSourceMode = (MCStreamSourceMode)modes[(NSUInteger)indexPath.row].integerValue;
        [self.tableView reloadData];
    } else if (indexPath.section == 2) {
        NSArray<NSNumber *> *tiers = @[
            @(MCAudioQualityHighAAC),
            @(MCAudioQualityLosslessFLAC),
            @(MCAudioQualityDataSaver)
        ];
        [MCYouTubeMusicClient sharedClient].preferredAudioQuality = (MCAudioQualityTier)tiers[(NSUInteger)indexPath.row].integerValue;
        [self.tableView reloadData];
    } else if (indexPath.section == 3) {
        BOOL next = ![MCSettingsViewController showsPlaybackStats];
        [MCSettingsViewController setShowsPlaybackStats:next];
        [self.tableView reloadData];
    } else if (indexPath.section == 4 && indexPath.row == 1) {
        [[NSURLCache sharedURLCache] removeAllCachedResponses];
        MCPresentAlertMessage(self, @"Cache Cleared", @"Temporary image and URL cache cleared.");
    }
}

@end
