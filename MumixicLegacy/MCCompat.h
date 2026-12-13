#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface NSString (MCCompat)
- (BOOL)mc_containsString:(NSString *)str;
@end

FOUNDATION_EXPORT BOOL MCIsIPad(void);
FOUNDATION_EXPORT UIFont *MCFontLight(CGFloat size);
FOUNDATION_EXPORT UIFont *MCFontRegular(CGFloat size);
FOUNDATION_EXPORT UIFont *MCFontMedium(CGFloat size);
FOUNDATION_EXPORT NSString *MCUUIDString(void);
FOUNDATION_EXPORT NSData * _Nullable MCDecodeBase64(NSString *base64);
FOUNDATION_EXPORT NSString *MCURLEncode(NSString *str);
FOUNDATION_EXPORT NSURL * _Nullable MCBuildURLWithQuery(NSString *baseURL, NSDictionary<NSString *, NSString *> *params);

FOUNDATION_EXPORT void MCHTTPAsyncRequest(NSURLRequest *request,
                                          void (^completion)(NSData * _Nullable data, NSHTTPURLResponse * _Nullable response, NSError * _Nullable error));

FOUNDATION_EXPORT NSData * _Nullable MCHTTPSyncRequest(NSURLRequest *request,
                                                       NSHTTPURLResponse * _Nullable * _Nullable outResponse,
                                                       NSError * _Nullable * _Nullable outError);

// Streams HTTP response headers and chunks synchronously on the calling background thread (works iOS 5+)
FOUNDATION_EXPORT void MCHTTPStreamSync(NSURLRequest *request,
                                        BOOL (^onHeaders)(NSHTTPURLResponse * _Nullable response),
                                        BOOL (^onChunk)(NSData *data),
                                        void (^onComplete)(NSError * _Nullable error));

@interface MCActionOption : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) BOOL destructive;
@property (nonatomic, copy, nullable) void (^handler)(void);
+ (instancetype)optionWithTitle:(NSString *)title destructive:(BOOL)destructive handler:(nullable void (^)(void))handler;
@end

FOUNDATION_EXPORT void MCPresentActionSheet(UIViewController *vc,
                                            NSString * _Nullable title,
                                            NSString * _Nullable message,
                                            UIView * _Nullable sourceView,
                                            NSArray<MCActionOption *> *options);

FOUNDATION_EXPORT void MCPresentAlertMessage(UIViewController *vc,
                                             NSString *title,
                                             NSString * _Nullable message);

FOUNDATION_EXPORT void MCPresentTextPrompt(UIViewController *vc,
                                           NSString *title,
                                           NSString * _Nullable message,
                                           NSString * _Nullable placeholder,
                                           NSString *confirmTitle,
                                           void (^onConfirm)(NSString *text));

FOUNDATION_EXPORT void MCPresentConfirmAlert(UIViewController *vc,
                                             NSString *title,
                                             NSString * _Nullable message,
                                             NSString *confirmTitle,
                                             BOOL destructive,
                                             void (^onConfirm)(void));

NS_ASSUME_NONNULL_END
