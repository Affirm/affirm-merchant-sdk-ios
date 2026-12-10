//
//  ConnectedAccountsViewController.swift
//  ExamplesSwift
//
//  Copyright © 2026 Affirm, Inc. All rights reserved.
//

import UIKit
import WebKit
import AffirmSDK

/// Connected Accounts: prepareAuth, the merchant server's session code exchange, then a checkout with the
/// session code. The mock server's session codes are rejected by Affirm, so those checkouts still ask the
/// customer to sign in; Manual takes a real session code instead.
final class ConnectedAccountsViewController: UIViewController {

    private enum Server: Int, CaseIterable {
        case linked, notLinked, tokenRejected, manual

        var title: String {
            switch self {
            case .linked: return "Linked"
            case .notLinked: return "Not linked"
            case .tokenRejected: return "Token rejected"
            case .manual: return "Manual"
            }
        }
    }

    private static let noChallenge = "No code challenge yet"

    private let backend = MockMerchantBackend()
    private let originalPublicKey = AffirmConfiguration.shared.publicKey
    private let originalEnvironment = AffirmConfiguration.shared.environment
    private let originalLocale = AffirmConfiguration.shared.locale
    private let originalCountryCode = AffirmConfiguration.shared.countryCode
    private let originalCurrency = AffirmConfiguration.shared.currency
    private let originalMerchantName = AffirmConfiguration.shared.merchantName

    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private var publicKeyField: UITextField!
    private var accountLinkingIdField: UITextField!
    private let serverControl = UISegmentedControl(items: Server.allCases.map(\.title))
    private let manualSection = UIStackView()
    private var codeChallengeLabel: UILabel!
    private var sessionCodeField: UITextField!
    private var errorLabel: UILabel!
    private var logLabel: UILabel!
    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private var server: Server {
        Server(rawValue: serverControl.selectedSegmentIndex) ?? .linked
    }

    init() {
        super.init(nibName: nil, bundle: nil)
        title = "Connected Accounts"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        buildLayout()
        updateManualSection()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true {
            backend.cancel()
            // Leave the rest of the example app with its configured merchant.
            AffirmConfiguration.shared.configure(publicKey: originalPublicKey, environment: originalEnvironment, locale: originalLocale,
                                                 countryCode: originalCountryCode, currency: originalCurrency, merchantName: originalMerchantName)
        }
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    // MARK: - Layout

    private func buildLayout() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.keyboardDismissMode = .onDrag
        view.addSubview(scrollView)

        stackView.axis = .vertical
        stackView.spacing = 12
        stackView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stackView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20),
            stackView.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20),
        ])

        let environment = originalEnvironment == .production ? "Production" : "Sandbox"
        addHeader("Merchant",
                  note: "Environment: \(environment). Use a US merchant enabled for Connected Accounts; checkout uses USD and a US address.",
                  to: stackView)
        publicKeyField = addTextField(placeholder: "Merchant public key", identifier: "ca-public-key", to: stackView)
        publicKeyField.text = originalPublicKey
        accountLinkingIdField = addTextField(placeholder: "Account linking ID (your stable customer ID)", identifier: "ca-account-linking-id", to: stackView)
        accountLinkingIdField.text = "demo_customer_1"

        addHeader("Merchant server",
                  note: "The mock server returns fake session codes that Affirm rejects, so checkout still asks the customer to sign in. To test acceleration, choose Manual and paste a real session code.",
                  to: stackView)
        serverControl.selectedSegmentIndex = Server.linked.rawValue
        serverControl.apportionsSegmentWidthsByContent = true
        serverControl.addTarget(self, action: #selector(updateManualSection), for: .valueChanged)
        stackView.addArrangedSubview(serverControl)

        manualSection.axis = .vertical
        manualSection.spacing = 8
        addHeader("Manual",
                  note: "Get a code challenge and have your server exchange it for a session code (POST /api/pba/v1/oauth/session). Paste the code and start checkout within 60 seconds. The session code only works with this challenge, and only once.",
                  to: manualSection)
        codeChallengeLabel = label(Self.noChallenge, style: .footnote)
        codeChallengeLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        codeChallengeLabel.accessibilityIdentifier = "ca-code-challenge"
        manualSection.addArrangedSubview(codeChallengeLabel)
        let challengeButtons = UIStackView(arrangedSubviews: [
            button("Get code challenge", action: #selector(showCodeChallenge)),
            button("Copy", action: #selector(copyCodeChallenge)),
        ])
        challengeButtons.distribution = .fillEqually
        manualSection.addArrangedSubview(challengeButtons)
        sessionCodeField = addTextField(placeholder: "Session code", identifier: "ca-session-code", to: manualSection)
        stackView.addArrangedSubview(manualSection)

        errorLabel = label("", style: .footnote)
        errorLabel.textColor = .systemRed
        errorLabel.isHidden = true
        stackView.addArrangedSubview(errorLabel)
        stackView.addArrangedSubview(button("Checkout", action: #selector(startCheckoutTapped)))
        stackView.addArrangedSubview(button("VCN checkout", action: #selector(startVCNCheckoutTapped)))

        addHeader("Sign out",
                  note: "Removes USER_ARI_SIGNED_COOKIE, session, and PARTITIONED_USER_SESSION so the next checkout is signed out. Use this between the first and second checkout in the Connected Accounts testing guide.",
                  to: stackView)
        stackView.addArrangedSubview(button("Clear sessions & cookies", action: #selector(clearAffirmCookies)))

        addHeader("Steps", note: "In-app log of each step. Also printed to the Xcode console as [Connected Accounts].", to: stackView)
        stackView.addArrangedSubview(button("Copy log", action: #selector(copyLog)))
        logLabel = label("(empty)", style: .caption1)
        logLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        logLabel.textColor = .label
        logLabel.backgroundColor = .secondarySystemBackground
        logLabel.accessibilityIdentifier = "ca-log"
        stackView.addArrangedSubview(logLabel)
    }

    private func addHeader(_ title: String, note: String, to stackView: UIStackView) {
        let titleLabel = label(title, style: .headline)
        stackView.addArrangedSubview(titleLabel)
        stackView.setCustomSpacing(4, after: titleLabel)
        let noteLabel = label(note, style: .footnote)
        noteLabel.textColor = .secondaryLabel
        stackView.addArrangedSubview(noteLabel)
    }

    private func label(_ text: String, style: UIFont.TextStyle) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        return label
    }

    private func addTextField(placeholder: String, identifier: String, to stackView: UIStackView) -> UITextField {
        let textField = UITextField()
        textField.borderStyle = .roundedRect
        textField.placeholder = placeholder
        textField.accessibilityIdentifier = identifier
        textField.autocapitalizationType = .none
        textField.autocorrectionType = .no
        textField.clearButtonMode = .whileEditing
        stackView.addArrangedSubview(textField)
        return textField
    }

    private func button(_ title: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    @objc private func updateManualSection() {
        manualSection.isHidden = server != .manual
    }

    // MARK: - Log

    private func log(_ message: String) {
        let line = "\(timeFormatter.string(from: Date()))  \(message)"
        print("[Connected Accounts] \(message)")
        if logLabel.text == nil || logLabel.text?.isEmpty == true || logLabel.text == "(empty)" {
            logLabel.text = line
        } else {
            logLabel.text! += "\n" + line
        }
        view.layoutIfNeeded()
        let rect = logLabel.convert(logLabel.bounds, to: scrollView).insetBy(dx: 0, dy: -20)
        scrollView.scrollRectToVisible(rect, animated: true)
    }

    @objc private func copyLog() {
        UIPasteboard.general.string = logLabel.text
    }

    // MARK: - Actions

    @objc private func showCodeChallenge() {
        applyMerchantFromFields()
        AffirmPrepareAuth.prepareAuth { result in
            self.codeChallengeLabel.text = result.codeChallenge ?? Self.noChallenge
            self.log(result.codeChallenge.map { "prepareAuth: code challenge \($0)" } ?? "prepareAuth: unavailable")
        }
    }

    @objc private func copyCodeChallenge() {
        UIPasteboard.general.string = codeChallengeLabel.text
    }

    private func describe(_ cookie: HTTPCookie) -> String {
        "\(cookie.name) domain=\(cookie.domain) path=\(cookie.path)"
    }

    @objc private func clearAffirmCookies() {
        // Testing guide: remove USER_ARI_SIGNED_COOKIE, session, and PARTITIONED_USER_SESSION so the user is not signed in.
        let names: Set = ["USER_ARI_SIGNED_COOKIE", "session", "PARTITIONED_USER_SESSION"]
        var removed: [String] = []

        log("Clearing cookies USER_ARI_SIGNED_COOKIE, session, and PARTITIONED_USER_SESSION…")
        for cookie in HTTPCookieStorage.shared.cookies ?? [] where names.contains(cookie.name) {
            let line = "NSHTTPCookieStorage: \(describe(cookie))"
            HTTPCookieStorage.shared.deleteCookie(cookie)
            removed.append(line)
            log("Deleted \(line)")
        }

        let store = WKWebsiteDataStore.default().httpCookieStore
        store.getAllCookies { cookies in
            let group = DispatchGroup()
            for cookie in cookies where names.contains(cookie.name) {
                let line = "WKHTTPCookieStore: \(self.describe(cookie))"
                group.enter()
                store.delete(cookie) {
                    DispatchQueue.main.async {
                        removed.append(line)
                        self.log("Deleted \(line)")
                        group.leave()
                    }
                }
            }
            group.notify(queue: .main) {
                let summary = removed.isEmpty
                    ? "No USER_ARI_SIGNED_COOKIE, session, or PARTITIONED_USER_SESSION cookies were present."
                    : removed.joined(separator: "\n")
                self.log(removed.isEmpty
                         ? "Finished clearing cookies (none found)"
                         : "Finished clearing cookies (\(removed.count) deleted)")
                let alert = UIAlertController(title: "Cookies cleared", message: summary, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self.present(alert, animated: true)
            }
        }
    }

    @objc private func startCheckoutTapped() {
        start(useVCN: false)
    }

    @objc private func startVCNCheckoutTapped() {
        start(useVCN: true)
    }

    private func showError(_ message: String?) {
        errorLabel.text = message
        errorLabel.isHidden = message == nil
    }

    private func trimmedText(of textField: UITextField) -> String {
        (textField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func applyMerchantFromFields() {
        AffirmConfiguration.shared.configure(publicKey: trimmedText(of: publicKeyField), environment: originalEnvironment, locale: "en_US",
                                             countryCode: "USA", currency: "USD", merchantName: originalMerchantName)
    }

    private func start(useVCN: Bool) {
        let publicKey = trimmedText(of: publicKeyField)
        let accountLinkingId = trimmedText(of: accountLinkingIdField)
        let manualSessionCode = trimmedText(of: sessionCodeField)
        if publicKey.isEmpty {
            showError("Enter a public key")
            return
        }
        if accountLinkingId.isEmpty {
            showError("Enter an account linking ID")
            return
        }
        if server == .manual && manualSessionCode.isEmpty {
            showError("Paste the session code your server created from this code challenge")
            return
        }
        showError(nil)
        view.endEditing(true)
        applyMerchantFromFields()
        backend.cancel()

        log("— \(publicKey) · \(accountLinkingId) · \(server.title)\(useVCN ? " · VCN" : "")")
        switch server {
        case .manual:
            startManualCheckout(accountLinkingId: accountLinkingId, useVCN: useVCN, sessionCode: manualSessionCode)
            return
        case .linked:
            backend.mode = .linked
        case .notLinked:
            backend.mode = .notLinked
        case .tokenRejected:
            backend.mode = .tokenRejected
        }

        AffirmPrepareAuth.prepareAuth { result in
            guard result.status == .pending, let codeChallenge = result.codeChallenge else {
                self.log("prepareAuth: unavailable, checking out without a session code")
                self.startCheckout(accountLinkingId: accountLinkingId, useVCN: useVCN, sessionCode: nil)
                return
            }
            self.log("prepareAuth: code challenge \(codeChallenge)")
            self.backend.requestSessionCode(accountLinkingId: accountLinkingId, codeChallenge: codeChallenge) { sessionCode, detail in
                self.log("Merchant server: \(detail)")
                self.startCheckout(accountLinkingId: accountLinkingId, useVCN: useVCN, sessionCode: sessionCode)
            }
        }
    }

    private func startManualCheckout(accountLinkingId: String, useVCN: Bool, sessionCode: String) {
        let shownChallenge = codeChallengeLabel.text
        AffirmPrepareAuth.prepareAuth { result in
            if let codeChallenge = result.codeChallenge {
                if codeChallenge != shownChallenge {
                    self.log("prepareAuth: code challenge \(codeChallenge) is not the one shown, so Affirm will reject the session code. Get a new challenge.")
                }
            } else {
                self.log("prepareAuth: unavailable, the session code will be ignored")
            }
            // Both are single use: the next checkout needs a new challenge and session code.
            self.codeChallengeLabel.text = Self.noChallenge
            self.sessionCodeField.text = nil
            self.startCheckout(accountLinkingId: accountLinkingId, useVCN: useVCN, sessionCode: sessionCode)
        }
    }

    private func startCheckout(accountLinkingId: String, useVCN: Bool, sessionCode: String?) {
        log("startCheckout: session code \(sessionCode ?? "none")")
        let checkoutViewController = AffirmCheckoutViewController.start(checkout: checkout(accountLinkingId: accountLinkingId),
                                                                        useVCN: useVCN,
                                                                        getReasonCodes: useVCN,
                                                                        delegate: self)
        checkoutViewController.sessionCode = sessionCode
        present(UINavigationController(rootViewController: checkoutViewController), animated: true)
    }

    private func checkout(accountLinkingId: String) -> AffirmCheckout {
        let price = NSDecimalNumber(string: "1000")
        let item = AffirmItem(name: "Great Deal Wheel", sku: "wheel", unitPrice: price, quantity: 1,
                              url: URL(string: "https://merchant.com/great_deal_wheel")!)
        let shipping = AffirmShippingDetail.shippingDetail(name: "John Smith", line1: "333 Kansas St", line2: "", city: "San Francisco",
                                                           state: "CA", zipCode: "94107", countryCode: "USA")
        let checkout = AffirmCheckout.checkout(items: [item], shipping: shipping, totalAmount: price)
        checkout.accountLinkingId = accountLinkingId
        return checkout
    }
}

extension ConnectedAccountsViewController: AffirmCheckoutDelegate {

    func checkout(_ checkoutViewController: AffirmCheckoutViewController, completedWithToken checkoutToken: String) {
        log("Checkout succeeded, token \(checkoutToken)")
        checkoutViewController.dismiss(animated: true)
    }

    func vcnCheckout(_ checkoutViewController: UIViewController, completedWith creditCard: AffirmCreditCard) {
        log("VCN checkout succeeded")
        checkoutViewController.dismiss(animated: true)
    }

    func checkoutCancelled(_ checkoutViewController: UIViewController) {
        log("Checkout cancelled")
        checkoutViewController.dismiss(animated: true)
    }

    func checkoutCancelled(_ checkoutViewController: AffirmCheckoutViewController, checkoutCanceledWithReason reasonCode: AffirmReasonCode) {
        log("VCN checkout cancelled: \(reasonCode.reason)")
        checkoutViewController.dismiss(animated: true)
    }

    func checkout(_ checkoutViewController: AffirmCheckoutViewController, didFailWithError error: Error) {
        log("Checkout error: \(error.localizedDescription)")
        // Checkout creation can fail before the presentation finishes, when a dismiss would be dropped.
        if let coordinator = presentedViewController?.transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { _ in self.dismiss(animated: true) }
        } else {
            dismiss(animated: true)
        }
    }
}
