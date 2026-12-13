#import "ACSettingsViewController.h"
#import "ACAPI.h"
#import "ACDownloadManager.h"
#import "ACUIHelpers.h"
#import "ACDownloadListViewController.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@interface ACSettingsViewController () <UIAlertViewDelegate, UIActionSheetDelegate>
@property (nonatomic, strong) NSArray *rowTitles;
@end

@implementation ACSettingsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        self.title = @"设置";
        _rowTitles = @[@"账号", @"缓存管理", @"修改 API 地址", @"播放器模式", @"播放倍速", @"关于"];
    }
    return self;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.rowTitles.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellID = @"ACSettingsCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:cellID];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }

    cell.textLabel.text = self.rowTitles[(NSUInteger)indexPath.row];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];

    switch (indexPath.row) {
        case 0:
            cell.detailTextLabel.text = ([ACAPI shared].token.length > 0) ? @"已登录" : @"未登录";
            break;
        case 1:
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu 个任务", (unsigned long)[ACDownloadManager shared].tasks.count];
            break;
        case 2:
            cell.detailTextLabel.text = [ACAPI shared].baseURL;
            break;
        case 3: {
            NSString *mode = [ud stringForKey:ACDefaultsPlayModeKey];
            cell.detailTextLabel.text = [mode isEqualToString:@"AVF"] ? @"AVPlayer" : @"MPMoviePlayer";
            break;
        }
        case 4: {
            float spd = [ud floatForKey:ACDefaultsPlaySpeedKey];
            if (spd <= 0.0f) spd = 1.0f;
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%.2gx", spd];
            break;
        }
        case 5:
            cell.detailTextLabel.text = @"v1.1";
            break;
        default:
            cell.detailTextLabel.text = @"";
            break;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    switch (indexPath.row) {
        case 0:
            if ([ACAPI shared].token.length > 0) {
                UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"账号"
                                                                   delegate:self
                                                          cancelButtonTitle:@"取消"
                                                     destructiveButtonTitle:@"退出登录"
                                                          otherButtonTitles:nil];
                sheet.tag = 1;
                [sheet showInView:self.view];
            } else {
                [self showLoginAlert];
            }
            break;
        case 1: {
            ACDownloadListViewController *vc = [[ACDownloadListViewController alloc] init];
            [self.navigationController pushViewController:vc animated:YES];
            break;
        }
        case 2:
            [self showEditAPIAlert];
            break;
        case 3: {
            UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"播放器"
                                                               delegate:self
                                                      cancelButtonTitle:@"取消"
                                                 destructiveButtonTitle:nil
                                                      otherButtonTitles:@"MPMoviePlayer（默认）", @"AVPlayer", nil];
            sheet.tag = 2;
            [sheet showInView:self.view];
            break;
        }
        case 4: {
            UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"倍速"
                                                               delegate:self
                                                      cancelButtonTitle:@"取消"
                                                 destructiveButtonTitle:nil
                                                      otherButtonTitles:@"0.5x", @"0.75x", @"1.0x", @"1.25x", @"1.5x", @"2.0x", nil];
            sheet.tag = 3;
            [sheet showInView:self.view];
            break;
        }
        case 5:
            ACShowAlert(@"关于", @"AniCh Native v1.1\n原生 UIKit 重构版 (iOS 7.0+)");
            break;
    }
}

#pragma mark - Dialogs

- (void)showEditAPIAlert {
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"修改 API"
                                                 message:@"输入完整地址（含 https://）"
                                                delegate:self
                                       cancelButtonTitle:@"取消"
                                       otherButtonTitles:@"保存", nil];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    [av textFieldAtIndex:0].text = [ACAPI shared].baseURL;
    av.tag = 10;
    [av show];
}

- (void)showLoginAlert {
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"登录"
                                                 message:@"用户名+密码"
                                                delegate:self
                                       cancelButtonTitle:@"取消"
                                       otherButtonTitles:@"确定", nil];
    av.alertViewStyle = UIAlertViewStyleLoginAndPasswordInput;
    av.tag = 11;
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == alertView.cancelButtonIndex) return;
    if (alertView.tag == 10) {
        NSString *url = [[alertView textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (url.length > 0) {
            [ACAPI shared].baseURL = url;
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            [ud setObject:url forKey:ACDefaultsBaseURLKey];
            [ud synchronize];
            [self.tableView reloadData];
            ACShowAlert(@"成功", @"已更新 API 地址");
        }
    } else if (alertView.tag == 11) {
        NSString *user = [alertView textFieldAtIndex:0].text ?: @"";
        NSString *pwd = [alertView textFieldAtIndex:1].text ?: @"";
        if (user.length == 0 || pwd.length == 0) return;
        __weak typeof(self) weakSelf = self;
        [[ACAPI shared] loginWithUsername:user password:pwd completion:^(NSDictionary *result, NSError *error) {
            if (error || [ACAPI shared].token.length == 0) {
                ACShowAlert(@"登录失败", error.localizedDescription ?: @"请检查用户名或密码");
            } else {
                [weakSelf.tableView reloadData];
                ACShowAlert(@"登录", @"成功");
            }
        }];
    }
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];

    if (actionSheet.tag == 1 && buttonIndex == actionSheet.destructiveButtonIndex) {
        [[ACAPI shared] logout];
        [self.tableView reloadData];
    } else if (actionSheet.tag == 2) {
        NSInteger idx = buttonIndex - actionSheet.firstOtherButtonIndex;
        [ud setObject:(idx == 1 ? @"AVF" : @"MP") forKey:ACDefaultsPlayModeKey];
        [ud synchronize];
        [self.tableView reloadData];
    } else if (actionSheet.tag == 3) {
        static const float speeds[] = {0.5f, 0.75f, 1.0f, 1.25f, 1.5f, 2.0f};
        NSInteger idx = buttonIndex - actionSheet.firstOtherButtonIndex;
        if (idx >= 0 && idx < 6) {
            [ud setFloat:speeds[idx] forKey:ACDefaultsPlaySpeedKey];
            [ud synchronize];
            [self.tableView reloadData];
        }
    }
}

@end

#pragma clang diagnostic pop
