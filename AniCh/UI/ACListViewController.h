#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, ACListMode) {
    ACListModeCharacters = 0,
    ACListModePersons = 1
};

@interface ACListViewController : UITableViewController
- (instancetype)initWithMode:(ACListMode)mode bid:(NSInteger)bid;
@end
