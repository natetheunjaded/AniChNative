#import "ACSearchViewController.h"
#import "ACAPI.h"
#import "ACProtobuf.h"
#import "ACLocalStore.h"
#import "ACUIHelpers.h"
#import "ACBangumiDetailViewController.h"

@interface ACSearchViewController () <UISearchBarDelegate>
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) NSMutableArray *rows;
@property (nonatomic, assign) BOOL showingResults;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation ACSearchViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = @"搜索";
        _rows = [NSMutableArray array];
        _showingResults = NO;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;

    self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 44.0)];
    self.searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.searchBar.placeholder = @"搜索番剧";
    self.searchBar.delegate = self;
    self.tableView.tableHeaderView = self.searchBar;

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.spinner.hidesWhenStopped = YES;
    self.spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                                    UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:self.spinner];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(onStoreChanged)
                                                 name:ACLocalStoreDidChangeNotification
                                               object:nil];
    [self updateNavigationItems];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.showingResults) {
        [self.tableView reloadData];
    }
    [self updateNavigationItems];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.spinner.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
}

- (void)onStoreChanged {
    if (!self.showingResults) {
        [self.tableView reloadData];
    }
    [self updateNavigationItems];
}

- (void)updateNavigationItems {
    if (!self.showingResults && [ACLocalStore shared].searchHistory.count > 0) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"清空历史"
                                                                                  style:UIBarButtonItemStylePlain
                                                                                 target:self
                                                                                 action:@selector(clearHistoryTapped)];
    } else if (self.showingResults) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"历史"
                                                                                  style:UIBarButtonItemStylePlain
                                                                                 target:self
                                                                                 action:@selector(showHistoryMode)];
    } else {
        self.navigationItem.rightBarButtonItem = nil;
    }
}

- (void)clearHistoryTapped {
    [[ACLocalStore shared] clearSearchHistory];
    [self.tableView reloadData];
    [self updateNavigationItems];
}

- (void)showHistoryMode {
    [self.searchBar resignFirstResponder];
    self.searchBar.text = @"";
    self.searchBar.showsCancelButton = NO;
    self.showingResults = NO;
    [self.rows removeAllObjects];
    [self.tableView reloadData];
    [self updateNavigationItems];
}

- (void)performSearchWithKeyword:(NSString *)keyword {
    NSString *kw = [keyword stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (kw.length == 0) return;

    self.searchBar.text = kw;
    [self.searchBar resignFirstResponder];
    self.searchBar.showsCancelButton = NO;

    [[ACLocalStore shared] addSearchKeyword:kw];
    self.showingResults = YES;
    [self.rows removeAllObjects];
    [self.tableView reloadData];
    [self updateNavigationItems];
    [self.spinner startAnimating];

    __weak typeof(self) weakSelf = self;
    [[ACAPI shared] searchBangumi:kw skip:0 completion:^(NSDictionary *result, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf.spinner stopAnimating];
        if (error) {
            ACShowAlert(@"网络错误", error.localizedDescription);
            return;
        }
        if (!result || result.count == 0) {
            ACShowAlert(@"搜索失败", @"服务器无响应，请重试");
            return;
        }
        [strongSelf populateWithResponse:result];
    }];
}

#pragma mark - UISearchBarDelegate

- (void)searchBarTextDidBeginEditing:(UISearchBar *)searchBar {
    [searchBar setShowsCancelButton:YES animated:YES];
}

- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    [self showHistoryMode];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    if (searchText.length == 0 && self.showingResults) {
        self.showingResults = NO;
        [self.rows removeAllObjects];
        [self.tableView reloadData];
        [self updateNavigationItems];
    }
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [self performSearchWithKeyword:searchBar.text];
}

- (void)populateWithResponse:(NSDictionary *)resp {
    NSArray *items = ACArrayValue(resp, @"f1_pb");
    if (items.count == 0) {
        items = ACArrayValue(resp, @"data");
    }
    [self.rows removeAllObjects];
    for (id obj in items) {
        if ([obj isKindOfClass:[NSDictionary class]]) {
            [self.rows addObject:obj];
        }
    }
    [self.tableView reloadData];
    if (self.rows.count == 0) {
        ACShowAlert(@"无结果", @"没找到相关番剧");
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (!self.showingResults) {
        return (NSInteger)[ACLocalStore shared].searchHistory.count;
    }
    return (NSInteger)self.rows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!self.showingResults) {
        return [ACLocalStore shared].searchHistory.count > 0 ? @"搜索历史" : nil;
    }
    return nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.showingResults) {
        return 44.0;
    }
    return [ACListCell preferredHeight];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return !self.showingResults;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.showingResults && editingStyle == UITableViewCellEditingStyleDelete) {
        [[ACLocalStore shared] removeSearchKeywordAtIndex:(NSUInteger)indexPath.row];
        [tableView reloadData];
        [self updateNavigationItems];
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.showingResults) {
        static NSString *histID = @"ACSearchHistoryCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:histID];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:histID];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        NSArray *hist = [ACLocalStore shared].searchHistory;
        cell.textLabel.text = (indexPath.row < (NSInteger)hist.count) ? hist[(NSUInteger)indexPath.row] : @"";
        return cell;
    }

    static NSString *cellID = @"ACSearchCell";
    ACListCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[ACListCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cellID];
    }

    NSDictionary *item = self.rows[(NSUInteger)indexPath.row];
    NSString *title = ACStringValue(item, @"f2");
    if (title.length == 0) title = ACStringValue(item, @"title");
    cell.titleLabel.text = title;

    NSString *bidStr = ACStringValue(item, @"f1");
    NSString *curEp = ACStringValue(item, @"f3");
    NSString *totEp = ACStringValue(item, @"f4");
    NSString *meta = ACStringValue(item, @"f8");
    if (meta.length > 0) {
        cell.subtitleLabel.text = [NSString stringWithFormat:@"ID %@ · %@/%@ 集 · %@", bidStr, curEp, totEp, meta];
    } else {
        cell.subtitleLabel.text = [NSString stringWithFormat:@"ID %@ · %@/%@ 集", bidStr, curEp, totEp];
    }

    NSString *imgURL = ACStringValue(item, @"f7");
    if (!ACIsImageURL(imgURL)) imgURL = ACStringValue(item, @"f6");
    if (!ACIsImageURL(imgURL)) imgURL = ACStringValue(item, @"image");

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

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.showingResults) {
        NSArray *hist = [ACLocalStore shared].searchHistory;
        if (indexPath.row < (NSInteger)hist.count) {
            [self performSearchWithKeyword:hist[(NSUInteger)indexPath.row]];
        }
        return;
    }

    NSDictionary *item = self.rows[(NSUInteger)indexPath.row];
    NSInteger bid = [ACStringValue(item, @"f1") integerValue];
    if (bid <= 0) {
        ACShowAlert(@"提示", @"此条目无番剧ID");
        return;
    }
    ACBangumiDetailViewController *vc = [[ACBangumiDetailViewController alloc] initWithBid:bid];
    [self.navigationController pushViewController:vc animated:YES];
}

@end
