import Foundation
import PayGuardCore
import SwiftUI
public struct ReceiptStatus: Equatable {
    public enum Tone: Equatable { case good, warning, danger }
    public let title: String
    public let detail: String
    public let symbol: String
    public let tone: Tone
    public let offersRestore: Bool
    public init(_ verdict: ReceiptVerdict, timeZone: TimeZone = .current) {
        switch verdict {
        case .valid(let payload):
            title = "이용 중"
            detail = payload.productID
            symbol = "checkmark.seal.fill"
            tone = .good
            offersRestore = false
        case .inGracePeriod(_, until: let until):
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let month = calendar.component(.month, from: until)
            let day = calendar.component(.day, from: until)
            title = "결제를 확인해 주세요"
            detail = "\(month)월 \(day)일까지 그대로 쓸 수 있어요"
            symbol = "creditcard.trianglebadge.exclamationmark"
            tone = .warning
            offersRestore = false
        case .expired(let payload):
            title = "기간이 끝났어요"
            detail = payload.productID
            symbol = "clock.badge.exclamationmark"
            tone = .warning
            offersRestore = true
        case .revoked(let payload):
            title = "환불된 구매예요"
            detail = payload.productID
            symbol = "arrow.uturn.backward.circle"
            tone = .warning
            offersRestore = true
        case .wrongApp:
            title = "다른 앱의 영수증이에요"
            detail = "이 앱에서 산 영수증만 쓸 수 있어요"
            symbol = "xmark.shield"
            tone = .danger
            offersRestore = true
        case .badSignature, .malformed:
            title = "영수증을 확인할 수 없어요"
            detail = "구매 복원을 다시 해 주세요"
            symbol = "xmark.shield"
            tone = .danger
            offersRestore = true
        }
    }
}
public struct ReceiptStatusView: View {
    private let status: ReceiptStatus
    private let onRestore: () -> Void
    public init(verdict: ReceiptVerdict, onRestore: @escaping () -> Void) {
        self.status = ReceiptStatus(verdict)
        self.onRestore = onRestore
    }
    private var color: Color {
        switch status.tone {
        case .good: return .green
        case .warning: return .orange
        case .danger: return .red
        }
    }
    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: status.symbol)
                .font(.largeTitle)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(status.title).font(.headline)
            Text(status.detail).font(.subheadline).foregroundStyle(.secondary)
            if status.offersRestore {
                Button("구매 복원", action: onRestore).buttonStyle(.borderedProminent)
            }
        }
        .padding()
    }
}
