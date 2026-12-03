//
//  CheckoutCameraViewController.m
//  Examples
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

#import "CheckoutCameraViewController.h"
#import <AVFoundation/AVFoundation.h>
#import <OSLog/OSLog.h>
#import <AffirmSDK/AffirmSDK.h>
#import <AffirmSDK/AffirmLogger.h>

static void *CheckoutCameraLoadingContext = &CheckoutCameraLoadingContext;
static const NSTimeInterval CheckoutCameraTestPageTimeout = 30;

// AffirmConfiguration keeps the last configured key, which may be a US one, so the UK key entered
// here is kept for the next visit.
static NSString *CheckoutCameraPublicKey;

@interface CheckoutCameraViewController () <UITextFieldDelegate, UIAdaptivePresentationControllerDelegate, AffirmCheckoutDelegate>

@property (nonatomic, strong) UIStackView *stackView;
@property (nonatomic, strong) UILabel *permissionStatusLabel;
@property (nonatomic, strong) UITextField *publicKeyTextField;
@property (nonatomic, strong) UILabel *resultLabel;
@property (nonatomic, strong) UITextView *logView;

@property (nonatomic, copy) NSString *originalPublicKey;
@property (nonatomic) AffirmEnvironment originalEnvironment;
@property (nonatomic, copy) NSString *originalLocale;
@property (nonatomic, copy) NSString *originalCountryCode;
@property (nonatomic, copy) NSString *originalCurrency;
@property (nonatomic, copy, nullable) NSString *originalMerchantName;
@property (nonatomic) BOOL originalLogPrinted;

@property (nonatomic, weak, nullable) WKWebView *observedWebView;
@property (nonatomic, strong, nullable) NSTimer *testPageTimeout;

@property (nonatomic, strong) NSDate *logStart;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *logMarks;
@property (nonatomic, strong, nullable) NSTimer *logTimer;
@property (nonatomic) BOOL readingLog;

@end

@implementation CheckoutCameraViewController

- (instancetype)init
{
    if (self = [super initWithNibName:nil bundle:nil]) {
        self.title = @"Checkout camera and microphone";
        AffirmConfiguration *configuration = [AffirmConfiguration sharedInstance];
        _originalPublicKey = [configuration.publicKey copy];
        _originalEnvironment = configuration.environment;
        _originalLocale = [configuration.locale copy];
        _originalCountryCode = [configuration.countryCode copy];
        _originalCurrency = [configuration.currency copy];
        _originalMerchantName = [configuration.merchantName copy];
        _originalLogPrinted = [AffirmLogger sharedInstance].enableLogPrinted;
        _logStart = [NSDate date];
        _logMarks = [NSMutableArray array];
    }
    return self;
}

- (void)dealloc
{
    [self disarmTestPage];
    [self.logTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                           target:self
                                                                                           action:@selector(close)];
    // The SDK only prints its log, which this screen shows, when this is on.
    [AffirmLogger sharedInstance].enableLogPrinted = YES;
    [self buildLayout];
    [self showPermissionStatus];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(showPermissionStatus)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    __weak typeof(self) weakSelf = self;
    self.logTimer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refreshLog];
    }];
}

#pragma mark - Layout

- (void)buildLayout
{
    UIScrollView *scrollView = [UIScrollView new];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:scrollView];

    UIStackView *stackView = [UIStackView new];
    stackView.translatesAutoresizingMaskIntoConstraints = NO;
    stackView.axis = UILayoutConstraintAxisVertical;
    stackView.alignment = UIStackViewAlignmentLeading;
    stackView.spacing = 8;
    [scrollView addSubview:stackView];
    self.stackView = stackView;

    UILayoutGuide *safeArea = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scrollView.topAnchor constraintEqualToAnchor:safeArea.topAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:safeArea.bottomAnchor],
        [scrollView.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor],
        [stackView.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor constant:20],
        [stackView.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor constant:-20],
        [stackView.leadingAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.leadingAnchor constant:20],
        [stackView.trailingAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.trailingAnchor constant:-20],
    ]];

    [self addHeader:@"Permissions"];
    [self addNote:@"This app declares NSCameraUsageDescription and NSMicrophoneUsageDescription in its Info.plist; the SDK does not. To test a denial again, turn them off in the app settings."];
    self.permissionStatusLabel = [self addLabel];
    self.permissionStatusLabel.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightRegular];
    [self addButtonWithTitle:@"App settings" action:@selector(openAppSettings)];

    [self addHeader:@"Merchant"];
    NSString *environment = [AffirmConfiguration sharedInstance].isProductionEnvironment ? @"production" : @"sandbox";
    [self addNote:[NSString stringWithFormat:@"Environment: %@, country GBR. Use a UK public key; the SDK only grants the camera and microphone on UK checkout.", environment]];
    UITextField *publicKeyTextField = [UITextField new];
    publicKeyTextField.borderStyle = UITextBorderStyleRoundedRect;
    publicKeyTextField.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
    publicKeyTextField.placeholder = @"Public key";
    publicKeyTextField.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    publicKeyTextField.autocorrectionType = UITextAutocorrectionTypeNo;
    publicKeyTextField.clearButtonMode = UITextFieldViewModeWhileEditing;
    publicKeyTextField.returnKeyType = UIReturnKeyDone;
    publicKeyTextField.accessibilityLabel = @"public key input";
    publicKeyTextField.text = CheckoutCameraPublicKey ?: self.originalPublicKey;
    publicKeyTextField.delegate = self;
    [self.stackView addArrangedSubview:publicKeyTextField];
    [publicKeyTextField.widthAnchor constraintEqualToAnchor:self.stackView.widthAnchor].active = YES;
    self.publicKeyTextField = publicKeyTextField;
    [self addButtonWithTitle:@"Checkout" action:@selector(startCheckout)];
    self.resultLabel = [self addLabel];

    [self addHeader:@"Media test page"];
    [self addNote:@"Starts a checkout, then replaces it in the SDK's web view with a page on the checkout's origin that asks for the camera, the microphone or both. Use it to allow or deny each one, which the UK verification step, asking only for the camera, does not cover."];
    [self addButtonWithTitle:@"Open the media test page" action:@selector(openTestPage)];

    UILabel *logHeader = [UILabel new];
    logHeader.text = @"SDK log since the last checkout";
    logHeader.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    UIButton *copyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [copyButton setTitle:@"Copy" forState:UIControlStateNormal];
    [copyButton addTarget:self action:@selector(copyLog) forControlEvents:UIControlEventTouchUpInside];
    [copyButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *logRow = [[UIStackView alloc] initWithArrangedSubviews:@[logHeader, copyButton]];
    [self.stackView setCustomSpacing:16 afterView:self.stackView.arrangedSubviews.lastObject];
    [self.stackView addArrangedSubview:logRow];
    [logRow.widthAnchor constraintEqualToAnchor:self.stackView.widthAnchor].active = YES;

    UITextView *logView = [UITextView new];
    logView.editable = NO;
    logView.scrollEnabled = NO;
    logView.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    logView.backgroundColor = [UIColor secondarySystemBackgroundColor];
    logView.textContainerInset = UIEdgeInsetsMake(8, 8, 8, 8);
    [self.stackView addArrangedSubview:logView];
    [logView.widthAnchor constraintEqualToAnchor:self.stackView.widthAnchor].active = YES;
    self.logView = logView;
}

- (UILabel *)addLabel
{
    UILabel *label = [UILabel new];
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.numberOfLines = 0;
    [self.stackView addArrangedSubview:label];
    return label;
}

- (void)addHeader:(NSString *)text
{
    if (self.stackView.arrangedSubviews.count > 0) {
        [self.stackView setCustomSpacing:20 afterView:self.stackView.arrangedSubviews.lastObject];
    }
    UILabel *label = [self addLabel];
    label.text = text;
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
}

- (void)addNote:(NSString *)text
{
    UILabel *label = [self addLabel];
    label.text = text;
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    label.textColor = [UIColor secondaryLabelColor];
}

- (void)addButtonWithTitle:(NSString *)title action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.stackView addArrangedSubview:button];
}

#pragma mark - Permissions

- (void)showPermissionStatus
{
    self.permissionStatusLabel.text = [NSString stringWithFormat:@"Camera: %@\nMicrophone: %@",
                                       [self describeStatus:[AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo]],
                                       [self describeStatus:[AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio]]];
}

- (NSString *)describeStatus:(AVAuthorizationStatus)status
{
    switch (status) {
        case AVAuthorizationStatusAuthorized:
            return @"granted";
        case AVAuthorizationStatusDenied:
            return @"denied";
        case AVAuthorizationStatusRestricted:
            return @"restricted";
        case AVAuthorizationStatusNotDetermined:
            return @"not asked yet";
    }
    return @"unknown";
}

- (void)openAppSettings
{
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString]
                                       options:@{}
                             completionHandler:nil];
}

#pragma mark - Checkout

- (void)startCheckout
{
    [self disarmTestPage];
    [self start];
}

- (void)openTestPage
{
    AffirmCheckoutViewController *checkoutViewController = [self start];
    if (!checkoutViewController) {
        return;
    }
    // The web view is created in viewDidLoad.
    [checkoutViewController loadViewIfNeeded];
    [self armTestPageInWebView:checkoutViewController.webView];
}

/// Returns nil when the checkout could not start.
- (nullable AffirmCheckoutViewController *)start
{
    [self.view endEditing:YES];
    NSString *publicKey = [self.publicKeyTextField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (publicKey.length == 0) {
        self.resultLabel.text = @"Enter a public key";
        return nil;
    }
    CheckoutCameraPublicKey = publicKey;
    // The SDK only grants camera requests on uk.affirm.com pages, so the demo checks out in the UK.
    [[AffirmConfiguration sharedInstance] configureWithPublicKey:publicKey
                                                     environment:self.originalEnvironment
                                                          locale:@"en_GB"
                                                     countryCode:@"GBR"
                                                        currency:@"GBP"
                                                    merchantName:self.originalMerchantName];

    self.logStart = [NSDate date];
    [self.logMarks removeAllObjects];
    [self mark:@"Start checkout"];
    self.resultLabel.text = @"Started checkout";

    AffirmCheckoutViewController *checkoutViewController = [[AffirmCheckoutViewController alloc] initWithDelegate:self
                                                                                                         checkout:[self ukCheckout]
                                                                                                           useVCN:NO
                                                                                                   getReasonCodes:NO];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:checkoutViewController];
    nav.presentationController.delegate = self;
    [self presentViewController:nav animated:YES completion:nil];
    return checkoutViewController;
}

- (AffirmCheckout *)ukCheckout
{
    AffirmItem *item = [AffirmItem itemWithName:@"Great Deal Wheel"
                                            SKU:@"wheel"
                                      unitPrice:[NSDecimalNumber decimalNumberWithString:@"1000"]
                                       quantity:1
                                            URL:[NSURL URLWithString:@"https://merchant.com/great_deal_wheel"]];
    AffirmShippingDetail *shipping = [AffirmShippingDetail shippingDetailWithName:@"John Smith"
                                                                 addressWithLine1:@"1 Oxford Street"
                                                                            line2:@""
                                                                             city:@"London"
                                                                            state:@"London"
                                                                          zipCode:@"W1D 1AN"
                                                                      countryCode:@"GBR"];
    AffirmCheckout *checkout = [[AffirmCheckout alloc] initWithItems:@[item]
                                                            shipping:shipping
                                                           taxAmount:[NSDecimalNumber decimalNumberWithString:@"100"]
                                                      shippingAmount:[NSDecimalNumber zero]
                                                           discounts:nil
                                                            metadata:nil
                                                    financingProgram:nil
                                                             orderId:@"camera-demo"];
    checkout.billing = [AffirmBillingDetail billingDetailWithName:@"John Smith"
                                                            email:nil
                                                      phoneNumber:nil
                                                 addressWithLine1:@"1 Oxford Street"
                                                            line2:@""
                                                             city:@"London"
                                                            state:@"London"
                                                          zipCode:@"W1D 1AN"
                                                      countryCode:@"GBR"];
    return checkout;
}

- (void)showResult:(NSString *)result
{
    [self disarmTestPage];
    self.resultLabel.text = result;
    [self showPermissionStatus];
    [self refreshLog];
}

#pragma mark - Media test page

/// Once the checkout page has loaded in `webView`, replaces it with the media test page.
- (void)armTestPageInWebView:(WKWebView *)webView
{
    [self disarmTestPage];
    [webView addObserver:self forKeyPath:@"loading" options:NSKeyValueObservingOptionNew context:CheckoutCameraLoadingContext];
    self.observedWebView = webView;
    __weak typeof(self) weakSelf = self;
    self.testPageTimeout = [NSTimer scheduledTimerWithTimeInterval:CheckoutCameraTestPageTimeout repeats:NO block:^(NSTimer *timer) {
        [weakSelf disarmTestPage];
        weakSelf.resultLabel.text = [NSString stringWithFormat:@"Checkout did not load within %.0f s", CheckoutCameraTestPageTimeout];
    }];
}

- (void)disarmTestPage
{
    [self.testPageTimeout invalidate];
    self.testPageTimeout = nil;
    [self.observedWebView removeObserver:self forKeyPath:@"loading" context:CheckoutCameraLoadingContext];
    self.observedWebView = nil;
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey,id> *)change context:(void *)context
{
    if (context != CheckoutCameraLoadingContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    WKWebView *webView = object;
    NSURL *URL = webView.URL;
    // The SDK loads the checkout URL once the checkout is created; a page loaded earlier would be replaced.
    if (webView.isLoading || ![URL.scheme isEqualToString:@"https"] || URL.host.length == 0) {
        return;
    }
    [self disarmTestPage];
    [self mark:@"Open the media test page"];
    // The SDK only answers media requests on uk.affirm.com pages, so the page gets the checkout's
    // origin. It needs a UK public key.
    NSURL *origin = [NSURL URLWithString:[NSString stringWithFormat:@"https://%@/", URL.host]];
    NSURL *pageURL = [[NSBundle mainBundle] URLForResource:@"media_test_page" withExtension:@"html"];
    NSString *page = [NSString stringWithContentsOfURL:pageURL encoding:NSUTF8StringEncoding error:nil];
    [webView loadHTMLString:page baseURL:origin];
}

#pragma mark - Log

- (void)mark:(NSString *)text
{
    [self.logMarks addObject:@{@"date": [NSDate date], @"text": [@"--- " stringByAppendingString:text]}];
    [self refreshLog];
}

/// Shows the SDK's NSLog lines since the last checkout, read back from this process's log.
- (void)refreshLog
{
    if (self.readingLog || self.presentedViewController) {
        return;
    }
    self.readingLog = YES;
    NSDate *start = self.logStart;
    NSArray<NSDictionary *> *marks = [self.logMarks copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableArray<NSDictionary *> *lines = [marks mutableCopy];
        OSLogStore *store = [OSLogStore storeWithScope:OSLogStoreCurrentProcessIdentifier error:nil];
        OSLogEnumerator *entries = [store entriesEnumeratorWithOptions:0 position:[store positionWithDate:start] predicate:nil error:nil];
        for (OSLogEntry *entry in entries) {
            if (![entry isKindOfClass:[OSLogEntryLog class]] || [entry.date compare:start] == NSOrderedAscending) {
                continue;
            }
            OSLogEntryLog *log = (OSLogEntryLog *)entry;
            // The SDK logs through NSLog, which has no subsystem, with the event name in brackets.
            if (log.subsystem.length > 0 || ![log.composedMessage hasPrefix:@"["]) {
                continue;
            }
            NSArray *words = [log.composedMessage componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            NSString *text = [[words filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" "];
            [lines addObject:@{@"date": log.date, @"text": text}];
        }
        [lines sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"date" ascending:YES]]];
        NSDateFormatter *formatter = [NSDateFormatter new];
        formatter.dateFormat = @"HH:mm:ss";
        NSMutableArray<NSString *> *formatted = [NSMutableArray array];
        for (NSDictionary *line in lines) {
            [formatted addObject:[NSString stringWithFormat:@"%@ %@", [formatter stringFromDate:line[@"date"]], line[@"text"]]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.readingLog = NO;
            NSString *text = [formatted componentsJoinedByString:@"\n"];
            if (![self.logView.text isEqualToString:text]) {
                self.logView.text = text;
            }
        });
    });
}

- (void)copyLog
{
    [UIPasteboard generalPasteboard].string = self.logView.text;
}

#pragma mark - Actions

- (void)close
{
    [self.logTimer invalidate];
    [self disarmTestPage];
    [AffirmLogger sharedInstance].enableLogPrinted = self.originalLogPrinted;
    [[AffirmConfiguration sharedInstance] configureWithPublicKey:self.originalPublicKey
                                                     environment:self.originalEnvironment
                                                          locale:self.originalLocale
                                                     countryCode:self.originalCountryCode
                                                        currency:self.originalCurrency
                                                    merchantName:self.originalMerchantName];
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - UITextFieldDelegate

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    [textField resignFirstResponder];
    return YES;
}

#pragma mark - UIAdaptivePresentationControllerDelegate

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController
{
    [self showResult:@"Cancelled"];
}

#pragma mark - AffirmCheckoutDelegate

- (void)finishCheckout:(UIViewController *)checkoutViewController result:(NSString *)result
{
    [checkoutViewController dismissViewControllerAnimated:YES completion:^{
        [self showResult:result];
    }];
}

- (void)checkout:(AffirmCheckoutViewController *)checkoutViewController completedWithToken:(NSString *)checkoutToken
{
    [self finishCheckout:checkoutViewController result:[NSString stringWithFormat:@"Success, token: %@", checkoutToken]];
}

- (void)vcnCheckout:(UIViewController *)checkoutViewController completedWithCreditCard:(AffirmCreditCard *)creditCard
{
    [self finishCheckout:checkoutViewController result:@"Unexpected VCN card"];
}

- (void)checkoutCancelled:(UIViewController *)checkoutViewController
{
    [self finishCheckout:checkoutViewController result:@"Cancelled"];
}

- (void)checkoutCancelled:(AffirmCheckoutViewController *)checkoutViewController checkoutCanceledWithReason:(AffirmReasonCode *)reasonCode
{
    [self finishCheckout:checkoutViewController result:[NSString stringWithFormat:@"Cancelled, reason: %@", reasonCode.reason]];
}

- (void)checkout:(AffirmCheckoutViewController *)checkoutViewController didFailWithError:(NSError *)error
{
    [self finishCheckout:checkoutViewController result:[NSString stringWithFormat:@"Error: %@", error.localizedDescription]];
}

@end
