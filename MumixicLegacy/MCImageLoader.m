#import "MCImageLoader.h"
#import "MCPlaylistManager.h"
#import "MCCompat.h"
#import <objc/runtime.h>

static const void *kMCImageURLAssocKey = &kMCImageURLAssocKey;

@implementation MCImageLoader

+ (NSCache<NSString *, UIImage *> *)cache {
    static NSCache *c = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        c = [[NSCache alloc] init];
        c.countLimit = 80;
        c.totalCostLimit = 8 * 1024 * 1024;
        [NSURLCache setSharedURLCache:[[NSURLCache alloc] initWithMemoryCapacity:4 * 1024 * 1024
                                                                    diskCapacity:32 * 1024 * 1024
                                                                        diskPath:@"mc_img_cache"]];
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidReceiveMemoryWarningNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *note) {
            [c removeAllObjects];
        }];
    });
    return c;
}

+ (void)loadArtworkForTrack:(nullable MCTrack *)track intoImageView:(UIImageView *)imageView {
    if (!track) {
        objc_setAssociatedObject(imageView, kMCImageURLAssocKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        imageView.image = nil;
        return;
    }
    UIImage *custom = [[MCPlaylistManager sharedManager] customCoverImageForKey:track.videoId];
    if (custom) {
        objc_setAssociatedObject(imageView, kMCImageURLAssocKey, track.videoId, OBJC_ASSOCIATION_COPY_NONATOMIC);
        imageView.image = custom;
        return;
    }
    [self loadImageFromURLString:track.artworkURLString intoImageView:imageView];
}

+ (void)loadImageFromURLString:(nullable NSString *)urlString intoImageView:(UIImageView *)imageView {
    if (urlString.length == 0) {
        objc_setAssociatedObject(imageView, kMCImageURLAssocKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        imageView.image = nil;
        return;
    }

    NSString *normURL = urlString;
    if ([normURL hasPrefix:@"http://"]) {
        normURL = [@"https://" stringByAppendingString:[normURL substringFromIndex:7]];
    }
    objc_setAssociatedObject(imageView, kMCImageURLAssocKey, normURL, OBJC_ASSOCIATION_COPY_NONATOMIC);

    UIImage *cached = [[self cache] objectForKey:normURL];
    if (cached) {
        imageView.image = cached;
        return;
    }

    imageView.image = nil;
    [self fetchURLString:normURL intoImageView:imageView retriesLeft:1];
}

+ (void)fetchURLString:(NSString *)key intoImageView:(UIImageView *)imageView retriesLeft:(NSInteger)retries {
    NSURL *url = [NSURL URLWithString:key];
    if (!url) return;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                     cachePolicy:NSURLRequestReturnCacheDataElseLoad
                                                 timeoutInterval:20.0];
    __weak UIImageView *weakView = imageView;
    MCHTTPAsyncRequest(req, ^(NSData *data, NSHTTPURLResponse *response, NSError *error) {
        UIImage *img = (data && !error) ? [UIImage imageWithData:data] : nil;
        if (!img) {
            if (retries > 0) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    UIImageView *v = weakView;
                    if (!v) return;
                    NSString *currentKey = objc_getAssociatedObject(v, kMCImageURLAssocKey);
                    if ([currentKey isEqualToString:key]) {
                        [self fetchURLString:key intoImageView:v retriesLeft:retries - 1];
                    }
                });
            }
            return;
        }
        NSUInteger cost = (NSUInteger)(img.size.width * img.size.height * img.scale * 4);
        [[self cache] setObject:img forKey:key cost:MAX((NSUInteger)1, cost)];
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImageView *strongView = weakView;
            if (!strongView) return;
            NSString *currentKey = objc_getAssociatedObject(strongView, kMCImageURLAssocKey);
            if ([currentKey isEqualToString:key]) {
                strongView.image = img;
            }
        });
    });
}

@end
