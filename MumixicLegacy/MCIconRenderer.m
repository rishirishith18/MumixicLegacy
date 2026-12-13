#import "MCIconRenderer.h"

@implementation MCIconRenderer

+ (UIImage *)renderSize:(CGFloat)size color:(nullable UIColor *)color templateMode:(BOOL)asTemplate block:(void (^)(CGContextRef ctx, CGFloat s))block {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIColor *drawColor = color ?: [UIColor whiteColor];
    [drawColor setStroke];
    [drawColor setFill];
    block(ctx, size);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if ([img respondsToSelector:@selector(imageWithRenderingMode:)]) {
        if (asTemplate && !color) {
            return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
        return [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    }
    return img;
}

+ (UIImage *)renderSize:(CGFloat)size block:(void (^)(CGContextRef ctx, CGFloat s))block {
    return [self renderSize:size color:[UIColor whiteColor] templateMode:NO block:block];
}

+ (UIImage *)homeIcon {
    return [self renderSize:22 block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.6;
        p.lineCapStyle = kCGLineCapRound;
        p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(s * 0.14, s * 0.48)];
        [p addLineToPoint:CGPointMake(s * 0.50, s * 0.16)];
        [p addLineToPoint:CGPointMake(s * 0.86, s * 0.48)];
        [p moveToPoint:CGPointMake(s * 0.24, s * 0.42)];
        [p addLineToPoint:CGPointMake(s * 0.24, s * 0.84)];
        [p addLineToPoint:CGPointMake(s * 0.42, s * 0.84)];
        [p addLineToPoint:CGPointMake(s * 0.42, s * 0.60)];
        [p addLineToPoint:CGPointMake(s * 0.58, s * 0.60)];
        [p addLineToPoint:CGPointMake(s * 0.58, s * 0.84)];
        [p addLineToPoint:CGPointMake(s * 0.76, s * 0.84)];
        [p addLineToPoint:CGPointMake(s * 0.76, s * 0.42)];
        [p stroke];
    }];
}

+ (UIImage *)playlistsIcon {
    return [self renderSize:22 block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.6;
        p.lineCapStyle = kCGLineCapRound;
        [p moveToPoint:CGPointMake(s * 0.16, s * 0.28)];
        [p addLineToPoint:CGPointMake(s * 0.68, s * 0.28)];
        [p moveToPoint:CGPointMake(s * 0.16, s * 0.50)];
        [p addLineToPoint:CGPointMake(s * 0.68, s * 0.50)];
        [p moveToPoint:CGPointMake(s * 0.16, s * 0.72)];
        [p addLineToPoint:CGPointMake(s * 0.52, s * 0.72)];
        [p moveToPoint:CGPointMake(s * 0.72, s * 0.76)];
        [p addLineToPoint:CGPointMake(s * 0.72, s * 0.36)];
        [p addLineToPoint:CGPointMake(s * 0.88, s * 0.42)];
        [p stroke];
        UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(s * 0.56, s * 0.68, s * 0.18, s * 0.16)];
        [dot fill];
    }];
}

+ (UIImage *)searchIcon {
    return [self renderSize:22 block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(s * 0.18, s * 0.18, s * 0.46, s * 0.46)];
        p.lineWidth = 1.6;
        [p moveToPoint:CGPointMake(s * 0.57, s * 0.57)];
        [p addLineToPoint:CGPointMake(s * 0.84, s * 0.84)];
        p.lineCapStyle = kCGLineCapRound;
        [p stroke];
    }];
}

+ (UIImage *)playIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(s * 0.30, s * 0.20)];
        [p addLineToPoint:CGPointMake(s * 0.80, s * 0.50)];
        [p addLineToPoint:CGPointMake(s * 0.30, s * 0.80)];
        [p closePath];
        [p fill];
    }];
}

+ (UIImage *)pauseIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *left = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.25, s * 0.22, s * 0.18, s * 0.56) cornerRadius:1.0];
        UIBezierPath *right = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.57, s * 0.22, s * 0.18, s * 0.56) cornerRadius:1.0];
        [left fill];
        [right fill];
    }];
}

+ (UIImage *)previousIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *bar = [UIBezierPath bezierPathWithRect:CGRectMake(s * 0.20, s * 0.24, s * 0.10, s * 0.52)];
        [bar fill];
        UIBezierPath *tri = [UIBezierPath bezierPath];
        [tri moveToPoint:CGPointMake(s * 0.78, s * 0.24)];
        [tri addLineToPoint:CGPointMake(s * 0.34, s * 0.50)];
        [tri addLineToPoint:CGPointMake(s * 0.78, s * 0.76)];
        [tri closePath];
        [tri fill];
    }];
}

+ (UIImage *)nextIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *bar = [UIBezierPath bezierPathWithRect:CGRectMake(s * 0.70, s * 0.24, s * 0.10, s * 0.52)];
        [bar fill];
        UIBezierPath *tri = [UIBezierPath bezierPath];
        [tri moveToPoint:CGPointMake(s * 0.22, s * 0.24)];
        [tri addLineToPoint:CGPointMake(s * 0.66, s * 0.50)];
        [tri addLineToPoint:CGPointMake(s * 0.22, s * 0.76)];
        [tri closePath];
        [tri fill];
    }];
}

+ (UIImage *)shuffleIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.6;
        p.lineCapStyle = kCGLineCapRound;
        p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(s * 0.16, s * 0.32)];
        [p addLineToPoint:CGPointMake(s * 0.36, s * 0.32)];
        [p addLineToPoint:CGPointMake(s * 0.64, s * 0.68)];
        [p addLineToPoint:CGPointMake(s * 0.84, s * 0.68)];
        [p moveToPoint:CGPointMake(s * 0.16, s * 0.68)];
        [p addLineToPoint:CGPointMake(s * 0.36, s * 0.68)];
        [p addLineToPoint:CGPointMake(s * 0.64, s * 0.32)];
        [p addLineToPoint:CGPointMake(s * 0.84, s * 0.32)];
        // Arrowheads
        [p moveToPoint:CGPointMake(s * 0.74, s * 0.23)];
        [p addLineToPoint:CGPointMake(s * 0.84, s * 0.32)];
        [p addLineToPoint:CGPointMake(s * 0.74, s * 0.41)];
        [p moveToPoint:CGPointMake(s * 0.74, s * 0.59)];
        [p addLineToPoint:CGPointMake(s * 0.84, s * 0.68)];
        [p addLineToPoint:CGPointMake(s * 0.74, s * 0.77)];
        [p stroke];
    }];
}

+ (UIImage *)repeatIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.6;
        p.lineCapStyle = kCGLineCapRound;
        p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(s * 0.22, s * 0.44)];
        [p addLineToPoint:CGPointMake(s * 0.22, s * 0.30)];
        [p addLineToPoint:CGPointMake(s * 0.76, s * 0.30)];
        [p moveToPoint:CGPointMake(s * 0.66, s * 0.21)];
        [p addLineToPoint:CGPointMake(s * 0.76, s * 0.30)];
        [p addLineToPoint:CGPointMake(s * 0.66, s * 0.39)];

        [p moveToPoint:CGPointMake(s * 0.78, s * 0.56)];
        [p addLineToPoint:CGPointMake(s * 0.78, s * 0.70)];
        [p addLineToPoint:CGPointMake(s * 0.24, s * 0.70)];
        [p moveToPoint:CGPointMake(s * 0.34, s * 0.61)];
        [p addLineToPoint:CGPointMake(s * 0.24, s * 0.70)];
        [p addLineToPoint:CGPointMake(s * 0.34, s * 0.79)];
        [p stroke];
    }];
}

+ (UIImage *)closeIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.8;
        p.lineCapStyle = kCGLineCapRound;
        [p moveToPoint:CGPointMake(s * 0.24, s * 0.24)];
        [p addLineToPoint:CGPointMake(s * 0.76, s * 0.76)];
        [p moveToPoint:CGPointMake(s * 0.76, s * 0.24)];
        [p addLineToPoint:CGPointMake(s * 0.24, s * 0.76)];
        [p stroke];
    }];
}

+ (UIImage *)backIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.8;
        p.lineCapStyle = kCGLineCapRound;
        p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(s * 0.60, s * 0.22)];
        [p addLineToPoint:CGPointMake(s * 0.32, s * 0.50)];
        [p addLineToPoint:CGPointMake(s * 0.60, s * 0.78)];
        [p stroke];
    }];
}

+ (UIImage *)plusIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.8;
        p.lineCapStyle = kCGLineCapRound;
        [p moveToPoint:CGPointMake(s * 0.50, s * 0.22)];
        [p addLineToPoint:CGPointMake(s * 0.50, s * 0.78)];
        [p moveToPoint:CGPointMake(s * 0.22, s * 0.50)];
        [p addLineToPoint:CGPointMake(s * 0.78, s * 0.50)];
        [p stroke];
    }];
}

+ (UIImage *)moreIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        CGFloat r = s * 0.08;
        for (NSNumber *num in @[@(0.24), @(0.50), @(0.76)]) {
            CGFloat x = (CGFloat)num.doubleValue;
            UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(s * x - r, s * 0.50 - r, r * 2, r * 2)];
            [dot fill];
        }
    }];
}

+ (UIImage *)chevronRightIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.6;
        p.lineCapStyle = kCGLineCapRound;
        p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(s * 0.36, s * 0.24)];
        [p addLineToPoint:CGPointMake(s * 0.66, s * 0.50)];
        [p addLineToPoint:CGPointMake(s * 0.36, s * 0.76)];
        [p stroke];
    }];
}

+ (UIImage *)downloadIconWithSize:(CGFloat)size {
    return [self downloadIconWithSize:size color:nil];
}

+ (UIImage *)downloadIconWithSize:(CGFloat)size color:(nullable UIColor *)color {
    return [self renderSize:size color:color templateMode:(color == nil) block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.6;
        p.lineCapStyle = kCGLineCapRound;
        p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(s * 0.50, s * 0.18)];
        [p addLineToPoint:CGPointMake(s * 0.50, s * 0.64)];
        [p moveToPoint:CGPointMake(s * 0.30, s * 0.46)];
        [p addLineToPoint:CGPointMake(s * 0.50, s * 0.66)];
        [p addLineToPoint:CGPointMake(s * 0.70, s * 0.46)];
        [p moveToPoint:CGPointMake(s * 0.22, s * 0.78)];
        [p addLineToPoint:CGPointMake(s * 0.78, s * 0.78)];
        [p stroke];
    }];
}

+ (UIImage *)checkmarkIconWithSize:(CGFloat)size {
    return [self checkmarkIconWithSize:size color:nil];
}

+ (UIImage *)checkmarkIconWithSize:(CGFloat)size color:(nullable UIColor *)color {
    return [self renderSize:size color:color templateMode:(color == nil) block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.8;
        p.lineCapStyle = kCGLineCapRound;
        p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(s * 0.24, s * 0.54)];
        [p addLineToPoint:CGPointMake(s * 0.44, s * 0.72)];
        [p addLineToPoint:CGPointMake(s * 0.78, s * 0.30)];
        [p stroke];
    }];
}

+ (UIImage *)starIconWithSize:(CGFloat)size filled:(BOOL)filled {
    return [self starIconWithSize:size filled:filled color:nil];
}

+ (UIImage *)starIconWithSize:(CGFloat)size filled:(BOOL)filled color:(nullable UIColor *)color {
    return [self renderSize:size color:color templateMode:(color == nil) block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.5;
        p.lineJoinStyle = kCGLineJoinRound;
        CGFloat cx = s * 0.5;
        CGFloat cy = s * 0.52;
        CGFloat outerR = s * 0.38;
        CGFloat innerR = s * 0.16;
        for (int i = 0; i < 10; i++) {
            CGFloat angle = -M_PI_2 + i * (M_PI / 5.0);
            CGFloat r = (i % 2 == 0) ? outerR : innerR;
            CGPoint pt = CGPointMake(cx + cos(angle) * r, cy + sin(angle) * r);
            if (i == 0) [p moveToPoint:pt];
            else [p addLineToPoint:pt];
        }
        [p closePath];
        if (filled) [p fill];
        [p stroke];
    }];
}

+ (UIImage *)lyricsIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.6;
        p.lineCapStyle = kCGLineCapRound;
        [p moveToPoint:CGPointMake(s * 0.20, s * 0.28)];
        [p addLineToPoint:CGPointMake(s * 0.80, s * 0.28)];
        [p moveToPoint:CGPointMake(s * 0.20, s * 0.50)];
        [p addLineToPoint:CGPointMake(s * 0.66, s * 0.50)];
        [p moveToPoint:CGPointMake(s * 0.20, s * 0.72)];
        [p addLineToPoint:CGPointMake(s * 0.74, s * 0.72)];
        [p stroke];
    }];
}

+ (UIImage *)gridIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        CGFloat pad = s * 0.16;
        CGFloat gap = s * 0.12;
        CGFloat box = (s - pad * 2.0 - gap) / 2.0;
        for (int r = 0; r < 2; r++) {
            for (int c = 0; c < 2; c++) {
                UIBezierPath *sq = [UIBezierPath bezierPathWithRect:CGRectMake(pad + c * (box + gap), pad + r * (box + gap), box, box)];
                sq.lineWidth = 1.5;
                [sq stroke];
            }
        }
    }];
}

+ (UIImage *)listIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.6;
        p.lineCapStyle = kCGLineCapRound;
        CGFloat ys[3] = {s * 0.28, s * 0.50, s * 0.72};
        for (int i = 0; i < 3; i++) {
            UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(s * 0.16, ys[i] - 1.5, 3.0, 3.0)];
            [dot fill];
            [p moveToPoint:CGPointMake(s * 0.34, ys[i])];
            [p addLineToPoint:CGPointMake(s * 0.84, ys[i])];
        }
        [p stroke];
    }];
}

+ (UIImage *)settingsIconWithSize:(CGFloat)size {
    return [self renderSize:size block:^(CGContextRef ctx, CGFloat s) {
        CGFloat cx = s * 0.5;
        CGFloat cy = s * 0.5;
        UIBezierPath *inner = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - s * 0.14, cy - s * 0.14, s * 0.28, s * 0.28)];
        inner.lineWidth = 1.5;
        [inner stroke];

        UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - s * 0.28, cy - s * 0.28, s * 0.56, s * 0.56)];
        ring.lineWidth = 1.5;
        [ring stroke];

        UIBezierPath *teeth = [UIBezierPath bezierPath];
        teeth.lineWidth = 2.0;
        teeth.lineCapStyle = kCGLineCapRound;
        for (int i = 0; i < 8; i++) {
            CGFloat a = i * (M_PI / 4.0);
            [teeth moveToPoint:CGPointMake(cx + cos(a) * s * 0.29, cy + sin(a) * s * 0.29)];
            [teeth addLineToPoint:CGPointMake(cx + cos(a) * s * 0.40, cy + sin(a) * s * 0.40)];
        }
        [teeth stroke];
    }];
}

@end
