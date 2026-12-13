#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    uint8_t adtsProfile;       // 0 = Main, 1 = AAC-LC, 2 = SSR, 3 = LTP
    uint8_t sampleRateIndex;   // 4 = 44100 Hz, 3 = 48000 Hz, 7 = 22050 Hz
    uint8_t channelConfig;     // 2 = stereo
    uint32_t defaultSampleSize;
    BOOL valid;
} MCAudioConfig;

@interface MCSidxSegment : NSObject
@property (nonatomic, assign) uint64_t offset;
@property (nonatomic, assign) uint32_t size;
@property (nonatomic, assign) double duration;
@property (nonatomic, assign) double startTime;
@end

@interface MCFMP4Converter : NSObject

+ (BOOL)isFragmentedMP4Data:(NSData *)data;
+ (MCAudioConfig)parseAudioConfigFromInitData:(NSData *)data;
+ (NSArray<MCSidxSegment *> *)parseSidxSegmentsFromData:(NSData *)data;

// Converts one or more (moof + mdat) pairs into ADTS .aac audio bytes
+ (nullable NSData *)convertSegmentData:(NSData *)segData config:(MCAudioConfig)config;

// Builds a 73-byte Apple HLS ID3v2.4 PRIV transportStreamTimestamp tag for .aac segments
+ (NSData *)hlsTimestampTagForSeconds:(double)seconds;

@end

NS_ASSUME_NONNULL_END
