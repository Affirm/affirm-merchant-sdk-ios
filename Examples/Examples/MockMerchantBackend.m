//
//  MockMerchantBackend.m
//  Examples
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

#import "MockMerchantBackend.h"

static const NSTimeInterval MockMerchantBackendLatency = 0.5;

@interface MockMerchantBackend ()

@property (nonatomic) NSUInteger requestCount;

@end

@implementation MockMerchantBackend

- (void)requestSessionCodeForAccountLinkingId:(NSString *)accountLinkingId
                                codeChallenge:(NSString *)codeChallenge
                                   completion:(void (^)(NSString * _Nullable, NSString *))completion
{
    MockMerchantBackendMode mode = self.mode;
    NSUInteger request = ++self.requestCount;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MockMerchantBackendLatency * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakSelf == nil || request != weakSelf.requestCount) {
            return;
        }
        switch (mode) {
            case MockMerchantBackendModeLinked:
                completion([@"mock_session_" stringByAppendingString:[codeChallenge substringToIndex:MIN(8, codeChallenge.length)]],
                           [NSString stringWithFormat:@"refresh token found for %@, session code issued (mock, Affirm will reject it)", accountLinkingId]);
                break;
            case MockMerchantBackendModeNotLinked:
                completion(nil, [NSString stringWithFormat:@"no refresh token for %@, the customer has not opted in", accountLinkingId]);
                break;
            case MockMerchantBackendModeTokenRejected:
                completion(nil, [NSString stringWithFormat:@"token exchange returned 401 for %@, delete the stored token and check out normally", accountLinkingId]);
                break;
        }
    });
}

- (void)cancel
{
    self.requestCount++;
}

@end
