#import "ACUIHelpers.h"
#import <QuartzCore/QuartzCore.h>

BOOL ACIsPad(void) {
    return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad;
}

void ACShowAlert(NSString *title, NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        UIAlertView *av = [[UIAlertView alloc] initWithTitle:title
                                                     message:message
                                                    delegate:nil
                                           cancelButtonTitle:@"确定"
                                           otherButtonTitles:nil];
        [av show];
#pragma clang diagnostic pop
    });
}

UIImage *ACTabIconSettings(void) {
    CGSize size = CGSizeMake(25.0, 25.0);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor blackColor] setStroke];
    CGContextSetLineWidth(ctx, 1.8);

    CGFloat cx = size.width * 0.5;
    CGFloat cy = size.height * 0.5;
    // Minimal native gear outline
    CGContextAddArc(ctx, cx, cy, 4.0, 0, (CGFloat)(M_PI * 2.0), 0);
    CGContextStrokePath(ctx);

    CGContextAddArc(ctx, cx, cy, 8.2, 0, (CGFloat)(M_PI * 2.0), 0);
    CGContextStrokePath(ctx);

    for (int i = 0; i < 8; i++) {
        CGFloat angle = (CGFloat)(i * M_PI / 4.0);
        CGFloat x1 = cx + cosf(angle) * 8.2f;
        CGFloat y1 = cy + sinf(angle) * 8.2f;
        CGFloat x2 = cx + cosf(angle) * 11.0f;
        CGFloat y2 = cy + sinf(angle) * 11.0f;
        CGContextMoveToPoint(ctx, x1, y1);
        CGContextAddLineToPoint(ctx, x2, y2);
        CGContextStrokePath(ctx);
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

#pragma mark - ACListCell

@interface ACListCell ()
@property (nonatomic, strong, readwrite) UIImageView *coverView;
@property (nonatomic, strong, readwrite) UILabel *titleLabel;
@property (nonatomic, strong, readwrite) UILabel *subtitleLabel;
@end

@implementation ACListCell

+ (CGFloat)preferredHeight {
    return ACIsPad() ? 96.0 : 84.0;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier];
    if (self) {
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

        _coverView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = [UIColor colorWithWhite:0.93 alpha:1.0];
        [self.contentView addSubview:_coverView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont boldSystemFontOfSize:ACIsPad() ? 17.0 : 15.0];
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.numberOfLines = 2;
        [self.contentView addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _subtitleLabel.font = [UIFont systemFontOfSize:ACIsPad() ? 14.0 : 12.0];
        _subtitleLabel.textColor = [UIColor grayColor];
        _subtitleLabel.numberOfLines = 2;
        [self.contentView addSubview:_subtitleLabel];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.representedImageURL = nil;
    self.coverView.image = nil;
    self.titleLabel.text = nil;
    self.subtitleLabel.text = nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.contentView.bounds);
    CGFloat h = CGRectGetHeight(self.contentView.bounds);
    CGFloat pad = ACIsPad() ? 14.0 : 10.0;
    CGFloat imgH = MAX(40.0, h - pad * 2.0);
    CGFloat imgW = floor(imgH * 0.72);

    self.coverView.frame = CGRectMake(pad, pad, imgW, imgH);

    CGFloat tx = CGRectGetMaxX(self.coverView.frame) + 12.0;
    CGFloat tw = MAX(40.0, w - tx - 8.0);
    CGFloat titleH = floor(imgH * 0.56);
    self.titleLabel.frame = CGRectMake(tx, pad, tw, titleH);
    self.subtitleLabel.frame = CGRectMake(tx, CGRectGetMaxY(self.titleLabel.frame) + 2.0, tw, imgH - titleH - 2.0);
}

@end

#pragma mark - ACIntroCell

@interface ACIntroCell ()
@property (nonatomic, strong, readwrite) UIImageView *coverView;
@property (nonatomic, strong, readwrite) UILabel *titleLabel;
@property (nonatomic, strong, readwrite) UILabel *overviewLabel;
@end

@implementation ACIntroCell

+ (CGFloat)coverWidth {
    return ACIsPad() ? 120.0 : 96.0;
}

+ (CGFloat)coverHeight {
    return ACIsPad() ? 168.0 : 134.0;
}

+ (CGFloat)heightForTitle:(NSString *)title overview:(NSString *)overview width:(CGFloat)width {
    CGFloat pad = ACIsPad() ? 16.0 : 12.0;
    CGFloat coverW = [self coverWidth];
    CGFloat coverH = [self coverHeight];
    CGFloat textX = pad + coverW + 12.0;
    CGFloat textW = MAX(100.0, width - textX - pad);

    UIFont *titleFont = [UIFont boldSystemFontOfSize:ACIsPad() ? 19.0 : 16.0];
    UIFont *ovFont = [UIFont systemFontOfSize:ACIsPad() ? 14.0 : 13.0];

    CGRect tRect = [(title ?: @"") boundingRectWithSize:CGSizeMake(textW, 80.0)
                                                options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                             attributes:@{NSFontAttributeName: titleFont}
                                                context:nil];
    CGFloat fullW = MAX(120.0, width - pad * 2.0);
    CGRect oRect = [(overview ?: @"") boundingRectWithSize:CGSizeMake(fullW, 600.0)
                                                   options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                                attributes:@{NSFontAttributeName: ovFont}
                                                   context:nil];

    CGFloat topBlock = MAX(coverH, ceil(CGRectGetHeight(tRect)) + 16.0);
    CGFloat ovHeight = overview.length > 0 ? (ceil(CGRectGetHeight(oRect)) + 12.0) : 0.0;
    return pad + topBlock + ovHeight + pad;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _coverView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.userInteractionEnabled = YES;
        _coverView.backgroundColor = [UIColor colorWithWhite:0.93 alpha:1.0];
        [self.contentView addSubview:_coverView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont boldSystemFontOfSize:ACIsPad() ? 19.0 : 16.0];
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.numberOfLines = 4;
        [self.contentView addSubview:_titleLabel];

        _overviewLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _overviewLabel.font = [UIFont systemFontOfSize:ACIsPad() ? 14.0 : 13.0];
        _overviewLabel.textColor = [UIColor darkGrayColor];
        _overviewLabel.numberOfLines = 0;
        [self.contentView addSubview:_overviewLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.contentView.bounds);
    CGFloat pad = ACIsPad() ? 16.0 : 12.0;
    CGFloat coverW = [ACIntroCell coverWidth];
    CGFloat coverH = [ACIntroCell coverHeight];

    self.coverView.frame = CGRectMake(pad, pad, coverW, coverH);

    CGFloat tx = CGRectGetMaxX(self.coverView.frame) + 12.0;
    CGFloat tw = MAX(80.0, w - tx - pad);
    CGSize titleFit = [self.titleLabel sizeThatFits:CGSizeMake(tw, coverH)];
    self.titleLabel.frame = CGRectMake(tx, pad, tw, MIN(coverH, ceil(titleFit.height)));

    CGFloat oy = CGRectGetMaxY(self.coverView.frame) + 10.0;
    CGFloat ow = MAX(100.0, w - pad * 2.0);
    CGFloat oh = MAX(0.0, CGRectGetHeight(self.contentView.bounds) - oy - pad);
    self.overviewLabel.frame = CGRectMake(pad, oy, ow, oh);
}

@end
