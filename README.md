
Affirm iOS SDK
==============
[![Swift Package Manager](https://img.shields.io/badge/SPM-6.0.0-blue)](https://github.com/Affirm/affirm-merchant-sdk-ios/releases/tag/6.0.0) [![Carthage compatible](https://img.shields.io/badge/Carthage-compatible-4BC51D.svg?style=flat)](https://github.com/Carthage/Carthage)

The Affirm iOS SDK allows you to offer Affirm in your own app.

**Version 6.0.0 requires iOS 15.0 or later.**

For migration requirements, see the [upgrade guide](UPGRADE.md).

Installation
============

[Swift Package Manager](https://www.swift.org/package-manager/) is the recommended installation method. CocoaPods users can install directly from a Git tag as described below.

### Swift Package Manager (recommended)

1. In Xcode, select **File > Add Package Dependencies** and enter `https://github.com/Affirm/affirm-merchant-sdk-ios.git`.
2. Select **Up to Next Major Version**, starting at **6.0.0**.
3. Add the **AffirmSDK** library to your app target.

For more info, read [Adding Package Dependencies to Your App](https://developer.apple.com/documentation/xcode/adding_package_dependencies_to_your_app) from Apple.

Alternatively, you can also add AffirmSDK to your `Package.swift` file:

```swift
dependencies: [
    .package(url: "https://github.com/Affirm/affirm-merchant-sdk-ios.git", from: "6.0.0")
]
```

The version rule allows compatible 6.x updates. To adopt a new release, update the package dependency in Xcode, test your integration, and rebuild your app.

### CocoaPods (direct Git tag)

Public CocoaPods Trunk no longer accepts ordinary new releases ([CocoaPods announcement](https://blog.cocoapods.org/CocoaPods-Specs-Repo/)). Version 6.0.0 is available from the Git tag, rather than from Trunk.

Add this to your Podfile and run `pod install`:

```ruby
pod 'AffirmSDK', :git => 'https://github.com/Affirm/affirm-merchant-sdk-ios.git', :tag => '6.0.0'
```

If you already use `pod 'AffirmSDK'`, replace that declaration with the Git-tag declaration and run `pod update AffirmSDK`. For future releases, update `:tag` to the published version and run `pod update AffirmSDK` again.

### Carthage

Add the following to your Cartfile and follow the [Carthage setup instructions](https://github.com/Carthage/Carthage#adding-frameworks-to-an-application):

```
github "Affirm/affirm-merchant-sdk-ios" == 6.0.0
```

### Manual

Check out the [6.0.0 tag](https://github.com/Affirm/affirm-merchant-sdk-ios/tree/6.0.0), then drag the `AffirmSDK` folder into your Xcode project.

Usage Overview
==============

An Affirm integration consists of two components: checkout and promotional messaging.

Before you can use these components, you must first set the AffirmSDK with your public API key from your sandbox [Merchant Dashboard](https://sandbox.affirm.com/dashboard). You must set this key to the shared AffirmConfiguration once (preferably in your AppDelegate) as follows:
```
[[AffirmConfiguration sharedInstance] configureWithPublicKey:@"PUBLIC_API_KEY"
                                                 environment:AffirmEnvironmentSandbox
                                                      locale:@"en_US"
                                                 countryCode:@"USA"
                                                    currency:@"USD"
                                                merchantName:@"Affirm Example"];
```

## Checkout

### Checkout creation

Checkout creation is the process in which a customer uses Affirm to pay for a purchase in your app. This process is governed by the `AffirmCheckoutViewController` object, which requires three parameters:

- The `AffirmCheckout` object which contains details about the order
- The `useVCN` object which determines whether the checkout flow should use virtual card network to handle the checkout.

  - if set YES, it will return the debit card information from this delegate 
    ```
    - (void)vcnCheckout:(AffirmCheckoutViewController *)checkoutViewController completedWithCreditCard:(AffirmCreditCard *)creditCard
    ```

  - if set NO, it will return checkout token from this delegate 
    ```
    - (void)checkout:(AffirmCheckoutViewController *)checkoutViewController completedWithToken:(NSString *)checkoutToken
    ```

- The `AffirmCheckoutDelegate` object which receives messages at various stages in the checkout process

Once the AffirmCheckoutViewController has been constructed from the parameters above, you may present it with any other view controller. This initiates the flow which guides the user through the Affirm checkout process. An example of how this is implemented is provided as follows:

```
// initialize an AffirmItem with item details
AffirmItem *item = [AffirmItem itemWithName:@"Affirm Test Item" SKU:@"test_item" unitPrice:price quantity:1 URL:[NSURL URLWithString:@"http://sandbox.affirm.com/item"]];

// initialize an AffirmShippingDetail with the user's shipping address
AffirmShippingDetail *shipping = [AffirmShippingDetail shippingDetailWithName:@"Chester Cheetah" addressWithLine1:@"633 Folsom Street" line2:@"" city:@"San Francisco" state:@"CA" zipCode:@"94107" countryCode:@"USA"];

// initialize an AffirmCheckout object with the item(s), shipping details, tax amount, shipping amount, discounts, financing program, and order ID
AffirmCheckout *checkout = [[AffirmCheckout alloc] initWithItems:@[item] shipping:shipping taxAmount:[NSDecimalNumber zero] shippingAmount:[NSDecimalNumber zero] discounts:nil metadata:nil financingProgram:nil orderId:@"JKLMO4321"];

// The minimum requirements are to initialize the AffirmCheckout object with the item(s), shipping details, and payout Amount
AffirmCheckout *checkout = [AffirmCheckout checkoutWithItems:@[item] shipping:shipping payoutAmount:price];

// initialize an UINavigationController with the checkout object and present it
AffirmCheckoutViewController *checkoutViewController = [[AffirmCheckoutViewController alloc] initWithDelegate:self checkout:checkout useVCN:NO getReasonCodes:NO cardAuthWindow:10];
UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:checkoutViewController];
[self presentViewController:nav animated:YES completion:nil];

// It is recommended that you round the total in the checkout request to two decimal places. Affirm SDK converts the float total to integer cents before initiating the checkout, so may round up or down depending on the decimal places. Ensure that the rounding in your app uses the same calculation across your other backend systems, otherwise, it may cause an error of 1 cent or more in the total validation on your end. 
```

**[Note: the amount fields passed to the checkout object should be in dollars (no cents), so it is best practice to round up to the nearest dollar before passing.]**

The flow ends once the user has successfully confirmed the checkout or vcn checkout, canceled the checkout, or encountered an error in the process. In each of these cases, Affirm will send a message to the AffirmCheckoutDelegate along with additional information about the result.

### Charge authorization

Once the checkout has been successfully confirmed by the user, the AffirmCheckoutDelegate object will receive a checkout token. This token should be forwarded to your server, which should then use the token to authorize a charge on the user's account. For more details about the server integration, see our [API documentation](https://docs.affirm.com/Integrate_Affirm/Direct_API#3._Authorize_the_charge).

Note - For VCN Checkout, all actions should be done using your existing payment gateway and debit card processor using the virtual card number returned after a successful checkout.

### Checkout camera and microphone

UK checkout (`uk.affirm.com`) may ask the customer to verify their identity with a photo of an ID document and a selfie. The capture runs inside the checkout page, so the checkout web view needs the camera, and for some steps the microphone.

If you offer Affirm in the UK, add both usage descriptions to your app's `Info.plist`:

```xml
<key>NSCameraUsageDescription</key>
<string>Affirm uses the camera to verify your identity.</string>
<key>NSMicrophoneUsageDescription</key>
<string>Affirm uses the microphone to verify your identity.</string>
```

iOS shows its camera and microphone permission prompts the first time checkout asks for them. If the customer declines, the page is told the camera is unavailable and checkout handles it.

The SDK only grants the camera and microphone to checkout, and only when the checkout page is served over https from `uk.affirm.com` or one of its subdomains. On those pages, when a usage description is missing, the SDK denies the request and logs a warning that names the missing key; your app does not crash. Any other page, including promotional messaging and prequalification, works as before: WebKit asks the customer.

If you only offer Affirm outside the UK, no change is needed.

### Express Checkout

Express Checkout lets the customer pick a shipping address in Affirm. Affirm then gets the shipping, tax and total from your Shipping & Totals endpoint, so the checkout does not send a shipping address, shipping amount, tax amount or total. Your merchant account must have Express Checkout enabled.

An Express Checkout requires an order ID, the URL of your Shipping & Totals endpoint, at least one item and the subtotal of the items, in cents, in `metadata[@"subtotal"]`. When a field is missing or empty, `expressCheckoutWithItems:…error:` returns `nil` and an `AffirmSDKErrorMissingExpressCheckoutFields` error that lists the missing fields; in Swift, the call throws. Express Checkout does not support VCN.

```
NSError *error;
AffirmCheckout *checkout = [AffirmCheckout expressCheckoutWithItems:@[item]
                                                            orderId:@"JKLMO4321"
                                       shippingAndTotalsCallbackURL:@"https://merchant.com/shipping-and-totals"
                                                           metadata:@{@"subtotal": @"50000"}
                                                              error:&error];
if (!checkout) {
    // Show or log error.localizedDescription
    return;
}

AffirmCheckoutViewController *checkoutViewController = [[AffirmCheckoutViewController alloc] initWithDelegate:self checkout:checkout useVCN:NO getReasonCodes:NO];
UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:checkoutViewController];
[self presentViewController:nav animated:YES completion:nil];
```

The checkout ends with a checkout token, the same as a regular checkout.

## Checkout Button

`AffirmCheckoutButton` is a pre-styled "Buy now with Affirm" button. It does not start a checkout: add a target for `UIControlEventTouchUpInside` and start the checkout yourself. Affirm tracks each click.

```
AffirmCheckoutButton *button = [[AffirmCheckoutButton alloc] initWithPageType:AffirmPageTypeProduct
                                                                         size:AffirmCheckoutButtonSizeMedium
                                                                        theme:AffirmCheckoutButtonThemeDark
                                                                        shape:AffirmCheckoutButtonShapePill
                                                                   buttonText:AffirmCheckoutButtonTextTypeBuyNow
                                                                    fullWidth:NO
                                                                        frame:CGRectZero];
[button addTarget:self action:@selector(startCheckout:) forControlEvents:UIControlEventTouchUpInside];
```

| Property | Values | Default |
| --- | --- | --- |
| `size` | `Small` (44pt), `Medium` (48pt), `Large` (64pt) | `Medium` |
| `theme` | `Dark`, `Light` | `Dark` |
| `shape` | `Sharp`, `Pill`, `Rounded` | `Pill` |
| `buttonText` | `BuyNow` ("Buy now with Affirm"), `Checkout` ("Checkout with Affirm"), `LogoOnly` | `BuyNow` |
| `fullWidth` | `YES` stretches the button to the width you give it | `NO` |

The button sizes itself with Auto Layout, and every property can also be set in Interface Builder. The light theme has no border, so place it on a background that contrasts with white.

### Connected Accounts

Connected Accounts lets returning customers skip signing in to Affirm. Complete the [merchant integration](https://docs.affirm.com/developers/docs/set-up-connected-accounts) first (including storing tokens on your backend), then:

1. Set the account linking ID on the checkout:
    ```objc
    checkout.accountLinkingId = accountLinkingId;
    ```
2. Ask the SDK for a PKCE code challenge and send it to your backend to obtain a session code. The matching code verifier stays inside the SDK.
    ```objc
    [AffirmPrepareAuth prepareAuthWithCompletion:^(AffirmPrepareAuthResult *result) {
        if (result.status == AffirmPrepareAuthStatusPending) {
            // send result.codeChallenge to your backend, which returns a session code
        }
    }];
    ```
    ```swift
    AffirmPrepareAuth.prepareAuth { result in
        if result.status == .pending {
            // send result.codeChallenge to your backend, which returns a session code
        }
    }
    ```
3. Set the session code before presenting checkout:
    ```objc
    AffirmCheckoutViewController *checkoutViewController = [AffirmCheckoutViewController startCheckout:checkout useVCN:NO getReasonCodes:NO delegate:self];
    checkoutViewController.sessionCode = sessionCode;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:checkoutViewController];
    [self presentViewController:nav animated:YES completion:nil];
    ```

The SDK appends the session code and code verifier to the checkout URL, for both regular and VCN checkout. Session codes are single use and expire after 60 seconds, so present checkout right after obtaining one, and call `prepareAuthWithCompletion:` again before the next checkout. Configure `AffirmConfiguration` before calling it; the completion is called on the main queue. If anything is missing or fails, checkout proceeds as a normal checkout. The VCN loan amount flow (`AffirmEligibilityViewController`) does not support Connected Accounts.

## Promotional Messaging

Affirm promotional messaging components—monthly payment messaging and educational modals—show customers how they can use Affirm to finance their purchases. Promos consist of promotional messaging, which appears directly in your app, and a modal, which  offers users an ability to prequalify.

To create promotional messaging view, the SDK provides the `AffirmPromotionalButton` class, only requires the developer to add to their view and configure to implement. The AffirmPromotionalButton is implemented as follows:

```
self.promotionalButton = [[AffirmPromotionalButton alloc] initWithPromoID:nil
                                                                  showCTA:YES
                                                                 pageType:AffirmPageTypeProduct
                                                 presentingViewController:self
                                                                    frame:CGRectMake(0, 0, 315, 34)];
[self.stackView insertArrangedSubview:self.promotionalButton atIndex:0];
```

To show / refresh promotional messaging, use
```
[self.promotionalButton configureByHtmlStylingWithAmount:[NSDecimalNumber decimalNumberWithString:amountText]
                                          affirmLogoType:AffirmLogoTypeName
                                             affirmColor:AffirmColorTypeBlue
                                           remoteFontURL:fontURL
                                            remoteCssURL:cssURL];
```
or
```
self.promotionalButton.configure(amount: NSDecimalNumber(string: amountText),
                         affirmLogoType: .name,
                            affirmColor: .blue,
                                   font: UIFont.italicSystemFont(ofSize: 15),
                              textColor: .gray)
```

If you have got the html raw string, you could show the promotional messaging using
```
[self.promotionalButton configureWithHtmlString:html
                                         amount:amount
                                  remoteFontURL:fontURL
                                   remoteCssURL:cssURL];
```
**[Note: the amount fields passed to the promotional messaging configuration methods should be in dollars (no cents), so it is best practice to round up to the nearest dollar before passing.]**

If you want to use local fonts, you need do following steps:
> 1. Add the font files to your project (make sure that the files are targeted properly to your application)
> 2. Add the font files to yourApp-Info.plist
> 3. Use the font in your CSS file, for example
```
@font-face
{
font-family: 'OpenSansCondensed-Bold';
src: local('OpenSansCondensed-Bold'),url('OpenSansCondensed-Bold.ttf') format('truetype');
}

body {
font-family: 'OpenSansCondensed-Light';
font-weight: normal;
!important;
}
```
**[Note: if no promotional message returned, the button will be hidden automatically]**

### HTML rendering for the native API

Affirm can switch `configureWithAmount:…` (`configure(amount:…)` in Swift) from native text to HTML, so the promo can show the same styled badges as on the web. Affirm turns this on from its side, in the promo response; no code change is needed. When it is on:

- The promo is shown in the button's web view, with your font, size and text color carried over, centered in the button like the native text.
- If the HTML fails or is not ready within 5 seconds, the button shows the native text from the same response instead. It does not make a second request.
- Tapping and VoiceOver work as before. VoiceOver reads the promo as one button, labelled with the promo text.

The button keeps native text, even when Affirm turns HTML on, if:

- **The font has no HTML mapping.** Only the system, serif and monospaced system fonts map, each in regular, bold, italic and bold italic, for example `[UIFont systemFontOfSize:15]`, `[UIFont italicSystemFontOfSize:15]` or `[UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightRegular]`. Other weights, the rounded design, named fonts such as Helvetica, and your app's own fonts stay native. To show a custom font in HTML, use `configureByHtmlStylingWithAmount:…` with your own font or CSS; that path has no native fallback.
- **You opt out:**
  ```
  [AffirmConfiguration sharedInstance].useLegacyNativeRendering = YES;
  ```
  It is read each time a promo is configured, so a change applies from the next `configure…` call. It does not affect `configureByHtmlStylingWithAmount:…` or `configureWithHtmlString:…`, which always use HTML.

What to expect whenever a promo is shown as HTML, including `configureByHtmlStylingWithAmount:…` and `configureWithHtmlString:…`:

- **Promo HTML is sanitized.** Scripts, event handlers, inline `style`, ARIA attributes, `id`, `name`, `data-*` attributes and non-https links and images are removed. Style the promo through classes in your stylesheet.
- **Stylesheets and fonts are restricted.** `remoteCssURL` and `remoteFontURL` must be https URLs or files inside your app bundle, and your stylesheets, fonts and images must load within 5 seconds. With `configureByHtmlStylingWithAmount:…` and `configureWithHtmlString:…`, a failure hides the button instead of showing native text.
- **Layout can differ slightly.** Line wrapping and spacing can differ a little from native text.
- **There is a cost.** A web view uses more memory and takes longer to start than the native button, most noticeably for the first promo after launch.

Tapping on the Promotional button automatically opens a modal in an `AffirmPrequalModalViewController` with more information, including (if you have it configured) a button that prompts the user to prequalify for Affirm financing.

To display the AffirmPromoModal outside of tapping on the AffirmPromotionalButton, you may initialize and display an instance of the promo modal viewController as follows:

```
AffirmPromoModalViewController *viewController = [[AffirmPromoModalViewController alloc] initWithPromoId:@"promo_id" amount:amount delegate:delegate];
UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:viewController];
[self.presentingViewController presentViewController:nav animated:YES completion:nil];
```

## Retrieve raw string from As low as message

You can retrieve raw string using `AffirmDataHandler`.

```
NSDecimalNumber *dollarPrice = [NSDecimalNumber decimalNumberWithString:self.amountTextField.text];
[AffirmDataHandler getPromoMessageWithPromoID:nil
                                       amount:dollarPrice
                                      showCTA:YES
                                     pageType:AffirmPageTypeBanner
                                     logoType:AffirmLogoTypeName
                                    colorType:AffirmColorTypeBlue
                                         font:[UIFont boldSystemFontOfSize:15]
                                    textColor:[UIColor grayColor]
                     presentingViewController:self
                            completionHandler:^(NSAttributedString *attributedString, UIViewController *viewController, NSError *error) {
                                [self.promoButton setAttributedTitle:attributedString forState:UIControlStateNormal];
                                self.promoViewController = viewController;
}];
```
After that, you could present promo modal using
```
UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:self.promoViewController];
[self presentViewController:nav animated:YES completion:nil];
```

## Track Order Confirmed

The trackOrderConfirmed event triggers when a customer completes their purchase. The SDK provides the  `AffirmOrderTrackerViewController` class to track it, it requires `AffirmOrder` and an array with `AffirmProduct`.

```
[AffirmOrderTrackerViewController trackOrder:order products:@[product0, product1]];
```

**[Note: this feature will be improved after the endpoint is ready for app and it will be disappeared after 5 seconds]**

Example
=======

A demo app that integrates Affirm is included in the repo. You may clone our [GitHub repository](https://github.com/Affirm/affirm-merchant-sdk-ios) into a new XCode project folder and run the Examples project.

Both the Objective-C (`Examples`) and Swift (`ExamplesSwift`) apps have two screens for the HTML rendering of the native API, opened from buttons on the main screen. Both screens can rewrite the promo response in the app, to try Affirm's HTML switch whatever the server sends for your merchant (`PromoFlagSimulator`, for the example apps only):

- **Native → HTML render demo** shows a promo from the native API, how it was rendered and why, and the promo response it was rendered from. You can use the real API response or a mocked one (HTML on, HTML off, switch missing, unsafe markup, HTML that fails), change the font and the text color, and turn on `useLegacyNativeRendering`.
- **Promos in a table view** shows a promo with a different amount in each of 100 rows, and counts how often cells are created, reused and configured again while you scroll.

The **Connected Accounts** screen runs a checkout with an account linking ID. Without a session code, the checkout is a standard one, which is how a new customer links their account. For a returning customer, tap **Get code challenge**, have your server exchange the challenge and the customer's refresh token for a session code, paste the session code, and start checkout within 60 seconds. The exchange needs your private key, so the example app does not do it. **Clear sessions & cookies** signs the customer out of Affirm between the two checkouts.

Upgrade
==============

If you are using an older version of the SDK, you can refer to this [upgrade document](https://github.com/Affirm/affirm-merchant-sdk-ios/blob/master/UPGRADE.md). We recommend that you install the lastest version of this SDK to access the most up-to-date features and experience. 

Changelog
==============

All notable changes to this project will be documented in [changelog document](https://github.com/Affirm/affirm-merchant-sdk-ios/blob/master/CHANGELOG.md).

Package Size
==============

Final Binary Size: 0.67 MB
