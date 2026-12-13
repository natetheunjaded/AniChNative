#import "ACListViewController.h"
#import "ACAPI.h"
#import "ACProtobuf.h"
#import "ACUIHelpers.h"

@interface ACListViewController ()
@property (nonatomic, assign) ACListMode mode;
@property (nonatomic, assign) NSInteger bid;
@property (nonatomic, strong) NSMutableArray *rows;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation ACListViewController

- (instancetype)initWithMode:(ACListMode)mode bid:(NSInteger)bid {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _mode = mode;
        _bid = bid;
        _rows = [NSMutableArray array];
        self.title = (mode == ACListModeCharacters) ? @"角色" : @"制作";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.spinner.hidesWhenStopped = YES;
    self.spinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                                    UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:self.spinner];

    [self loadData];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.spinner.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
}

- (void)loadData {
    [self.spinner startAnimating];
    __weak typeof(self) weakSelf = self;
    ACAPICallback cb = ^(NSDictionary *result, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf.spinner stopAnimating];
        if (error) {
            ACShowAlert(@"错误", error.localizedDescription);
            return;
        }
        NSArray *items = ACArrayValue(result, @"f1_pb");
        [strongSelf.rows removeAllObjects];
        for (id obj in items) {
            if ([obj isKindOfClass:[NSDictionary class]]) {
                [strongSelf.rows addObject:obj];
            }
        }
        [strongSelf.tableView reloadData];
    };

    if (self.mode == ACListModeCharacters) {
        [[ACAPI shared] fetchBangumiCharacters:self.bid completion:cb];
    } else {
        [[ACAPI shared] fetchBangumiPersons:self.bid completion:cb];
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.rows.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return [ACListCell preferredHeight];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"ACInfoListCell";
    ACListCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[ACListCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cellID];
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }

    NSDictionary *item = self.rows[(NSUInteger)indexPath.row];
    NSString *title = nil;
    NSString *sub = nil;
    NSString *imgURL = nil;

    if (self.mode == ACListModeCharacters) {
        // Characters: f3 = name, f2 = role, f4 = avatar
        title = ACStringValue(item, @"f3");
        sub = ACStringValue(item, @"f2");
        imgURL = ACStringValue(item, @"f4");
    } else {
        // Persons: f2 = name, f4 = jobs, f3 = avatar
        title = ACStringValue(item, @"f2");
        sub = ACStringValue(item, @"f4");
        imgURL = ACStringValue(item, @"f3");
    }
    if (!ACIsImageURL(imgURL)) {
        NSString *alt = ACStringValue(item, @"f7");
        if (ACIsImageURL(alt)) imgURL = alt;
    }

    cell.titleLabel.text = title;
    cell.subtitleLabel.text = sub;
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

@end
