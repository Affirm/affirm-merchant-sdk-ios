//
//  ConnectedAccountsViewController.h
//  Examples
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/**
 Connected Accounts: prepareAuth, the merchant server's session code exchange, then a checkout with the
 session code. The mock server's session codes are rejected by Affirm, so those checkouts still ask the
 customer to sign in; Manual takes a real session code instead.
 */
@interface ConnectedAccountsViewController : UIViewController

@end

NS_ASSUME_NONNULL_END
