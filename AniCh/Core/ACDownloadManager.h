#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, ACDownloadState) {
    ACDownloadStatePaused = 0,
    ACDownloadStateDownloading = 1,
    ACDownloadStateCompleted = 2,
    ACDownloadStateFailed = 3
};

@interface ACDownloadTask : NSObject

@property (nonatomic, copy) NSString *url;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *filePath;
@property (nonatomic, assign) NSInteger bid;
@property (nonatomic, assign) NSInteger ep;
@property (nonatomic, assign) ACDownloadState state;
@property (nonatomic, assign) long long totalBytes;
@property (nonatomic, assign) long long downloadedBytes;

- (instancetype)initWithURL:(NSString *)url title:(NSString *)title bid:(NSInteger)bid ep:(NSInteger)ep;
- (void)start;
- (void)pause;
- (void)cancelAndRemoveFile;
- (NSString *)stateDisplayString;

@end

@interface ACDownloadManager : NSObject

@property (nonatomic, strong, readonly) NSMutableArray *tasks;

+ (instancetype)shared;
+ (NSString *)videosDirectory;
- (ACDownloadTask *)addTaskWithURL:(NSString *)url title:(NSString *)title bid:(NSInteger)bid ep:(NSInteger)ep;
- (void)removeTask:(ACDownloadTask *)task;

@end
