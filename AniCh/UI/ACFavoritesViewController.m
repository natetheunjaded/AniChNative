#import "ACFavoritesViewController.h"
#import "ACLocalStore.h"
#import "ACAPI.h"
#import "ACProtobuf.h"
#import "ACUIHelpers.h"
#import "ACBangumiDetailViewController.h"

@implementation ACFavoritesViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        self.title = @"本地收藏";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    self.navigationItem.rightBarButtonItem = self.editButtonItem;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reloadFavorites)
                                                 name:ACLocalStoreDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadFavorites];
}

- (void)reloadFavorites {
    [self.tableView reloadData];
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[ACLocalStore shared].favorites.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return [ACListCell preferredHeight];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"ACFavoriteCell";
    ACListCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[ACListCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cellID];
    }

    NSArray *favs = [ACLocalStore shared].favorites;
    NSDictionary *item = favs[(NSUInteger)indexPath.row];
    NSInteger bid = [item[@"bid"] integerValue];
    cell.titleLabel.text = ACStringValue(item, @"title");

    NSDictionary *watch = [[ACLocalStore shared] watchRecordForBid:bid];
    NSString *meta = ACStringValue(item, @"meta");
    if (watch) {
        NSInteger ep = [watch[@"episode"] integerValue];
        cell.subtitleLabel.text = meta.length > 0
            ? [NSString stringWithFormat:@"看到 第%ld集 · %@", (long)ep, meta]
            : [NSString stringWithFormat:@"看到 第%ld集", (long)ep];
    } else {
        cell.subtitleLabel.text = meta.length > 0 ? meta : [NSString stringWithFormat:@"ID %ld", (long)bid];
    }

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
        [[ACLocalStore shared] removeFavoriteAtIndex:(NSUInteger)indexPath.row];
        [tableView reloadData];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray *favs = [ACLocalStore shared].favorites;
    if (indexPath.row >= (NSInteger)favs.count) return;
    NSInteger bid = [favs[(NSUInteger)indexPath.row][@"bid"] integerValue];
    if (bid <= 0) return;
    ACBangumiDetailViewController *vc = [[ACBangumiDetailViewController alloc] initWithBid:bid];
    [self.navigationController pushViewController:vc animated:YES];
}

@end
