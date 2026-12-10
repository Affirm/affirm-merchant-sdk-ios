//
//  ConnectedAccountsViewController.h
//  Examples
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/**
 Connected Accounts: a checkout with an account linking ID links a new customer; prepareAuth's code
 challenge plus a session code that the merchant server got for it accelerates a returning customer.
 The exchange needs the merchant's private key, so it stays on the server and the session code is pasted in.
 */
@interface ConnectedAccountsViewController : UIViewController

@end

NS_ASSUME_NONNULL_END
