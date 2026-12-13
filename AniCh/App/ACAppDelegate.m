#import "ACAppDelegate.h"
#import "ACSearchViewController.h"
#import "ACFavoritesViewController.h"
#import "ACHistoryViewController.h"
#import "ACSettingsViewController.h"
#import "ACUIHelpers.h"
#import "ACDownloadManager.h"
#import "ACLocalStore.h"

@interface ACRootTabBarController : UITabBarController
@end

@implementation ACRootTabBarController

- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    // Keep main navigation portrait on iPhone so dismissing the landscape player always snaps cleanly back to portrait.
    return ACIsPad() ? UIInterfaceOrientationMaskAll : UIInterfaceOrientationMaskPortrait;
}

@end

@implementation ACAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [ACLocalStore shared];
    [ACDownloadManager shared];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [UIColor whiteColor];

    ACSearchViewController *searchVC = [[ACSearchViewController alloc] init];
    UINavigationController *searchNav = [[UINavigationController alloc] initWithRootViewController:searchVC];
    searchNav.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemSearch tag:0];

    ACFavoritesViewController *favVC = [[ACFavoritesViewController alloc] init];
    UINavigationController *favNav = [[UINavigationController alloc] initWithRootViewController:favVC];
    favNav.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemFavorites tag:1];

    ACHistoryViewController *histVC = [[ACHistoryViewController alloc] init];
    UINavigationController *histNav = [[UINavigationController alloc] initWithRootViewController:histVC];
    histNav.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemHistory tag:2];

    ACSettingsViewController *settingsVC = [[ACSettingsViewController alloc] init];
    UINavigationController *settingsNav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
    settingsNav.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"设置" image:ACTabIconSettings() tag:3];

    ACRootTabBarController *tabBar = [[ACRootTabBarController alloc] init];
    tabBar.viewControllers = @[searchNav, favNav, histNav, settingsNav];

    self.window.rootViewController = tabBar;
    [self.window makeKeyAndVisible];
    return YES;
}

@end
