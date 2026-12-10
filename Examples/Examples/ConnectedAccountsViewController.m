//
//  ConnectedAccountsViewController.m
//  Examples
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

#import "ConnectedAccountsViewController.h"
#import <AffirmSDK/AffirmSDK.h>
#import <WebKit/WebKit.h>
#import "MockMerchantBackend.h"

typedef NS_ENUM(NSInteger, ConnectedAccountsServer) {
    ConnectedAccountsServerLinked,
    ConnectedAccountsServerNotLinked,
    ConnectedAccountsServerTokenRejected,
    ConnectedAccountsServerManual,
};

@interface ConnectedAccountsViewController () <AffirmCheckoutDelegate>

@property (nonatomic, strong) MockMerchantBackend *backend;
@property (nonatomic, copy) NSString *originalPublicKey;
@property (nonatomic) AffirmEnvironment originalEnvironment;
@property (nonatomic, copy) NSString *originalLocale, *originalCountryCode, *originalCurrency;
@property (nonatomic, copy, nullable) NSString *originalMerchantName;

@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *stackView;
@property (nonatomic, strong) UITextField *publicKeyField;
@property (nonatomic, strong) UITextField *accountLinkingIdField;
@property (nonatomic, strong) UISegmentedControl *serverControl;
@property (nonatomic, strong) UIStackView *manualSection;
@property (nonatomic, strong) UILabel *codeChallengeLabel;
@property (nonatomic, strong) UITextField *sessionCodeField;
@property (nonatomic, strong) UILabel *errorLabel;
@property (nonatomic, strong) UILabel *logLabel;
@property (nonatomic, strong) NSDateFormatter *timeFormatter;

@end

@implementation ConnectedAccountsViewController

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil
{
    if (self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil]) {
        self.title = @"Connected Accounts";
        _backend = [MockMerchantBackend new];
        AffirmConfiguration *configuration = [AffirmConfiguration sharedInstance];
        _originalPublicKey = [configuration.publicKey copy];
        _originalEnvironment = configuration.environment;
        _originalLocale = [configuration.locale copy];
        _originalCountryCode = [configuration.countryCode copy];
        _originalCurrency = [configuration.currency copy];
        _originalMerchantName = [configuration.merchantName copy];
        _timeFormatter = [NSDateFormatter new];
        _timeFormatter.dateFormat = @"HH:mm:ss";
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                           target:self
                                                                                           action:@selector(close)];
    [self buildLayout];
    [self updateManualSection];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    if (self.isBeingDismissed || self.navigationController.isBeingDismissed) {
        [self.backend cancel];
        // Leave the rest of the example app with its configured merchant.
        [[AffirmConfiguration sharedInstance] configureWithPublicKey:self.originalPublicKey
                                                         environment:self.originalEnvironment
                                                              locale:self.originalLocale
                                                         countryCode:self.originalCountryCode
                                                            currency:self.originalCurrency
                                                        merchantName:self.originalMerchantName];
    }
}

- (void)close
{
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - Layout

- (void)buildLayout
{
    UIScrollView *scrollView = [UIScrollView new];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:scrollView];
    self.scrollView = scrollView;

    UIStackView *stackView = [UIStackView new];
    stackView.axis = UILayoutConstraintAxisVertical;
    stackView.spacing = 12;
    stackView.translatesAutoresizingMaskIntoConstraints = NO;
    [scrollView addSubview:stackView];
    self.stackView = stackView;

    UILayoutGuide *content = scrollView.contentLayoutGuide;
    UILayoutGuide *frame = scrollView.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scrollView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [stackView.topAnchor constraintEqualToAnchor:content.topAnchor constant:20],
        [stackView.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-20],
        [stackView.leadingAnchor constraintEqualToAnchor:frame.leadingAnchor constant:20],
        [stackView.trailingAnchor constraintEqualToAnchor:frame.trailingAnchor constant:-20],
    ]];

    NSString *environment = self.originalEnvironment == AffirmEnvironmentProduction ? @"Production" : @"Sandbox";
    [self addHeader:@"Merchant"
               note:[NSString stringWithFormat:@"Environment: %@. Use a US merchant enabled for Connected Accounts; checkout uses USD and a US address.", environment]
                 to:self.stackView];
    self.publicKeyField = [self addTextFieldWithPlaceholder:@"Merchant public key" identifier:@"ca-public-key" to:self.stackView];
    self.publicKeyField.text = self.originalPublicKey;
    self.accountLinkingIdField = [self addTextFieldWithPlaceholder:@"Account linking ID (your stable customer ID)" identifier:@"ca-account-linking-id" to:self.stackView];
    self.accountLinkingIdField.text = @"test-account-linking-id";

    [self addHeader:@"Merchant server"
               note:@"The mock server returns fake session codes that Affirm rejects, so checkout still asks the customer to sign in. To test acceleration, choose Manual and paste a real session code."
                 to:self.stackView];
    self.serverControl = [[UISegmentedControl alloc] initWithItems:@[@"Linked", @"Not linked", @"Token rejected", @"Manual"]];
    self.serverControl.selectedSegmentIndex = ConnectedAccountsServerLinked;
    self.serverControl.apportionsSegmentWidthsByContent = YES;
    [self.serverControl addTarget:self action:@selector(updateManualSection) forControlEvents:UIControlEventValueChanged];
    [self.stackView addArrangedSubview:self.serverControl];

    self.manualSection = [UIStackView new];
    self.manualSection.axis = UILayoutConstraintAxisVertical;
    self.manualSection.spacing = 8;
    [self addHeader:@"Manual"
               note:@"Get a code challenge and have your server exchange it for a session code (POST /api/pba/v1/oauth/session). Paste the code and start checkout within 60 seconds. The session code only works with this challenge, and only once."
                 to:self.manualSection];
    self.codeChallengeLabel = [self labelWithText:@"No code challenge yet" style:UIFontTextStyleFootnote];
    self.codeChallengeLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.codeChallengeLabel.accessibilityIdentifier = @"ca-code-challenge";
    [self.manualSection addArrangedSubview:self.codeChallengeLabel];
    UIStackView *challengeButtons = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self buttonWithTitle:@"Get code challenge" action:@selector(showCodeChallenge)],
        [self buttonWithTitle:@"Copy" action:@selector(copyCodeChallenge)],
    ]];
    challengeButtons.distribution = UIStackViewDistributionFillEqually;
    [self.manualSection addArrangedSubview:challengeButtons];
    self.sessionCodeField = [self addTextFieldWithPlaceholder:@"Session code" identifier:@"ca-session-code" to:self.manualSection];
    [self.stackView addArrangedSubview:self.manualSection];

    self.errorLabel = [self labelWithText:@"" style:UIFontTextStyleFootnote];
    self.errorLabel.textColor = [UIColor systemRedColor];
    self.errorLabel.hidden = YES;
    [self.stackView addArrangedSubview:self.errorLabel];
    [self.stackView addArrangedSubview:[self buttonWithTitle:@"Checkout" action:@selector(checkout)]];
    [self.stackView addArrangedSubview:[self buttonWithTitle:@"VCN checkout" action:@selector(vcnCheckout)]];

    [self addHeader:@"Sign out"
               note:@"Removes USER_ARI_SIGNED_COOKIE, session, and PARTITIONED_USER_SESSION so the next checkout is signed out. Use this between the first and second checkout in the Connected Accounts testing guide."
               to:self.stackView];
    [self.stackView addArrangedSubview:[self buttonWithTitle:@"Clear sessions & cookies" action:@selector(clearAffirmCookies)]];

    [self addHeader:@"Steps" note:@"In-app log of each step. Also printed to the Xcode console as [Connected Accounts]." to:self.stackView];
    [self.stackView addArrangedSubview:[self buttonWithTitle:@"Copy log" action:@selector(copyLog)]];
    self.logLabel = [self labelWithText:@"(empty)" style:UIFontTextStyleCaption1];
    self.logLabel.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.logLabel.textColor = [UIColor labelColor];
    self.logLabel.backgroundColor = [UIColor secondarySystemBackgroundColor];
    self.logLabel.accessibilityIdentifier = @"ca-log";
    [self.stackView addArrangedSubview:self.logLabel];
}

- (void)addHeader:(NSString *)title note:(NSString *)note to:(UIStackView *)stackView
{
    UILabel *titleLabel = [self labelWithText:title style:UIFontTextStyleHeadline];
    [stackView addArrangedSubview:titleLabel];
    [stackView setCustomSpacing:4 afterView:titleLabel];
    UILabel *noteLabel = [self labelWithText:note style:UIFontTextStyleFootnote];
    noteLabel.textColor = [UIColor secondaryLabelColor];
    [stackView addArrangedSubview:noteLabel];
}

- (UILabel *)labelWithText:(NSString *)text style:(UIFontTextStyle)style
{
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont preferredFontForTextStyle:style];
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    return label;
}

- (UITextField *)addTextFieldWithPlaceholder:(NSString *)placeholder identifier:(NSString *)identifier to:(UIStackView *)stackView
{
    UITextField *textField = [UITextField new];
    textField.borderStyle = UITextBorderStyleRoundedRect;
    textField.placeholder = placeholder;
    textField.accessibilityIdentifier = identifier;
    textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    textField.autocorrectionType = UITextAutocorrectionTypeNo;
    textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    [stackView addArrangedSubview:textField];
    return textField;
}

- (UIButton *)buttonWithTitle:(NSString *)title action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)updateManualSection
{
    self.manualSection.hidden = self.serverControl.selectedSegmentIndex != ConnectedAccountsServerManual;
}

#pragma mark - Log

- (void)log:(NSString *)message
{
    NSString *line = [NSString stringWithFormat:@"%@  %@", [self.timeFormatter stringFromDate:[NSDate date]], message];
    NSLog(@"[Connected Accounts] %@", message);
    if (self.logLabel.text.length == 0 || [self.logLabel.text isEqualToString:@"(empty)"]) {
        self.logLabel.text = line;
    } else {
        self.logLabel.text = [self.logLabel.text stringByAppendingFormat:@"\n%@", line];
    }
    [self.view layoutIfNeeded];
    CGRect rect = [self.logLabel convertRect:self.logLabel.bounds toView:self.scrollView];
    [self.scrollView scrollRectToVisible:CGRectInset(rect, 0, -20) animated:YES];
}

- (void)copyLog
{
    UIPasteboard.generalPasteboard.string = self.logLabel.text;
}

#pragma mark - Actions

- (void)showCodeChallenge
{
    [self applyMerchantFromFields];
    [AffirmPrepareAuth prepareAuthWithCompletion:^(AffirmPrepareAuthResult *result) {
        self.codeChallengeLabel.text = result.codeChallenge ?: @"No code challenge yet";
        [self log:result.codeChallenge ? [@"prepareAuth: code challenge " stringByAppendingString:result.codeChallenge] : @"prepareAuth: unavailable"];
    }];
}

- (void)copyCodeChallenge
{
    UIPasteboard.generalPasteboard.string = self.codeChallengeLabel.text;
}

- (NSString *)describeCookie:(NSHTTPCookie *)cookie
{
    return [NSString stringWithFormat:@"%@ domain=%@ path=%@", cookie.name, cookie.domain, cookie.path];
}

- (void)clearAffirmCookies
{
    // Testing guide: remove USER_ARI_SIGNED_COOKIE, session, and PARTITIONED_USER_SESSION so the user is not signed in.
    NSSet<NSString *> *names = [NSSet setWithObjects:@"USER_ARI_SIGNED_COOKIE", @"session", @"PARTITIONED_USER_SESSION", nil];
    NSMutableArray<NSString *> *removed = [NSMutableArray array];

    [self log:@"Clearing cookies USER_ARI_SIGNED_COOKIE, session, and PARTITIONED_USER_SESSION…"];
    for (NSHTTPCookie *cookie in NSHTTPCookieStorage.sharedHTTPCookieStorage.cookies) {
        if ([names containsObject:cookie.name]) {
            NSString *line = [self describeCookie:cookie];
            [NSHTTPCookieStorage.sharedHTTPCookieStorage deleteCookie:cookie];
            [removed addObject:[@"NSHTTPCookieStorage: " stringByAppendingString:line]];
            [self log:[@"Deleted " stringByAppendingString:removed.lastObject]];
        }
    }

    WKHTTPCookieStore *store = [WKWebsiteDataStore defaultDataStore].httpCookieStore;
    [store getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
        dispatch_group_t group = dispatch_group_create();
        for (NSHTTPCookie *cookie in cookies) {
            if (![names containsObject:cookie.name]) {
                continue;
            }
            NSString *line = [self describeCookie:cookie];
            dispatch_group_enter(group);
            [store deleteCookie:cookie completionHandler:^{
                dispatch_async(dispatch_get_main_queue(), ^{
                    [removed addObject:[@"WKHTTPCookieStore: " stringByAppendingString:line]];
                    [self log:[@"Deleted " stringByAppendingString:removed.lastObject]];
                    dispatch_group_leave(group);
                });
            }];
        }
        dispatch_group_notify(group, dispatch_get_main_queue(), ^{
            NSString *summary = removed.count > 0
                ? [removed componentsJoinedByString:@"\n"]
                : @"No USER_ARI_SIGNED_COOKIE, session, or PARTITIONED_USER_SESSION cookies were present.";
            [self log:removed.count > 0
                 ? [NSString stringWithFormat:@"Finished clearing cookies (%lu deleted)", (unsigned long)removed.count]
                 : @"Finished clearing cookies (none found)"];
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Cookies cleared"
                                                                           message:summary
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        });
    }];
}

- (void)checkout
{
    [self startWithVCN:NO];
}

- (void)vcnCheckout
{
    [self startWithVCN:YES];
}

- (void)showError:(nullable NSString *)message
{
    self.errorLabel.text = message;
    self.errorLabel.hidden = message == nil;
}

- (NSString *)trimmedTextOf:(UITextField *)textField
{
    return [textField.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (void)applyMerchantFromFields
{
    [[AffirmConfiguration sharedInstance] configureWithPublicKey:[self trimmedTextOf:self.publicKeyField]
                                                     environment:self.originalEnvironment
                                                          locale:@"en_US"
                                                     countryCode:@"USA"
                                                        currency:@"USD"
                                                    merchantName:self.originalMerchantName];
}

- (void)startWithVCN:(BOOL)useVCN
{
    NSString *publicKey = [self trimmedTextOf:self.publicKeyField];
    NSString *accountLinkingId = [self trimmedTextOf:self.accountLinkingIdField];
    NSString *manualSessionCode = [self trimmedTextOf:self.sessionCodeField];
    BOOL manual = self.serverControl.selectedSegmentIndex == ConnectedAccountsServerManual;
    if (publicKey.length == 0) {
        [self showError:@"Enter a public key"];
        return;
    }
    if (accountLinkingId.length == 0) {
        [self showError:@"Enter an account linking ID"];
        return;
    }
    if (manual && manualSessionCode.length == 0) {
        [self showError:@"Paste the session code your server created from this code challenge"];
        return;
    }
    [self showError:nil];
    [self.view endEditing:YES];
    [self applyMerchantFromFields];
    [self.backend cancel];

    NSString *serverName = [self.serverControl titleForSegmentAtIndex:self.serverControl.selectedSegmentIndex];
    [self log:[NSString stringWithFormat:@"— %@ · %@ · %@%@", publicKey, accountLinkingId, serverName, useVCN ? @" · VCN" : @""]];
    if (manual) {
        [self startManualCheckoutWithAccountLinkingId:accountLinkingId useVCN:useVCN sessionCode:manualSessionCode];
        return;
    }

    self.backend.mode = (MockMerchantBackendMode)self.serverControl.selectedSegmentIndex;
    [AffirmPrepareAuth prepareAuthWithCompletion:^(AffirmPrepareAuthResult *result) {
        if (result.status != AffirmPrepareAuthStatusPending) {
            [self log:@"prepareAuth: unavailable, checking out without a session code"];
            [self startCheckoutWithAccountLinkingId:accountLinkingId useVCN:useVCN sessionCode:nil];
            return;
        }
        [self log:[@"prepareAuth: code challenge " stringByAppendingString:result.codeChallenge]];
        [self.backend requestSessionCodeForAccountLinkingId:accountLinkingId
                                              codeChallenge:result.codeChallenge
                                                 completion:^(NSString *sessionCode, NSString *detail) {
            [self log:[@"Merchant server: " stringByAppendingString:detail]];
            [self startCheckoutWithAccountLinkingId:accountLinkingId useVCN:useVCN sessionCode:sessionCode];
        }];
    }];
}

- (void)startManualCheckoutWithAccountLinkingId:(NSString *)accountLinkingId useVCN:(BOOL)useVCN sessionCode:(NSString *)sessionCode
{
    NSString *shownChallenge = self.codeChallengeLabel.text;
    [AffirmPrepareAuth prepareAuthWithCompletion:^(AffirmPrepareAuthResult *result) {
        if (result.codeChallenge == nil) {
            [self log:@"prepareAuth: unavailable, the session code will be ignored"];
        } else if (![result.codeChallenge isEqualToString:shownChallenge]) {
            [self log:[NSString stringWithFormat:@"prepareAuth: code challenge %@ is not the one shown, so Affirm will reject the session code. Get a new challenge.", result.codeChallenge]];
        }
        // Both are single use: the next checkout needs a new challenge and session code.
        self.codeChallengeLabel.text = @"No code challenge yet";
        self.sessionCodeField.text = nil;
        [self startCheckoutWithAccountLinkingId:accountLinkingId useVCN:useVCN sessionCode:sessionCode];
    }];
}

- (void)startCheckoutWithAccountLinkingId:(NSString *)accountLinkingId useVCN:(BOOL)useVCN sessionCode:(nullable NSString *)sessionCode
{
    [self log:[@"startCheckout: session code " stringByAppendingString:sessionCode ?: @"none"]];
    AffirmCheckoutViewController *checkoutViewController = [AffirmCheckoutViewController startCheckout:[self checkoutWithAccountLinkingId:accountLinkingId]
                                                                                                useVCN:useVCN
                                                                                        getReasonCodes:useVCN
                                                                                              delegate:self];
    checkoutViewController.sessionCode = sessionCode;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:checkoutViewController];
    [self presentViewController:nav animated:YES completion:nil];
}

- (AffirmCheckout *)checkoutWithAccountLinkingId:(NSString *)accountLinkingId
{
    NSDecimalNumber *price = [NSDecimalNumber decimalNumberWithString:@"1000"];
    AffirmItem *item = [AffirmItem itemWithName:@"Great Deal Wheel"
                                            SKU:@"wheel"
                                      unitPrice:price
                                       quantity:1
                                            URL:[NSURL URLWithString:@"https://merchant.com/great_deal_wheel"]];
    AffirmShippingDetail *shipping = [AffirmShippingDetail shippingDetailWithName:@"John Smith"
                                                                 addressWithLine1:@"333 Kansas St"
                                                                            line2:@""
                                                                             city:@"San Francisco"
                                                                            state:@"CA"
                                                                          zipCode:@"94107"
                                                                      countryCode:@"USA"];
    AffirmCheckout *checkout = [AffirmCheckout checkoutWithItems:@[item] shipping:shipping totalAmount:price];
    checkout.accountLinkingId = accountLinkingId;
    return checkout;
}

#pragma mark - Affirm checkout delegate

- (void)checkout:(AffirmCheckoutViewController *)checkoutViewController completedWithToken:(NSString *)checkoutToken
{
    [self log:[@"Checkout succeeded, token " stringByAppendingString:checkoutToken]];
    [checkoutViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)vcnCheckout:(UIViewController *)checkoutViewController completedWithCreditCard:(AffirmCreditCard *)creditCard
{
    [self log:@"VCN checkout succeeded"];
    [checkoutViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)checkoutCancelled:(UIViewController *)checkoutViewController
{
    [self log:@"Checkout cancelled"];
    [checkoutViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)checkoutCancelled:(AffirmCheckoutViewController *)checkoutViewController checkoutCanceledWithReason:(AffirmReasonCode *)reasonCode
{
    [self log:[@"VCN checkout cancelled: " stringByAppendingString:reasonCode.reason]];
    [checkoutViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)checkout:(AffirmCheckoutViewController *)checkoutViewController didFailWithError:(NSError *)error
{
    [self log:[@"Checkout error: " stringByAppendingString:error.localizedDescription ?: @"unknown"]];
    // Checkout creation can fail before the presentation finishes, when a dismiss would be dropped.
    id<UIViewControllerTransitionCoordinator> coordinator = self.presentedViewController.transitionCoordinator;
    if (coordinator) {
        [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
            [self dismissViewControllerAnimated:YES completion:nil];
        }];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

@end
