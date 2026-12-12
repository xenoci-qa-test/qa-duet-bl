import SwiftUI
import UIKit

@main
struct OpenInQAApp: App {
    @State private var received = "none"
    var body: some Scene {
        WindowGroup {
            ContentView(received: $received)
                .onOpenURL { received = $0.absoluteString }
        }
    }
}

struct ContentView: View {
    @Binding var received: String
    @State private var log: [String] = []

    var body: some View {
        VStack(spacing: 16) {
            Text("OpenIn QA").font(.largeTitle)
            Text("received: \(received)").accessibilityIdentifier("received")
            Button("Open Maps") { open("maps://?q=Seoul") }.accessibilityIdentifier("maps")
            Button("Open web") { open("https://example.com") }.accessibilityIdentifier("web")
            Text(log.joined(separator: "\n")).font(.caption).accessibilityIdentifier("log")
        }
        .padding()
        .task {
            // box screenshot launches the app with no arguments: open Maps after 2 s so the
            // "Open in ...?" confirmation (if iOS shows one) appears while the picture is taken.
            guard !ProcessInfo.processInfo.arguments.contains("-noAutoOpen") else { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            open("maps://?q=Seoul")
        }
    }

    private func open(_ s: String) {
        print("QA-OPEN request \(s)")
        UIApplication.shared.open(URL(string: s)!) { ok in
            print("QA-OPEN result \(s) -> \(ok)")
            log.append("\(s) -> \(ok)")
        }
    }
}
