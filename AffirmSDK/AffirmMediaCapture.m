//
//  AffirmMediaCapture.m
//  AffirmSDK
//

#import "AffirmMediaCapture.h"

NSString *const AffirmCameraUsageDescriptionKey = @"NSCameraUsageDescription";
NSString *const AffirmMicrophoneUsageDescriptionKey = @"NSMicrophoneUsageDescription";

NSArray<NSString *> *AFFIRM_MEDIA_CAPTURE_DOMAINS(void)
{
    return @[@"uk.affirm.com"];
}

@implementation AffirmMediaCapture

+ (BOOL)isMediaCapturePage:(nullable NSURL *)URL
{
    if (![URL.scheme.lowercaseString isEqualToString:@"https"]) {
        return NO;
    }
    NSString *host = URL.host.lowercaseString;
    if (host.length == 0) {
        return NO;
    }
    for (NSString *domain in AFFIRM_MEDIA_CAPTURE_DOMAINS()) {
        if ([host isEqualToString:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]]) {
            return YES;
        }
    }
    return NO;
}

+ (NSArray<NSString *> *)missingUsageDescriptionsForType:(WKMediaCaptureType)type
                                          infoDictionary:(nullable NSDictionary<NSString *, id> *)infoDictionary
{
    NSArray<NSString *> *required;
    switch (type) {
        case WKMediaCaptureTypeCamera:
            required = @[AffirmCameraUsageDescriptionKey];
            break;
        case WKMediaCaptureTypeMicrophone:
            required = @[AffirmMicrophoneUsageDescriptionKey];
            break;
        default:
            required = @[AffirmCameraUsageDescriptionKey, AffirmMicrophoneUsageDescriptionKey];
            break;
    }
    NSMutableArray<NSString *> *missing = [NSMutableArray array];
    for (NSString *key in required) {
        id value = infoDictionary[key];
        if (![value isKindOfClass:[NSString class]] || [(NSString *)value length] == 0) {
            [missing addObject:key];
        }
    }
    return missing;
}

+ (WKPermissionDecision)decisionForOriginProtocol:(nullable NSString *)originProtocol
                                          pageURL:(nullable NSURL *)pageURL
                                             type:(WKMediaCaptureType)type
                                   infoDictionary:(nullable NSDictionary<NSString *, id> *)infoDictionary
                                           reason:(NSString * _Nullable * _Nullable)reason
{
    NSString *why;
    WKPermissionDecision decision;
    NSArray<NSString *> *missing = [self missingUsageDescriptionsForType:type infoDictionary:infoDictionary];
    if (![originProtocol.lowercaseString isEqualToString:@"https"]) {
        why = @"Origin is not https";
        decision = WKPermissionDecisionPrompt;
    } else if (![self isMediaCapturePage:pageURL]) {
        why = @"Page is not an allowed checkout page";
        decision = WKPermissionDecisionPrompt;
    } else if (missing.count > 0) {
        why = [NSString stringWithFormat:@"Info.plist is missing %@", [missing componentsJoinedByString:@", "]];
        decision = WKPermissionDecisionDeny;
    } else {
        decision = WKPermissionDecisionGrant;
    }
    if (reason) {
        *reason = why;
    }
    return decision;
}

@end
