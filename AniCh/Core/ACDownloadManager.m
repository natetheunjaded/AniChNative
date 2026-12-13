#import "ACDownloadManager.h"

@interface ACDownloadTask () <NSURLSessionDataDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSURLSessionDataTask *dataTask;
@property (nonatomic, strong) NSFileHandle *fileHandle;
@end

@implementation ACDownloadTask

- (instancetype)initWithURL:(NSString *)url title:(NSString *)title bid:(NSInteger)bid ep:(NSInteger)ep {
    self = [super init];
    if (self) {
        _url = [url copy] ?: @"";
        _title = [title copy] ?: [NSString stringWithFormat:@"[%ld] 第%ld集", (long)bid, (long)ep];
        _bid = bid;
        _ep = ep;
        _state = ACDownloadStatePaused;

        NSString *dir = [ACDownloadManager videosDirectory];
        _filePath = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%ld_%ld.mp4", (long)bid, (long)ep]];
    }
    return self;
}

- (void)closeFileHandle {
    if (self.fileHandle) {
        @try {
            [self.fileHandle closeFile];
        } @catch (NSException *ex) {
        }
        self.fileHandle = nil;
    }
}

- (void)start {
    if (self.state == ACDownloadStateDownloading || self.url.length == 0) {
        return;
    }
    NSURL *nsurl = [NSURL URLWithString:self.url];
    if (!nsurl) {
        self.state = ACDownloadStateFailed;
        return;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:self.filePath]) {
        NSDictionary *attrs = [fm attributesOfItemAtPath:self.filePath error:nil];
        self.downloadedBytes = [attrs fileSize];
    } else {
        self.downloadedBytes = 0;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:nsurl];
    [req setValue:@"Mozilla/5.0" forHTTPHeaderField:@"User-Agent"];
    if (self.downloadedBytes > 0) {
        [req setValue:[NSString stringWithFormat:@"bytes=%lld-", self.downloadedBytes] forHTTPHeaderField:@"Range"];
    }

    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
    cfg.timeoutIntervalForRequest = 30.0;
    cfg.timeoutIntervalForResource = 3600.0;
    self.session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:[NSOperationQueue mainQueue]];
    self.dataTask = [self.session dataTaskWithRequest:req];
    self.state = ACDownloadStateDownloading;
    [self.dataTask resume];
}

- (void)pause {
    if (self.dataTask) {
        [self.dataTask cancel];
        self.dataTask = nil;
    }
    if (self.session) {
        [self.session invalidateAndCancel];
        self.session = nil;
    }
    [self closeFileHandle];
    if (self.state == ACDownloadStateDownloading) {
        self.state = ACDownloadStatePaused;
    }
}

- (void)cancelAndRemoveFile {
    [self pause];
    [[NSFileManager defaultManager] removeItemAtPath:self.filePath error:nil];
}

- (NSString *)stateDisplayString {
    switch (self.state) {
        case ACDownloadStatePaused: return @"已暂停";
        case ACDownloadStateDownloading: return @"下载中";
        case ACDownloadStateCompleted: return @"已完成";
        case ACDownloadStateFailed: return @"失败";
    }
}

#pragma mark - NSURLSessionDataDelegate

- (void)URLSession:(NSURLSession *)session
didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
 completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential * _Nullable))completionHandler {
    if ([challenge.protectionSpace.authenticationMethod isEqualToString:NSURLAuthenticationMethodServerTrust] &&
        challenge.protectionSpace.serverTrust != NULL) {
        completionHandler(NSURLSessionAuthChallengeUseCredential,
                          [NSURLCredential credentialForTrust:challenge.protectionSpace.serverTrust]);
        return;
    }
    completionHandler(NSURLSessionAuthChallengePerformDefaultHandling, nil);
}

- (void)URLSession:(NSURLSession *)session
          dataTask:(NSURLSessionDataTask *)dataTask
didReceiveResponse:(NSURLResponse *)response
 completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    NSHTTPURLResponse *http = [response isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)response : nil;
    NSInteger status = http ? http.statusCode : 200;

    NSFileManager *fm = [NSFileManager defaultManager];
    if (status == 206) {
        NSString *cr = http.allHeaderFields[@"Content-Range"] ?: http.allHeaderFields[@"content-range"];
        NSRange slash = [cr rangeOfString:@"/"];
        if (slash.location != NSNotFound && slash.location + 1 < cr.length) {
            long long total = [[cr substringFromIndex:slash.location + 1] longLongValue];
            if (total > 0) self.totalBytes = total;
        }
        if (self.totalBytes <= 0 && response.expectedContentLength > 0) {
            self.totalBytes = self.downloadedBytes + response.expectedContentLength;
        }
    } else if (status >= 200 && status < 300) {
        self.downloadedBytes = 0;
        self.totalBytes = response.expectedContentLength > 0 ? response.expectedContentLength : 0;
        [fm removeItemAtPath:self.filePath error:nil];
    } else {
        self.state = ACDownloadStateFailed;
        completionHandler(NSURLSessionResponseCancel);
        return;
    }

    if (![fm fileExistsAtPath:self.filePath]) {
        [fm createFileAtPath:self.filePath contents:nil attributes:nil];
    }
    self.fileHandle = [NSFileHandle fileHandleForWritingAtPath:self.filePath];
    [self.fileHandle seekToEndOfFile];
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    if (!self.fileHandle || data.length == 0) return;
    [self.fileHandle writeData:data];
    self.downloadedBytes += (long long)data.length;
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    [self closeFileHandle];
    self.dataTask = nil;
    if (self.session) {
        [self.session finishTasksAndInvalidate];
        self.session = nil;
    }
    if (!error) {
        if (self.totalBytes <= 0) {
            self.totalBytes = self.downloadedBytes;
        }
        self.state = ACDownloadStateCompleted;
    } else if (error.code != NSURLErrorCancelled) {
        self.state = ACDownloadStateFailed;
    }
}

@end

#pragma mark - ACDownloadManager

@interface ACDownloadManager ()
@property (nonatomic, strong, readwrite) NSMutableArray *tasks;
@end

@implementation ACDownloadManager

+ (instancetype)shared {
    static ACDownloadManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[ACDownloadManager alloc] init];
    });
    return instance;
}

+ (NSString *)videosDirectory {
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString *dir = [docs stringByAppendingPathComponent:@"AniCh_videos"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _tasks = [NSMutableArray array];
        [self restoreFromDisk];
    }
    return self;
}

- (void)restoreFromDisk {
    NSString *dir = [ACDownloadManager videosDirectory];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *files = [fm contentsOfDirectoryAtPath:dir error:nil];
    for (NSString *name in files) {
        if (![name hasSuffix:@".mp4"]) continue;
        NSString *full = [dir stringByAppendingPathComponent:name];
        NSDictionary *attrs = [fm attributesOfItemAtPath:full error:nil];
        long long size = [attrs fileSize];
        NSString *stem = [name stringByDeletingPathExtension];
        NSArray *parts = [stem componentsSeparatedByString:@"_"];
        NSInteger bid = parts.count > 0 ? [parts[0] integerValue] : 0;
        NSInteger ep = parts.count > 1 ? [parts[1] integerValue] : 0;
        NSString *title = [NSString stringWithFormat:@"[%ld] 第%ld集", (long)bid, (long)ep];
        ACDownloadTask *t = [[ACDownloadTask alloc] initWithURL:@"" title:title bid:bid ep:ep];
        t.filePath = full;
        t.downloadedBytes = size;
        t.totalBytes = size;
        t.state = (size > 0) ? ACDownloadStateCompleted : ACDownloadStatePaused;
        [self.tasks addObject:t];
    }
}

- (ACDownloadTask *)addTaskWithURL:(NSString *)url title:(NSString *)title bid:(NSInteger)bid ep:(NSInteger)ep {
    for (ACDownloadTask *existing in self.tasks) {
        if (existing.bid == bid && existing.ep == ep) {
            if (url.length > 0) existing.url = url;
            if (title.length > 0) existing.title = title;
            if (existing.state != ACDownloadStateCompleted && existing.state != ACDownloadStateDownloading) {
                [existing start];
            }
            return existing;
        }
    }
    ACDownloadTask *task = [[ACDownloadTask alloc] initWithURL:url title:title bid:bid ep:ep];
    [self.tasks insertObject:task atIndex:0];
    [task start];
    return task;
}

- (void)removeTask:(ACDownloadTask *)task {
    if (!task) return;
    [task cancelAndRemoveFile];
    [self.tasks removeObject:task];
}

@end
