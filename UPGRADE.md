How to upgrade? 
====================
To upgrade to version 6.0.0, review the installation and migration requirements below.

## Version
Version **6.0.0 requires iOS 15.0 or later**. Use [Swift Package Manager](README.md#swift-package-manager-recommended) as the primary installation method. Existing CocoaPods integrations can use the direct Git-tag option below.

## Fetch updated library

### Swift Package Manager

In Xcode, add `https://github.com/Affirm/affirm-merchant-sdk-ios.git`, select **Up to Next Major Version** starting at **6.0.0**, and add **AffirmSDK** to your app target. If the package is already installed, update its version requirement to allow 6.0.0 and resolve the dependency again. See the [installation instructions](README.md#swift-package-manager-recommended).

### CocoaPods

Replace the existing `AffirmSDK` declaration in your Podfile with:

```ruby
pod 'AffirmSDK', :git => 'https://github.com/Affirm/affirm-merchant-sdk-ios.git', :tag => '6.0.0'
```

Run `pod update AffirmSDK`. Version 6.0.0 is distributed through Git rather than public CocoaPods Trunk; updating the Trunk specs repository or running `pod search AffirmSDK` will not make this version available. For subsequent releases, update `:tag` to the published version.


## Version 6.0.0: what changes for promotional messaging

No API is removed or renamed, and existing code compiles unchanged. Check the following before you ship:

- **The minimum iOS version is now 15.0** in CocoaPods, Swift Package Manager and the Xcode project.
- **`configureWithAmount:…` can render as HTML.** When Affirm turns this on for the promo, the native API shows the promo HTML in the button's web view with your font, size and text color, and falls back to the native text if the HTML fails or takes longer than 5 seconds. Fonts other than the system, serif and monospaced system fonts (regular, bold, italic, bold italic) always stay native. See [HTML rendering for the native API](README.md#html-rendering-for-the-native-api).
- **To keep native text**, opt out before configuring promos:
  ```
  [AffirmConfiguration sharedInstance].useLegacyNativeRendering = YES;
  ```
- **Promo HTML is sanitized** in every HTML mode, including `configureByHtmlStylingWithAmount:…` and `configureWithHtmlString:…`. Inline `style`, ARIA attributes, `id`, `name`, `data-*`, scripts, event handlers and non-https links and images are removed, so move any styling you rely on into your stylesheet's classes.
- **`remoteCssURL` and `remoteFontURL` must be https or files in your app bundle.** The stylesheets, fonts and promo images must also load within 5 seconds. Otherwise the HTML promo fails and the button is hidden, because explicit HTML never falls back to native text.
- **VoiceOver reads a promo as one button.** If your UI tests find promo text inside the web view, find the button by its accessibility label instead.

## Earlier SDK API migrations

The following API migrations apply when upgrading from older SDK releases; they are not new changes introduced by 6.0.0.

- `AffirmConfiguration` can be setup with simplified method. Current implementation is as follows:
  ```
  [[AffirmConfiguration sharedInstance] configureWithPublicKey:@"PUBLIC_API_KEY" environment:AffirmEnvironmentSandbox];
  ```

  >  ~~AffirmConfiguration *config = [AffirmConfiguration configurationWithPublicAPIKey:@"PUBLIC_API_KEY" environment:AffirmEnvironmentSandbox];~~
  ~~[AffirmConfiguration setSharedConfiguration:config];~~
  

- ~~`AffirmCheckoutType`~~ was deprecated, no need to pass this paramter when start checkout. Activity indicator was built into the webview controller, automatically show/hidden according to the loading progress. Current implementation is as follows:
  
  ``` 
  AffirmCheckoutViewController *checkoutVC = [AffirmCheckoutViewController startCheckout:checkout delegate:self];
  ```

  > ~~AffirmCheckoutViewController *checkoutVC = [AffirmCheckoutViewController startCheckout:checkout checkoutType:AffirmCheckoutTypeAutomatic useVCN:NO delegate:self];~~


- ~~`AffirmErrorModal`~~ was deprecated. Developer can handle callback flexibly when checkout creation was failed. 
  ```
  - (void)checkout:(AffirmCheckoutViewController *)checkoutViewController didFailWithError:(NSError *)error;
  ```

  > ~~`- (void)checkout:(AffirmCheckoutViewController *)checkoutVC creationFailedWithError:(NSError *)error`~~

- ~~`AffirmAsLowAsButton`~~ is modified to `AffirmPromotionalButton`. Current implementation is as follows:

	```
	AffirmPromotionalButton *button = [[AffirmPromotionalButton alloc] initWithPromoID:@"promoID"
                                                                              showCTA:showCTA
                                                             presentingViewController:viewController
                                                                                frame:frame];
	```
	`AffirmPromotionalButton` now suppports Interface builder.
	
	`presentingViewController` must implement `AffirmPrequalDelegate`.
	
- ~~`AffirmAsLowAsData`~~ was deprecated. Promotional information is modified from `AffirmPromoRequest`, the processing of attribute text is encapsulated in `AffirmPromotionalButton`.

-  `AffirmPrequalDelegate` provides a callback when prequalify flow fails.

-  ~~`totalAmount`~~ was renamed to `payoutAmount` and ~~`total`~~ was renamed to `totalAmount` in `AffirmCheckout` Class.

## Rebuild and ship
Rebuild you project, if there is no compile error and AffirmSDK work as you expected. **Congratulations!** you can ship it now.
