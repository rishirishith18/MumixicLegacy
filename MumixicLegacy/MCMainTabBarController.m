#import "MCMainTabBarController.h"
#import "MCHomeViewController.h"
#import "MCSearchViewController.h"
#import "MCPlaylistsViewController.h"
#import "MCSettingsViewController.h"
#import "MCNowPlayingViewController.h"
#import "MCPlayerEngine.h"
#import "MCPlaylistManager.h"
#import "MCImageLoader.h"
#import "MCIconRenderer.h"
#import "MCCompat.h"

@interface MCMainTabBarController ()
@property (nonatomic, strong) UIView *miniPlayerContainer;
@property (nonatomic, strong) UIView *stackBackCard1;
@property (nonatomic, strong) UIView *stackBackCard2;
@property (nonatomic, strong) UIView *topGrabIndicator;
@property (nonatomic, strong) UIImageView *miniArtView;
@property (nonatomic, strong) UILabel *miniTitleLabel;
@property (nonatomic, strong) UILabel *miniArtistLabel;
@property (nonatomic, strong) UIButton *miniPlayButton;
@property (nonatomic, strong) UIButton *miniNextButton;
@property (nonatomic, assign) BOOL isDraggingMini;
@end

@implementation MCMainTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];

    MCHomeViewController *home = [[MCHomeViewController alloc] init];
    home.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"home" image:[MCIconRenderer homeIcon] tag:0];

    MCPlaylistsViewController *playlists = [[MCPlaylistsViewController alloc] init];
    playlists.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"playlists" image:[MCIconRenderer playlistsIcon] tag:1];

    MCSearchViewController *search = [[MCSearchViewController alloc] init];
    search.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"search" image:[MCIconRenderer searchIcon] tag:2];

    MCSettingsViewController *settings = [[MCSettingsViewController alloc] init];
    settings.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"settings" image:[MCIconRenderer settingsIconWithSize:22] tag:3];

    self.viewControllers = @[home, playlists, search, settings];
    self.tabBar.barStyle = UIBarStyleBlack;
    self.tabBar.tintColor = [UIColor whiteColor];
    if ([self.tabBar respondsToSelector:@selector(setTranslucent:)]) {
        self.tabBar.translucent = YES;
    }

    [self setupStackedMiniPlayer];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateMiniPlayer) name:MCPlayerEngineStateDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateMiniPlayer) name:MCCustomCoversDidChangeNotification object:nil];
    [self updateMiniPlayer];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [[UIApplication sharedApplication] beginReceivingRemoteControlEvents];
    [self becomeFirstResponder];
}

- (BOOL)canBecomeFirstResponder { return YES; }

- (void)remoteControlReceivedWithEvent:(UIEvent *)event {
    [[MCPlayerEngine sharedEngine] handleRemoteControlEvent:event];
}

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (void)setupStackedMiniPlayer {
    self.stackBackCard2 = [[UIView alloc] init];
    self.stackBackCard2.backgroundColor = [UIColor colorWithWhite:0.16 alpha:0.45];
    self.stackBackCard2.layer.cornerRadius = 8.0;
    self.stackBackCard2.hidden = YES;
    [self.view addSubview:self.stackBackCard2];

    self.stackBackCard1 = [[UIView alloc] init];
    self.stackBackCard1.backgroundColor = [UIColor colorWithWhite:0.14 alpha:0.75];
    self.stackBackCard1.layer.cornerRadius = 10.0;
    self.stackBackCard1.hidden = YES;
    [self.view addSubview:self.stackBackCard1];

    self.miniPlayerContainer = [[UIView alloc] init];
    self.miniPlayerContainer.backgroundColor = [UIColor colorWithRed:0.10 green:0.10 blue:0.12 alpha:0.96];
    self.miniPlayerContainer.layer.cornerRadius = 10.0;
    self.miniPlayerContainer.layer.borderWidth = 0.75;
    self.miniPlayerContainer.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
    self.miniPlayerContainer.hidden = YES;

    self.topGrabIndicator = [[UIView alloc] init];
    self.topGrabIndicator.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.35];
    self.topGrabIndicator.layer.cornerRadius = 1.75;
    [self.miniPlayerContainer addSubview:self.topGrabIndicator];

    self.miniArtView = [[UIImageView alloc] init];
    self.miniArtView.backgroundColor = [UIColor colorWithWhite:0.2 alpha:1.0];
    self.miniArtView.contentMode = UIViewContentModeScaleAspectFill;
    self.miniArtView.clipsToBounds = YES;
    self.miniArtView.layer.cornerRadius = 2.0;
    [self.miniPlayerContainer addSubview:self.miniArtView];

    self.miniTitleLabel = [[UILabel alloc] init];
    self.miniTitleLabel.backgroundColor = [UIColor clearColor];
    self.miniTitleLabel.textColor = [UIColor whiteColor];
    self.miniTitleLabel.font = MCFontRegular(14);
    [self.miniPlayerContainer addSubview:self.miniTitleLabel];

    self.miniArtistLabel = [[UILabel alloc] init];
    self.miniArtistLabel.backgroundColor = [UIColor clearColor];
    self.miniArtistLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    self.miniArtistLabel.font = MCFontLight(12);
    [self.miniPlayerContainer addSubview:self.miniArtistLabel];

    self.miniPlayButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.miniPlayButton.layer.cornerRadius = 17.0;
    self.miniPlayButton.layer.borderWidth = 1.2;
    self.miniPlayButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    [self.miniPlayButton addTarget:self action:@selector(miniPlayTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.miniPlayerContainer addSubview:self.miniPlayButton];

    self.miniNextButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.miniNextButton.layer.cornerRadius = 15.0;
    self.miniNextButton.layer.borderWidth = 1.2;
    self.miniNextButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    [self.miniNextButton setImage:[MCIconRenderer nextIconWithSize:15] forState:UIControlStateNormal];
    [self.miniNextButton addTarget:self action:@selector(miniNextTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.miniPlayerContainer addSubview:self.miniNextButton];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(expandNowPlaying)];
    [self.miniPlayerContainer addGestureRecognizer:tap];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(miniPlayerPanned:)];
    [self.miniPlayerContainer addGestureRecognizer:pan];
    [self.view addSubview:self.miniPlayerContainer];
}

- (void)miniPlayerPanned:(UIPanGestureRecognizer *)pan {
    CGPoint tr = [pan translationInView:self.view];
    CGPoint vel = [pan velocityInView:self.view];
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.isDraggingMini = YES;
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat dy = MIN(0.0, tr.y) * 0.45;
        CGAffineTransform xf = CGAffineTransformMakeTranslation(0, dy);
        self.miniPlayerContainer.transform = xf;
        self.stackBackCard1.transform = xf;
        self.stackBackCard2.transform = xf;
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        self.isDraggingMini = NO;
        BOOL shouldOpen = (tr.y < -36.0 || vel.y < -300.0);
        [UIView animateWithDuration:0.22 animations:^{
            self.miniPlayerContainer.transform = CGAffineTransformIdentity;
            self.stackBackCard1.transform = CGAffineTransformIdentity;
            self.stackBackCard2.transform = CGAffineTransformIdentity;
        }];
        if (shouldOpen) {
            [self expandNowPlaying];
        }
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat tabH = self.tabBar.bounds.size.height > 0 ? self.tabBar.bounds.size.height : 49.0;

    CGFloat barW = MCIsIPad() ? MIN(w - 40.0, 560.0) : (w - 20.0);
    CGFloat barX = (w - barW) / 2.0;
    CGFloat barH = 66.0;
    CGFloat barY = h - tabH - barH - 6.0;

    self.miniPlayerContainer.frame = CGRectMake(barX, barY, barW, barH);
    self.stackBackCard1.frame = CGRectMake(barX + 10.0, barY - 4.0, barW - 20.0, 14.0);
    self.stackBackCard2.frame = CGRectMake(barX + 20.0, barY - 7.0, barW - 40.0, 14.0);

    self.topGrabIndicator.frame = CGRectMake((barW - 32.0) / 2.0, 5.0, 32.0, 3.5);
    self.miniArtView.frame = CGRectMake(10.0, 14.0, 42.0, 42.0);
    self.miniTitleLabel.frame = CGRectMake(62.0, 14.0, barW - 154.0, 21.0);
    self.miniArtistLabel.frame = CGRectMake(62.0, 36.0, barW - 154.0, 18.0);
    self.miniPlayButton.frame = CGRectMake(barW - 82.0, 17.0, 34.0, 34.0);
    self.miniNextButton.frame = CGRectMake(barW - 40.0, 19.0, 30.0, 30.0);
}

- (void)miniPlayTapped { [[MCPlayerEngine sharedEngine] togglePlayPause]; }
- (void)miniNextTapped { [[MCPlayerEngine sharedEngine] nextTrack]; }

- (void)expandNowPlaying {
    MCNowPlayingViewController *np = [[MCNowPlayingViewController alloc] init];
    [self presentViewController:np animated:YES completion:nil];
}

- (void)updateMiniPlayer {
    MCPlayerEngine *engine = [MCPlayerEngine sharedEngine];
    MCTrack *track = engine.currentTrack;
    BOOL hasTrack = (track != nil);
    self.miniPlayerContainer.hidden = !hasTrack;
    self.stackBackCard1.hidden = !hasTrack;
    self.stackBackCard2.hidden = !hasTrack;
    if (!hasTrack) return;

    self.miniTitleLabel.text = track.title;
    self.miniArtistLabel.text = track.artist;
    UIImage *playImg = engine.isPlaying ? [MCIconRenderer pauseIconWithSize:18] : [MCIconRenderer playIconWithSize:18];
    [self.miniPlayButton setImage:playImg forState:UIControlStateNormal];
    [MCImageLoader loadArtworkForTrack:track intoImageView:self.miniArtView];
}

@end
