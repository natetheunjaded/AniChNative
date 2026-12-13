#import "ACEpisodeViewController.h"
#import "ACAPI.h"
#import "ACProtobuf.h"
#import "ACDownloadManager.h"
#import "ACLocalStore.h"
#import "ACUIHelpers.h"
#import "ACVodViewController.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface ACEpisodeViewController () <UIActionSheetDelegate>
@property (nonatomic, assign) NSInteger bid;
@property (nonatomic, copy) NSString *bangumiTitle;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, strong) NSMutableArray *episodes;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation ACEpisodeViewController

- (instancetype)initWithBid:(NSInteger)bid bangumiTitle:(NSString *)bangumiTitle coverURL:(NSString *)coverURL {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _bid = bid;
        _bangumiTitle = [bangumiTitle copy] ?: @"";
        _coverURL = [coverURL copy] ?: @"";
        self.title = @"剧集";
        _episodes = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];

    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onLongPressEpisode:)];
    [self.tableView addGestureRecognizer:lp];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.spinner.hidesWhenStopped = YES;
    self.spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                                    UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:self.spinner];

    [self loadEpisodes];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.spinner.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
}

- (void)loadEpisodes {
    [self.spinner startAnimating];
    __weak typeof(self) weakSelf = self;
    [[ACAPI shared] fetchBangumiEpisodes:self.bid completion:^(NSDictionary *result, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf.spinner stopAnimating];
        if (error) {
            ACShowAlert(@"错误", error.localizedDescription);
            return;
        }
        NSArray *items = ACArrayValue(result, @"f1_pb");
        [strongSelf.episodes removeAllObjects];
        for (id obj in items) {
            if ([obj isKindOfClass:[NSDictionary class]]) {
                [strongSelf.episodes addObject:obj];
            }
        }
        [strongSelf.tableView reloadData];
        if (strongSelf.episodes.count == 0) {
            ACShowAlert(@"无剧集", @"服务器返回空列表");
        }
    }];
}

#pragma mark - Long Press to Cache

- (void)onLongPressEpisode:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    CGPoint pt = [gr locationInView:self.tableView];
    NSIndexPath *ip = [self.tableView indexPathForRowAtPoint:pt];
    if (!ip || ip.row >= (NSInteger)self.episodes.count) return;
    NSDictionary *epDict = self.episodes[(NSUInteger)ip.row];
    NSInteger epNum = [ACStringValue(epDict, @"f2") integerValue];
    if (epNum <= 0) epNum = ip.row + 1;

    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:[NSString stringWithFormat:@"第%ld集", (long)epNum]
                                                       delegate:self
                                              cancelButtonTitle:@"取消"
                                         destructiveButtonTitle:nil
                                              otherButtonTitles:@"缓存该集", nil];
    sheet.tag = epNum;
    [sheet showInView:self.view];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    [self cacheEpisode:actionSheet.tag];
}

- (void)cacheEpisode:(NSInteger)ep {
    [[ACAPI shared] fetchVodForBangumi:self.bid episode:ep completion:^(NSDictionary *result, NSError *error) {
        if (error || !result) {
            ACShowAlert(@"失败", @"获取播放源失败");
            return;
        }
        NSString *url = [ACAPI extractPlayableURLFromVod:result];
        if (url.length == 0) {
            ACShowAlert(@"失败", @"无播放源");
            return;
        }
        NSString *taskTitle = self.bangumiTitle.length > 0
            ? [NSString stringWithFormat:@"%@ 第%ld集", self.bangumiTitle, (long)ep]
            : [NSString stringWithFormat:@"[%ld] 第%ld集", (long)self.bid, (long)ep];
        [[ACDownloadManager shared] addTaskWithURL:url title:taskTitle bid:self.bid ep:ep];
        ACShowAlert(@"已加入缓存", @"请到 设置 → 缓存管理 查看");
    }];
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.episodes.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"ACEpisodeCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellID];
    }
    NSDictionary *ep = self.episodes[(NSUInteger)indexPath.row];
    NSString *num = ACStringValue(ep, @"f2");
    NSInteger epNum = [num integerValue];
    if (epNum <= 0) epNum = indexPath.row + 1;
    NSString *title = ACStringValue(ep, @"f8");
    NSString *desc = ACStringValue(ep, @"f9");

    NSDictionary *watch = [[ACLocalStore shared] watchRecordForBid:self.bid];
    BOOL isLastWatched = (watch && [watch[@"episode"] integerValue] == epNum);

    cell.textLabel.text = [NSString stringWithFormat:@"第 %ld 集  %@", (long)epNum, title];
    cell.detailTextLabel.text = desc;
    cell.detailTextLabel.textColor = [UIColor grayColor];
    cell.accessoryType = isLastWatched ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *ep = self.episodes[(NSUInteger)indexPath.row];
    NSInteger epNum = [ACStringValue(ep, @"f2") integerValue];
    if (epNum <= 0) epNum = indexPath.row + 1;
    NSString *epTitle = ACStringValue(ep, @"f8");

    [ACVodViewController presentPlayerFrom:self
                                       bid:self.bid
                                   episode:epNum
                              bangumiTitle:self.bangumiTitle
                                     cover:self.coverURL
                              episodeTitle:epTitle];
}

@end

#pragma clang diagnostic pop
