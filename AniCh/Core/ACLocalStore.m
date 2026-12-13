#import "ACLocalStore.h"

NSString *const ACLocalStoreDidChangeNotification = @"ACLocalStoreDidChangeNotification";

static const NSUInteger ACMaxSearchHistory = 30;
static const NSUInteger ACMaxWatchHistory = 100;

NSString *ACFormatDuration(double seconds) {
    if (!isfinite(seconds) || seconds < 0.0) seconds = 0.0;
    int total = (int)seconds;
    int h = total / 3600;
    int m = (total % 3600) / 60;
    int s = total % 60;
    if (h > 0) {
        return [NSString stringWithFormat:@"%d:%02d:%02d", h, m, s];
    }
    return [NSString stringWithFormat:@"%d:%02d", m, s];
}

@interface ACLocalStore ()
@property (nonatomic, copy) NSString *storagePath;
@property (nonatomic, strong) NSMutableArray *searchItems;
@property (nonatomic, strong) NSMutableArray *watchItems;
@property (nonatomic, strong) NSMutableArray *favoriteItems;
@property (nonatomic, strong) NSMutableDictionary *progressMap;
@end

@implementation ACLocalStore

+ (instancetype)shared {
    static ACLocalStore *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        NSString *path = [docs stringByAppendingPathComponent:@"anich_local_store.json"];
        instance = [[ACLocalStore alloc] initWithStoragePath:path];
    });
    return instance;
}

- (instancetype)initWithStoragePath:(NSString *)path {
    self = [super init];
    if (self) {
        _storagePath = [path copy];
        _searchItems = [NSMutableArray array];
        _watchItems = [NSMutableArray array];
        _favoriteItems = [NSMutableArray array];
        _progressMap = [NSMutableDictionary dictionary];
        [self loadFromDisk];
    }
    return self;
}

- (void)loadFromDisk {
    NSData *data = [NSData dataWithContentsOfFile:self.storagePath];
    if (data.length == 0) return;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *dict = (NSDictionary *)obj;
    if ([dict[@"searchHistory"] isKindOfClass:[NSArray class]]) {
        [self.searchItems setArray:dict[@"searchHistory"]];
    }
    if ([dict[@"watchHistory"] isKindOfClass:[NSArray class]]) {
        [self.watchItems setArray:dict[@"watchHistory"]];
    }
    if ([dict[@"favorites"] isKindOfClass:[NSArray class]]) {
        [self.favoriteItems setArray:dict[@"favorites"]];
    }
    if ([dict[@"episodeProgress"] isKindOfClass:[NSDictionary class]]) {
        [self.progressMap setDictionary:dict[@"episodeProgress"]];
    }
}

- (void)saveToDisk {
    NSDictionary *payload = @{
        @"searchHistory": self.searchItems,
        @"watchHistory": self.watchItems,
        @"favorites": self.favoriteItems,
        @"episodeProgress": self.progressMap
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (data) {
        [data writeToFile:self.storagePath atomically:YES];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:ACLocalStoreDidChangeNotification object:self];
}

#pragma mark - Search History

- (NSArray *)searchHistory {
    return [self.searchItems copy];
}

- (void)addSearchKeyword:(NSString *)keyword {
    NSString *trimmed = [keyword stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    [self.searchItems removeObject:trimmed];
    [self.searchItems insertObject:trimmed atIndex:0];
    while (self.searchItems.count > ACMaxSearchHistory) {
        [self.searchItems removeLastObject];
    }
    [self saveToDisk];
}

- (void)removeSearchKeywordAtIndex:(NSUInteger)index {
    if (index >= self.searchItems.count) return;
    [self.searchItems removeObjectAtIndex:index];
    [self saveToDisk];
}

- (void)clearSearchHistory {
    if (self.searchItems.count == 0) return;
    [self.searchItems removeAllObjects];
    [self saveToDisk];
}

#pragma mark - Watch History

- (NSArray *)watchHistory {
    return [self.watchItems copy];
}

- (void)recordWatchBid:(NSInteger)bid
                 title:(NSString *)title
                 cover:(NSString *)cover
               episode:(NSInteger)episode
          episodeTitle:(NSString *)episodeTitle {
    if (bid <= 0 || episode <= 0) return;

    NSString *resolvedTitle = title;
    NSString *resolvedCover = cover;

    NSUInteger existingIdx = NSNotFound;
    for (NSUInteger i = 0; i < self.watchItems.count; i++) {
        NSDictionary *item = self.watchItems[i];
        if ([item[@"bid"] integerValue] == bid) {
            existingIdx = i;
            if (resolvedTitle.length == 0) resolvedTitle = item[@"title"];
            if (resolvedCover.length == 0) resolvedCover = item[@"cover"];
            break;
        }
    }
    if (existingIdx != NSNotFound) {
        [self.watchItems removeObjectAtIndex:existingIdx];
    }

    double savedPos = [self savedPositionForBid:bid episode:episode];
    NSDictionary *entry = @{
        @"bid": @(bid),
        @"title": resolvedTitle.length > 0 ? resolvedTitle : [NSString stringWithFormat:@"番剧 #%ld", (long)bid],
        @"cover": resolvedCover ?: @"",
        @"episode": @(episode),
        @"episodeTitle": episodeTitle ?: @"",
        @"position": @(savedPos),
        @"updatedAt": @([[NSDate date] timeIntervalSince1970])
    };
    [self.watchItems insertObject:entry atIndex:0];
    while (self.watchItems.count > ACMaxWatchHistory) {
        [self.watchItems removeLastObject];
    }
    [self saveToDisk];
}

- (NSDictionary *)watchRecordForBid:(NSInteger)bid {
    for (NSDictionary *item in self.watchItems) {
        if ([item[@"bid"] integerValue] == bid) {
            return item;
        }
    }
    return nil;
}

- (void)removeWatchHistoryAtIndex:(NSUInteger)index {
    if (index >= self.watchItems.count) return;
    [self.watchItems removeObjectAtIndex:index];
    [self saveToDisk];
}

- (void)clearWatchHistory {
    if (self.watchItems.count == 0) return;
    [self.watchItems removeAllObjects];
    [self saveToDisk];
}

#pragma mark - Playback Progress Memory

- (NSString *)progressKeyForBid:(NSInteger)bid episode:(NSInteger)episode {
    return [NSString stringWithFormat:@"%ld_%ld", (long)bid, (long)episode];
}

- (void)saveProgressForBid:(NSInteger)bid
                   episode:(NSInteger)episode
                  position:(double)position
                  duration:(double)duration {
    if (bid <= 0 || episode <= 0 || !isfinite(position) || position < 0.0) return;
    if (!isfinite(duration) || duration < 0.0) duration = 0.0;

    // If user finished the episode (within last 10s of a >30s video), reset saved position to 0
    double effectivePos = position;
    if (duration > 30.0 && position >= duration - 10.0) {
        effectivePos = 0.0;
    }

    NSString *key = [self progressKeyForBid:bid episode:episode];
    self.progressMap[key] = @{
        @"position": @(effectivePos),
        @"duration": @(duration),
        @"updatedAt": @([[NSDate date] timeIntervalSince1970])
    };

    // Keep the watchHistory entry's position/duration in sync
    for (NSUInteger i = 0; i < self.watchItems.count; i++) {
        NSDictionary *item = self.watchItems[i];
        if ([item[@"bid"] integerValue] == bid && [item[@"episode"] integerValue] == episode) {
            NSMutableDictionary *mut = [item mutableCopy];
            mut[@"position"] = @(effectivePos);
            mut[@"duration"] = @(duration);
            mut[@"updatedAt"] = @([[NSDate date] timeIntervalSince1970]);
            self.watchItems[i] = [mut copy];
            break;
        }
    }
    [self saveToDisk];
}

- (double)savedPositionForBid:(NSInteger)bid episode:(NSInteger)episode {
    if (bid <= 0 || episode <= 0) return 0.0;
    NSDictionary *rec = self.progressMap[[self progressKeyForBid:bid episode:episode]];
    if (![rec isKindOfClass:[NSDictionary class]]) return 0.0;
    double pos = [rec[@"position"] doubleValue];
    double dur = [rec[@"duration"] doubleValue];
    if (!isfinite(pos) || pos < 3.0) return 0.0;
    if (dur > 30.0 && pos >= dur - 10.0) return 0.0;
    return pos;
}

#pragma mark - Local Favorites

- (NSArray *)favorites {
    return [self.favoriteItems copy];
}

- (NSUInteger)favoriteIndexForBid:(NSInteger)bid {
    for (NSUInteger i = 0; i < self.favoriteItems.count; i++) {
        if ([self.favoriteItems[i][@"bid"] integerValue] == bid) {
            return i;
        }
    }
    return NSNotFound;
}

- (BOOL)isFavoriteBid:(NSInteger)bid {
    return [self favoriteIndexForBid:bid] != NSNotFound;
}

- (BOOL)toggleFavoriteBid:(NSInteger)bid
                    title:(NSString *)title
                    cover:(NSString *)cover
                     meta:(NSString *)meta {
    if (bid <= 0) return NO;
    NSUInteger idx = [self favoriteIndexForBid:bid];
    if (idx != NSNotFound) {
        [self.favoriteItems removeObjectAtIndex:idx];
        [self saveToDisk];
        return NO;
    }
    NSDictionary *entry = @{
        @"bid": @(bid),
        @"title": title.length > 0 ? title : [NSString stringWithFormat:@"番剧 #%ld", (long)bid],
        @"cover": cover ?: @"",
        @"meta": meta ?: @"",
        @"addedAt": @([[NSDate date] timeIntervalSince1970])
    };
    [self.favoriteItems insertObject:entry atIndex:0];
    [self saveToDisk];
    return YES;
}

- (void)removeFavoriteAtIndex:(NSUInteger)index {
    if (index >= self.favoriteItems.count) return;
    [self.favoriteItems removeObjectAtIndex:index];
    [self saveToDisk];
}

@end
