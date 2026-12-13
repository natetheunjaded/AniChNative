#import "ACVodViewController.h"
#import "ACAPI.h"
#import "ACLocalStore.h"
#import "ACUIHelpers.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <MediaPlayer/MediaPlayer.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

#pragma mark - Orientation Helper

static void ACForceInterfaceOrientation(UIInterfaceOrientation orientation) {
    UIDevice *dev = [UIDevice currentDevice];
    [dev setValue:@(UIInterfaceOrientationUnknown) forKey:@"orientation"];
    [dev setValue:@(orientation) forKey:@"orientation"];
    [UIViewController attemptRotationToDeviceOrientation];
}

#pragma mark - Native System Fullscreen Player Subclass

@interface ACSystemMoviePlayerViewController : MPMoviePlayerViewController <UIGestureRecognizerDelegate>
@property (nonatomic, assign) NSInteger bid;
@property (nonatomic, assign) NSInteger episode;
@property (nonatomic, assign) double resumePosition;
@property (nonatomic, assign) float desiredSpeed;
@property (nonatomic, assign) BOOL appliedResumeAndSpeed;
@property (nonatomic, assign) BOOL isLandscape;
@property (nonatomic, assign) BOOL rotateButtonHidden;
@property (nonatomic, strong) UIButton *rotateButton;
@property (nonatomic, strong) NSTimer *saveTimer;
@end

@implementation ACSystemMoviePlayerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];

    self.moviePlayer.scalingMode = MPMovieScalingModeAspectFit;
    self.moviePlayer.controlStyle = MPMovieControlStyleFullscreen;
    self.moviePlayer.shouldAutoplay = YES;

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self
           selector:@selector(onLoadStateChanged:)
               name:MPMoviePlayerLoadStateDidChangeNotification
             object:self.moviePlayer];
    [nc addObserver:self
           selector:@selector(onPlaybackFinished:)
               name:MPMoviePlayerPlaybackDidFinishNotification
             object:self.moviePlayer];
    [nc addObserver:self
           selector:@selector(saveCurrentProgress)
               name:UIApplicationWillResignActiveNotification
             object:nil];

    self.rotateButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.rotateButton.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];
    self.rotateButton.layer.cornerRadius = 6.0;
    self.rotateButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    self.rotateButton.layer.borderWidth = 0.5;
    self.rotateButton.titleLabel.font = [UIFont systemFontOfSize:13.0];
    [self.rotateButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [self.rotateButton setTitle:@"横屏" forState:UIControlStateNormal];
    [self.rotateButton addTarget:self action:@selector(toggleLandscape) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.rotateButton];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onVideoAreaTapped:)];
    tap.cancelsTouchesInView = NO;
    tap.delegate = self;
    [self.view addGestureRecognizer:tap];

    self.saveTimer = [NSTimer scheduledTimerWithTimeInterval:5.0
                                                      target:self
                                                    selector:@selector(saveCurrentProgress)
                                                    userInfo:nil
                                                     repeats:YES];

    [self setRotateButtonVisible:YES autoHide:YES];
}

- (void)setRotateButtonVisible:(BOOL)visible autoHide:(BOOL)autoHide {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoHideRotateButton) object:nil];
    self.rotateButtonHidden = !visible;
    self.rotateButton.userInteractionEnabled = visible;
    [UIView animateWithDuration:0.2 animations:^{
        self.rotateButton.alpha = visible ? 1.0 : 0.0;
    }];
    if (visible && autoHide) {
        [self performSelector:@selector(autoHideRotateButton) withObject:nil afterDelay:4.0];
    }
}

- (void)autoHideRotateButton {
    [self setRotateButtonVisible:NO autoHide:NO];
}

- (void)onVideoAreaTapped:(UITapGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateEnded) return;
    [self setRotateButtonVisible:self.rotateButtonHidden autoHide:YES];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    UIView *v = touch.view;
    while (v) {
        if (v == self.rotateButton || [v isKindOfClass:[UIControl class]]) {
            return NO;
        }
        v = v.superview;
    }
    return YES;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = CGRectGetWidth(self.view.bounds);
    CGFloat h = CGRectGetHeight(self.view.bounds);
    self.isLandscape = (w > h);
    [self.rotateButton setTitle:(self.isLandscape ? @"竖屏" : @"横屏") forState:UIControlStateNormal];
    CGFloat btnW = 54.0;
    CGFloat btnH = 30.0;
    self.rotateButton.frame = CGRectMake(w - btnW - 12.0, 68.0, btnW, btnH);
    [self.view bringSubviewToFront:self.rotateButton];
}

- (void)restorePortraitIfNeeded {
    if (!ACIsPad()) {
        dispatch_async(dispatch_get_main_queue(), ^{
            ACForceInterfaceOrientation(UIInterfaceOrientationPortrait);
        });
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self saveCurrentProgress];
    if (self.isBeingDismissed) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoHideRotateButton) object:nil];
        [self.saveTimer invalidate];
        self.saveTimer = nil;
        [self restorePortraitIfNeeded];
    }
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed) {
        [self restorePortraitIfNeeded];
    }
}

- (void)toggleLandscape {
    self.isLandscape = !self.isLandscape;
    ACForceInterfaceOrientation(self.isLandscape ? UIInterfaceOrientationLandscapeRight : UIInterfaceOrientationPortrait);
    [self setRotateButtonVisible:YES autoHide:YES];
}

- (void)saveCurrentProgress {
    if (self.bid <= 0 || self.episode <= 0 || !self.moviePlayer) return;
    double cur = self.moviePlayer.currentPlaybackTime;
    double dur = self.moviePlayer.duration;
    if (isfinite(cur) && cur > 0.5) {
        [[ACLocalStore shared] saveProgressForBid:self.bid
                                          episode:self.episode
                                         position:cur
                                         duration:(isfinite(dur) ? dur : 0.0)];
    }
}

- (void)onLoadStateChanged:(NSNotification *)note {
    if (!self.appliedResumeAndSpeed && (self.moviePlayer.loadState & MPMovieLoadStatePlayable)) {
        self.appliedResumeAndSpeed = YES;
        if (self.resumePosition >= 3.0) {
            self.moviePlayer.currentPlaybackTime = self.resumePosition;
        }
        if (self.desiredSpeed > 0.0f && fabsf(self.desiredSpeed - 1.0f) > 0.01f) {
            self.moviePlayer.currentPlaybackRate = self.desiredSpeed;
        }
    }
}

- (void)onPlaybackFinished:(NSNotification *)note {
    [self saveCurrentProgress];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoHideRotateButton) object:nil];
    [self.saveTimer invalidate];
    self.saveTimer = nil;
    [self restorePortraitIfNeeded];
}

- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAllButUpsideDown;
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoHideRotateButton) object:nil];
    [self.saveTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end

#pragma mark - ACVodViewController

@interface ACVodViewController ()
@property (nonatomic, assign) NSInteger bid;
@property (nonatomic, assign) NSInteger episode;
@property (nonatomic, assign) double resumePosition;
@property (nonatomic, assign) BOOL appliedResume;
@property (nonatomic, copy) NSString *localPath;
@property (nonatomic, copy) NSString *localTitle;
@property (nonatomic, assign) NSInteger tickCount;

@property (nonatomic, strong) UIView *playerContainer;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) AVPlayer *avPlayer;
@property (nonatomic, strong) AVPlayerLayer *avLayer;

@property (nonatomic, strong) UIView *controlBar;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *rotateButton;
@property (nonatomic, strong) UISlider *progressSlider;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) NSTimer *progressTimer;
@property (nonatomic, assign) BOOL isSeeking;
@property (nonatomic, assign) BOOL controlsVisible;
@property (nonatomic, assign) float playSpeed;
@property (nonatomic, assign) BOOL stopped;
@end

@implementation ACVodViewController

+ (float)savedPlaySpeed {
    float s = [[NSUserDefaults standardUserDefaults] floatForKey:ACDefaultsPlaySpeedKey];
    return (s > 0.0f) ? s : 1.0f;
}

+ (BOOL)usesAVPlayerMode {
    NSString *mode = [[NSUserDefaults standardUserDefaults] stringForKey:ACDefaultsPlayModeKey];
    return [mode isEqualToString:@"AVF"];
}

+ (void)presentSystemPlayerFrom:(UIViewController *)presenter
                            url:(NSURL *)url
                            bid:(NSInteger)bid
                        episode:(NSInteger)episode {
    if (!presenter || !url) return;
    ACSystemMoviePlayerViewController *mpvc = [[ACSystemMoviePlayerViewController alloc] initWithContentURL:url];
    mpvc.bid = bid;
    mpvc.episode = episode;
    mpvc.resumePosition = (bid > 0 && episode > 0) ? [[ACLocalStore shared] savedPositionForBid:bid episode:episode] : 0.0;
    mpvc.desiredSpeed = [self savedPlaySpeed];
    [presenter presentMoviePlayerViewControllerAnimated:mpvc];
}

+ (void)presentPlayerFrom:(UIViewController *)presenter
                      bid:(NSInteger)bid
                  episode:(NSInteger)episode
             bangumiTitle:(NSString *)bangumiTitle
                    cover:(NSString *)cover
             episodeTitle:(NSString *)episodeTitle {
    if (!presenter || bid <= 0 || episode <= 0) return;

    [[ACLocalStore shared] recordWatchBid:bid
                                    title:bangumiTitle
                                    cover:cover
                                  episode:episode
                             episodeTitle:episodeTitle];

    if ([self usesAVPlayerMode]) {
        ACVodViewController *vod = [[ACVodViewController alloc] initWithBid:bid episode:episode];
        vod.resumePosition = [[ACLocalStore shared] savedPositionForBid:bid episode:episode];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vod];
        vod.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"关闭"
                                                                                 style:UIBarButtonItemStyleDone
                                                                                target:vod
                                                                                action:@selector(closeSelf)];
        [presenter presentViewController:nav animated:YES completion:nil];
        return;
    }

    UIActivityIndicatorView *hud = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    hud.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.65];
    hud.layer.cornerRadius = 10.0;
    hud.frame = CGRectMake(0, 0, 72.0, 72.0);
    hud.center = CGPointMake(CGRectGetMidX(presenter.view.bounds), CGRectGetMidY(presenter.view.bounds));
    hud.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                           UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [presenter.view addSubview:hud];
    [hud startAnimating];

    __weak UIViewController *weakPresenter = presenter;
    [[ACAPI shared] fetchVodForBangumi:bid episode:episode completion:^(NSDictionary *result, NSError *error) {
        [hud stopAnimating];
        [hud removeFromSuperview];
        UIViewController *strongPresenter = weakPresenter;
        if (!strongPresenter) return;
        if (error) {
            ACShowAlert(@"请求失败", error.localizedDescription);
            return;
        }
        if (!result || result.count == 0) {
            ACShowAlert(@"提示", @"服务器无响应");
            return;
        }
        NSString *urlStr = [ACAPI extractPlayableURLFromVod:result];
        if (urlStr.length == 0) {
            ACShowAlert(@"暂无播放源", @"服务器未返回播放地址");
            return;
        }
        NSURL *url = [NSURL URLWithString:urlStr];
        if (!url) {
            ACShowAlert(@"提示", @"无效的播放链接");
            return;
        }
        [self presentSystemPlayerFrom:strongPresenter url:url bid:bid episode:episode];
    }];
}

+ (void)presentLocalPlayerFrom:(UIViewController *)presenter
                          path:(NSString *)localPath
                         title:(NSString *)title {
    if (!presenter || localPath.length == 0) return;

    if ([self usesAVPlayerMode]) {
        ACVodViewController *vod = [[ACVodViewController alloc] initWithLocalPath:localPath title:title];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vod];
        vod.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"关闭"
                                                                                 style:UIBarButtonItemStyleDone
                                                                                target:vod
                                                                                action:@selector(closeSelf)];
        [presenter presentViewController:nav animated:YES completion:nil];
        return;
    }

    NSURL *fileURL = [NSURL fileURLWithPath:localPath];
    [self presentSystemPlayerFrom:presenter url:fileURL bid:0 episode:0];
}

#pragma mark - AVPlayer ViewController

- (instancetype)initWithBid:(NSInteger)bid episode:(NSInteger)episode {
    self = [super init];
    if (self) {
        _bid = bid;
        _episode = episode;
        self.title = [NSString stringWithFormat:@"第 %ld 集", (long)episode];
    }
    return self;
}

- (instancetype)initWithLocalPath:(NSString *)localPath title:(NSString *)title {
    self = [super init];
    if (self) {
        _localPath = [localPath copy];
        _localTitle = [title copy];
        self.title = title.length > 0 ? title : @"本地播放";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.edgesForExtendedLayout = UIRectEdgeNone;

    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];

    self.playSpeed = [ACVodViewController savedPlaySpeed];

    self.playerContainer = [[UIView alloc] initWithFrame:self.view.bounds];
    self.playerContainer.backgroundColor = [UIColor blackColor];
    self.playerContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.playerContainer];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.spinner.hidesWhenStopped = YES;
    self.spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                                    UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:self.spinner];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(saveAVProgress)
                                                 name:UIApplicationWillResignActiveNotification
                                               object:nil];

    if (self.localPath.length > 0) {
        [self startAVPlayerWithURL:[NSURL fileURLWithPath:self.localPath]];
    } else {
        [self loadOnlineVod];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self saveAVProgress];
    if (self.isBeingDismissed || self.navigationController.isBeingDismissed || self.isMovingFromParentViewController) {
        [self cleanupPlayback];
        if (!ACIsPad()) {
            dispatch_async(dispatch_get_main_queue(), ^{
                ACForceInterfaceOrientation(UIInterfaceOrientationPortrait);
            });
        }
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self cleanupPlayback];
}

- (void)saveAVProgress {
    if (self.bid <= 0 || self.episode <= 0 || !self.avPlayer) return;
    double cur = [self currentPlaybackSeconds];
    double dur = [self totalDurationSeconds];
    if (cur > 0.5) {
        [[ACLocalStore shared] saveProgressForBid:self.bid episode:self.episode position:cur duration:dur];
    }
}

- (void)cleanupPlayback {
    [self saveAVProgress];
    self.stopped = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideControls) object:nil];
    if (self.progressTimer) {
        [self.progressTimer invalidate];
        self.progressTimer = nil;
    }
    if (self.avPlayer) {
        [self.avPlayer pause];
        self.avPlayer = nil;
    }
    if (self.avLayer) {
        [self.avLayer removeFromSuperlayer];
        self.avLayer = nil;
    }
}

- (void)closeSelf {
    [self cleanupPlayback];
    if (!ACIsPad()) {
        ACForceInterfaceOrientation(UIInterfaceOrientationPortrait);
    }
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAllButUpsideDown;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.playerContainer.frame = self.view.bounds;
    self.spinner.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
    if (self.avLayer) {
        self.avLayer.frame = self.playerContainer.bounds;
    }
    if (self.controlBar) {
        CGFloat w = CGRectGetWidth(self.view.bounds);
        CGFloat h = CGRectGetHeight(self.view.bounds);
        CGFloat barH = 48.0;
        self.controlBar.frame = CGRectMake(0, h - barH, w, barH);
        self.playButton.frame = CGRectMake(8.0, 6.0, 40.0, 36.0);
        CGFloat rotW = 46.0;
        self.rotateButton.frame = CGRectMake(w - rotW - 8.0, 6.0, rotW, 36.0);
        [self.rotateButton setTitle:(w > h ? @"竖屏" : @"横屏") forState:UIControlStateNormal];
        CGFloat timeW = 88.0;
        self.timeLabel.frame = CGRectMake(CGRectGetMinX(self.rotateButton.frame) - timeW - 4.0, 6.0, timeW, 36.0);
        CGFloat sx = CGRectGetMaxX(self.playButton.frame) + 6.0;
        CGFloat sw = MAX(50.0, CGRectGetMinX(self.timeLabel.frame) - sx - 6.0);
        self.progressSlider.frame = CGRectMake(sx, 8.0, sw, 32.0);
    }
}

- (void)loadOnlineVod {
    [self.spinner startAnimating];
    __weak typeof(self) weakSelf = self;
    [[ACAPI shared] fetchVodForBangumi:self.bid episode:self.episode completion:^(NSDictionary *result, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.stopped) return;
        [strongSelf.spinner stopAnimating];
        if (error) {
            ACShowAlert(@"请求失败", error.localizedDescription);
            return;
        }
        if (!result || result.count == 0) {
            ACShowAlert(@"提示", @"服务器无响应");
            return;
        }
        NSString *urlStr = [ACAPI extractPlayableURLFromVod:result];
        if (urlStr.length == 0) {
            ACShowAlert(@"暂无播放源", @"服务器未返回播放地址");
            return;
        }
        NSURL *url = [NSURL URLWithString:urlStr];
        if (!url) {
            ACShowAlert(@"提示", @"无效的播放链接");
            return;
        }
        [strongSelf startAVPlayerWithURL:url];
    }];
}

- (void)startAVPlayerWithURL:(NSURL *)url {
    self.avPlayer = [AVPlayer playerWithURL:url];
    self.avLayer = [AVPlayerLayer playerLayerWithPlayer:self.avPlayer];
    self.avLayer.videoGravity = AVLayerVideoGravityResizeAspect;
    self.avLayer.frame = self.playerContainer.bounds;
    [self.playerContainer.layer addSublayer:self.avLayer];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapOnVideo:)];
    [self.playerContainer addGestureRecognizer:tap];

    [self buildAVFControls];
    if (self.resumePosition >= 3.0) {
        [self.avPlayer seekToTime:CMTimeMakeWithSeconds(self.resumePosition, 600)];
        self.appliedResume = YES;
    }
    [self.avPlayer play];
    if (fabsf(self.playSpeed - 1.0f) > 0.01f) {
        self.avPlayer.rate = self.playSpeed;
    }
    self.progressTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}

- (void)buildAVFControls {
    self.controlBar = [[UIView alloc] initWithFrame:CGRectZero];
    self.controlBar.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.65];
    self.controlsVisible = YES;
    [self.view addSubview:self.controlBar];

    self.playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.playButton setTitle:@"▶" forState:UIControlStateNormal];
    [self.playButton setTitle:@"❚❚" forState:UIControlStateSelected];
    [self.playButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [self.playButton setTitleColor:[UIColor whiteColor] forState:UIControlStateSelected];
    self.playButton.titleLabel.font = [UIFont boldSystemFontOfSize:16.0];
    self.playButton.selected = YES;
    [self.playButton addTarget:self action:@selector(togglePlay) forControlEvents:UIControlEventTouchUpInside];
    [self.controlBar addSubview:self.playButton];

    self.timeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.timeLabel.textColor = [UIColor whiteColor];
    self.timeLabel.font = [UIFont systemFontOfSize:12.0];
    self.timeLabel.textAlignment = NSTextAlignmentRight;
    self.timeLabel.text = @"0:00 / 0:00";
    [self.controlBar addSubview:self.timeLabel];

    self.progressSlider = [[UISlider alloc] initWithFrame:CGRectZero];
    self.progressSlider.minimumValue = 0.0f;
    self.progressSlider.maximumValue = 1.0f;
    self.progressSlider.value = 0.0f;
    [self.progressSlider addTarget:self action:@selector(onSeekStart) forControlEvents:UIControlEventTouchDown];
    [self.progressSlider addTarget:self action:@selector(onSeekEnd) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.controlBar addSubview:self.progressSlider];

    self.rotateButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.rotateButton setTitle:@"横屏" forState:UIControlStateNormal];
    [self.rotateButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.rotateButton.titleLabel.font = [UIFont systemFontOfSize:13.0];
    [self.rotateButton addTarget:self action:@selector(toggleAVFLandscape) forControlEvents:UIControlEventTouchUpInside];
    [self.controlBar addSubview:self.rotateButton];

    [self.view setNeedsLayout];
    [self performSelector:@selector(hideControls) withObject:nil afterDelay:4.0];
}

- (void)toggleAVFLandscape {
    BOOL currentlyLandscape = (CGRectGetWidth(self.view.bounds) > CGRectGetHeight(self.view.bounds));
    ACForceInterfaceOrientation(currentlyLandscape ? UIInterfaceOrientationPortrait : UIInterfaceOrientationLandscapeRight);
    [self showControls];
}

- (void)tapOnVideo:(UITapGestureRecognizer *)gr {
    if (self.controlsVisible) {
        [self hideControls];
    } else {
        [self showControls];
    }
}

- (void)showControls {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideControls) object:nil];
    self.controlsVisible = YES;
    [UIView animateWithDuration:0.2 animations:^{
        self.controlBar.alpha = 1.0;
    }];
    [self performSelector:@selector(hideControls) withObject:nil afterDelay:4.0];
}

- (void)hideControls {
    self.controlsVisible = NO;
    [UIView animateWithDuration:0.2 animations:^{
        self.controlBar.alpha = 0.0;
    }];
}

- (double)currentPlaybackSeconds {
    if (self.avPlayer) {
        double t = CMTimeGetSeconds([self.avPlayer currentTime]);
        return isfinite(t) ? MAX(0.0, t) : 0.0;
    }
    return 0.0;
}

- (double)totalDurationSeconds {
    if (self.avPlayer.currentItem) {
        double d = CMTimeGetSeconds(self.avPlayer.currentItem.duration);
        return isfinite(d) && d > 0.0 ? d : 0.0;
    }
    return 0.0;
}

- (void)tick {
    if (self.isSeeking || !self.avPlayer) return;
    double cur = [self currentPlaybackSeconds];
    double dur = [self totalDurationSeconds];
    if (dur > 0.0) {
        self.progressSlider.value = (float)(cur / dur);
    }
    self.timeLabel.text = [NSString stringWithFormat:@"%@ / %@", ACFormatDuration(cur), ACFormatDuration(dur)];
    self.playButton.selected = (self.avPlayer.rate > 0.01f);

    self.tickCount++;
    if (self.tickCount % 10 == 0) {
        [self saveAVProgress];
    }
}

- (void)togglePlay {
    if (!self.avPlayer) return;
    if (self.avPlayer.rate > 0.01f) {
        [self.avPlayer pause];
        self.playButton.selected = NO;
        [self saveAVProgress];
    } else {
        [self.avPlayer play];
        self.avPlayer.rate = self.playSpeed;
        self.playButton.selected = YES;
    }
    [self showControls];
}

- (void)onSeekStart {
    self.isSeeking = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideControls) object:nil];
}

- (void)onSeekEnd {
    double dur = [self totalDurationSeconds];
    if (self.avPlayer && dur > 0.0) {
        double target = dur * (double)self.progressSlider.value;
        [self.avPlayer seekToTime:CMTimeMakeWithSeconds(target, 600)];
        if (self.bid > 0 && self.episode > 0) {
            [[ACLocalStore shared] saveProgressForBid:self.bid episode:self.episode position:target duration:dur];
        }
    }
    self.isSeeking = NO;
    [self showControls];
}

@end

#pragma clang diagnostic pop
