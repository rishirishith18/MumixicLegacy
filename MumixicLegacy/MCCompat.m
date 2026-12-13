#import "MCCompat.h"
#import <objc/runtime.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@implementation NSString (MCCompat)
- (BOOL)mc_containsString:(NSString *)str {
    if (!str || str.length == 0) return NO;
    return [self rangeOfString:str].location != NSNotFound;
}
@end

BOOL MCIsIPad(void) {
    return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad;
}

UIFont *MCFontLight(CGFloat size) {
    if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)]) {
        return [UIFont systemFontOfSize:size weight:0.0]; // Avoid UIFontWeightLight symbol dependency on iOS 5-8.1
    }
    return [UIFont fontWithName:@"HelveticaNeue-Light" size:size] ?: [UIFont systemFontOfSize:size];
}

UIFont *MCFontRegular(CGFloat size) {
    return [UIFont systemFontOfSize:size];
}

UIFont *MCFontMedium(CGFloat size) {
    return [UIFont boldSystemFontOfSize:size];
}

NSString *MCUUIDString(void) {
    CFUUIDRef uuid = CFUUIDCreate(NULL);
    NSString *str = (__bridge_transfer NSString *)CFUUIDCreateString(NULL, uuid);
    if (uuid) CFRelease(uuid);
    return str ?: [NSString stringWithFormat:@"%ld-%u", (long)[[NSDate date] timeIntervalSince1970], arc4random()];
}

NSData * _Nullable MCDecodeBase64(NSString *base64) {
    if (![base64 isKindOfClass:[NSString class]] || base64.length == 0) return nil;
    static const int8_t T[256] = {
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,62,-1,-1,-1,63,
        52,53,54,55,56,57,58,59,60,61,-1,-1,-1,-1,-1,-1,
        -1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9,10,11,12,13,14,
        15,16,17,18,19,20,21,22,23,24,25,-1,-1,-1,-1,-1,
        -1,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,
        41,42,43,44,45,46,47,48,49,50,51,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1
    };
    const char *src = [base64 UTF8String];
    if (!src) return nil;
    NSMutableData *out = [NSMutableData dataWithCapacity:(base64.length * 3) / 4];
    int val = 0, valb = -8;
    for (size_t i = 0; src[i]; i++) {
        uint8_t c = (uint8_t)src[i];
        int8_t d = T[c];
        if (d == -1) continue;
        val = (val << 6) + d;
        valb += 6;
        if (valb >= 0) {
            uint8_t b = (uint8_t)((val >> valb) & 0xFF);
            [out appendBytes:&b length:1];
            valb -= 8;
        }
    }
    return out;
}

NSString *MCURLEncode(NSString *str) {
    if (!str) return @"";
    CFStringRef encoded = CFURLCreateStringByAddingPercentEscapes(NULL,
                                                                  (__bridge CFStringRef)str,
                                                                  NULL,
                                                                  CFSTR("!*'();:@&=+$,/?%#[]"),
                                                                  kCFStringEncodingUTF8);
    return (__bridge_transfer NSString *)encoded ?: @"";
}

NSURL * _Nullable MCBuildURLWithQuery(NSString *baseURL, NSDictionary<NSString *, NSString *> *params) {
    if (baseURL.length == 0) return nil;
    NSMutableArray<NSString *> *pairs = [NSMutableArray array];
    for (NSString *k in params) {
        [pairs addObject:[NSString stringWithFormat:@"%@=%@", MCURLEncode(k), MCURLEncode(params[k])]];
    }
    NSString *sep = [baseURL mc_containsString:@"?"] ? @"&" : @"?";
    NSString *full = pairs.count > 0 ? [NSString stringWithFormat:@"%@%@%@", baseURL, sep, [pairs componentsJoinedByString:@"&"]] : baseURL;
    return [NSURL URLWithString:full];
}

#pragma mark - HTTP Client (iOS 5+ NSURLConnection & iOS 7+ NSURLSession)

static NSOperationQueue *mc_httpQueue(void) {
    static NSOperationQueue *q = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        q = [[NSOperationQueue alloc] init];
        q.maxConcurrentOperationCount = 8;
    });
    return q;
}

void MCHTTPAsyncRequest(NSURLRequest *request,
                        void (^completion)(NSData * _Nullable data, NSHTTPURLResponse * _Nullable response, NSError * _Nullable error)) {
    if (!request) {
        if (completion) completion(nil, nil, nil);
        return;
    }
    Class sessionCls = NSClassFromString(@"NSURLSession");
    if (sessionCls) {
        NSURLSession *s = [sessionCls sharedSession];
        NSURLSessionDataTask *t = [s dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            NSHTTPURLResponse *http = [resp isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)resp : nil;
            if (completion) completion(data, http, err);
        }];
        [t resume];
        return;
    }
    [NSURLConnection sendAsynchronousRequest:request queue:mc_httpQueue() completionHandler:^(NSURLResponse *resp, NSData *data, NSError *err) {
        NSHTTPURLResponse *http = [resp isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)resp : nil;
        if (completion) completion(data, http, err);
    }];
}

NSData * _Nullable MCHTTPSyncRequest(NSURLRequest *request,
                                     NSHTTPURLResponse * _Nullable * _Nullable outResponse,
                                     NSError * _Nullable * _Nullable outError) {
    if (!request) return nil;
    __block NSData *outData = nil;
    __block NSHTTPURLResponse *outResp = nil;
    __block NSError *outErr = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
#if !OS_OBJECT_USE_OBJC
    dispatch_retain(sem);
#endif
    MCHTTPAsyncRequest(request, ^(NSData *data, NSHTTPURLResponse *resp, NSError *err) {
        outData = data;
        outResp = resp;
        outErr = err;
        dispatch_semaphore_signal(sem);
#if !OS_OBJECT_USE_OBJC
        dispatch_release(sem);
#endif
    });
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30 * NSEC_PER_SEC)));
#if !OS_OBJECT_USE_OBJC
    dispatch_release(sem);
#endif
    if (outResponse) *outResponse = outResp;
    if (outError) *outError = outErr;
    return outData;
}

@interface MCConnectionStreamDriver : NSObject <NSURLConnectionDataDelegate, NSURLConnectionDelegate>
@property (nonatomic, copy) BOOL (^onHeaders)(NSHTTPURLResponse * _Nullable);
@property (nonatomic, copy) BOOL (^onChunk)(NSData *);
@property (nonatomic, copy) void (^onComplete)(NSError * _Nullable);
@property (nonatomic, strong) NSURLConnection *conn;
@property (nonatomic, assign) BOOL finished;
@end

@implementation MCConnectionStreamDriver
- (void)connection:(NSURLConnection *)connection didReceiveResponse:(NSURLResponse *)response {
    NSHTTPURLResponse *http = [response isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)response : nil;
    BOOL keepGoing = self.onHeaders ? self.onHeaders(http) : YES;
    if (!keepGoing) {
        [connection cancel];
        self.finished = YES;
        if (self.onComplete) self.onComplete(nil);
    }
}
- (void)connection:(NSURLConnection *)connection didReceiveData:(NSData *)data {
    if (self.finished) return;
    BOOL keepGoing = self.onChunk ? self.onChunk(data) : YES;
    if (!keepGoing) {
        [connection cancel];
        self.finished = YES;
        if (self.onComplete) self.onComplete(nil);
    }
}
- (void)connectionDidFinishLoading:(NSURLConnection *)connection {
    if (self.finished) return;
    self.finished = YES;
    if (self.onComplete) self.onComplete(nil);
}
- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)error {
    if (self.finished) return;
    self.finished = YES;
    if (self.onComplete) self.onComplete(error);
}
@end

void MCHTTPStreamSync(NSURLRequest *request,
                      BOOL (^onHeaders)(NSHTTPURLResponse * _Nullable response),
                      BOOL (^onChunk)(NSData *data),
                      void (^onComplete)(NSError * _Nullable error)) {
    MCConnectionStreamDriver *driver = [[MCConnectionStreamDriver alloc] init];
    driver.onHeaders = onHeaders;
    driver.onChunk = onChunk;
    driver.onComplete = onComplete;

    NSRunLoop *rl = [NSRunLoop currentRunLoop];
    NSURLConnection *conn = [[NSURLConnection alloc] initWithRequest:request delegate:driver startImmediately:NO];
    driver.conn = conn;
    [conn scheduleInRunLoop:rl forMode:NSDefaultRunLoopMode];
    [conn start];

    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:120.0];
    while (!driver.finished && [limit timeIntervalSinceNow] > 0) {
        [rl runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    }
    if (!driver.finished) {
        [conn cancel];
        driver.finished = YES;
        if (onComplete) onComplete(nil);
    }
}

#pragma mark - Cross-iOS Alerts & ActionSheets (iOS 5+)

@implementation MCActionOption
+ (instancetype)optionWithTitle:(NSString *)title destructive:(BOOL)destructive handler:(nullable void (^)(void))handler {
    MCActionOption *opt = [[MCActionOption alloc] init];
    opt.title = title;
    opt.destructive = destructive;
    opt.handler = handler;
    return opt;
}
@end

static const void *kMCAlertDelegateAssocKey = &kMCAlertDelegateAssocKey;

@interface MCLegacyAlertDelegate : NSObject <UIActionSheetDelegate, UIAlertViewDelegate>
@property (nonatomic, strong) NSArray<MCActionOption *> *options;
@property (nonatomic, copy) void (^textConfirm)(NSString *text);
@property (nonatomic, copy) void (^simpleConfirm)(void);
@property (nonatomic, assign) NSInteger confirmIdx;
@end

@implementation MCLegacyAlertDelegate
- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex >= 0 && buttonIndex < (NSInteger)self.options.count) {
        MCActionOption *opt = self.options[(NSUInteger)buttonIndex];
        if (opt.handler) opt.handler();
    }
    objc_setAssociatedObject(actionSheet, kMCAlertDelegateAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == self.confirmIdx) {
        if (self.textConfirm) {
            NSString *txt = [alertView textFieldAtIndex:0].text ?: @"";
            self.textConfirm(txt);
        } else if (self.simpleConfirm) {
            self.simpleConfirm();
        }
    }
    objc_setAssociatedObject(alertView, kMCAlertDelegateAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

void MCPresentActionSheet(UIViewController *vc,
                          NSString * _Nullable title,
                          NSString * _Nullable message,
                          UIView * _Nullable sourceView,
                          NSArray<MCActionOption *> *options) {
    Class alertCls = NSClassFromString(@"UIAlertController");
    Class actionCls = NSClassFromString(@"UIAlertAction");
    if (alertCls && actionCls) {
        UIAlertController *sheet = [(id)alertCls alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleActionSheet];
        for (MCActionOption *opt in options) {
            UIAlertActionStyle style = opt.destructive ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault;
            UIAlertAction *action = [(id)actionCls actionWithTitle:opt.title style:style handler:^(UIAlertAction *a) {
                if (opt.handler) opt.handler();
            }];
            [sheet addAction:action];
        }
        UIAlertAction *cancelAct = [(id)actionCls actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {}];
        [sheet addAction:cancelAct];
        if ([sheet respondsToSelector:@selector(popoverPresentationController)] && sheet.popoverPresentationController) {
            UIView *anchor = sourceView ?: vc.view;
            sheet.popoverPresentationController.sourceView = anchor;
            sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(anchor.bounds), CGRectGetMidY(anchor.bounds), 1, 1);
        }
        [vc presentViewController:sheet animated:YES completion:nil];
        return;
    }

    UIActionSheet *legacy = [[UIActionSheet alloc] init];
    legacy.title = title ?: @"";
    MCLegacyAlertDelegate *del = [[MCLegacyAlertDelegate alloc] init];
    NSMutableArray<MCActionOption *> *ordered = [NSMutableArray array];
    NSInteger destructiveIndex = -1;
    for (MCActionOption *opt in options) {
        if (opt.destructive && destructiveIndex < 0) {
            destructiveIndex = [legacy addButtonWithTitle:opt.title];
        } else {
            [legacy addButtonWithTitle:opt.title];
        }
        [ordered addObject:opt];
    }
    if (destructiveIndex >= 0) legacy.destructiveButtonIndex = destructiveIndex;
    legacy.cancelButtonIndex = [legacy addButtonWithTitle:@"Cancel"];
    del.options = ordered;
    legacy.delegate = del;
    objc_setAssociatedObject(legacy, kMCAlertDelegateAssocKey, del, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (MCIsIPad() && sourceView && sourceView.window) {
        [legacy showFromRect:sourceView.bounds inView:sourceView animated:YES];
    } else {
        [legacy showInView:vc.view];
    }
}

void MCPresentAlertMessage(UIViewController *vc, NSString *title, NSString * _Nullable message) {
    Class alertCls = NSClassFromString(@"UIAlertController");
    Class actionCls = NSClassFromString(@"UIAlertAction");
    if (alertCls && actionCls) {
        UIAlertController *ok = [(id)alertCls alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
        [ok addAction:[(id)actionCls actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {}]];
        [vc presentViewController:ok animated:YES completion:nil];
        return;
    }
    UIAlertView *legacy = [[UIAlertView alloc] initWithTitle:title message:message delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil];
    [legacy show];
}

void MCPresentTextPrompt(UIViewController *vc,
                         NSString *title,
                         NSString * _Nullable message,
                         NSString * _Nullable placeholder,
                         NSString *confirmTitle,
                         void (^onConfirm)(NSString *text)) {
    Class alertCls = NSClassFromString(@"UIAlertController");
    Class actionCls = NSClassFromString(@"UIAlertAction");
    if (alertCls && actionCls) {
        UIAlertController *prompt = [(id)alertCls alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
        [prompt addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = placeholder; }];
        [prompt addAction:[(id)actionCls actionWithTitle:confirmTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            if (onConfirm) onConfirm(prompt.textFields.firstObject.text ?: @"");
        }]];
        [prompt addAction:[(id)actionCls actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {}]];
        [vc presentViewController:prompt animated:YES completion:nil];
        return;
    }
    MCLegacyAlertDelegate *del = [[MCLegacyAlertDelegate alloc] init];
    del.textConfirm = onConfirm;
    del.confirmIdx = 1;
    UIAlertView *legacy = [[UIAlertView alloc] initWithTitle:title message:message delegate:del cancelButtonTitle:@"Cancel" otherButtonTitles:confirmTitle, nil];
    legacy.alertViewStyle = UIAlertViewStylePlainTextInput;
    [legacy textFieldAtIndex:0].placeholder = placeholder;
    objc_setAssociatedObject(legacy, kMCAlertDelegateAssocKey, del, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [legacy show];
}

void MCPresentConfirmAlert(UIViewController *vc,
                           NSString *title,
                           NSString * _Nullable message,
                           NSString *confirmTitle,
                           BOOL destructive,
                           void (^onConfirm)(void)) {
    Class alertCls = NSClassFromString(@"UIAlertController");
    Class actionCls = NSClassFromString(@"UIAlertAction");
    if (alertCls && actionCls) {
        UIAlertController *alert = [(id)alertCls alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[(id)actionCls actionWithTitle:confirmTitle
                                                   style:(destructive ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault)
                                                 handler:^(UIAlertAction *a) {
            if (onConfirm) onConfirm();
        }]];
        [alert addAction:[(id)actionCls actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {}]];
        [vc presentViewController:alert animated:YES completion:nil];
        return;
    }
    MCLegacyAlertDelegate *del = [[MCLegacyAlertDelegate alloc] init];
    del.simpleConfirm = onConfirm;
    del.confirmIdx = 1;
    UIAlertView *legacy = [[UIAlertView alloc] initWithTitle:title message:message delegate:del cancelButtonTitle:@"Cancel" otherButtonTitles:confirmTitle, nil];
    objc_setAssociatedObject(legacy, kMCAlertDelegateAssocKey, del, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [legacy show];
}

#pragma clang diagnostic pop
