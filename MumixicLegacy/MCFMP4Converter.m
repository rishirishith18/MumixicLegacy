#import "MCFMP4Converter.h"

@implementation MCSidxSegment
@end

static inline uint32_t mc_read_u32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | (uint32_t)p[3];
}

static inline uint16_t mc_read_u16(const uint8_t *p) {
    return (uint16_t)(((uint16_t)p[0] << 8) | (uint16_t)p[1]);
}

static inline uint64_t mc_read_u64(const uint8_t *p) {
    return ((uint64_t)mc_read_u32(p) << 32) | (uint64_t)mc_read_u32(p + 4);
}

static inline BOOL mc_box_eq(const uint8_t *p, const char *fourcc) {
    return p[0] == (uint8_t)fourcc[0] && p[1] == (uint8_t)fourcc[1] &&
           p[2] == (uint8_t)fourcc[2] && p[3] == (uint8_t)fourcc[3];
}

static NSUInteger mc_read_desc_len(const uint8_t *buf, NSUInteger *pos, NSUInteger end) {
    NSUInteger len = 0;
    for (int i = 0; i < 4 && *pos < end; i++) {
        uint8_t b = buf[(*pos)++];
        len = (len << 7) | (b & 0x7F);
        if ((b & 0x80) == 0) break;
    }
    return len;
}

@implementation MCFMP4Converter

+ (BOOL)isFragmentedMP4Data:(NSData *)data {
    if (data.length < 16) return NO;
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger len = data.length;
    NSUInteger pos = 0;
    while (pos + 8 <= len) {
        uint64_t sz = mc_read_u32(bytes + pos);
        if (sz == 1 && pos + 16 <= len) {
            sz = mc_read_u64(bytes + pos + 8);
        }
        if (sz < 8 || pos + sz > len) {
            // Check top-level header type even if truncated
            if (mc_box_eq(bytes + pos + 4, "sidx") || mc_box_eq(bytes + pos + 4, "moof")) return YES;
            if (mc_box_eq(bytes + pos + 4, "ftyp") && pos + 16 <= len) {
                if (mc_box_eq(bytes + pos + 8, "dash")) return YES;
            }
            break;
        }
        if (mc_box_eq(bytes + pos + 4, "ftyp") && sz >= 16) {
            if (mc_box_eq(bytes + pos + 8, "dash")) return YES;
        }
        if (mc_box_eq(bytes + pos + 4, "sidx") || mc_box_eq(bytes + pos + 4, "moof")) {
            return YES;
        }
        pos += (NSUInteger)sz;
    }
    return NO;
}

+ (MCAudioConfig)parseAudioConfigFromInitData:(NSData *)data {
    MCAudioConfig cfg;
    cfg.adtsProfile = 1;       // AAC-LC
    cfg.sampleRateIndex = 4;   // 44100 Hz fallback
    cfg.channelConfig = 2;     // Stereo fallback
    cfg.defaultSampleSize = 0;
    cfg.valid = NO;

    if (data.length < 16) return cfg;
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger len = data.length;

    // Locate 'trex' for default_sample_size and 'esds' for AudioSpecificConfig
    for (NSUInteger i = 0; i + 12 <= len; i++) {
        if (mc_box_eq(bytes + i + 4, "trex") && i + 32 <= len) {
            uint32_t boxSz = mc_read_u32(bytes + i);
            if (boxSz >= 32) {
                cfg.defaultSampleSize = mc_read_u32(bytes + i + 24);
            }
        } else if (mc_box_eq(bytes + i + 4, "esds")) {
            uint32_t boxSz = mc_read_u32(bytes + i);
            NSUInteger boxEnd = MIN(len, i + MAX(boxSz, 12u));
            NSUInteger pos = i + 12; // skip size, 'esds', version+flags

            while (pos + 2 <= boxEnd) {
                uint8_t tag = bytes[pos++];
                NSUInteger dlen = mc_read_desc_len(bytes, &pos, boxEnd);
                if (tag == 0x03) {
                    if (pos + 3 > boxEnd) break;
                    pos += 2; // ES_ID
                    uint8_t flags = bytes[pos++];
                    if (flags & 0x80) pos += 2;
                    if (flags & 0x40) {
                        if (pos >= boxEnd) break;
                        uint8_t ulen = bytes[pos++];
                        pos += ulen;
                    }
                    if (flags & 0x20) pos += 2;
                } else if (tag == 0x04) {
                    if (pos + 13 > boxEnd) break;
                    pos += 13; // objectTypeIndication(1) + streamType(1) + buffer(3) + maxBR(4) + avgBR(4)
                } else if (tag == 0x05) {
                    if (pos + 2 <= boxEnd && dlen >= 2) {
                        uint8_t b0 = bytes[pos];
                        uint8_t b1 = bytes[pos + 1];
                        uint8_t aot = (b0 >> 3) & 0x1F;
                        uint8_t freqIdx = ((b0 & 0x07) << 1) | ((b1 >> 7) & 0x01);
                        uint8_t chan = (b1 >> 3) & 0x0F;

                        cfg.adtsProfile = (aot >= 1 && aot <= 4) ? (uint8_t)(aot - 1) : 1;
                        if (freqIdx < 13) {
                            cfg.sampleRateIndex = freqIdx;
                        }
                        if (chan > 0 && chan < 8) {
                            cfg.channelConfig = chan;
                        }
                        cfg.valid = YES;
                    }
                    break;
                } else {
                    pos += dlen;
                }
            }
        }
    }
    return cfg;
}

+ (NSArray<MCSidxSegment *> *)parseSidxSegmentsFromData:(NSData *)data {
    NSMutableArray<MCSidxSegment *> *segments = [NSMutableArray array];
    if (data.length < 32) return segments;
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger len = data.length;
    NSUInteger pos = 0;

    while (pos + 8 <= len) {
        uint64_t sz = mc_read_u32(bytes + pos);
        NSUInteger hdr = 8;
        if (sz == 1 && pos + 16 <= len) {
            sz = mc_read_u64(bytes + pos + 8);
            hdr = 16;
        }
        if (sz < hdr || pos + sz > len) break;

        if (mc_box_eq(bytes + pos + 4, "sidx")) {
            NSUInteger p = pos + hdr;
            if (p + 12 > pos + sz) break;
            uint8_t version = bytes[p];
            p += 4; // version + flags
            p += 4; // reference_ID
            uint32_t timescale = mc_read_u32(bytes + p);
            p += 4;
            if (timescale == 0) timescale = 44100;

            uint64_t firstOffset = 0;
            if (version == 0) {
                if (p + 8 > pos + sz) break;
                p += 4; // earliest_presentation_time
                firstOffset = mc_read_u32(bytes + p);
                p += 4;
            } else {
                if (p + 16 > pos + sz) break;
                p += 8; // earliest_presentation_time
                firstOffset = mc_read_u64(bytes + p);
                p += 8;
            }
            if (p + 4 > pos + sz) break;
            p += 2; // reserved
            uint16_t refCount = mc_read_u16(bytes + p);
            p += 2;

            uint64_t curOffset = (uint64_t)(pos + sz) + firstOffset;
            double curTime = 0.0;
            for (uint16_t i = 0; i < refCount && p + 12 <= pos + sz; i++) {
                uint32_t w0 = mc_read_u32(bytes + p);
                uint32_t subDur = mc_read_u32(bytes + p + 4);
                p += 12;
                uint32_t refSize = w0 & 0x7FFFFFFF;
                if (refSize > 0) {
                    double dur = (double)subDur / (double)timescale;
                    MCSidxSegment *seg = [[MCSidxSegment alloc] init];
                    seg.offset = curOffset;
                    seg.size = refSize;
                    seg.duration = dur;
                    seg.startTime = curTime;
                    [segments addObject:seg];
                    curOffset += refSize;
                    curTime += dur;
                }
            }
            break;
        }
        pos += (NSUInteger)sz;
    }
    return segments;
}

+ (void)collectSampleSizesInMoof:(const uint8_t *)moof start:(NSUInteger)start end:(NSUInteger)end defaultSize:(uint32_t)defaultSize outSizes:(NSMutableArray<NSNumber *> *)outSizes {
    uint32_t tfhdDefaultSize = defaultSize;
    NSUInteger pos = start + 8;

    // Scan children of 'moof' recursively for 'traf' -> ('tfhd', 'trun')
    NSMutableArray<NSValue *> *stack = [NSMutableArray array];
    for (NSUInteger p = pos; p + 8 <= end;) {
        uint32_t sz = mc_read_u32(moof + p);
        if (sz < 8 || p + sz > end) break;
        if (mc_box_eq(moof + p + 4, "traf")) {
            [stack addObject:[NSValue valueWithRange:NSMakeRange(p, sz)]];
        }
        p += sz;
    }

    for (NSValue *rangeVal in stack) {
        NSRange trafRange = [rangeVal rangeValue];
        NSUInteger tp = trafRange.location + 8;
        NSUInteger tend = NSMaxRange(trafRange);
        uint32_t localDefault = tfhdDefaultSize;

        while (tp + 8 <= tend) {
            uint32_t sz = mc_read_u32(moof + tp);
            if (sz < 8 || tp + sz > tend) break;
            NSUInteger cend = tp + sz;

            if (mc_box_eq(moof + tp + 4, "tfhd") && tp + 16 <= cend) {
                uint32_t flags = mc_read_u32(moof + tp + 8) & 0x00FFFFFF;
                NSUInteger fp = tp + 16; // skip size, 'tfhd', ver+flags, track_ID
                if (flags & 0x000001) fp += 8; // base_data_offset
                if (flags & 0x000002) fp += 4; // sample_description_index
                if (flags & 0x000008) fp += 4; // default_sample_duration
                if ((flags & 0x000010) && fp + 4 <= cend) {
                    localDefault = mc_read_u32(moof + fp);
                }
            } else if (mc_box_eq(moof + tp + 4, "trun") && tp + 16 <= cend) {
                uint32_t flags = mc_read_u32(moof + tp + 8) & 0x00FFFFFF;
                uint32_t sampleCount = mc_read_u32(moof + tp + 12);
                NSUInteger rp = tp + 16;
                if (flags & 0x000001) rp += 4; // data_offset
                if (flags & 0x000004) rp += 4; // first_sample_flags

                for (uint32_t i = 0; i < sampleCount; i++) {
                    if (flags & 0x000100) rp += 4; // sample_duration
                    uint32_t sampleSize = localDefault;
                    if (flags & 0x000200) {
                        if (rp + 4 > cend) break;
                        sampleSize = mc_read_u32(moof + rp);
                        rp += 4;
                    }
                    if (flags & 0x000400) rp += 4; // sample_flags
                    if (flags & 0x000800) rp += 4; // sample_composition_time_offset
                    if (sampleSize > 0) {
                        [outSizes addObject:@(sampleSize)];
                    }
                }
            }
            tp += sz;
        }
    }
}

+ (nullable NSData *)convertSegmentData:(NSData *)segData config:(MCAudioConfig)config {
    if (segData.length < 24) return nil;
    const uint8_t *bytes = (const uint8_t *)segData.bytes;
    NSUInteger len = segData.length;

    NSMutableData *adtsOut = [NSMutableData dataWithCapacity:len + 4096];
    NSMutableArray<NSNumber *> *pendingSizes = [NSMutableArray array];

    NSUInteger pos = 0;
    while (pos + 8 <= len) {
        uint64_t sz = mc_read_u32(bytes + pos);
        NSUInteger hdr = 8;
        if (sz == 1 && pos + 16 <= len) {
            sz = mc_read_u64(bytes + pos + 8);
            hdr = 16;
        }
        if (sz < hdr || pos + sz > len) break;

        if (mc_box_eq(bytes + pos + 4, "moof")) {
            [pendingSizes removeAllObjects];
            [self collectSampleSizesInMoof:bytes start:pos end:pos + (NSUInteger)sz defaultSize:config.defaultSampleSize outSizes:pendingSizes];
        } else if (mc_box_eq(bytes + pos + 4, "mdat") && pendingSizes.count > 0) {
            NSUInteger mdatPos = pos + hdr;
            NSUInteger mdatEnd = pos + (NSUInteger)sz;
            for (NSNumber *num in pendingSizes) {
                uint32_t sampleLen = (uint32_t)num.unsignedIntegerValue;
                if (sampleLen == 0 || mdatPos + sampleLen > mdatEnd) break;

                uint32_t frameLen = sampleLen + 7;
                uint8_t adts[7];
                adts[0] = 0xFF;
                adts[1] = 0xF1; // MPEG-4 AAC, no CRC
                adts[2] = (uint8_t)(((config.adtsProfile & 0x03) << 6) | ((config.sampleRateIndex & 0x0F) << 2) | ((config.channelConfig >> 2) & 0x01));
                adts[3] = (uint8_t)(((config.channelConfig & 0x03) << 6) | ((frameLen >> 11) & 0x03));
                adts[4] = (uint8_t)((frameLen >> 3) & 0xFF);
                adts[5] = (uint8_t)(((frameLen & 0x07) << 5) | 0x1F);
                adts[6] = 0xFC;

                [adtsOut appendBytes:adts length:7];
                [adtsOut appendBytes:(bytes + mdatPos) length:sampleLen];
                mdatPos += sampleLen;
            }
            [pendingSizes removeAllObjects];
        }

        pos += (NSUInteger)sz;
    }

    return adtsOut.length > 0 ? adtsOut : nil;
}

+ (NSData *)hlsTimestampTagForSeconds:(double)seconds {
    // 10B ID3v2.4 header + 10B PRIV header + 45B owner + 8B 90kHz PTS = 73 bytes
    uint8_t tag[73];
    memset(tag, 0, sizeof(tag));

    tag[0] = 'I'; tag[1] = 'D'; tag[2] = '3';
    tag[3] = 0x04; tag[4] = 0x00;
    tag[5] = 0x00;
    tag[6] = 0x00; tag[7] = 0x00; tag[8] = 0x00; tag[9] = 0x3F; // 63 bytes follow

    tag[10] = 'P'; tag[11] = 'R'; tag[12] = 'I'; tag[13] = 'V';
    tag[14] = 0x00; tag[15] = 0x00; tag[16] = 0x00; tag[17] = 0x35; // 53 bytes follow
    tag[18] = 0x00; tag[19] = 0x00;

    static const char owner[] = "com.apple.streaming.transportStreamTimestamp";
    memcpy(tag + 20, owner, 45); // includes trailing null byte

    uint64_t pts = (uint64_t)llround(MAX(0.0, seconds) * 90000.0);
    pts &= 0x1FFFFFFFFULL; // 33-bit MPEG-TS PTS
    for (int i = 0; i < 8; i++) {
        tag[65 + i] = (uint8_t)((pts >> ((7 - i) * 8)) & 0xFF);
    }
    return [NSData dataWithBytes:tag length:sizeof(tag)];
}

@end
