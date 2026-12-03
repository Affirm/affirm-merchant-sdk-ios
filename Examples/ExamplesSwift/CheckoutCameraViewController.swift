//
//  CheckoutCameraViewController.swift
//  ExamplesSwift
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

import AVFoundation
import OSLog
import UIKit
import WebKit
import AffirmSDK

/// Starts a UK checkout so the checkout web view can ask for the camera and microphone, as the UK
/// identity verification step does, or opens a test page in that web view that asks for them.
/// Shows the app's permission state, the checkout result and the SDK's log.
final class CheckoutCameraViewController: UIViewController {

    private static let testPageTimeout: TimeInterval = 30

    // AffirmConfiguration keeps the last configured key, which may be a US one, so the UK key
    // entered here is kept for the next visit.
    private static var publicKey: String?

    private struct SavedConfiguration {
        let publicKey: String
        let environment: AffirmEnvironment
        let locale: String
        let countryCode: String
        let currency: String
        let merchantName: String?
    }

    private struct LogLine {
        let date: Date
        let text: String
    }

    private let originalConfiguration: SavedConfiguration
    private let originalLogPrinted: Bool
    private let stackView = UIStackView()
    private let publicKeyTextField = UITextField()
    private let logView = UITextView()
    private var permissionStatusLabel: UILabel!
    private var resultLabel: UILabel!
    private var loadingObservation: NSKeyValueObservation?
    private var testPageTimer: Timer?
    private var activeObserver: NSObjectProtocol?

    private var logStart = Date()
    private var logMarks: [LogLine] = []
    private var logTimer: Timer?
    private var readingLog = false

    init() {
        let configuration = AffirmConfiguration.shared
        originalConfiguration = SavedConfiguration(publicKey: configuration.publicKey,
                                                   environment: configuration.environment,
                                                   locale: configuration.locale,
                                                   countryCode: configuration.countryCode,
                                                   currency: configuration.currency,
                                                   merchantName: configuration.merchantName)
        originalLogPrinted = AffirmLogger.shared.enableLogPrinted
        super.init(nibName: nil, bundle: nil)
        title = "Checkout camera and microphone"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        testPageTimer?.invalidate()
        logTimer?.invalidate()
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        // The SDK only prints its log, which this screen shows, when this is on.
        AffirmLogger.shared.enableLogPrinted = true
        buildLayout()
        showPermissionStatus()
        activeObserver = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.showPermissionStatus()
        }
        logTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.refreshLog()
        }
    }

    // MARK: - Layout

    private func buildLayout() {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.keyboardDismissMode = .onDrag
        view.addSubview(scrollView)

        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        stackView.alignment = .leading
        stackView.spacing = 8
        scrollView.addSubview(stackView)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: safeArea.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20),
            stackView.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20),
        ])

        addHeader("Permissions")
        addNote("This app declares NSCameraUsageDescription and NSMicrophoneUsageDescription in its Info.plist; the SDK does not. To test a denial again, turn them off in the app settings.")
        permissionStatusLabel = addLabel()
        permissionStatusLabel.font = .monospacedSystemFont(ofSize: 15, weight: .regular)
        addButton(title: "App settings", action: #selector(openAppSettings))

        addHeader("Merchant")
        let environment = AffirmConfiguration.shared.isProductionEnvironment ? "production" : "sandbox"
        addNote("Environment: \(environment), country GBR. Use a UK public key; the SDK only grants the camera and microphone on UK checkout.")
        publicKeyTextField.borderStyle = .roundedRect
        publicKeyTextField.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        publicKeyTextField.placeholder = "Public key"
        publicKeyTextField.autocapitalizationType = .allCharacters
        publicKeyTextField.autocorrectionType = .no
        publicKeyTextField.clearButtonMode = .whileEditing
        publicKeyTextField.returnKeyType = .done
        publicKeyTextField.accessibilityLabel = "public key input"
        publicKeyTextField.text = Self.publicKey ?? originalConfiguration.publicKey
        publicKeyTextField.delegate = self
        stackView.addArrangedSubview(publicKeyTextField)
        publicKeyTextField.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
        addButton(title: "Checkout", action: #selector(startCheckout))
        resultLabel = addLabel()

        addHeader("Media test page")
        addNote("Starts a checkout, then replaces it in the SDK's web view with a page on the checkout's origin that asks for the camera, the microphone or both. Use it to allow or deny each one, which the UK verification step, asking only for the camera, does not cover.")
        addButton(title: "Open the media test page", action: #selector(openTestPage))

        let logHeader = UILabel()
        logHeader.text = "SDK log since the last checkout"
        logHeader.font = .preferredFont(forTextStyle: .headline)
        let copyButton = UIButton(type: .system)
        copyButton.setTitle("Copy", for: .normal)
        copyButton.addTarget(self, action: #selector(copyLog), for: .touchUpInside)
        copyButton.setContentHuggingPriority(.required, for: .horizontal)
        let logRow = UIStackView(arrangedSubviews: [logHeader, copyButton])
        if let last = stackView.arrangedSubviews.last {
            stackView.setCustomSpacing(16, after: last)
        }
        stackView.addArrangedSubview(logRow)
        logRow.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true

        logView.isEditable = false
        logView.isScrollEnabled = false
        logView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        logView.backgroundColor = .secondarySystemBackground
        logView.textContainerInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        stackView.addArrangedSubview(logView)
        logView.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
    }

    @discardableResult
    private func addLabel() -> UILabel {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .body)
        label.numberOfLines = 0
        stackView.addArrangedSubview(label)
        return label
    }

    private func addHeader(_ text: String) {
        if let last = stackView.arrangedSubviews.last {
            stackView.setCustomSpacing(20, after: last)
        }
        let label = addLabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
    }

    private func addNote(_ text: String) {
        let label = addLabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = .secondaryLabel
    }

    private func addButton(title: String, action: Selector) {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.addTarget(self, action: action, for: .touchUpInside)
        stackView.addArrangedSubview(button)
    }

    // MARK: - Permissions

    private func showPermissionStatus() {
        permissionStatusLabel.text = """
        Camera: \(describe(AVCaptureDevice.authorizationStatus(for: .video)))
        Microphone: \(describe(AVCaptureDevice.authorizationStatus(for: .audio)))
        """
    }

    private func describe(_ status: AVAuthorizationStatus) -> String {
        switch status {
        case .authorized: return "granted"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "not asked yet"
        @unknown default: return "unknown"
        }
    }

    @objc private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Checkout

    @objc private func startCheckout() {
        disarmTestPage()
        start()
    }

    @objc private func openTestPage() {
        guard let checkoutViewController = start() else {
            return
        }
        // The web view is created in viewDidLoad.
        checkoutViewController.loadViewIfNeeded()
        armTestPage(in: checkoutViewController.webView)
    }

    /// Returns nil when the checkout could not start.
    @discardableResult
    private func start() -> AffirmCheckoutViewController? {
        view.endEditing(true)
        let publicKey = publicKeyTextField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !publicKey.isEmpty else {
            resultLabel.text = "Enter a public key"
            return nil
        }
        Self.publicKey = publicKey
        // The SDK only grants camera requests on uk.affirm.com pages, so the demo checks out in the UK.
        AffirmConfiguration.shared.configure(publicKey: publicKey,
                                             environment: originalConfiguration.environment,
                                             locale: "en_GB",
                                             countryCode: "GBR",
                                             currency: "GBP",
                                             merchantName: originalConfiguration.merchantName)

        logStart = Date()
        logMarks.removeAll()
        mark("Start checkout")
        resultLabel.text = "Started checkout"

        let checkoutViewController = AffirmCheckoutViewController(delegate: self, checkout: ukCheckout(), useVCN: false, getReasonCodes: false)
        let nav = UINavigationController(rootViewController: checkoutViewController)
        nav.presentationController?.delegate = self
        present(nav, animated: true)
        return checkoutViewController
    }

    private func ukCheckout() -> AffirmCheckout {
        let item = AffirmItem(name: "Great Deal Wheel",
                              sku: "wheel",
                              unitPrice: NSDecimalNumber(string: "1000"),
                              quantity: 1,
                              url: URL(string: "https://merchant.com/great_deal_wheel"))
        let shipping = AffirmShippingDetail(name: "John Smith", email: nil, phoneNumber: nil, line1: "1 Oxford Street", line2: "", city: "London", state: "London", zipCode: "W1D 1AN", countryCode: "GBR")
        let checkout = AffirmCheckout(items: [item],
                                      shipping: shipping,
                                      taxAmount: NSDecimalNumber(string: "100"),
                                      shippingAmount: .zero,
                                      discounts: nil,
                                      metadata: nil,
                                      financingProgram: nil,
                                      orderId: "camera-demo")
        checkout.billing = AffirmBillingDetail(name: "John Smith", email: nil, phoneNumber: nil, line1: "1 Oxford Street", line2: "", city: "London", state: "London", zipCode: "W1D 1AN", countryCode: "GBR")
        return checkout
    }

    private func showResult(_ result: String) {
        disarmTestPage()
        resultLabel.text = result
        showPermissionStatus()
        refreshLog()
    }

    // MARK: - Media test page

    /// Once the checkout page has loaded in `webView`, replaces it with the media test page.
    private func armTestPage(in webView: WKWebView) {
        disarmTestPage()
        loadingObservation = webView.observe(\.isLoading, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async {
                self?.loadingChanged(in: webView)
            }
        }
        testPageTimer = Timer.scheduledTimer(withTimeInterval: Self.testPageTimeout, repeats: false) { [weak self] _ in
            self?.disarmTestPage()
            self?.resultLabel.text = "Checkout did not load within \(Int(Self.testPageTimeout)) s"
        }
    }

    private func disarmTestPage() {
        testPageTimer?.invalidate()
        testPageTimer = nil
        loadingObservation = nil
    }

    private func loadingChanged(in webView: WKWebView) {
        // The SDK loads the checkout URL once the checkout is created; a page loaded earlier would be replaced.
        guard loadingObservation != nil, !webView.isLoading,
              let url = webView.url, url.scheme == "https", let host = url.host, !host.isEmpty,
              let origin = URL(string: "https://\(host)/"),
              let pageURL = Bundle.main.url(forResource: "media_test_page", withExtension: "html"),
              let page = try? String(contentsOf: pageURL, encoding: .utf8) else {
            return
        }
        disarmTestPage()
        mark("Open the media test page")
        // The SDK only answers media requests on uk.affirm.com pages, so the page gets the checkout's
        // origin. It needs a UK public key.
        webView.loadHTMLString(page, baseURL: origin)
    }

    // MARK: - Log

    private func mark(_ text: String) {
        logMarks.append(LogLine(date: Date(), text: "--- \(text)"))
        refreshLog()
    }

    /// Shows the SDK's NSLog lines since the last checkout, read back from this process's log.
    private func refreshLog() {
        guard !readingLog, presentedViewController == nil else {
            return
        }
        readingLog = true
        let start = logStart
        let marks = logMarks
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var lines = marks
            if let store = try? OSLogStore(scope: .currentProcessIdentifier),
               let entries = try? store.getEntries(at: store.position(date: start)) {
                for case let entry as OSLogEntryLog in entries where entry.date >= start {
                    // The SDK logs through NSLog, which has no subsystem, with the event name in brackets.
                    guard entry.subsystem.isEmpty, entry.composedMessage.hasPrefix("[") else {
                        continue
                    }
                    let text = entry.composedMessage.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                    lines.append(LogLine(date: entry.date, text: text))
                }
            }
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss"
            let text = lines.sorted { $0.date < $1.date }
                .map { "\(formatter.string(from: $0.date)) \($0.text)" }
                .joined(separator: "\n")
            DispatchQueue.main.async {
                guard let self else {
                    return
                }
                self.readingLog = false
                if self.logView.text != text {
                    self.logView.text = text
                }
            }
        }
    }

    @objc private func copyLog() {
        UIPasteboard.general.string = logView.text
    }

    // MARK: - Actions

    @objc private func close() {
        logTimer?.invalidate()
        disarmTestPage()
        AffirmLogger.shared.enableLogPrinted = originalLogPrinted
        let saved = originalConfiguration
        AffirmConfiguration.shared.configure(publicKey: saved.publicKey, environment: saved.environment, locale: saved.locale, countryCode: saved.countryCode, currency: saved.currency, merchantName: saved.merchantName)
        dismiss(animated: true)
    }

    private func finishCheckout(_ checkoutViewController: UIViewController, result: String) {
        checkoutViewController.dismiss(animated: true) { [weak self] in
            self?.showResult(result)
        }
    }
}

extension CheckoutCameraViewController: UITextFieldDelegate {

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

extension CheckoutCameraViewController: UIAdaptivePresentationControllerDelegate {

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        showResult("Cancelled")
    }
}

extension CheckoutCameraViewController: AffirmCheckoutDelegate {

    func checkout(_ checkoutViewController: AffirmCheckoutViewController, completedWithToken checkoutToken: String) {
        finishCheckout(checkoutViewController, result: "Success, token: \(checkoutToken)")
    }

    func vcnCheckout(_ checkoutViewController: UIViewController, completedWith creditCard: AffirmCreditCard) {
        finishCheckout(checkoutViewController, result: "Unexpected VCN card")
    }

    func checkoutCancelled(_ checkoutViewController: UIViewController) {
        finishCheckout(checkoutViewController, result: "Cancelled")
    }

    func checkoutCancelled(_ checkoutViewController: AffirmCheckoutViewController, checkoutCanceledWithReason reasonCode: AffirmReasonCode) {
        finishCheckout(checkoutViewController, result: "Cancelled, reason: \(reasonCode.reason)")
    }

    func checkout(_ checkoutViewController: AffirmCheckoutViewController, didFailWithError error: Error) {
        finishCheckout(checkoutViewController, result: "Error: \(error.localizedDescription)")
    }
}
