#import "MCGoogleAuthManager.h"
#import "MCIconRenderer.h"
#import "MCCompat.h"
#import <CommonCrypto/CommonDigest.h>

NSString *const MCGoogleAuthDidChangeNotification = @"MCGoogleAuthDidChangeNotification";

static NSString *const kCookieDefaultsKey = @"mc_google_cookie_v1";
static NSString *const kSapisidDefaultsKey = @"mc_google_sapisid_v1";
static NSString *const kAccountLabelDefaultsKey = @"mc_google_account_v1";
static NSString *const kAccountEmailDefaultsKey = @"mc_google_email_v1";
static NSString *const kAccountAvatarDefaultsKey = @"mc_google_avatar_v1";

@interface MCGoogleLoginWebViewController : UIViewController <UIWebViewDelegate>
@property (nonatomic, strong) UIWebView *webView;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, assign) BOOL didCaptureAuth;
@end

@implementation MCGoogleLoginWebViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];

    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        @"UserAgent": @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    }];

    CGFloat w = self.view.bounds.size.width;
    UIView *topBar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 64)];
    topBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    topBar.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1.0];
    [self.view addSubview:topBar];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    closeBtn.frame = CGRectMake(12, 24, 34, 34);
    [closeBtn setImage:[MCIconRenderer closeIconWithSize:18] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [topBar addSubview:closeBtn];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(54, 24, w - 160, 34)];
    self.statusLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.statusLabel.text = @"sign in to youtube music";
    self.statusLabel.textColor = [UIColor whiteColor];
    self.statusLabel.backgroundColor = [UIColor clearColor];
    self.statusLabel.font = MCFontLight(15);
    [topBar addSubview:self.statusLabel];

    UIButton *pasteBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    pasteBtn.frame = CGRectMake(w - 102, 24, 90, 34);
    pasteBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [pasteBtn setTitle:@"paste cookie" forState:UIControlStateNormal];
    [pasteBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    pasteBtn.titleLabel.font = MCFontRegular(13);
    [pasteBtn addTarget:self action:@selector(pasteCookieTapped) forControlEvents:UIControlEventTouchUpInside];
    [topBar addSubview:pasteBtn];

    self.webView = [[UIWebView alloc] initWithFrame:CGRectMake(0, 64, w, self.view.bounds.size.height - 64)];
    self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.webView.delegate = self;
    self.webView.scalesPageToFit = YES;
    [self.view addSubview:self.webView];

    NSURL *loginURL = [NSURL URLWithString:@"https://accounts.google.com/ServiceLogin?service=youtube&uilel=3&passive=true&continue=https%3A%2F%2Fmusic.youtube.com%2F"];
    [self.webView loadRequest:[NSURLRequest requestWithURL:loginURL]];
}

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)io { return YES; }

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)pasteCookieTapped {
    __weak typeof(self) weakSelf = self;
    MCPresentTextPrompt(self,
                        @"Paste YouTube Music Cookie",
                        @"Copy your music.youtube.com Cookie header (containing SAPISID) and paste it here.",
                        @"SAPISID=...; SID=...;",
                        @"Save",
                        ^(NSString *cookie) {
        [[MCGoogleAuthManager sharedManager] applyCookieString:cookie accountLabel:@"YouTube Music (Cookie)"];
        if ([MCGoogleAuthManager sharedManager].isSignedIn) {
            [weakSelf dismissViewControllerAnimated:YES completion:nil];
        }
    });
}

- (void)webViewDidFinishLoad:(UIWebView *)webView {
    if (self.didCaptureAuth) return;
    NSString *curURL = webView.request.URL.absoluteString ?: @"";
    if ([curURL mc_containsString:@"music.youtube.com"] || [curURL mc_containsString:@"youtube.com"]) {
        [self tryExtractCookies];
    }
}

- (void)tryExtractCookies {
    NSArray<NSHTTPCookie *> *cookies = [NSHTTPCookieStorage sharedHTTPCookieStorage].cookies;
    NSMutableDictionary<NSString *, NSString *> *map = [NSMutableDictionary dictionary];
    for (NSHTTPCookie *c in cookies) {
        if ([c.domain mc_containsString:@"youtube.com"] || [c.domain mc_containsString:@"google.com"]) {
            map[c.name] = c.value;
        }
    }
    NSString *sapisid = map[@"SAPISID"] ?: map[@"__Secure-3PAPISID"] ?: map[@"APISID"];
    if (sapisid.length > 0 && (map[@"SID"] || map[@"__Secure-3PSID"] || map[@"HSID"])) {
        NSMutableArray<NSString *> *pairs = [NSMutableArray array];
        for (NSString *k in map) {
            [pairs addObject:[NSString stringWithFormat:@"%@=%@", k, map[k]]];
        }
        self.didCaptureAuth = YES;
        [[MCGoogleAuthManager sharedManager] applyCookieString:[pairs componentsJoinedByString:@"; "]
                                                  accountLabel:@"Google Account Signed In"];
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

@end

@interface MCGoogleAuthManager ()
@property (nonatomic, copy, nullable) NSString *storedCookie;
@property (nonatomic, copy, nullable) NSString *storedSapisid;
@property (nonatomic, copy, nullable) NSString *storedLabel;
@property (nonatomic, copy, nullable) NSString *storedEmail;
@property (nonatomic, copy, nullable) NSString *storedAvatarURL;
@end

@implementation MCGoogleAuthManager

+ (instancetype)sharedManager {
    static MCGoogleAuthManager *mgr = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        mgr = [[MCGoogleAuthManager alloc] init];
    });
    return mgr;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        _storedCookie = [ud stringForKey:kCookieDefaultsKey];
        _storedSapisid = [ud stringForKey:kSapisidDefaultsKey];
        _storedLabel = [ud stringForKey:kAccountLabelDefaultsKey];
        _storedEmail = [ud stringForKey:kAccountEmailDefaultsKey];
        _storedAvatarURL = [ud stringForKey:kAccountAvatarDefaultsKey];
        if (_storedCookie.length > 0 && _storedSapisid.length > 0 && (_storedEmail.length == 0 || _storedAvatarURL.length == 0)) {
            [self refreshAccountProfile];
        }
    }
    return self;
}

- (BOOL)isSignedIn {
    return self.storedCookie.length > 0 && self.storedSapisid.length > 0;
}

- (nullable NSString *)accountLabel {
    return self.storedLabel;
}

- (nullable NSString *)accountEmail {
    return self.storedEmail;
}

- (nullable NSString *)accountAvatarURLString {
    return self.storedAvatarURL;
}

- (nullable NSString *)cookieHeader {
    return self.storedCookie;
}

- (nullable NSString *)sapisidHashForOrigin:(NSString *)origin {
    if (!self.isSignedIn || origin.length == 0) return nil;
    long long ts = (long long)[[NSDate date] timeIntervalSince1970];
    NSString *raw = [NSString stringWithFormat:@"%lld %@ %@", ts, self.storedSapisid, origin];
    NSData *utf8 = [raw dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(utf8.bytes, (CC_LONG)utf8.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA1_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return [NSString stringWithFormat:@"SAPISIDHASH %lld_%@", ts, hex];
}

- (void)applyCookieString:(NSString *)cookieString accountLabel:(nullable NSString *)label {
    NSString *trimmed = [cookieString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;

    NSString *foundSapisid = nil;
    for (NSString *part in [trimmed componentsSeparatedByString:@";"]) {
        NSString *p = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSRange eq = [p rangeOfString:@"="];
        if (eq.location == NSNotFound) continue;
        NSString *k = [p substringToIndex:eq.location];
        NSString *v = [p substringFromIndex:eq.location + 1];
        if ([k isEqualToString:@"SAPISID"] || [k isEqualToString:@"__Secure-3PAPISID"]) {
            foundSapisid = v;
            break;
        }
    }

    if (foundSapisid.length == 0) return;
    self.storedCookie = trimmed;
    self.storedSapisid = foundSapisid;
    self.storedLabel = label.length > 0 ? label : @"Google Account Signed In";

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:self.storedCookie forKey:kCookieDefaultsKey];
    [ud setObject:self.storedSapisid forKey:kSapisidDefaultsKey];
    [ud setObject:self.storedLabel forKey:kAccountLabelDefaultsKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:MCGoogleAuthDidChangeNotification object:self];
    [self refreshAccountProfile];
}

- (void)refreshAccountProfile {
    if (!self.isSignedIn) return;
    NSURL *url = [NSURL URLWithString:@"https://music.youtube.com/youtubei/v1/account/account_menu?prettyPrint=false"];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 12.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"https://music.youtube.com" forHTTPHeaderField:@"Origin"];
    [req setValue:@"https://music.youtube.com/" forHTTPHeaderField:@"Referer"];
    NSString *hash = [self sapisidHashForOrigin:@"https://music.youtube.com"];
    if (hash.length > 0) [req setValue:hash forHTTPHeaderField:@"Authorization"];
    if (self.storedCookie.length > 0) [req setValue:self.storedCookie forHTTPHeaderField:@"Cookie"];
    [req setValue:@"0" forHTTPHeaderField:@"X-Goog-AuthUser"];
    NSDictionary *body = @{@"context": @{@"client": @{@"clientName": @"WEB_REMIX", @"clientVersion": @"1.20261020.01.00"}}};
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];

    MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *resp, NSError *err) {
        if (!data || err) return;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![obj isKindOfClass:[NSDictionary class]]) return;
        NSDictionary *hdr = [self findActiveAccountHeaderInObject:obj];
        if (!hdr) return;

        NSString *name = [self joinedRunsFromText:hdr[@"accountName"]];
        NSString *email = [self joinedRunsFromText:hdr[@"email"]] ?: [self joinedRunsFromText:hdr[@"channelHandle"]];
        NSArray *thumbs = [hdr[@"accountPhoto"] isKindOfClass:[NSDictionary class]] ? hdr[@"accountPhoto"][@"thumbnails"] : nil;
        NSString *avatar = ([thumbs isKindOfClass:[NSArray class]] && thumbs.count > 0 && [thumbs.lastObject isKindOfClass:[NSDictionary class]])
            ? thumbs.lastObject[@"url"] : nil;

        dispatch_async(dispatch_get_main_queue(), ^{
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            if (name.length > 0) {
                self.storedLabel = name;
                [ud setObject:name forKey:kAccountLabelDefaultsKey];
            }
            if (email.length > 0) {
                self.storedEmail = email;
                [ud setObject:email forKey:kAccountEmailDefaultsKey];
            }
            if ([avatar isKindOfClass:[NSString class]] && avatar.length > 0) {
                self.storedAvatarURL = avatar;
                [ud setObject:avatar forKey:kAccountAvatarDefaultsKey];
            }
            [[NSNotificationCenter defaultCenter] postNotificationName:MCGoogleAuthDidChangeNotification object:self];
        });
    });
}

- (nullable NSDictionary *)findActiveAccountHeaderInObject:(id)obj {
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id it in (NSArray *)obj) {
            NSDictionary *found = [self findActiveAccountHeaderInObject:it];
            if (found) return found;
        }
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *d = (NSDictionary *)obj;
        if ([d[@"activeAccountHeaderRenderer"] isKindOfClass:[NSDictionary class]]) {
            return d[@"activeAccountHeaderRenderer"];
        }
        for (id v in d.allValues) {
            NSDictionary *found = [self findActiveAccountHeaderInObject:v];
            if (found) return found;
        }
    }
    return nil;
}

- (nullable NSString *)joinedRunsFromText:(id)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    NSArray *runs = dict[@"runs"];
    if (![runs isKindOfClass:[NSArray class]]) {
        NSString *s = dict[@"simpleText"];
        return [s isKindOfClass:[NSString class]] ? s : nil;
    }
    NSMutableString *out = [NSMutableString string];
    for (NSDictionary *r in runs) {
        if ([r isKindOfClass:[NSDictionary class]] && [r[@"text"] isKindOfClass:[NSString class]]) {
            [out appendString:r[@"text"]];
        }
    }
    return out.length > 0 ? out : nil;
}

- (void)signOut {
    self.storedCookie = nil;
    self.storedSapisid = nil;
    self.storedLabel = nil;
    self.storedEmail = nil;
    self.storedAvatarURL = nil;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud removeObjectForKey:kCookieDefaultsKey];
    [ud removeObjectForKey:kSapisidDefaultsKey];
    [ud removeObjectForKey:kAccountLabelDefaultsKey];
    [ud removeObjectForKey:kAccountEmailDefaultsKey];
    [ud removeObjectForKey:kAccountAvatarDefaultsKey];

    NSHTTPCookieStorage *storage = [NSHTTPCookieStorage sharedHTTPCookieStorage];
    for (NSHTTPCookie *c in [storage.cookies copy]) {
        if ([c.domain mc_containsString:@"google.com"] || [c.domain mc_containsString:@"youtube.com"]) {
            [storage deleteCookie:c];
        }
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:MCGoogleAuthDidChangeNotification object:self];
}

- (void)presentSignInFromViewController:(UIViewController *)presenting {
    MCGoogleLoginWebViewController *vc = [[MCGoogleLoginWebViewController alloc] init];
    [presenting presentViewController:vc animated:YES completion:nil];
}

@end
