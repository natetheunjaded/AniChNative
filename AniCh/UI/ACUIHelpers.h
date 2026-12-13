#import <UIKit/UIKit.h>

BOOL ACIsPad(void);
void ACShowAlert(NSString *title, NSString *message);
UIImage *ACTabIconSettings(void);

@interface ACListCell : UITableViewCell
@property (nonatomic, strong, readonly) UIImageView *coverView;
@property (nonatomic, strong, readonly) UILabel *titleLabel;
@property (nonatomic, strong, readonly) UILabel *subtitleLabel;
@property (nonatomic, copy) NSString *representedImageURL;
+ (CGFloat)preferredHeight;
@end

@interface ACIntroCell : UITableViewCell
@property (nonatomic, strong, readonly) UIImageView *coverView;
@property (nonatomic, strong, readonly) UILabel *titleLabel;
@property (nonatomic, strong, readonly) UILabel *overviewLabel;
@property (nonatomic, copy) NSString *representedImageURL;
+ (CGFloat)heightForTitle:(NSString *)title overview:(NSString *)overview width:(CGFloat)width;
@end
