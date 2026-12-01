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
 Why a capture request must be denied, or nil when it may be granted.

 @param originProtocol The protocol of the frame that asked, such as `https`.
 @param pageURL The URL of the web view's main page. The frame that asks may be a cross-origin iframe, so the page, not the frame, is checked against the allowed domains.
 @param type The devices the page asked for.
 @param infoDictionary The host app's Info.plist.
 */
+ (nullable NSString *)denialReasonForOriginProtocol:(nullable NSString *)originProtocol
                                             pageURL:(nullable NSURL *)pageURL
                                                type:(WKMediaCaptureType)type
                                      infoDictionary:(nullable NSDictionary<NSString *, id> *)infoDictionary;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
