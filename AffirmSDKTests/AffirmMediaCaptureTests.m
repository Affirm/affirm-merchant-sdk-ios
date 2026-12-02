//
//  AffirmMediaCaptureTests.m
//  AffirmSDKTests
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>
#import "../AffirmSDK/AffirmMediaCapture.h"
#import "../AffirmSDK/AffirmBaseWebViewController.h"
#import "../AffirmSDK/AffirmCheckoutViewController.h"
#import "../AffirmSDK/AffirmCheckoutDelegate.h"
#import "../AffirmSDK/AffirmPrequalModalViewController.h"
#import "../AffirmSDK/AffirmPromoModalViewController.h"
#import "../AffirmSDK/AffirmPopupViewController.h"
#import "../AffirmSDK/AffirmConfiguration.h"
#import "../AffirmSDK/AffirmCheckout.h"
#import "../AffirmSDK/AffirmItem.h"
#import "../AffirmSDK/AffirmUtils.h"

// WKSecurityOrigin and WKWebView can't be built with arbitrary values, and the delegate methods
// only read these properties.
@interface AffirmFakeSecurityOrigin : NSObject
@property (nonatomic, copy) NSString *protocol;
@property (nonatomic, copy) NSString *host;
@property (nonatomic) NSInteger port;
@end

@implementation AffirmFakeSecurityOrigin
@end

@interface AffirmFakeWebView : NSObject
@property (nonatomic, copy, nullable) NSURL *URL;
@end

@implementation AffirmFakeWebView
@end

@interface AffirmMediaCaptureTestDelegate : NSObject <AffirmCheckoutDelegate, AffirmPrequalDelegate>
@end

@implementation AffirmMediaCaptureTestDelegate
- (void)checkout:(AffirmCheckoutViewController *)checkoutViewController completedWithToken:(NSString *)checkoutToken {}
- (void)vcnCheckout:(UIViewController *)checkoutViewController completedWithCreditCard:(AffirmCreditCard *)creditCard {}
- (void)checkoutCancelled:(UIViewController *)checkoutViewController {}
- (void)checkoutCancelled:(AffirmCheckoutViewController *)checkoutViewController checkoutCanceledWithReason:(AffirmReasonCode *)reasonCode {}
- (void)checkout:(AffirmCheckoutViewController *)checkoutViewController didFailWithError:(NSError *)error {}
- (void)webViewController:(nullable AffirmBaseWebViewController *)webViewController didFailWithError:(NSError *)error {}
@end

@interface AffirmMediaCaptureTests : XCTestCase
@property (nonatomic, strong) AffirmMediaCaptureTestDelegate *delegate;
@property (nonatomic) IMP originalInfoDictionaryIMP;
@end

@implementation AffirmMediaCaptureTests

- (void)setUp
{
    [super setUp];
    self.delegate = [AffirmMediaCaptureTestDelegate new];
    [[AffirmConfiguration sharedInstance] configureWithPublicKey:@"Y8CQXFF044903JC0"
                                                     environment:AffirmEnvironmentSandbox];
}

- (void)tearDown
{
    if (self.originalInfoDictionaryIMP) {
        method_setImplementation(class_getInstanceMethod([NSBundle class], @selector(infoDictionary)), self.originalInfoDictionaryIMP);
        self.originalInfoDictionaryIMP = NULL;
    }
    [super tearDown];
}

- (NSDictionary *)fullInfoDictionary
{
    return @{AffirmCameraUsageDescriptionKey: @"Verify your identity",
             AffirmMicrophoneUsageDescriptionKey: @"Verify your identity"};
}

- (void)stubMainBundleInfoDictionary:(NSDictionary *)infoDictionary
{
    Method method = class_getInstanceMethod([NSBundle class], @selector(infoDictionary));
    IMP original = method_getImplementation(method);
    NSBundle *mainBundle = [NSBundle mainBundle];
    self.originalInfoDictionaryIMP = method_setImplementation(method, imp_implementationWithBlock(^NSDictionary *(NSBundle *bundle) {
        if (bundle == mainBundle) {
            return infoDictionary;
        }
        return ((NSDictionary *(*)(id, SEL))original)(bundle, @selector(infoDictionary));
    }));
}

- (AffirmCheckoutViewController *)checkoutViewController
{
    AffirmItem *item = [AffirmItem itemWithName:@"Affirm Test Item"
                                            SKU:@"test_item"
                                      unitPrice:[NSDecimalNumber decimalNumberWithString:@"15.00"]
                                       quantity:1
                                            URL:[NSURL URLWithString:@"https://sandbox.affirm.com/item"]];
    AffirmCheckout *checkout = [AffirmCheckout checkoutWithItems:@[item] shipping:nil totalAmount:[NSDecimalNumber decimalNumberWithString:@"15.00"]];
    return [[AffirmCheckoutViewController alloc] initWithDelegate:self.delegate checkout:checkout useVCN:NO getReasonCodes:NO];
}

- (NSArray<AffirmBaseWebViewController *> *)nonCheckoutViewControllers
{
    NSURL *URL = [NSURL URLWithString:@"https://uk.affirm.com/apps/prequal"];
    return @[[[AffirmPrequalModalViewController alloc] initWithURL:URL delegate:self.delegate],
             [[AffirmPromoModalViewController alloc] initWithPromoId:nil amount:[NSDecimalNumber decimalNumberWithString:@"100"] delegate:self.delegate],
             [[AffirmPopupViewController alloc] initWithURL:URL]];
}

- (WKPermissionDecision)decisionOf:(AffirmBaseWebViewController *)viewController
                    originProtocol:(NSString *)originProtocol
                           pageURL:(nullable NSString *)pageURL
                              type:(WKMediaCaptureType)type
{
    AffirmFakeSecurityOrigin *origin = [AffirmFakeSecurityOrigin new];
    origin.protocol = originProtocol;
    origin.host = @"sdk.onfido.com";
    origin.port = 0;
    AffirmFakeWebView *webView = [AffirmFakeWebView new];
    webView.URL = pageURL ? [NSURL URLWithString:pageURL] : nil;

    __block NSInteger decision = -1;
    [viewController webView:(WKWebView *)webView
requestMediaCapturePermissionForOrigin:(WKSecurityOrigin *)origin
           initiatedByFrame:(WKFrameInfo *)[NSNull null]
                       type:type
            decisionHandler:^(WKPermissionDecision d) {
        decision = d;
    }];
    XCTAssertNotEqual(decision, -1, @"decision handler must be called synchronously");
    return (WKPermissionDecision)decision;
}

#pragma mark - Page whitelist

- (void)testAllowedPages
{
    for (NSString *URL in @[@"https://uk.affirm.com/products/checkout",
                            @"https://sandbox.uk.affirm.com/checkout/abc",
                            @"https://a.b.uk.affirm.com/",
                            @"HTTPS://UK.Affirm.COM/checkout"]) {
        XCTAssertTrue([AffirmMediaCapture isMediaCapturePage:[NSURL URLWithString:URL]], @"%@", URL);
    }
}

- (void)testRejectedPages
{
    for (NSString *URL in @[@"http://uk.affirm.com/products/checkout",
                            @"https://affirm.com/checkout",
                            @"https://www.affirm.com/checkout",
                            @"https://evil-uk.affirm.com.example.com/",
                            @"https://uk.affirm.com.example.com/",
                            @"https://evilsuk.affirm.com/",
                            @"https://example.com/uk.affirm.com",
                            @"file:///uk.affirm.com/index.html",
                            @"about:blank"]) {
        XCTAssertFalse([AffirmMediaCapture isMediaCapturePage:[NSURL URLWithString:URL]], @"%@", URL);
    }
    XCTAssertFalse([AffirmMediaCapture isMediaCapturePage:nil]);
}

#pragma mark - Usage descriptions

- (void)testMissingUsageDescriptions
{
    NSDictionary *full = [self fullInfoDictionary];
    NSDictionary *cameraOnly = @{AffirmCameraUsageDescriptionKey: @"Verify"};
    NSDictionary *microphoneOnly = @{AffirmMicrophoneUsageDescriptionKey: @"Verify"};
    NSDictionary *empty = @{AffirmCameraUsageDescriptionKey: @"", AffirmMicrophoneUsageDescriptionKey: @42};

    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeCamera infoDictionary:full], @[]);
    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeMicrophone infoDictionary:full], @[]);
    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeCameraAndMicrophone infoDictionary:full], @[]);

    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeCamera infoDictionary:microphoneOnly], @[AffirmCameraUsageDescriptionKey]);
    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeCamera infoDictionary:cameraOnly], @[]);

    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeMicrophone infoDictionary:cameraOnly], @[AffirmMicrophoneUsageDescriptionKey]);
    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeMicrophone infoDictionary:microphoneOnly], @[]);

    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeCameraAndMicrophone infoDictionary:cameraOnly], @[AffirmMicrophoneUsageDescriptionKey]);
    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeCameraAndMicrophone infoDictionary:microphoneOnly], @[AffirmCameraUsageDescriptionKey]);
    NSArray *both = @[AffirmCameraUsageDescriptionKey, AffirmMicrophoneUsageDescriptionKey];
    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeCameraAndMicrophone infoDictionary:nil], both);
    XCTAssertEqualObjects([AffirmMediaCapture missingUsageDescriptionsForType:WKMediaCaptureTypeCameraAndMicrophone infoDictionary:empty], both);
}

#pragma mark - Decision

- (void)testDecision
{
    NSURL *page = [NSURL URLWithString:@"https://uk.affirm.com/products/checkout"];
    NSDictionary *full = [self fullInfoDictionary];
    NSString *reason = @"unset";

    XCTAssertEqual([AffirmMediaCapture decisionForOriginProtocol:@"https" pageURL:page type:WKMediaCaptureTypeCameraAndMicrophone infoDictionary:full reason:&reason], WKPermissionDecisionGrant);
    XCTAssertNil(reason);

    XCTAssertEqual([AffirmMediaCapture decisionForOriginProtocol:@"http" pageURL:page type:WKMediaCaptureTypeCamera infoDictionary:full reason:&reason], WKPermissionDecisionPrompt);
    XCTAssertNotNil(reason);
    XCTAssertEqual([AffirmMediaCapture decisionForOriginProtocol:nil pageURL:page type:WKMediaCaptureTypeCamera infoDictionary:full reason:NULL], WKPermissionDecisionPrompt);
    XCTAssertEqual([AffirmMediaCapture decisionForOriginProtocol:@"https" pageURL:[NSURL URLWithString:@"https://www.affirm.com/"] type:WKMediaCaptureTypeCamera infoDictionary:full reason:&reason], WKPermissionDecisionPrompt);
    XCTAssertNotNil(reason);
    XCTAssertEqual([AffirmMediaCapture decisionForOriginProtocol:@"https" pageURL:nil type:WKMediaCaptureTypeCamera infoDictionary:full reason:NULL], WKPermissionDecisionPrompt);
    XCTAssertEqual([AffirmMediaCapture decisionForOriginProtocol:@"https" pageURL:[NSURL URLWithString:@"https://www.affirm.com/"] type:WKMediaCaptureTypeCamera infoDictionary:nil reason:NULL], WKPermissionDecisionPrompt, @"other pages keep WebKit's prompt even without usage descriptions");

    XCTAssertEqual([AffirmMediaCapture decisionForOriginProtocol:@"https" pageURL:page type:WKMediaCaptureTypeMicrophone infoDictionary:@{AffirmCameraUsageDescriptionKey: @"Verify"} reason:&reason], WKPermissionDecisionDeny);
    XCTAssertTrue([reason containsString:AffirmMicrophoneUsageDescriptionKey], @"%@", reason);
}

- (void)testCheckoutGrantsOnAllowedPage
{
    [self stubMainBundleInfoDictionary:[self fullInfoDictionary]];
    AffirmCheckoutViewController *checkout = [self checkoutViewController];
    for (NSNumber *type in @[@(WKMediaCaptureTypeCamera), @(WKMediaCaptureTypeMicrophone), @(WKMediaCaptureTypeCameraAndMicrophone)]) {
        XCTAssertEqual([self decisionOf:checkout originProtocol:@"https" pageURL:@"https://sandbox.uk.affirm.com/checkout" type:type.integerValue], WKPermissionDecisionGrant);
    }
}

- (void)testCheckoutPromptsOutsideAllowedPages
{
    [self stubMainBundleInfoDictionary:[self fullInfoDictionary]];
    AffirmCheckoutViewController *checkout = [self checkoutViewController];
    XCTAssertEqual([self decisionOf:checkout originProtocol:@"http" pageURL:@"https://uk.affirm.com/checkout" type:WKMediaCaptureTypeCamera], WKPermissionDecisionPrompt);
    XCTAssertEqual([self decisionOf:checkout originProtocol:@"https" pageURL:@"http://uk.affirm.com/checkout" type:WKMediaCaptureTypeCamera], WKPermissionDecisionPrompt);
    XCTAssertEqual([self decisionOf:checkout originProtocol:@"https" pageURL:@"https://www.affirm.com/checkout" type:WKMediaCaptureTypeCamera], WKPermissionDecisionPrompt);
    XCTAssertEqual([self decisionOf:checkout originProtocol:@"https" pageURL:nil type:WKMediaCaptureTypeCamera], WKPermissionDecisionPrompt);
}

- (void)testCheckoutDeniesWithoutUsageDescriptions
{
    [self stubMainBundleInfoDictionary:@{AffirmCameraUsageDescriptionKey: @"Verify"}];
    AffirmCheckoutViewController *checkout = [self checkoutViewController];
    NSString *page = @"https://uk.affirm.com/checkout";
    XCTAssertEqual([self decisionOf:checkout originProtocol:@"https" pageURL:page type:WKMediaCaptureTypeCamera], WKPermissionDecisionGrant);
    XCTAssertEqual([self decisionOf:checkout originProtocol:@"https" pageURL:page type:WKMediaCaptureTypeMicrophone], WKPermissionDecisionDeny);
    XCTAssertEqual([self decisionOf:checkout originProtocol:@"https" pageURL:page type:WKMediaCaptureTypeCameraAndMicrophone], WKPermissionDecisionDeny);
}

- (void)testOtherWebViewsPrompt
{
    [self stubMainBundleInfoDictionary:[self fullInfoDictionary]];
    for (AffirmBaseWebViewController *viewController in [self nonCheckoutViewControllers]) {
        XCTAssertEqual([self decisionOf:viewController originProtocol:@"https" pageURL:@"https://uk.affirm.com/checkout" type:WKMediaCaptureTypeCameraAndMicrophone], WKPermissionDecisionPrompt, @"%@", viewController.class);
    }
}

#pragma mark - Web view configuration

- (void)testOnlyCheckoutPlaysMediaInlineWithoutATap
{
    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    configuration.allowsInlineMediaPlayback = NO;
    configuration.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeAll;
    [[self checkoutViewController] configureWebViewConfiguration:configuration];
    XCTAssertTrue(configuration.allowsInlineMediaPlayback);
    XCTAssertEqual(configuration.mediaTypesRequiringUserActionForPlayback, WKAudiovisualMediaTypeNone);

    for (AffirmBaseWebViewController *viewController in [self nonCheckoutViewControllers]) {
        WKWebViewConfiguration *other = [WKWebViewConfiguration new];
        other.allowsInlineMediaPlayback = NO;
        other.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeAll;
        [viewController configureWebViewConfiguration:other];
        XCTAssertFalse(other.allowsInlineMediaPlayback, @"%@", viewController.class);
        XCTAssertEqual(other.mediaTypesRequiringUserActionForPlayback, WKAudiovisualMediaTypeAll, @"%@", viewController.class);
    }
}

- (void)testUserAgentKeepsSDKVersion
{
    // The base controller loads nothing. A loaded page would start WebKit processes that outlive
    // this test and hold up the main queue in the tests after it.
    AffirmBaseWebViewController *base = [[AffirmBaseWebViewController alloc] initWithNibName:nil bundle:nil];
    [base loadViewIfNeeded];
    NSString *expected = [NSString stringWithFormat:@"Affirm-iOS-SDK-%@", [AffirmConfiguration affirmSDKVersion]];
    XCTAssertEqualObjects(base.webView.configuration.applicationNameForUserAgent, expected);

    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    configuration.applicationNameForUserAgent = expected;
    [[self checkoutViewController] configureWebViewConfiguration:configuration];
    XCTAssertEqualObjects(configuration.applicationNameForUserAgent, expected);
}

- (void)testVCNIframeAllowsCameraAndMicrophone
{
    NSString *path = [[NSBundle resourceBundle] pathForResource:@"vcn_checkout" ofType:@"html"];
    XCTAssertNotNil(path);
    NSString *html = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    NSRange iframe = [html rangeOfString:@"<iframe[^>]*id=\"receiver\"[^>]*>" options:NSRegularExpressionSearch];
    XCTAssertNotEqual(iframe.location, NSNotFound);
    XCTAssertTrue([[html substringWithRange:iframe] containsString:@"allow=\"camera; microphone\""]);
}

@end
