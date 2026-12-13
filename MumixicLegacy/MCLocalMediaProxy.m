#import "MCLocalMediaProxy.h"
#import "MCFMP4Converter.h"
#import "MCCompat.h"
#import <UIKit/UIKit.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <signal.h>

@interface MCProxyEntry : NSObject
@property (nonatomic, copy) NSString *token;
@property (nonatomic, strong) MCResolvedStream *stream;
@property (nonatomic, assign) BOOL initialized;
@property (nonatomic, assign) MCAudioConfig audioConfig;
@property (nonatomic, strong) NSArray<MCSidxSegment *> *segments;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSData *> *segmentCache;
@end

@implementation MCProxyEntry
- (instancetype)init {
    self = [super init];
    if (self) {
        _segmentCache = [NSMutableDictionary dictionary];
    }
    return self;
}
@end

@interface MCLocalMediaProxy ()
@property (nonatomic, assign) int listenSocket;
@property (nonatomic, assign) uint16_t port;
@property (nonatomic, assign) dispatch_queue_t acceptQueue;
@property (nonatomic, assign) dispatch_queue_t clientQueue;
@property (nonatomic, strong) NSMutableDictionary<NSString *, MCProxyEntry *> *entries;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *urlToToken;
@property (nonatomic, strong) NSMutableArray<NSString *> *entryOrder;
@end

@implementation MCLocalMediaProxy

+ (instancetype)sharedProxy {
    static MCLocalMediaProxy *proxy = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        proxy = [[MCLocalMediaProxy alloc] init];
    });
    return proxy;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        signal(SIGPIPE, SIG_IGN);
        _listenSocket = -1;
        _acceptQueue = dispatch_queue_create("com.music.bitchord.proxy.accept", DISPATCH_QUEUE_SERIAL);
        _clientQueue = dispatch_queue_create("com.music.bitchord.proxy.clients", DISPATCH_QUEUE_CONCURRENT);
        _entries = [NSMutableDictionary dictionary];
        _urlToToken = [NSMutableDictionary dictionary];
        _entryOrder = [NSMutableArray array];

        [self startServerIfNeeded];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(startServerIfNeeded)
                                                     name:UIApplicationWillEnterForegroundNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleMemoryWarning)
                                                     name:UIApplicationDidReceiveMemoryWarningNotification
                                                   object:nil];
    }
    return self;
}

- (void)handleMemoryWarning {
    @synchronized(self) {
        for (MCProxyEntry *entry in self.entries.allValues) {
            @synchronized(entry.segmentCache) {
                [entry.segmentCache removeAllObjects];
            }
        }
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_listenSocket >= 0) {
        close(_listenSocket);
        _listenSocket = -1;
    }
}

- (void)startServerIfNeeded {
    @synchronized(self) {
        if (self.listenSocket >= 0 && self.port > 0) return;

        int sock = socket(AF_INET, SOCK_STREAM, 0);
        if (sock < 0) return;

        int yes = 1;
        setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
        setsockopt(sock, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));

        struct sockaddr_in addr;
        memset(&addr, 0, sizeof(addr));
        addr.sin_len = sizeof(addr);
        addr.sin_family = AF_INET;
        addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        addr.sin_port = htons(0);

        if (bind(sock, (struct sockaddr *)&addr, sizeof(addr)) != 0 || listen(sock, 16) != 0) {
            close(sock);
            return;
        }

        socklen_t len = sizeof(addr);
        if (getsockname(sock, (struct sockaddr *)&addr, &len) != 0) {
            close(sock);
            return;
        }

        self.listenSocket = sock;
        self.port = ntohs(addr.sin_port);

        int serverSock = sock;
        dispatch_async(self.acceptQueue, ^{
            while (1) {
                struct sockaddr_in clientAddr;
                socklen_t clen = sizeof(clientAddr);
                int clientSock = accept(serverSock, (struct sockaddr *)&clientAddr, &clen);
                if (clientSock < 0) {
                    break;
                }
                int noSig = 1;
                setsockopt(clientSock, SOL_SOCKET, SO_NOSIGPIPE, &noSig, sizeof(noSig));
                dispatch_async(self.clientQueue, ^{
                    [self handleClientSocket:clientSock];
                });
            }
            @synchronized(self) {
                if (self.listenSocket == serverSock) {
                    close(self.listenSocket);
                    self.listenSocket = -1;
                    self.port = 0;
                }
            }
        });
    }
}

- (nullable NSURL *)proxiedPlayableURLForStream:(MCResolvedStream *)stream {
    if (!stream || !stream.streamURL) return nil;
    if (stream.isHLS) {
        return stream.streamURL;
    }

    [self startServerIfNeeded];
    if (self.port == 0) return stream.streamURL;

    NSString *urlKey = stream.streamURL.absoluteString ?: @"";
    NSString *token = nil;
    @synchronized(self) {
        NSString *existingToken = self.urlToToken[urlKey];
        if (existingToken && self.entries[existingToken]) {
            token = existingToken;
        } else {
            token = [MCUUIDString() stringByReplacingOccurrencesOfString:@"-" withString:@""];
            MCProxyEntry *entry = [[MCProxyEntry alloc] init];
            entry.token = token;
            entry.stream = stream;
            self.entries[token] = entry;
            if (urlKey.length > 0) {
                self.urlToToken[urlKey] = token;
            }
            [self.entryOrder addObject:token];
            while (self.entryOrder.count > 10) {
                NSString *old = self.entryOrder.firstObject;
                MCProxyEntry *oldEntry = self.entries[old];
                if (oldEntry.stream.streamURL.absoluteString) {
                    [self.urlToToken removeObjectForKey:oldEntry.stream.streamURL.absoluteString];
                }
                [self.entryOrder removeObjectAtIndex:0];
                [self.entries removeObjectForKey:old];
            }
        }
    }

    NSString *file = stream.isProgressiveMP4 ? @"audio.mp4" : @"playlist.m3u8";
    NSString *urlStr = [NSString stringWithFormat:@"http://127.0.0.1:%u/stream/%@/%@", self.port, token, file];
    return [NSURL URLWithString:urlStr];
}

- (void)prewarmStream:(MCResolvedStream *)stream {
    if (!stream || stream.isHLS || stream.isProgressiveMP4 || !stream.streamURL) return;
    NSURL *proxied = [self proxiedPlayableURLForStream:stream];
    if (!proxied) return;
    NSString *urlKey = stream.streamURL.absoluteString ?: @"";
    MCProxyEntry *entry = nil;
    @synchronized(self) {
        NSString *token = self.urlToToken[urlKey];
        entry = token ? self.entries[token] : nil;
    }
    if (!entry) return;
    dispatch_async(self.clientQueue, ^{
        if ([self ensureInitializedEntry:entry]) {
            [self prefetchSegmentIndex:0 entry:entry];
        }
    });
}

#pragma mark - HTTP Request Handling

- (void)handleClientSocket:(int)sock {
    NSMutableData *reqBuf = [NSMutableData data];
    char buf[2048];
    while (reqBuf.length < 16384) {
        ssize_t n = recv(sock, buf, sizeof(buf), 0);
        if (n <= 0) break;
        [reqBuf appendBytes:buf length:(NSUInteger)n];
        if ([reqBuf rangeOfData:[@"\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:NSMakeRange(0, reqBuf.length)].location != NSNotFound) {
            break;
        }
    }

    NSString *reqStr = [[NSString alloc] initWithData:reqBuf encoding:NSUTF8StringEncoding];
    if (reqStr.length == 0) {
        close(sock);
        return;
    }

    NSArray<NSString *> *lines = [reqStr componentsSeparatedByString:@"\r\n"];
    NSArray<NSString *> *parts = [lines.firstObject componentsSeparatedByString:@" "];
    if (parts.count < 2) {
        [self sendStatus:@"400 Bad Request" contentType:@"text/plain" body:nil toSocket:sock];
        return;
    }

    NSString *method = parts[0];
    NSString *path = parts[1];
    // Strip leading '/' and query if any
    NSRange qRange = [path rangeOfString:@"?"];
    if (qRange.location != NSNotFound) path = [path substringToIndex:qRange.location];
    NSArray<NSString *> *comps = [path pathComponents];
    // Expect: ["/", "stream", "<token>", "playlist.m3u8"] or ["/", "stream", "<token>", "seg", "<idx>.aac"]
    if (comps.count < 4 || ![comps[1] isEqualToString:@"stream"]) {
        [self sendStatus:@"404 Not Found" contentType:@"text/plain" body:nil toSocket:sock];
        return;
    }

    NSString *token = comps[2];
    MCProxyEntry *entry = nil;
    @synchronized(self) {
        entry = self.entries[token];
    }
    if (!entry) {
        [self sendStatus:@"404 Not Found" contentType:@"text/plain" body:nil toSocket:sock];
        return;
    }

    NSString *action = comps[3];
    if ([action isEqualToString:@"audio.mp4"]) {
        [self handleProgressiveMP4ForEntry:entry method:method lines:lines toSocket:sock];
        return;
    }

    if ([action isEqualToString:@"playlist.m3u8"]) {
        if (![self ensureInitializedEntry:entry] || entry.segments.count == 0) {
            [self sendStatus:@"502 Bad Gateway" contentType:@"text/plain" body:nil toSocket:sock];
            return;
        }
        double maxDur = 1.0;
        NSMutableString *m3u8 = [NSMutableString string];
        for (MCSidxSegment *seg in entry.segments) {
            if (seg.duration > maxDur) maxDur = seg.duration;
        }
        NSInteger targetDur = (NSInteger)ceil(maxDur);
        if (targetDur < 1) targetDur = 10;

        [m3u8 appendString:@"#EXTM3U\n"];
        [m3u8 appendString:@"#EXT-X-VERSION:3\n"];
        [m3u8 appendFormat:@"#EXT-X-TARGETDURATION:%ld\n", (long)targetDur];
        [m3u8 appendString:@"#EXT-X-MEDIA-SEQUENCE:0\n"];
        [m3u8 appendString:@"#EXT-X-PLAYLIST-TYPE:VOD\n"];
        for (NSUInteger i = 0; i < entry.segments.count; i++) {
            MCSidxSegment *seg = entry.segments[i];
            [m3u8 appendFormat:@"#EXTINF:%.3f,\nseg/%lu.aac\n", seg.duration > 0 ? seg.duration : 10.0, (unsigned long)i];
        }
        [m3u8 appendString:@"#EXT-X-ENDLIST\n"];

        NSData *body = [m3u8 dataUsingEncoding:NSUTF8StringEncoding];
        if ([method isEqualToString:@"HEAD"]) {
            [self sendHeaderOnlyStatus:@"200 OK" contentType:@"application/vnd.apple.mpegurl" contentLength:body.length toSocket:sock];
        } else {
            [self sendStatus:@"200 OK" contentType:@"application/vnd.apple.mpegurl" body:body toSocket:sock];
        }
        return;
    }

    if ([action isEqualToString:@"seg"] && comps.count >= 5) {
        NSString *segFile = comps[4];
        NSInteger idx = [[segFile stringByDeletingPathExtension] integerValue];
        if (![self ensureInitializedEntry:entry] || idx < 0 || idx >= (NSInteger)entry.segments.count) {
            [self sendStatus:@"404 Not Found" contentType:@"text/plain" body:nil toSocket:sock];
            return;
        }

        if ([method isEqualToString:@"HEAD"]) {
            MCSidxSegment *seg = entry.segments[(NSUInteger)idx];
            [self sendHeaderOnlyStatus:@"200 OK" contentType:@"audio/aac" contentLength:seg.size toSocket:sock];
            return;
        }

        NSData *aacData = [self fetchAndConvertSegmentIndex:(NSUInteger)idx entry:entry];
        if (!aacData || aacData.length == 0) {
            [self sendStatus:@"502 Bad Gateway" contentType:@"text/plain" body:nil toSocket:sock];
            return;
        }

        [self prefetchSegmentIndex:(NSUInteger)idx + 1 entry:entry];
        [self sendStatus:@"200 OK" contentType:@"audio/aac" body:aacData toSocket:sock];
        return;
    }

    [self sendStatus:@"404 Not Found" contentType:@"text/plain" body:nil toSocket:sock];
}

#pragma mark - Progressive MP4 Range Relay (JioSaavn)

- (void)handleProgressiveMP4ForEntry:(MCProxyEntry *)entry
                              method:(NSString *)method
                               lines:(NSArray<NSString *> *)lines
                            toSocket:(int)sock {
    NSString *rangeHeader = nil;
    for (NSString *line in lines) {
        if ([[line lowercaseString] hasPrefix:@"range:"]) {
            rangeHeader = [[line substringFromIndex:6] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            break;
        }
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:entry.stream.streamURL];
    req.HTTPMethod = @"GET";
    req.timeoutInterval = 25.0;
    if (rangeHeader.length > 0) {
        [req setValue:rangeHeader forHTTPHeaderField:@"Range"];
    }
    if (entry.stream.userAgent.length > 0) {
        [req setValue:entry.stream.userAgent forHTTPHeaderField:@"User-Agent"];
    }

    BOOL isHEAD = [method isEqualToString:@"HEAD"];
    __block BOOL closed = NO;
    __block BOOL headersSent = NO;

    MCHTTPStreamSync(req, ^BOOL(NSHTTPURLResponse *http) {
        NSInteger code = http ? http.statusCode : 200;
        if (code < 200 || code >= 400) {
            [self sendStatus:@"502 Bad Gateway" contentType:@"text/plain" body:nil toSocket:sock];
            closed = YES;
            return NO;
        }
        NSString *statusText = (code == 206) ? @"206 Partial Content" : @"200 OK";
        NSString *ct = http.allHeaderFields[@"Content-Type"] ?: @"audio/mp4";
        NSString *cr = http.allHeaderFields[@"Content-Range"] ?: http.allHeaderFields[@"content-range"];
        long long cl = http.expectedContentLength;

        NSMutableString *hdr = [NSMutableString stringWithFormat:@"HTTP/1.1 %@\r\nContent-Type: %@\r\nAccept-Ranges: bytes\r\n", statusText, ct];
        if (cr.length > 0 && code == 206) {
            [hdr appendFormat:@"Content-Range: %@\r\n", cr];
        }
        if (cl >= 0) {
            [hdr appendFormat:@"Content-Length: %lld\r\n", cl];
        }
        [hdr appendString:@"Connection: close\r\n\r\n"];

        BOOL ok = [self writeData:[hdr dataUsingEncoding:NSUTF8StringEncoding] toSocket:sock];
        headersSent = YES;
        if (!ok || isHEAD) {
            close(sock);
            closed = YES;
            return NO;
        }
        return YES;
    }, ^BOOL(NSData *chunk) {
        if (closed) return NO;
        if (![self writeData:chunk toSocket:sock]) {
            close(sock);
            closed = YES;
            return NO;
        }
        return YES;
    }, ^(NSError *error) {
        if (!closed) {
            if (!headersSent) {
                [self sendStatus:@"502 Bad Gateway" contentType:@"text/plain" body:nil toSocket:sock];
            } else {
                close(sock);
            }
            closed = YES;
        }
    });
}

#pragma mark - Segment Fetch & Conversion

- (BOOL)ensureInitializedEntry:(MCProxyEntry *)entry {
    @synchronized(entry) {
        if (entry.initialized) return entry.segments.count > 0;

        uint64_t endByte = MAX(entry.stream.indexRangeEnd, 16383ULL);
        NSData *initData = [self downloadRangeStart:0 end:endByte url:entry.stream.streamURL userAgent:entry.stream.userAgent];
        if (initData.length < 32) return NO;

        entry.audioConfig = [MCFMP4Converter parseAudioConfigFromInitData:initData];
        NSArray<MCSidxSegment *> *segs = [MCFMP4Converter parseSidxSegmentsFromData:initData];

        // If indexRangeEnd wasn't enough to cover the whole sidx, fetch 64KB once
        if (segs.count == 0 && endByte < 65535ULL) {
            NSData *bigger = [self downloadRangeStart:0 end:65535ULL url:entry.stream.streamURL userAgent:entry.stream.userAgent];
            if (bigger.length > initData.length) {
                entry.audioConfig = [MCFMP4Converter parseAudioConfigFromInitData:bigger];
                segs = [MCFMP4Converter parseSidxSegmentsFromData:bigger];
            }
        }

        entry.segments = segs ?: @[];
        entry.initialized = YES;
        return entry.segments.count > 0;
    }
}

- (nullable NSData *)fetchAndConvertSegmentIndex:(NSUInteger)idx entry:(MCProxyEntry *)entry {
    if (idx >= entry.segments.count) return nil;

    @synchronized(entry.segmentCache) {
        NSData *cached = entry.segmentCache[@(idx)];
        if (cached) return cached;
    }

    MCSidxSegment *seg = entry.segments[idx];
    uint64_t endByte = seg.offset + seg.size - 1;
    NSData *raw = [self downloadRangeStart:seg.offset end:endByte url:entry.stream.streamURL userAgent:entry.stream.userAgent];
    if (!raw || raw.length == 0) {
        raw = [self downloadRangeStart:seg.offset end:endByte url:entry.stream.streamURL userAgent:entry.stream.userAgent];
    }
    if (!raw || raw.length == 0) return nil;

    NSData *aac = [MCFMP4Converter convertSegmentData:raw config:entry.audioConfig];
    if (aac.length > 0) {
        NSData *id3Tag = [MCFMP4Converter hlsTimestampTagForSeconds:seg.startTime];
        NSMutableData *segPayload = [NSMutableData dataWithCapacity:id3Tag.length + aac.length];
        [segPayload appendData:id3Tag];
        [segPayload appendData:aac];
        aac = segPayload;

        @synchronized(entry.segmentCache) {
            entry.segmentCache[@(idx)] = aac;
            if (entry.segmentCache.count > 4) {
                NSArray<NSNumber *> *keys = [[entry.segmentCache allKeys] sortedArrayUsingSelector:@selector(compare:)];
                if (keys.firstObject && keys.firstObject.unsignedIntegerValue != idx) {
                    [entry.segmentCache removeObjectForKey:keys.firstObject];
                }
            }
        }
    }
    return aac;
}

- (void)prefetchSegmentIndex:(NSUInteger)idx entry:(MCProxyEntry *)entry {
    if (idx >= entry.segments.count) return;
    @synchronized(entry.segmentCache) {
        if (entry.segmentCache[@(idx)]) return;
    }
    dispatch_async(self.clientQueue, ^{
        [self fetchAndConvertSegmentIndex:idx entry:entry];
    });
}

- (nullable NSData *)downloadRangeStart:(uint64_t)start end:(uint64_t)end url:(NSURL *)url userAgent:(NSString *)ua {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"GET";
    req.timeoutInterval = 20.0;
    [req setValue:[NSString stringWithFormat:@"bytes=%llu-%llu", start, end] forHTTPHeaderField:@"Range"];
    if (ua.length > 0) {
        [req setValue:ua forHTTPHeaderField:@"User-Agent"];
    }

    NSHTTPURLResponse *http = nil;
    NSError *err = nil;
    NSData *data = MCHTTPSyncRequest(req, &http, &err);
    if (!err && data.length > 0 && (!http || (http.statusCode >= 200 && http.statusCode < 300))) {
        return data;
    }
    return nil;
}

#pragma mark - Socket Helpers

- (void)sendStatus:(NSString *)status contentType:(NSString *)ct body:(nullable NSData *)body toSocket:(int)sock {
    NSUInteger len = body ? body.length : 0;
    NSString *hdr = [NSString stringWithFormat:@"HTTP/1.1 %@\r\nContent-Type: %@\r\nContent-Length: %lu\r\nAccept-Ranges: none\r\nConnection: close\r\n\r\n",
                     status, ct, (unsigned long)len];
    NSData *hdrData = [hdr dataUsingEncoding:NSUTF8StringEncoding];
    [self writeData:hdrData toSocket:sock];
    if (body.length > 0) {
        [self writeData:body toSocket:sock];
    }
    close(sock);
}

- (void)sendHeaderOnlyStatus:(NSString *)status contentType:(NSString *)ct contentLength:(NSUInteger)len toSocket:(int)sock {
    NSString *hdr = [NSString stringWithFormat:@"HTTP/1.1 %@\r\nContent-Type: %@\r\nContent-Length: %lu\r\nConnection: close\r\n\r\n",
                     status, ct, (unsigned long)len];
    [self writeData:[hdr dataUsingEncoding:NSUTF8StringEncoding] toSocket:sock];
    close(sock);
}

- (BOOL)writeData:(NSData *)data toSocket:(int)sock {
    const uint8_t *ptr = (const uint8_t *)data.bytes;
    NSUInteger remaining = data.length;
    while (remaining > 0) {
        ssize_t written = send(sock, ptr, remaining, 0);
        if (written <= 0) return NO;
        ptr += (NSUInteger)written;
        remaining -= (NSUInteger)written;
    }
    return YES;
}

@end
