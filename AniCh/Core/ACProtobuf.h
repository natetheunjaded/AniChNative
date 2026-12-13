#import <Foundation/Foundation.h>

@interface ACPBWriter : NSObject
+ (NSData *)varint:(uint64_t)value;
+ (NSData *)field:(int)fieldNumber string:(NSString *)value;
@end

@interface ACPBReader : NSObject
- (instancetype)initWithData:(NSData *)data;
- (BOOL)hasMore;
- (BOOL)readTag:(int *)fieldNumber wireType:(int *)wireType;
- (uint64_t)readVarint;
- (uint32_t)readFixed32;
- (double)readDouble;
- (NSData *)readLengthDelimited;
- (void)skipWireType:(int)wireType;
@end

@interface ACPBCodec : NSObject
+ (NSDictionary *)parseProtobuf:(NSData *)data;
+ (NSDictionary *)smartParse:(NSData *)data;
+ (NSDictionary *)parseVodPayload:(NSData *)data;
+ (NSString *)decodeVodURL:(NSString *)encoded;
+ (NSString *)joinBytesCSV:(NSData *)data;
+ (NSData *)decodeBase64:(NSString *)base64String;
@end

// Safe dictionary / array / string helpers matching AniCh response conventions
NSString *ACStringValue(NSDictionary *dict, NSString *key);
NSArray *ACArrayValue(NSDictionary *dict, NSString *key);
BOOL ACIsImageURL(NSString *urlString);
