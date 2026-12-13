#import <Foundation/Foundation.h>
#import "ACProtobuf.h"
#import "ACLocalStore.h"

static int gPassed = 0;
static int gFailed = 0;

static void check(BOOL cond, const char *name) {
    if (cond) {
        gPassed++;
    } else {
        gFailed++;
        fprintf(stderr, "FAIL: %s\n", name);
    }
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        // 1. PBW varint & string roundtrip
        NSMutableData *pb = [NSMutableData data];
        [pb appendData:[ACPBWriter field:1 string:@"alice"]];
        [pb appendData:[ACPBWriter field:2 string:@"secret123"]];
        NSDictionary *parsed = [ACPBCodec parseProtobuf:pb];
        check([ACStringValue(parsed, @"f1") isEqualToString:@"alice"], "PBW/PBR field 1 string");
        check([ACStringValue(parsed, @"f2") isEqualToString:@"secret123"], "PBW/PBR field 2 string");

        // 2. joinBytesCSV
        NSString *csv = [ACPBCodec joinBytesCSV:[NSData dataWithBytes:(const uint8_t[]){10, 2, 65, 66} length:4]];
        check([csv isEqualToString:@"10,2,65,66"], "joinBytesCSV format");

        // 3. decodeVodURL (index 3 char stripped + Base64)
        // "https://example.com/v.mp4" -> base64 "aHR0cHM6Ly9leGFtcGxlLmNvbS92Lm1wNA=="
        // insert 'X' at index 3 -> "aHRX0cHM6Ly9leGFtcGxlLmNvbS92Lm1wNA=="
        NSString *decoded = [ACPBCodec decodeVodURL:@"aHRX0cHM6Ly9leGFtcGxlLmNvbS92Lm1wNA=="];
        check([decoded isEqualToString:@"https://example.com/v.mp4"], "decodeVodURL roundtrip");

        // 4. parseVodPayload with JSON byte array
        NSMutableData *vodInner = [NSMutableData data];
        [vodInner appendData:[ACPBWriter field:1 string:@"aHRX0cHM6Ly9leGFtcGxlLmNvbS92Lm1wNA=="]];
        NSMutableData *vodOuter = [NSMutableData data];
        uint64_t tag = (1ULL << 3) | 2ULL;
        [vodOuter appendData:[ACPBWriter varint:tag]];
        [vodOuter appendData:[ACPBWriter varint:vodInner.length]];
        [vodOuter appendData:vodInner];
        NSString *jsonArr = [NSString stringWithFormat:@"[%@]", [ACPBCodec joinBytesCSV:vodOuter]];
        NSDictionary *vodParsed = [ACPBCodec parseVodPayload:[jsonArr dataUsingEncoding:NSUTF8StringEncoding]];
        NSArray *items = ACArrayValue(vodParsed, @"f1_pb");
        check(items.count == 1, "parseVodPayload extracts f1_pb");
        NSString *encUrl = ACStringValue(items.firstObject, @"f1");
        check([[ACPBCodec decodeVodURL:encUrl] isEqualToString:@"https://example.com/v.mp4"], "parseVodPayload + decodeVodURL");

        // 5. smartParse JSON vs Protobuf
        NSData *jsonData = [@"{\"title\":\"Test\",\"id\":42}" dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *jDict = [ACPBCodec smartParse:jsonData];
        check([ACStringValue(jDict, @"title") isEqualToString:@"Test"], "smartParse JSON title");
        check([ACStringValue(jDict, @"id") isEqualToString:@"42"], "smartParse JSON number->string");

        // 6. ACIsImageURL
        check(ACIsImageURL(@"https://example.com/a.jpg"), "ACIsImageURL https");
        check(ACIsImageURL(@"http://example.com/a.jpg"), "ACIsImageURL http");
        check(!ACIsImageURL(@"not-a-url"), "ACIsImageURL invalid");
        check(!ACIsImageURL(nil), "ACIsImageURL nil");

        // 7. ACLocalStore persistence (search history, watch history, local favorites)
        NSString *tmpPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"test_anich_store.json"];
        [[NSFileManager defaultManager] removeItemAtPath:tmpPath error:nil];
        ACLocalStore *store = [[ACLocalStore alloc] initWithStoragePath:tmpPath];
        [store addSearchKeyword:@"龙珠"];
        [store addSearchKeyword:@"鬼灭"];
        [store addSearchKeyword:@"龙珠"];
        check(store.searchHistory.count == 2 && [store.searchHistory[0] isEqualToString:@"龙珠"], "searchHistory dedup & order");

        [store recordWatchBid:39492 title:@"龙珠超" cover:@"https://example.com/1.jpg" episode:1 episodeTitle:@"破坏神"];
        [store recordWatchBid:39492 title:nil cover:nil episode:2 episodeTitle:@"第二集"];
        check(store.watchHistory.count == 1, "watchHistory dedup by bid");
        check([[store watchRecordForBid:39492][@"episode"] integerValue] == 2, "watchHistory updated episode");
        check([[store watchRecordForBid:39492][@"title"] isEqualToString:@"龙珠超"], "watchHistory preserves title");

        BOOL favOn = [store toggleFavoriteBid:39492 title:@"龙珠超" cover:@"https://example.com/1.jpg" meta:@"2026"];
        check(favOn && [store isFavoriteBid:39492], "favorites toggle on");

        // Reload from disk to verify JSON persistence
        [store saveProgressForBid:39492 episode:2 position:125.5 duration:1400.0];
        [store saveProgressForBid:39492 episode:3 position:1395.0 duration:1400.0];
        ACLocalStore *reloaded = [[ACLocalStore alloc] initWithStoragePath:tmpPath];
        check(reloaded.searchHistory.count == 2, "searchHistory persisted");
        check(reloaded.watchHistory.count == 1, "watchHistory persisted");
        check(fabs([reloaded savedPositionForBid:39492 episode:2] - 125.5) < 0.01, "playback progress persisted");
        check([reloaded savedPositionForBid:39492 episode:3] == 0.0, "completed episode resets saved position");
        check([ACFormatDuration(125.0) isEqualToString:@"2:05"], "ACFormatDuration mm:ss");
        check([ACFormatDuration(3661.0) isEqualToString:@"1:01:01"], "ACFormatDuration h:mm:ss");
        check([reloaded isFavoriteBid:39492], "favorites persisted");
        BOOL favOff = [reloaded toggleFavoriteBid:39492 title:nil cover:nil meta:nil];
        check(!favOff && ![reloaded isFavoriteBid:39492], "favorites toggle off");
        [[NSFileManager defaultManager] removeItemAtPath:tmpPath error:nil];

        printf("Tests passed: %d, failed: %d\n", gPassed, gFailed);
        return gFailed == 0 ? 0 : 1;
    }
}
