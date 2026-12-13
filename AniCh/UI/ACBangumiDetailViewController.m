#import "ACBangumiDetailViewController.h"
#import "ACAPI.h"
#import "ACProtobuf.h"
#import "ACDownloadManager.h"
#import "ACLocalStore.h"
#import "ACUIHelpers.h"
#import "ACEpisodeViewController.h"
#import "ACListViewController.h"
#import "ACVodViewController.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface ACBangumiDetailViewController () <UIAlertViewDelegate, UIActionSheetDelegate>
@property (nonatomic, assign) NSInteger bid;
@property (nonatomic, strong) NSDictionary *detail;
@property (nonatomic, strong) NSArray *actionRows;
@end

@implementation ACBangumiDetailViewController

- (instancetype)initWithBid:(NSInteger)bid {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _bid = bid;
        self.title = @"番剧详情";
        _actionRows = @[@"播放", @"缓存指定集", @"本地收藏", @"云端收藏", @"角色", @"制作"];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self updateFavoriteBarButton];
    [self loadDetail];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self updateFavoriteBarButton];
    [self.tableView reloadData];
}

- (void)updateFavoriteBarButton {
    BOOL fav = [[ACLocalStore shared] isFavoriteBid:self.bid];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:(fav ? @"已收藏" : @"收藏")
                                                                              style:(fav ? UIBarButtonItemStyleDone : UIBarButtonItemStylePlain)
                                                                             target:self
                                                                             action:@selector(toggleLocalFavorite)];
}

- (void)toggleLocalFavorite {
    NSString *bTitle = ACStringValue(self.detail, @"title");
    NSString *cover = ACStringValue(self.detail, @"image");
    NSString *airdate = ACStringValue(self.detail, @"airdate");
    [[ACLocalStore shared] toggleFavoriteBid:self.bid title:bTitle cover:cover meta:airdate];
    [self updateFavoriteBarButton];
    [self.tableView reloadData];
}

- (void)loadDetail {
    __weak typeof(self) weakSelf = self;
    [[ACAPI shared] fetchBangumiDetail:self.bid completion:^(NSDictionary *result, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (error) {
            ACShowAlert(@"错误", error.localizedDescription);
            return;
        }
        strongSelf.detail = result ?: @{};
        NSString *t = ACStringValue(strongSelf.detail, @"title");
        if (t.length > 0) {
            strongSelf.title = t;
        }
        [strongSelf.tableView reloadData];
    }];
}

#pragma mark - Cover Long Press

- (void)onLongPressCover:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    UIImageView *iv = [gr.view isKindOfClass:[UIImageView class]] ? (UIImageView *)gr.view : nil;
    if (!iv.image) {
        ACShowAlert(@"提示", @"图片未加载完成");
        return;
    }
    UIImageWriteToSavedPhotosAlbum(iv.image, self, @selector(image:didFinishSavingWithError:contextInfo:), NULL);
}

- (void)image:(UIImage *)image didFinishSavingWithError:(NSError *)error contextInfo:(void *)contextInfo {
    if (error) {
        ACShowAlert(@"保存封面", error.localizedDescription);
    } else {
        ACShowAlert(@"保存封面", @"已保存到相册");
    }
}

#pragma mark - Cache Specified Episode

- (void)promptCacheEpisode {
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"缓存指定集"
                                                 message:@"输入集数（如 1、3、5）"
                                                delegate:self
                                       cancelButtonTitle:@"取消"
                                       otherButtonTitles:@"缓存", nil];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    av.tag = 101;
    UITextField *tf = [av textFieldAtIndex:0];
    tf.keyboardType = UIKeyboardTypeNumberPad;
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView.tag != 101 || buttonIndex == alertView.cancelButtonIndex) return;
    NSString *input = [[alertView textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSInteger ep = [input integerValue];
    if (ep <= 0) {
        ACShowAlert(@"提示", @"无效集数");
        return;
    }
    NSString *bTitle = ACStringValue(self.detail, @"title");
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
        NSString *taskTitle = bTitle.length > 0
            ? [NSString stringWithFormat:@"%@ 第%ld集", bTitle, (long)ep]
            : [NSString stringWithFormat:@"[%ld] 第%ld集", (long)self.bid, (long)ep];
        [[ACDownloadManager shared] addTaskWithURL:url title:taskTitle bid:self.bid ep:ep];
        ACShowAlert(@"已加入缓存", @"请到 设置 → 缓存管理 查看");
    }];
}

#pragma mark - Cloud Collect Action Sheet

- (void)showCollectSheetWithStatus:(NSDictionary *)status {
    NSString *title = @"选择操作";
    if ([status isKindOfClass:[NSDictionary class]] && status.count > 0) {
        NSString *st = ACStringValue(status, @"status");
        if (st.length > 0) {
            title = [NSString stringWithFormat:@"选择操作（当前：%@）", st];
        }
    }
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:title
                                                       delegate:self
                                              cancelButtonTitle:@"取消"
                                         destructiveButtonTitle:nil
                                              otherButtonTitles:@"收藏", @"想追", @"看过", @"取消收藏", nil];
    sheet.tag = 201;
    [sheet showInView:self.view];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (actionSheet.tag != 201 || buttonIndex == actionSheet.cancelButtonIndex) return;
    NSInteger idx = buttonIndex - actionSheet.firstOtherButtonIndex;
    ACAPICallback done = ^(NSDictionary *result, NSError *error) {
        if (error) {
            ACShowAlert(@"错误", error.localizedDescription);
        } else {
            ACShowAlert(@"提示", @"操作成功");
        }
    };
    if (idx == 0) {
        [[ACAPI shared] collectBangumi:self.bid type:@"collect" completion:done];
    } else if (idx == 1) {
        [[ACAPI shared] collectBangumi:self.bid type:@"wish" completion:done];
    } else if (idx == 2) {
        [[ACAPI shared] collectBangumi:self.bid type:@"watched" completion:done];
    } else if (idx == 3) {
        [[ACAPI shared] cancelCollectBangumi:self.bid completion:done];
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSArray *)currentActionKeys {
    NSMutableArray *keys = [NSMutableArray array];
    if ([[ACLocalStore shared] watchRecordForBid:self.bid]) {
        [keys addObject:@"resume"];
    }
    [keys addObjectsFromArray:@[@"episodes", @"cache", @"localFav", @"cloudFav", @"chars", @"persons"]];
    return keys;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (section == 0) ? 1 : (NSInteger)[self currentActionKeys].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return (section == 0) ? @"简介（长按封面保存到相册）" : @"操作";
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        NSString *t = ACStringValue(self.detail, @"title");
        NSString *ov = ACStringValue(self.detail, @"overview");
        return [ACIntroCell heightForTitle:t overview:ov width:CGRectGetWidth(tableView.bounds)];
    }
    return 44.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        static NSString *introID = @"ACIntroCell";
        ACIntroCell *cell = [tableView dequeueReusableCellWithIdentifier:introID];
        if (!cell) {
            cell = [[ACIntroCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:introID];
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onLongPressCover:)];
            [cell.coverView addGestureRecognizer:lp];
        }
        cell.titleLabel.text = ACStringValue(self.detail, @"title");
        cell.overviewLabel.text = ACStringValue(self.detail, @"overview");
        NSString *imgURL = ACStringValue(self.detail, @"image");
        cell.representedImageURL = imgURL;
        if (ACIsImageURL(imgURL)) {
            [[ACAPI shared] loadImageFromURL:imgURL completion:^(UIImage *image) {
                if ([cell.representedImageURL isEqualToString:imgURL]) {
                    cell.coverView.image = image;
                }
            }];
        } else {
            cell.coverView.image = nil;
        }
        return cell;
    }

    static NSString *actID = @"ACActionCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:actID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:actID];
    }
    NSString *key = [self currentActionKeys][(NSUInteger)indexPath.row];
    cell.textLabel.textColor = [UIColor blackColor];
    cell.detailTextLabel.text = @"";
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

    if ([key isEqualToString:@"resume"]) {
        NSDictionary *watch = [[ACLocalStore shared] watchRecordForBid:self.bid];
        NSInteger ep = [watch[@"episode"] integerValue];
        double pos = [[ACLocalStore shared] savedPositionForBid:self.bid episode:ep];
        cell.textLabel.text = @"继续播放";
        cell.textLabel.textColor = self.view.tintColor;
        cell.detailTextLabel.text = pos >= 3.0
            ? [NSString stringWithFormat:@"第%ld集 · %@", (long)ep, ACFormatDuration(pos)]
            : [NSString stringWithFormat:@"第%ld集", (long)ep];
    } else if ([key isEqualToString:@"episodes"]) {
        cell.textLabel.text = @"选集播放";
        NSDictionary *watch = [[ACLocalStore shared] watchRecordForBid:self.bid];
        if (watch) {
            cell.detailTextLabel.text = [NSString stringWithFormat:@"上次看到 第%ld集", (long)[watch[@"episode"] integerValue]];
        }
    } else if ([key isEqualToString:@"cache"]) {
        cell.textLabel.text = @"缓存指定集";
    } else if ([key isEqualToString:@"localFav"]) {
        BOOL fav = [[ACLocalStore shared] isFavoriteBid:self.bid];
        cell.textLabel.text = @"本地收藏";
        cell.detailTextLabel.text = fav ? @"已收藏" : @"未收藏";
        cell.accessoryType = fav ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else if ([key isEqualToString:@"cloudFav"]) {
        cell.textLabel.text = @"云端收藏";
    } else if ([key isEqualToString:@"chars"]) {
        cell.textLabel.text = @"角色";
    } else if ([key isEqualToString:@"persons"]) {
        cell.textLabel.text = @"制作";
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;

    NSString *key = [self currentActionKeys][(NSUInteger)indexPath.row];
    if ([key isEqualToString:@"resume"]) {
        NSDictionary *watch = [[ACLocalStore shared] watchRecordForBid:self.bid];
        NSInteger ep = [watch[@"episode"] integerValue];
        if (ep > 0) {
            NSString *bTitle = ACStringValue(self.detail, @"title");
            if (bTitle.length == 0) bTitle = ACStringValue(watch, @"title");
            NSString *cover = ACStringValue(self.detail, @"image");
            if (cover.length == 0) cover = ACStringValue(watch, @"cover");
            [ACVodViewController presentPlayerFrom:self
                                               bid:self.bid
                                           episode:ep
                                      bangumiTitle:bTitle
                                             cover:cover
                                      episodeTitle:ACStringValue(watch, @"episodeTitle")];
        }
    } else if ([key isEqualToString:@"episodes"]) {
        NSString *bTitle = ACStringValue(self.detail, @"title");
        NSString *cover = ACStringValue(self.detail, @"image");
        ACEpisodeViewController *vc = [[ACEpisodeViewController alloc] initWithBid:self.bid bangumiTitle:bTitle coverURL:cover];
        [self.navigationController pushViewController:vc animated:YES];
    } else if ([key isEqualToString:@"cache"]) {
        [self promptCacheEpisode];
    } else if ([key isEqualToString:@"localFav"]) {
        [self toggleLocalFavorite];
    } else if ([key isEqualToString:@"cloudFav"]) {
        __weak typeof(self) weakSelf = self;
        [[ACAPI shared] fetchCollectStatus:self.bid completion:^(NSDictionary *result, NSError *error) {
            [weakSelf showCollectSheetWithStatus:result];
        }];
    } else if ([key isEqualToString:@"chars"]) {
        ACListViewController *vc = [[ACListViewController alloc] initWithMode:ACListModeCharacters bid:self.bid];
        [self.navigationController pushViewController:vc animated:YES];
    } else if ([key isEqualToString:@"persons"]) {
        ACListViewController *vc = [[ACListViewController alloc] initWithMode:ACListModePersons bid:self.bid];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

@end

#pragma clang diagnostic pop
