//
//  WatchFlowView.swift
//  test_yoga_ios
//

import AVFoundation
import SwiftUI
import WebKit

/// The website's 3D demo of a template or sequence (yogatechie.com/app/#/watch, web/src/pages/WatchPage.tsx), so the
/// app shows the same one. The page gets what to play as it opens, and asks the app for the voice's recordings, as
/// the app is signed in and the page isn't
struct WatchFlowView: View {
    let id: String
    let name: String
    let sections: [YogaSection]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FlowWebView(flow: flowScript)
                .ignoresSafeArea(edges: .bottom)
                .background(Color.yogaSurface)
                .navigationTitle(name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        // The demo has its own music and voice, which play even with the phone on silent
        .onAppear {
            AudioSessionQueue.enqueue { session in
                guard session.category != .playAndRecord else { return }
                try session.setCategory(.playback, mode: .default)
                try session.setActive(true)
            }
        }
        .onDisappear {
            AudioSessionQueue.enqueue { session in
                guard session.category != .playAndRecord else { return }
                try session.setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }

    /// Hands the page what to play, in the same fields as in Firestore
    private var flowScript: String {
        let flow = Flow(id: id, name: name, sections: sections)
        let json = (try? JSONEncoder().encode(flow)).map { String(decoding: $0, as: UTF8.self) } ?? "null"
        return "window.yogageekFlow = \(json);"
    }

    private struct Flow: Encodable {
        let id: String
        let name: String
        let sections: [YogaSection]
    }

    /// Whether the demo can show any of these poses: those people made up themselves it leaves out
    static func canWatch(_ sections: [YogaSection]) -> Bool {
        sections.contains { $0.poses.contains { !$0.poseId.hasPrefix("custom-") } }
    }
}

/// Opens the demo, over a template's or sequence's cover photo
struct WatchFlowButton: View {
    var title = "Watch the flow"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "play.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.yogaPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        }
        .buttonStyle(PressableCardStyle())
    }
}

private struct FlowWebView: UIViewRepresentable {
    let flow: String

    /// The website's page; `-watchPage <address>` at launch shows another copy of it, such as the dev server's
    private static var page: URL {
        UserDefaults.standard.string(forKey: "watchPage").flatMap(URL.init(string:))
            ?? URL(string: "https://yogatechie.com/app/#/watch")!
    }

    func makeCoordinator() -> VoiceForPage { VoiceForPage() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        // It starts playing as it opens, as on the website
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let content = configuration.userContentController
        content.addUserScript(WKUserScript(source: flow, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        content.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: VoiceForPage.name)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = UIColor(Color.yogaSurface)
        webView.load(URLRequest(url: Self.page))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: VoiceForPage) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: VoiceForPage.name, contentWorld: .page)
    }
}

/// Answers the page's asks for the voice's recordings (web/src/data/api.ts recordingURLs)
@MainActor
private final class VoiceForPage: NSObject, WKScriptMessageHandlerWithReply {
    static let name = "yogageekVoice"

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard let texts = (message.body as? [String: Any])?["texts"] as? [String] else { return (nil, "No lines to record") }
        let urls = await SpeechClipService.shared.recordingURLs(for: texts)
        return (urls.map { $0 ?? NSNull() as Any }, nil)
    }
}
