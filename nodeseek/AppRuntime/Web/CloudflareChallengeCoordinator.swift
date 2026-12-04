//
//  CloudflareChallengeCoordinator.swift
//  nodeseek
//
//  Created by Codex on 2026/12/4.
//

import UIKit
import WebKit

/// 协调前台 Cloudflare 人机验证：多个并发请求命中 Turnstile 时只弹出一次可见验证页，
/// 过盾成功后自动同步 `cf_clearance` 到全局 Cookie 存储并通知请求重试。
@MainActor
final class CloudflareChallengeCoordinator {
    static let shared = CloudflareChallengeCoordinator()

    var isInteractivePromptEnabled = true
    private var inFlightTask: Task<Bool, Never>?
    private var lastUserDismissedAt: Date?
    private let dismissCooldown: TimeInterval = 12

    func solveIfNeeded(for url: URL) async -> Bool {
        if let inFlightTask {
            return await inFlightTask.value
        }
        guard isInteractivePromptEnabled else { return false }
        if let lastUserDismissedAt, Date().timeIntervalSince(lastUserDismissedAt) < dismissCooldown {
            return false
        }
        guard UIApplication.shared.applicationState == .active,
              let presenter = Self.topMostPresenter(),
              !(presenter is UIAlertController),
              !(presenter is CloudflareChallengeViewController),
              !(presenter is LoginWebViewController),
              !(presenter is AddAccountWebViewController) else {
            return false
        }

        let targetURL = NodeSeekSite.isNodeSeekHost(url) && !NodeSeekSite.isWarningHost(url) ? url : NodeSeekSite.baseURL
        HiddenWebViewLoader.stopAllBackgroundLoads()
        let task = Task<Bool, Never> { @MainActor [weak self] in
            let solved = await self?.presentChallengeSheet(for: targetURL, from: presenter) ?? false
            if !solved {
                self?.lastUserDismissedAt = Date()
            } else {
                self?.lastUserDismissedAt = nil
                CloudflareRoutingState.shared.markPrimaryHitCloudflare()
            }
            return solved
        }
        inFlightTask = task
        let solved = await task.value
        inFlightTask = nil
        return solved
    }

    private func presentChallengeSheet(for url: URL, from presenter: UIViewController) async -> Bool {
        await withCheckedContinuation { continuation in
            var isResolved = false
            let finish: @MainActor (Bool) -> Void = { solved in
                guard !isResolved else { return }
                isResolved = true
                continuation.resume(returning: solved)
            }

            let challengeVC = CloudflareChallengeViewController(url: url, onFinish: finish)
            let nav = UINavigationController(rootViewController: challengeVC)
            nav.modalPresentationStyle = .pageSheet
            nav.presentationController?.delegate = challengeVC
            if let sheet = nav.sheetPresentationController {
                sheet.detents = [.large()]
                sheet.prefersGrabberVisible = true
            }
            presenter.present(nav, animated: true)
        }
    }

    private static func topMostPresenter() -> UIViewController? {
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        var current = keyWindow?.rootViewController
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }
}

@MainActor
final class CloudflareChallengeViewController: UIViewController, WKNavigationDelegate, UIAdaptivePresentationControllerDelegate {
    private let targetURL: URL
    private let onFinish: @MainActor (Bool) -> Void
    private let webView: WKWebView
    private let loadingIndicator = UIActivityIndicatorView(style: .medium)
    private var pollTask: Task<Void, Never>?
    private var isClosing = false

    private let hintContainerView: UIView = {
        let view = UIView()
        view.backgroundColor = ReadingColors.secondaryBackground
        view.layer.cornerRadius = 12
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = 0.5
        view.layer.borderColor = UIColor.separator.cgColor
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let hintLabel: UILabel = {
        let label = UILabel()
        label.text = "请完成 Cloudflare 安全验证，通过后将自动关闭并返回"
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = ReadingColors.text
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    init(url: URL, onFinish: @escaping @MainActor (Bool) -> Void) {
        self.targetURL = url
        self.onFinish = onFinish
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        WebRequestFingerprint.configureSafariUserAgent(on: configuration)
        configuration.userContentController = WKUserContentController()
        self.webView = NoBounceWebView(frame: .zero, configuration: configuration)
        super.init(nibName: nil, bundle: nil)
        title = "安全验证"
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        pollTask?.cancel()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ReadingColors.background
        WebRequestFingerprint.captureNativeUserAgentIfNeeded(from: webView)
        setupNavigationItems()
        setupLayout()
        startLoading()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startPolling()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        pollTask?.cancel()
        pollTask = nil
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        finish(solved: false, alreadyDismissed: true)
    }

    private func setupNavigationItems() {
        let refreshButton = UIBarButtonItem(
            image: UIImage(systemName: "arrow.clockwise"),
            style: .plain,
            target: self,
            action: #selector(reloadTapped)
        )
        refreshButton.tintColor = .label
        navigationItem.leftBarButtonItem = refreshButton

        let closeButton = UIBarButtonItem(
            image: UIImage(systemName: "xmark"),
            style: .plain,
            target: self,
            action: #selector(closeTapped)
        )
        closeButton.tintColor = .label
        navigationItem.rightBarButtonItem = closeButton
    }

    private func setupLayout() {
        webView.navigationDelegate = self
        webView.scrollView.backgroundColor = ReadingColors.background
        webView.translatesAutoresizingMaskIntoConstraints = false
        loadingIndicator.hidesWhenStopped = true
        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false

        hintContainerView.addSubview(hintLabel)
        view.addSubview(hintContainerView)
        view.addSubview(webView)
        view.addSubview(loadingIndicator)

        NSLayoutConstraint.activate([
            hintContainerView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 14),
            hintContainerView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -14),
            hintContainerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),

            hintLabel.leadingAnchor.constraint(equalTo: hintContainerView.leadingAnchor, constant: 14),
            hintLabel.trailingAnchor.constraint(equalTo: hintContainerView.trailingAnchor, constant: -14),
            hintLabel.topAnchor.constraint(equalTo: hintContainerView.topAnchor, constant: 10),
            hintLabel.bottomAnchor.constraint(equalTo: hintContainerView.bottomAnchor, constant: -10),

            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.topAnchor.constraint(equalTo: hintContainerView.bottomAnchor, constant: 10),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func startLoading() {
        loadingIndicator.startAnimating()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let cookieStore = WKWebCookieStoreAdapter(store: self.webView.configuration.websiteDataStore.httpCookieStore)
            await NodeSeekWebThemeSupport.syncPreferredColorSchemeCookie(
                to: cookieStore,
                userInterfaceStyle: self.traitCollection.userInterfaceStyle
            )
            var request = URLRequest(url: self.targetURL)
            request.timeoutInterval = 30
            request.cachePolicy = .reloadIgnoringLocalCacheData
            self.webView.load(request)
        }
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                await self?.checkPassedIfReady()
                do {
                    try await Task.sleep(nanoseconds: 500_000_000)
                } catch {
                    return
                }
            }
        }
    }

    private func checkPassedIfReady() async {
        guard !isClosing, !webView.isLoading,
              let currentURL = webView.url,
              NodeSeekSite.isNodeSeekHost(currentURL),
              !NodeSeekSite.isWarningHost(currentURL) else {
            return
        }
        guard let html = try? await webView.evaluateJavaScript("document.documentElement.outerHTML") as? String else {
            return
        }
        // 正常 NodeSeek 页面源码里也会内嵌 Turnstile/cf_chl 脚本，不能再用全页关键词误判仍在挑战页；
        // 只要在非 warning 域名上出现了站内正文 DOM，就说明验证已通过。
        let isUsable = ChallengeDetector.containsUsableNodeSeekHTML(html)
        if isUsable && !NodeSeekSite.isWarningHost(currentURL) {
            finish(solved: true, alreadyDismissed: false)
        }
    }

    @objc private func reloadTapped() {
        loadingIndicator.startAnimating()
        webView.reload()
    }

    @objc private func closeTapped() {
        finish(solved: false, alreadyDismissed: false)
    }

    private func finish(solved: Bool, alreadyDismissed: Bool) {
        guard !isClosing else { return }
        isClosing = true
        pollTask?.cancel()
        pollTask = nil
        webView.stopLoading()
        webView.navigationDelegate = nil

        Task { @MainActor [weak self] in
            guard let self else { return }
            await NodeSeekCookieSession().captureWebViewSession()
            let complete = {
                self.onFinish(solved)
            }
            let container = self.navigationController ?? self
            if !alreadyDismissed, container.presentingViewController != nil {
                container.dismiss(animated: true, completion: complete)
            } else {
                complete()
            }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadingIndicator.stopAnimating()
        Task { @MainActor [weak self] in
            await self?.checkPassedIfReady()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loadingIndicator.stopAnimating()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loadingIndicator.stopAnimating()
    }
}
