#import "ACProtobuf.h"
#import <string.h>

#pragma mark - ACPBWriter

@implementation ACPBWriter

+ (NSData *)varint:(uint64_t)value {
    NSMutableData *out = [NSMutableData data];
    uint64_t v = value;
    do {
        uint8_t byte = (uint8_t)(v & 0x7F);
        v >>= 7;
        if (v != 0) {
            byte |= 0x80;
        }
        [out appendBytes:&byte length:1];
    } while (v != 0);
    return out;
}

+ (NSData *)field:(int)fieldNumber string:(NSString *)value {
    NSData *utf8 = [(value ?: @"") dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData *out = [NSMutableData data];
    uint64_t tag = ((uint64_t)fieldNumber << 3) | 2ULL;
    [out appendData:[self varint:tag]];
    [out appendData:[self varint:(uint64_t)utf8.length]];
    [out appendData:utf8];
    return out;
}

@end

#pragma mark - ACPBReader

@interface ACPBReader ()
@property (nonatomic, strong) NSData *data;
@property (nonatomic, assign) NSUInteger pos;
@end

@implementation ACPBReader

- (instancetype)initWithData:(NSData *)data {
    self = [super init];
    if (self) {
        _data = data ?: [NSData data];
        _pos = 0;
    }
    return self;
}

- (BOOL)hasMore {
    return self.pos < self.data.length;
}

- (uint64_t)readVarint {
    const uint8_t *bytes = (const uint8_t *)self.data.bytes;
    NSUInteger len = self.data.length;
    uint64_t result = 0;
    int shift = 0;
    while (self.pos < len && shift < 64) {
        uint8_t b = bytes[self.pos++];
        result |= ((uint64_t)(b & 0x7F)) << shift;
        if ((b & 0x80) == 0) {
            break;
        }
        shift += 7;
    }
    return result;
}

- (BOOL)readTag:(int *)fieldNumber wireType:(int *)wireType {
    if (![self hasMore]) {
        return NO;
    }
    uint64_t tag = [self readVarint];
    int fn = (int)(tag >> 3);
    int wt = (int)(tag & 0x7);
    if (fn <= 0) {
        return NO;
    }
    if (fieldNumber) *fieldNumber = fn;
    if (wireType) *wireType = wt;
    return YES;
}

- (uint32_t)readFixed32 {
    if (self.pos + 4 > self.data.length) {
        self.pos = self.data.length;
        return 0;
    }
    uint32_t v = 0;
    memcpy(&v, (const uint8_t *)self.data.bytes + self.pos, 4);
    self.pos += 4;
    return v;
}

- (double)readDouble {
    if (self.pos + 8 > self.data.length) {
        self.pos = self.data.length;
        return 0.0;
    }
    double v = 0.0;
    memcpy(&v, (const uint8_t *)self.data.bytes + self.pos, 8);
    self.pos += 8;
    return v;
}

- (NSData *)readLengthDelimited {
    uint64_t len = [self readVarint];
    if (len > self.data.length - self.pos) {
        self.pos = self.data.length;
        return nil;
    }
    NSData *sub = [NSData dataWithBytes:(const uint8_t *)self.data.bytes + self.pos length:(NSUInteger)len];
    self.pos += (NSUInteger)len;
    return sub;
}

- (void)skipWireType:(int)wireType {
    switch (wireType) {
        case 0:
            [self readVarint];
            break;
        case 1:
            self.pos = MIN(self.data.length, self.pos + 8);
            break;
        case 2:
            [self readLengthDelimited];
            break;
        case 5:
            self.pos = MIN(self.data.length, self.pos + 4);
            break;
        default:
            self.pos = self.data.length;
            break;
    }
}

@end

#pragma mark - ACPBCodec

@implementation ACPBCodec

+ (void)addValue:(id)value forKey:(NSString *)key toDict:(NSMutableDictionary *)dict {
    if (!value || !key) return;
    id existing = dict[key];
    if (!existing) {
        dict[key] = value;
    } else if ([existing isKindOfClass:[NSMutableArray class]]) {
        [(NSMutableArray *)existing addObject:value];
    } else {
        NSMutableArray *arr = [NSMutableArray arrayWithObjects:existing, value, nil];
        dict[key] = arr;
    }
}

+ (BOOL)readMessage:(ACPBReader *)reader into:(NSMutableDictionary *)dict depth:(int)depth {
    if (depth > 8) return NO;
    int fieldCount = 0;
    while ([reader hasMore]) {
        int fn = 0, wt = 0;
        if (![reader readTag:&fn wireType:&wt]) {
            return NO;
        }
        if (fn > 10000) {
            return NO;
        }
        NSString *key = [NSString stringWithFormat:@"f%d", fn];
        if (wt == 0) {
            uint64_t v = [reader readVarint];
            [self addValue:@(v) forKey:key toDict:dict];
        } else if (wt == 1) {
            double d = [reader readDouble];
            [self addValue:@(d) forKey:key toDict:dict];
        } else if (wt == 2) {
            NSData *bytes = [reader readLengthDelimited];
            if (!bytes) return NO;
            NSString *str = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
            if (str) {
                [self addValue:str forKey:key toDict:dict];
            }
            if (bytes.length >= 2) {
                NSMutableDictionary *sub = [NSMutableDictionary dictionary];
                ACPBReader *subReader = [[ACPBReader alloc] initWithData:bytes];
                if ([self readMessage:subReader into:sub depth:depth + 1] && sub.count > 0 && ![subReader hasMore]) {
                    [self addValue:sub forKey:[key stringByAppendingString:@"_pb"] toDict:dict];
                }
            }
        } else if (wt == 5) {
            uint32_t u = [reader readFixed32];
            [self addValue:@(u) forKey:key toDict:dict];
        } else {
            return NO;
        }
        fieldCount++;
    }
    return fieldCount > 0;
}

+ (NSDictionary *)parseProtobuf:(NSData *)data {
    if (!data || data.length == 0) return @{};
    ACPBReader *reader = [[ACPBReader alloc] initWithData:data];
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    [self readMessage:reader into:dict depth:0];
    return dict;
}

+ (NSDictionary *)smartParse:(NSData *)data {
    if (!data || data.length == 0) return @{};
    const uint8_t *b = (const uint8_t *)data.bytes;
    if (b[0] == '{' || b[0] == '[' || b[0] == ' ' || b[0] == '\n' || b[0] == '\t') {
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([json isKindOfClass:[NSDictionary class]]) {
            return (NSDictionary *)json;
        }
    }
    return [self parseProtobuf:data];
}

+ (NSDictionary *)parseVodPayload:(NSData *)data {
    if (!data || data.length == 0) return @{};
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([json isKindOfClass:[NSDictionary class]]) {
        return (NSDictionary *)json;
    }
    if ([json isKindOfClass:[NSArray class]]) {
        NSArray *arr = (NSArray *)json;
        NSMutableData *raw = [NSMutableData dataWithCapacity:arr.count];
        for (id item in arr) {
            if ([item isKindOfClass:[NSNumber class]]) {
                uint8_t byte = (uint8_t)([(NSNumber *)item intValue] & 0xFF);
                [raw appendBytes:&byte length:1];
            }
        }
        return [self parseProtobuf:raw];
    }
    return [self parseProtobuf:data];
}

+ (NSData *)decodeBase64:(NSString *)base64String {
    if (!base64String || base64String.length == 0) return nil;
    // Standard NSData Base64 decoding is available on iOS 7.0+
    NSString *cleaned = [[base64String componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsJoinedByString:@""];
    NSUInteger rem = cleaned.length % 4;
    if (rem > 0) {
        cleaned = [cleaned stringByPaddingToLength:cleaned.length + (4 - rem) withString:@"=" startingAtIndex:0];
    }
    return [[NSData alloc] initWithBase64EncodedString:cleaned options:NSDataBase64DecodingIgnoreUnknownCharacters];
}

+ (NSString *)decodeVodURL:(NSString *)encoded {
    if (!encoded || encoded.length < 5) {
        return @"";
    }
    NSString *prefix = [encoded substringToIndex:3];
    NSString *suffix = [encoded substringFromIndex:4];
    NSString *b64 = [NSString stringWithFormat:@"%@%@", prefix, suffix];
    NSData *decoded = [self decodeBase64:b64];
    if (!decoded) {
        return @"";
    }
    NSString *url = [[NSString alloc] initWithData:decoded encoding:NSUTF8StringEncoding];
    return url ?: @"";
}

+ (NSString *)joinBytesCSV:(NSData *)data {
    if (!data || data.length == 0) return @"";
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSMutableArray *parts = [NSMutableArray arrayWithCapacity:data.length];
    for (NSUInteger i = 0; i < data.length; i++) {
        [parts addObject:[NSString stringWithFormat:@"%u", (unsigned int)bytes[i]]];
    }
    return [parts componentsJoinedByString:@","];
}

@end

#pragma mark - Helpers

NSString *ACStringValue(NSDictionary *dict, NSString *key) {
    if (![dict isKindOfClass:[NSDictionary class]] || !key) return @"";
    id v = dict[key];
    if (!v || v == [NSNull null]) return @"";
    if ([v isKindOfClass:[NSString class]]) return (NSString *)v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    return @"";
}

NSArray *ACArrayValue(NSDictionary *dict, NSString *key) {
    if (![dict isKindOfClass:[NSDictionary class]] || !key) return @[];
    id v = dict[key];
    if (!v || v == [NSNull null]) return @[];
    if ([v isKindOfClass:[NSArray class]]) return (NSArray *)v;
    return @[v];
}

BOOL ACIsImageURL(NSString *urlString) {
    if (![urlString isKindOfClass:[NSString class]] || urlString.length == 0) return NO;
    return [urlString hasPrefix:@"http://"] || [urlString hasPrefix:@"https://"];
}
