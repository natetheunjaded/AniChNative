#import "ACDownloadListViewController.h"
#import "ACDownloadManager.h"
#import "ACVodViewController.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface ACDownloadListViewController () <UIActionSheetDelegate>
@property (nonatomic, strong) NSTimer *refreshTimer;
@property (nonatomic, strong) ACDownloadTask *pendingTask;
@end

@implementation ACDownloadListViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = @"缓存管理";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    self.navigationItem.rightBarButtonItem = self.editButtonItem;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
    self.refreshTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(refreshProgress) userInfo:nil repeats:YES];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.refreshTimer invalidate];
    self.refreshTimer = nil;
}

- (void)dealloc {
    [self.refreshTimer invalidate];
}

- (void)refreshProgress {
    NSArray *tasks = [ACDownloadManager shared].tasks;
    for (UITableViewCell *cell in self.tableView.visibleCells) {
        NSIndexPath *ip = [self.tableView indexPathForCell:cell];
        if (ip && ip.row < (NSInteger)tasks.count) {
            [self configureCell:cell withTask:tasks[(NSUInteger)ip.row]];
        }
    }
}

- (void)configureCell:(UITableViewCell *)cell withTask:(ACDownloadTask *)task {
    cell.textLabel.text = task.title;
    double dlMB = (double)task.downloadedBytes / (1024.0 * 1024.0);
    double totMB = (double)task.totalBytes / (1024.0 * 1024.0);
    double pct = (task.totalBytes > 0) ? (100.0 * (double)task.downloadedBytes / (double)task.totalBytes) : 0.0;
    if (task.state == ACDownloadStateCompleted) {
        pct = 100.0;
    }
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  %.1f%%  (%.1f/%.1f MB)",
                                 [task stateDisplayString], pct, dlMB, totMB];
    cell.detailTextLabel.textColor = [UIColor grayColor];
    cell.accessoryType = (task.state == ACDownloadStateCompleted)
        ? UITableViewCellAccessoryDisclosureIndicator
        : UITableViewCellAccessoryNone;
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[ACDownloadManager shared].tasks.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 60.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"ACDownloadCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellID];
    }
    ACDownloadTask *task = [ACDownloadManager shared].tasks[(NSUInteger)indexPath.row];
    [self configureCell:cell withTask:task];
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        NSArray *tasks = [ACDownloadManager shared].tasks;
        if (indexPath.row < (NSInteger)tasks.count) {
            [[ACDownloadManager shared] removeTask:tasks[(NSUInteger)indexPath.row]];
            [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
        }
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray *tasks = [ACDownloadManager shared].tasks;
    if (indexPath.row >= (NSInteger)tasks.count) return;
    ACDownloadTask *task = tasks[(NSUInteger)indexPath.row];

    if (task.state == ACDownloadStateCompleted) {
        [ACVodViewController presentLocalPlayerFrom:self path:task.filePath title:task.title];
        return;
    }

    self.pendingTask = task;
    NSString *toggleTitle = (task.state == ACDownloadStateDownloading) ? @"暂停" : @"继续";
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:task.title
                                                       delegate:self
                                              cancelButtonTitle:@"取消"
                                         destructiveButtonTitle:@"删除任务"
                                              otherButtonTitles:toggleTitle, nil];
    [sheet showInView:self.view];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    ACDownloadTask *task = self.pendingTask;
    self.pendingTask = nil;
    if (!task || buttonIndex == actionSheet.cancelButtonIndex) return;

    if (buttonIndex == actionSheet.destructiveButtonIndex) {
        NSUInteger idx = [[ACDownloadManager shared].tasks indexOfObject:task];
        [[ACDownloadManager shared] removeTask:task];
        if (idx != NSNotFound) {
            [self.tableView deleteRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:(NSInteger)idx inSection:0]]
                                  withRowAnimation:UITableViewRowAnimationAutomatic];
        } else {
            [self.tableView reloadData];
        }
    } else if (buttonIndex == actionSheet.firstOtherButtonIndex) {
        if (task.state == ACDownloadStateDownloading) {
            [task pause];
        } else {
            [task start];
        }
        [self.tableView reloadData];
    }
}

@end

#pragma clang diagnostic pop
