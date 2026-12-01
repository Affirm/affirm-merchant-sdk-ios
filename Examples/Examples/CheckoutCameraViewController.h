//
//  CheckoutCameraViewController.h
//  Examples
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Starts a UK checkout so the checkout web view can ask for the camera and microphone, as the UK
/// identity verification step does, or opens a test page in that web view that asks for them.
/// Shows the app's permission state, the checkout result and the SDK's log.
@interface CheckoutCameraViewController : UIViewController

@end

NS_ASSUME_NONNULL_END
