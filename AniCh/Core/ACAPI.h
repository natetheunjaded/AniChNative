#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

extern NSString *const ACDefaultsTokenKey;
extern NSString *const ACDefaultsBaseURLKey;
extern NSString *const ACDefaultsPlayModeKey;
extern NSString *const ACDefaultsPlaySpeedKey;

typedef void (^ACAPICallback)(NSDictionary *result, NSError *error);
typedef void (^ACImageCallback)(UIImage *image);

@interface ACAPI : NSObject

@property (nonatomic, copy) NSString *baseURL;
@property (nonatomic, copy) NSString *userAgent;
@property (nonatomic, copy) NSString *token;

+ (instancetype)shared;

// Auth
- (void)loginWithUsername:(NSString *)username password:(NSString *)password completion:(ACAPICallback)completion;
- (void)logout;

// Bangumi
- (void)searchBangumi:(NSString *)keyword skip:(NSInteger)skip completion:(ACAPICallback)completion;
- (void)fetchBangumiDetail:(NSInteger)bid completion:(ACAPICallback)completion;
- (void)fetchBangumiEpisodes:(NSInteger)bid completion:(ACAPICallback)completion;
- (void)fetchBangumiCharacters:(NSInteger)bid completion:(ACAPICallback)completion;
- (void)fetchBangumiPersons:(NSInteger)bid completion:(ACAPICallback)completion;
- (void)fetchVodForBangumi:(NSInteger)bid episode:(NSInteger)episode completion:(ACAPICallback)completion;

// Collection
- (void)fetchCollectStatus:(NSInteger)bid completion:(ACAPICallback)completion;
- (void)collectBangumi:(NSInteger)bid type:(NSString *)type completion:(ACAPICallback)completion;
- (void)cancelCollectBangumi:(NSInteger)bid completion:(ACAPICallback)completion;

// Helper to resolve first playable URL from a VOD response dictionary
+ (NSString *)extractPlayableURLFromVod:(NSDictionary *)vod;

// Async image loader with in-memory NSCache
- (void)loadImageFromURL:(NSString *)urlString completion:(ACImageCallback)completion;

@end
