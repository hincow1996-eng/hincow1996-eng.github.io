import SwiftUI
import WebKit

struct ContentView: View {
    @StateObject private var model = WebAppModel()

    var body: some View {
        ZStack {
            Color(red: 0, green: 0.808, blue: 0.784)
                .ignoresSafeArea()

            if let error = model.loadError {
                errorView(error)
            } else {
                VStack(spacing: 0) {
                    WebView(model: model)
                    nativeBar
                }
            }
        }
        .statusBarHidden(false)
        .sheet(isPresented: $model.showAbout) {
            AboutView()
        }
        .onAppear {
            model.start()
        }
    }

    private var nativeBar: some View {
        HStack(spacing: 12) {
            Button("分享") { model.share() }
            Spacer()
            Button("關於") { model.showAbout = true }
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.12))
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color(red: 0, green: 0.808, blue: 0.784))
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Text("LEOR")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.12))
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.12))
                .padding(.horizontal, 24)
            Button("重新載入") {
                model.start()
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.04, green: 0.06, blue: 0.12))
        }
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("LEOR") {
                    Text("香港賽馬賽事卡。顯示排位、往績同模型估計，唔提供投注。")
                }
                Section("資料") {
                    Text("賽事資料打包喺 app 入面，冇網絡都可以睇。")
                    Link("網上版", destination: URL(string: "https://hincow1996-eng.github.io/")!)
                    Link("私隱說明", destination: URL(string: "https://hincow1996-eng.github.io/privacy.html")!)
                }
            }
            .navigationTitle("關於")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

final class WebAppModel: ObservableObject {
    @Published var loadError: String?
    @Published var showAbout = false
    @Published var canShare = false

    let webView: WKWebView
    private let handler: LocalSiteHandler
    private var started = false

    init() {
        let www = Bundle.main.resourceURL?.appendingPathComponent("www", isDirectory: true)
            ?? Bundle.main.bundleURL.appendingPathComponent("www", isDirectory: true)
        handler = LocalSiteHandler(root: www)

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(handler, forURLScheme: LocalSiteHandler.scheme)
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.allowsInlineMediaPlayback = true

        let viewport = WKUserScript(
            source: Self.bootstrapScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(viewport)

        let view = WKWebView(frame: .zero, configuration: config)
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.alwaysBounceVertical = true
        view.isOpaque = false
        view.backgroundColor = .white
        view.scrollView.backgroundColor = .white
        #if DEBUG
        if #available(iOS 16.4, *) {
            view.isInspectable = true
        }
        #endif
        webView = view
    }

    func start() {
        loadError = nil
        guard let www = Bundle.main.resourceURL?.appendingPathComponent("www/index.html"),
              FileManager.default.fileExists(atPath: www.path) else {
            loadError = "搵唔到內置賽事資料。"
            return
        }
        if !started {
            started = true
            webView.load(URLRequest(url: URL(string: "leor://app/index.html")!))
        } else {
            webView.reload()
        }
    }

    func share() {
        showAbout = false
        let hash = webView.url?.fragment.map { "#\($0)" } ?? ""
        let link = URL(string: "https://hincow1996-eng.github.io/\(hash)")!
        let items: [Any] = ["LEOR 賽事卡", link]
        let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            return
        }
        var presenter = root
        while let next = presenter.presentedViewController {
            presenter = next
        }
        if let pop = activity.popoverPresentationController {
            pop.sourceView = presenter.view
            pop.sourceRect = CGRect(x: presenter.view.bounds.midX, y: 44, width: 1, height: 1)
        }
        presenter.present(activity, animated: true)
    }

    private static let bootstrapScript = """
    (function () {
      var meta = document.querySelector('meta[name="viewport"]');
      if (meta) {
        meta.setAttribute('content', 'width=device-width, initial-scale=1, viewport-fit=cover');
      }
      var style = document.createElement('style');
      style.textContent = 'html,body{background:#ffffff;}';
      document.documentElement.appendChild(style);
    })();
    """
}

struct WebView: UIViewRepresentable {
    @ObservedObject var model: WebAppModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeUIView(context: Context) -> WKWebView {
        model.webView.navigationDelegate = context.coordinator
        model.webView.configuration.userContentController.removeScriptMessageHandler(forName: "leor")
        model.webView.configuration.userContentController.add(context.coordinator, name: "leor")

        let refresh = UIRefreshControl()
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.reload), for: .valueChanged)
        model.webView.scrollView.refreshControl = refresh
        context.coordinator.refresh = refresh
        return model.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        let model: WebAppModel
        weak var refresh: UIRefreshControl?

        init(model: WebAppModel) {
            self.model = model
        }

        @objc func reload() {
            model.webView.reload()
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let action = message.body as? String else { return }
            DispatchQueue.main.async {
                if action == "share" {
                    self.model.share()
                } else if action == "about" {
                    self.model.showAbout = true
                }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            refresh?.endRefreshing()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            refresh?.endRefreshing()
            model.loadError = error.localizedDescription
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            refresh?.endRefreshing()
            model.loadError = error.localizedDescription
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            if url.scheme == LocalSiteHandler.scheme || url.scheme == "about" {
                decisionHandler(.allow)
                return
            }
            if url.scheme == "https" || url.scheme == "http" {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.cancel)
        }
    }
}
