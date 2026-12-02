//
//  MockMerchantBackend.h
//  Examples
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MockMerchantBackendMode) {
    /// The server has a refresh token for the customer and returns a session code.
    MockMerchantBackendModeLinked,
    /// The customer has not opted in, so there is no refresh token.
    MockMerchantBackendModeNotLinked,
    /// Affirm rejected the stored refresh token with a 401.
    MockMerchantBackendModeTokenRejected,
};

/**
 Answers the way a merchant server would, without a network. A real server keeps the customer's refresh
 token and the private key, exchanges the refresh token for an access token (POST /api/pba/v1/oauth/token),
 then the access token and the code challenge for a session code (POST /api/pba/v1/oauth/session).
 Affirm rejects this mock's session codes, so a checkout started with one continues as a normal sign-in.
 */
@interface MockMerchantBackend : NSObject

@property (nonatomic) MockMerchantBackendMode mode;

/**
 Calls back on the main queue. The session code is nil when the customer can't be accelerated.
 */
- (void)requestSessionCodeForAccountLinkingId:(NSString *)accountLinkingId
                                codeChallenge:(NSString *)codeChallenge
                                   completion:(void (^)(NSString * _Nullable sessionCode, NSString *detail))completion;

/**
 Drops the pending request; its completion is not called.
 */
- (void)cancel;

@end

NS_ASSUME_NONNULL_END
