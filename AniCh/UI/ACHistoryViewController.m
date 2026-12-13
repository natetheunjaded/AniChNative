#import "ACHistoryViewController.h"
#import "ACLocalStore.h"
#import "ACAPI.h"
#import "ACProtobuf.h"
#import "ACUIHelpers.h"
#import "ACBangumiDetailViewController.h"
#import "ACVodViewController.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface ACHistoryViewController () <UIAlertViewDelegate>
@property (nonatomic, strong) NSDateFormatter *dateFormatter;
@end

@implementation ACHistoryViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = @"播放历史";
        _dateFormatter = [[NSDateFormatter alloc] init];
        _dateFormatter.dateFormat = @"MM-dd HH:mm";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reloadHistory)
                                                 name:ACLocalStoreDidChangeNotification
                                               object:nil];
    [self updateBarButtons];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadHistory];
}

- (void)reloadHistory {
    [self.tableView reloadData];
    [self updateBarButtons];
}

- (void)updateBarButtons {
    if ([ACLocalStore shared].watchHistory.count > 0) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"清空"
                                                                                  style:UIBarButtonItemStylePlain
                                                                                 target:self
                                                                                 action:@selector(confirmClear)];
    } else {
        self.navigationItem.rightBarButtonItem = nil;
    }
}

- (void)confirmClear {
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"清空播放历史"
                                                 message:@"确定清空所有番剧观看记录吗？"
                                                delegate:self
                                       cancelButtonTitle:@"取消"
                                       otherButtonTitles:@"清空", nil];
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex != alertView.cancelButtonIndex) {
        [[ACLocalStore shared] clearWatchHistory];
        [self reloadHistory];
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[ACLocalStore shared].watchHistory.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return [ACListCell preferredHeight];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"ACHistoryCell";
    ACListCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[ACListCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cellID];
        cell.accessoryType = UITableViewCellAccessoryDetailDisclosureButton;
    }

    NSArray *list = [ACLocalStore shared].watchHistory;
    NSDictionary *item = list[(NSUInteger)indexPath.row];
    cell.titleLabel.text = ACStringValue(item, @"title");

    NSInteger bid = [item[@"bid"] integerValue];
    NSInteger ep = [item[@"episode"] integerValue];
    NSString *epTitle = ACStringValue(item, @"episodeTitle");
    double pos = [[ACLocalStore shared] savedPositionForBid:bid episode:ep];
    double ts = [item[@"updatedAt"] doubleValue];
    NSString *timeStr = ts > 0 ? [self.dateFormatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:ts]] : @"";

    NSMutableString *sub = [NSMutableString stringWithFormat:@"第%ld集", (long)ep];
    if (pos >= 3.0) {
        [sub appendFormat:@" %@", ACFormatDuration(pos)];
    }
    if (epTitle.length > 0) {
        [sub appendFormat:@" · %@", epTitle];
    }
    if (timeStr.length > 0) {
        [sub appendFormat:@" · %@", timeStr];
    }
    cell.subtitleLabel.text = sub;

    NSString *imgURL = ACStringValue(item, @"cover");
    cell.representedImageURL = imgURL;
    cell.coverView.image = nil;
    if (ACIsImageURL(imgURL)) {
        [[ACAPI shared] loadImageFromURL:imgURL completion:^(UIImage *image) {
            if ([cell.representedImageURL isEqualToString:imgURL]) {
                cell.coverView.image = image;
            }
        }];
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        [[ACLocalStore shared] removeWatchHistoryAtIndex:(NSUInteger)indexPath.row];
        [self reloadHistory];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray *list = [ACLocalStore shared].watchHistory;
    if (indexPath.row >= (NSInteger)list.count) return;
    NSDictionary *item = list[(NSUInteger)indexPath.row];
    NSInteger bid = [item[@"bid"] integerValue];
    NSInteger ep = [item[@"episode"] integerValue];
    if (bid <= 0 || ep <= 0) return;

    [ACVodViewController presentPlayerFrom:self
                                       bid:bid
                                   episode:ep
                              bangumiTitle:ACStringValue(item, @"title")
                                     cover:ACStringValue(item, @"cover")
                              episodeTitle:ACStringValue(item, @"episodeTitle")];
}

- (void)tableView:(UITableView *)tableView accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)indexPath {
    NSArray *list = [ACLocalStore shared].watchHistory;
    if (indexPath.row >= (NSInteger)list.count) return;
    NSInteger bid = [list[(NSUInteger)indexPath.row][@"bid"] integerValue];
    if (bid <= 0) return;
    ACBangumiDetailViewController *vc = [[ACBangumiDetailViewController alloc] initWithBid:bid];
    [self.navigationController pushViewController:vc animated:YES];
}

@end

#pragma clang diagnostic pop
