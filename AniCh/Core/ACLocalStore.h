#import <Foundation/Foundation.h>

extern NSString *const ACLocalStoreDidChangeNotification;

NSString *ACFormatDuration(double seconds);

@interface ACLocalStore : NSObject

+ (instancetype)shared;
- (instancetype)initWithStoragePath:(NSString *)path;

// Search history (newest first, deduplicated)
- (NSArray *)searchHistory;
- (void)addSearchKeyword:(NSString *)keyword;
- (void)removeSearchKeywordAtIndex:(NSUInteger)index;
- (void)clearSearchHistory;

// Watch history (newest first, deduplicated by bid)
- (NSArray *)watchHistory;
- (void)recordWatchBid:(NSInteger)bid
                 title:(NSString *)title
                 cover:(NSString *)cover
               episode:(NSInteger)episode
          episodeTitle:(NSString *)episodeTitle;
- (NSDictionary *)watchRecordForBid:(NSInteger)bid;
- (void)removeWatchHistoryAtIndex:(NSUInteger)index;
- (void)clearWatchHistory;

// Playback progress memory (per bid + episode)
- (void)saveProgressForBid:(NSInteger)bid
                   episode:(NSInteger)episode
                  position:(double)position
                  duration:(double)duration;
- (double)savedPositionForBid:(NSInteger)bid episode:(NSInteger)episode;

// Local favorites (newest first, deduplicated by bid)
- (NSArray *)favorites;
- (BOOL)isFavoriteBid:(NSInteger)bid;
- (BOOL)toggleFavoriteBid:(NSInteger)bid
                    title:(NSString *)title
                    cover:(NSString *)cover
                     meta:(NSString *)meta;
- (void)removeFavoriteAtIndex:(NSUInteger)index;

@end
