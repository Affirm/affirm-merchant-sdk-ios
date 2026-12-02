//
//  AffirmMediaCapture.h
//  AffirmSDK
//
//  Decides whether a checkout page may use the camera and microphone through getUserMedia.
//  Internal. Not part of the public merchant API.
//

#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Hosts, with their subdomains, whose checkout pages may use the camera and microphone.
FOUNDATION_EXPORT NSArray<NSString *> *AFFIRM_MEDIA_CAPTURE_DOMAINS(void);

FOUNDATION_EXPORT NSString *const AffirmCameraUsageDescriptionKey;
FOUNDATION_EXPORT NSString *const AffirmMicrophoneUsageDescriptionKey;

@interface AffirmMediaCapture : NSObject

/// YES when `URL` is https and its host is one of `AFFIRM_MEDIA_CAPTURE_DOMAINS` or a subdomain of one.
+ (BOOL)isMediaCapturePage:(nullable NSURL *)URL;

/// The usage description keys that `type` needs and `infoDictionary` lacks or leaves empty.
+ (NSArray<NSString *> *)missingUsageDescriptionsForType:(WKMediaCaptureType)type
                                          infoDictionary:(nullable NSDictionary<NSString *, id> *)infoDictionary;

/**
 How checkout answers a capture request.

 Grant on an allowed checkout page when the app declares what was asked for. Deny on an allowed page
 when the app does not, since iOS would refuse the capture anyway. Prompt anywhere else, which is what
 WebKit does when the SDK does not answer, so other pages keep working as before.

 @param originProtocol The protocol of the frame that asked, such as `https`.
 @param pageURL The URL of the web view's main page. The frame that asks may be a cross-origin iframe, so the page, not the frame, is checked against the allowed domains.
 @param type The devices the page asked for.
 @param infoDictionary The host app's Info.plist.
 @param reason Set to why the request was not granted, or nil when it was.
 */
+ (WKPermissionDecision)decisionForOriginProtocol:(nullable NSString *)originProtocol
                                          pageURL:(nullable NSURL *)pageURL
                                             type:(WKMediaCaptureType)type
                                   infoDictionary:(nullable NSDictionary<NSString *, id> *)infoDictionary
                                           reason:(NSString * _Nullable * _Nullable)reason;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
