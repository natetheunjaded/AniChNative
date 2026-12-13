#import "ACAPI.h"
#import "ACProtobuf.h"

NSString *const ACDefaultsTokenKey = @"kToken";
NSString *const ACDefaultsBaseURLKey = @"kBaseUrl";
NSString *const ACDefaultsPlayModeKey = @"kPlayMode";
NSString *const ACDefaultsPlaySpeedKey = @"kPlaySpeed";

static NSString *const ACDefaultBaseURL = @"https://anich.sends.eu.org";
static NSString *const ACDefaultUserAgent = @"AniCh iOS5/1.0";
static NSString *const ACImageUserAgent = @"Mozilla/5.0 (iPhone; CPU iPhone OS 7_0 like Mac OS X) AppleWebKit/537.51.1";

@interface ACAPI () <NSURLSessionDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSCache *imageCache;
@end

@implementation ACAPI

+ (instancetype)shared {
    static ACAPI *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[ACAPI alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        NSString *savedBase = [ud stringForKey:ACDefaultsBaseURLKey];
        _baseURL = (savedBase.length > 0) ? [savedBase copy] : ACDefaultBaseURL;
        _token = [[ud stringForKey:ACDefaultsTokenKey] copy];
        _userAgent = ACDefaultUserAgent;

        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.timeoutIntervalForRequest = 20.0;
        cfg.timeoutIntervalForResource = 30.0;
        _session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];

        _imageCache = [[NSCache alloc] init];
        _imageCache.countLimit = 120;
    }
    return self;
}

#pragma mark - Legacy iOS 7/8 TLS Trust Support

- (void)URLSession:(NSURLSession *)session
didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
 completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential * _Nullable))completionHandler {
    if ([challenge.protectionSpace.authenticationMethod isEqualToString:NSURLAuthenticationMethodServerTrust] &&
        challenge.protectionSpace.serverTrust != NULL) {
        NSURLCredential *cred = [NSURLCredential credentialForTrust:challenge.protectionSpace.serverTrust];
        completionHandler(NSURLSessionAuthChallengeUseCredential, cred);
        return;
    }
    completionHandler(NSURLSessionAuthChallengePerformDefaultHandling, nil);
}

#pragma mark - URL Helpers

- (NSString *)normalizedBaseURL {
    NSString *b = [self.baseURL stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while ([b hasSuffix:@"/"]) {
        b = [b substringToIndex:b.length - 1];
    }
    return b.length > 0 ? b : ACDefaultBaseURL;
}

- (NSString *)percentEncode:(NSString *)str {
    if (!str) return @"";
    // CFURLCreateStringByAddingPercentEscapes works identically on iOS 7.0+ without iOS 9-only character sets
    CFStringRef escaped = CFURLCreateStringByAddingPercentEscapes(
        kCFAllocatorDefault,
        (__bridge CFStringRef)str,
        NULL,
        CFSTR("!*'();:@&=+$,/?%#[] "),
        kCFStringEncodingUTF8
    );
    return escaped ? CFBridgingRelease(escaped) : @"";
}

#pragma mark - Core Request

- (void)requestPath:(NSString *)path
             method:(NSString *)method
             params:(NSDictionary *)params
               body:(NSData *)body
        contentType:(NSString *)contentType
               auth:(BOOL)auth
              isVod:(BOOL)isVod
         completion:(ACAPICallback)completion {
    NSMutableString *urlStr = [NSMutableString stringWithFormat:@"%@%@", [self normalizedBaseURL], path];
    if (params.count > 0) {
        NSMutableArray *pairs = [NSMutableArray arrayWithCapacity:params.count];
        for (NSString *k in params) {
            NSString *val = [NSString stringWithFormat:@"%@", params[k]];
            [pairs addObject:[NSString stringWithFormat:@"%@=%@", [self percentEncode:k], [self percentEncode:val]]];
        }
        [urlStr appendFormat:@"?%@", [pairs componentsJoinedByString:@"&"]];
    }

    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) {
        if (completion) {
            NSError *err = [NSError errorWithDomain:@"ACAPI" code:-1 userInfo:@{NSLocalizedDescriptionKey: @"无效的请求地址"}];
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, err); });
        }
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = method ?: @"GET";
    [req setValue:self.userAgent forHTTPHeaderField:@"User-Agent"];
    if (contentType.length > 0) {
        [req setValue:contentType forHTTPHeaderField:@"Content-Type"];
    }
    if (body) {
        req.HTTPBody = body;
    }
    if (auth && self.token.length > 0) {
        [req setValue:self.token forHTTPHeaderField:@"_"];
    }

    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, error);
            });
            return;
        }
        NSDictionary *parsed = nil;
        if (data.length > 0) {
            parsed = isVod ? [ACPBCodec parseVodPayload:data] : [ACPBCodec smartParse:data];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(parsed, nil);
        });
    }];
    [task resume];
}

#pragma mark - Auth

- (void)loginWithUsername:(NSString *)username password:(NSString *)password completion:(ACAPICallback)completion {
    NSMutableData *pb = [NSMutableData data];
    [pb appendData:[ACPBWriter field:1 string:username ?: @""]];
    [pb appendData:[ACPBWriter field:2 string:password ?: @""]];
    NSString *csv = [ACPBCodec joinBytesCSV:pb];
    NSData *body = [[NSString stringWithFormat:@"data=%@", csv] dataUsingEncoding:NSUTF8StringEncoding];

    [self requestPath:@"/login"
               method:@"POST"
               params:nil
                 body:body
          contentType:@"application/x-www-form-urlencoded"
                 auth:NO
                isVod:NO
           completion:^(NSDictionary *result, NSError *error) {
        if (!error && [result isKindOfClass:[NSDictionary class]]) {
            id f3 = result[@"f3_pb"];
            if ([f3 isKindOfClass:[NSDictionary class]]) {
                NSString *tok = ACStringValue(f3, @"f2");
                if (tok.length > 0) {
                    self.token = tok;
                    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
                    [ud setObject:tok forKey:ACDefaultsTokenKey];
                    [ud synchronize];
                }
            }
        }
        if (completion) completion(result, error);
    }];
}

- (void)logout {
    self.token = nil;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud removeObjectForKey:ACDefaultsTokenKey];
    [ud synchronize];
}

#pragma mark - Bangumi

- (void)searchBangumi:(NSString *)keyword skip:(NSInteger)skip completion:(ACAPICallback)completion {
    [self requestPath:@"/bangumi/search"
               method:@"GET"
               params:@{@"keyword": keyword ?: @"", @"skip": @(skip)}
                 body:nil
          contentType:nil
                 auth:NO
                isVod:NO
           completion:completion];
}

- (void)fetchBangumiDetail:(NSInteger)bid completion:(ACAPICallback)completion {
    [self requestPath:[NSString stringWithFormat:@"/bangumi/detail/%ld", (long)bid]
               method:@"GET"
               params:nil
                 body:nil
          contentType:nil
                 auth:NO
                isVod:NO
           completion:completion];
}

- (void)fetchBangumiEpisodes:(NSInteger)bid completion:(ACAPICallback)completion {
    [self requestPath:[NSString stringWithFormat:@"/bangumi/episodes/%ld", (long)bid]
               method:@"GET"
               params:nil
                 body:nil
          contentType:nil
                 auth:NO
                isVod:NO
           completion:completion];
}

- (void)fetchBangumiCharacters:(NSInteger)bid completion:(ACAPICallback)completion {
    [self requestPath:[NSString stringWithFormat:@"/bangumi/characters/%ld", (long)bid]
               method:@"GET"
               params:nil
                 body:nil
          contentType:nil
                 auth:NO
                isVod:NO
           completion:completion];
}

- (void)fetchBangumiPersons:(NSInteger)bid completion:(ACAPICallback)completion {
    [self requestPath:[NSString stringWithFormat:@"/bangumi/persons/%ld", (long)bid]
               method:@"GET"
               params:nil
                 body:nil
          contentType:nil
                 auth:NO
                isVod:NO
           completion:completion];
}

- (void)fetchVodForBangumi:(NSInteger)bid episode:(NSInteger)episode completion:(ACAPICallback)completion {
    [self requestPath:[NSString stringWithFormat:@"/vod/%ld/%ld", (long)bid, (long)episode]
               method:@"GET"
               params:nil
                 body:nil
          contentType:nil
                 auth:NO
                isVod:YES
           completion:completion];
}

#pragma mark - Collection

- (void)fetchCollectStatus:(NSInteger)bid completion:(ACAPICallback)completion {
    [self requestPath:[NSString stringWithFormat:@"/bangumi/%ld/collect/status", (long)bid]
               method:@"GET"
               params:nil
                 body:nil
          contentType:nil
                 auth:YES
                isVod:NO
           completion:completion];
}

- (void)collectBangumi:(NSInteger)bid type:(NSString *)type completion:(ACAPICallback)completion {
    [self requestPath:[NSString stringWithFormat:@"/bangumi/%ld/collect/%@", (long)bid, type ?: @"collect"]
               method:@"POST"
               params:nil
                 body:nil
          contentType:nil
                 auth:YES
                isVod:NO
           completion:completion];
}

- (void)cancelCollectBangumi:(NSInteger)bid completion:(ACAPICallback)completion {
    [self requestPath:[NSString stringWithFormat:@"/bangumi/%ld/collect/cancel", (long)bid]
               method:@"DELETE"
               params:nil
                 body:nil
          contentType:nil
                 auth:YES
                isVod:NO
           completion:completion];
}

#pragma mark - VOD URL Extraction

+ (NSString *)extractPlayableURLFromVod:(NSDictionary *)vod {
    if (![vod isKindOfClass:[NSDictionary class]]) return @"";
    NSArray *items = ACArrayValue(vod, @"f1_pb");
    if (items.count == 0) {
        items = ACArrayValue(vod, @"data");
    }
    for (id entry in items) {
        if (![entry isKindOfClass:[NSDictionary class]]) continue;
        NSString *raw = ACStringValue(entry, @"f1");
        if (raw.length == 0) {
            raw = ACStringValue(entry, @"url");
        }
        if (raw.length == 0) continue;
        if ([raw hasPrefix:@"http://"] || [raw hasPrefix:@"https://"]) {
            return raw;
        }
        NSString *decoded = [ACPBCodec decodeVodURL:raw];
        if (decoded.length > 0) {
            return decoded;
        }
    }
    return @"";
}

#pragma mark - Image Loading

- (void)loadImageFromURL:(NSString *)urlString completion:(ACImageCallback)completion {
    if (!ACIsImageURL(urlString)) {
        if (completion) completion(nil);
        return;
    }
    UIImage *cached = [self.imageCache objectForKey:urlString];
    if (cached) {
        if (completion) completion(cached);
        return;
    }
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        if (completion) completion(nil);
        return;
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    [req setValue:ACImageUserAgent forHTTPHeaderField:@"User-Agent"];
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        UIImage *img = (!error && data.length > 0) ? [UIImage imageWithData:data] : nil;
        if (img) {
            [self.imageCache setObject:img forKey:urlString];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(img);
        });
    }];
    [task resume];
}

@end
