#import <UIKit/UIKit.h>

@interface ACVodViewController : UIViewController

// Recommended entry points: automatically record watch history and launch native system player (MPMoviePlayerViewController) or AVPlayer
+ (void)presentPlayerFrom:(UIViewController *)presenter
                      bid:(NSInteger)bid
                  episode:(NSInteger)episode
             bangumiTitle:(NSString *)bangumiTitle
                    cover:(NSString *)cover
             episodeTitle:(NSString *)episodeTitle;

+ (void)presentLocalPlayerFrom:(UIViewController *)presenter
                          path:(NSString *)localPath
                         title:(NSString *)title;

- (instancetype)initWithBid:(NSInteger)bid episode:(NSInteger)episode;
- (instancetype)initWithLocalPath:(NSString *)localPath title:(NSString *)title;
- (void)closeSelf;

@end
