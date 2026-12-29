import CryptoKit
import SwiftUI
import XCTest
import PayGuardCore
import PayGuardUI
final class PayGuardTests: XCTestCase {
    private let signer = P256.Signing.PrivateKey()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86_400
    private var verifier: ReceiptVerifier { ReceiptVerifier(publicKey: signer.publicKey, bundleID: "dev.example.shop") }
    private var graceVerifier: ReceiptVerifier {
        ReceiptVerifier(publicKey: signer.publicKey, bundleID: "dev.example.shop", gracePeriod: 3 * day)
    }
    private func payload(bundleID: String = "dev.example.shop", expiresAt: Date? = nil, revokedAt: Date? = nil) -> ReceiptPayload {
        ReceiptPayload(transactionID: "t1", productID: "pro.monthly", bundleID: bundleID, expiresAt: expiresAt, revokedAt: revokedAt)
    }
    private func sign(_ data: Data) throws -> SignedReceipt {
        SignedReceipt(payload: data, signature: try signer.signature(for: data).derRepresentation)
    }
    private func sign(_ value: ReceiptPayload) throws -> SignedReceipt { try sign(JSONEncoder().encode(value)) }
    func testValidReceiptGrantsAccess() throws {
        let value = payload(expiresAt: now.addingTimeInterval(1))
        let verdict = verifier.verify(try sign(value), now: now)
        XCTAssertEqual(verdict, .valid(value))
        XCTAssertTrue(verdict.grantsAccess)
    }
    func testPurchaseWithoutExpiryIsValid() throws {
        XCTAssertEqual(verifier.verify(try sign(payload()), now: now), .valid(payload()))
    }
    func testExpiresExactlyNow() throws {
        let value = payload(expiresAt: now)
        let verdict = verifier.verify(try sign(value), now: now)
        XCTAssertEqual(verdict, .expired(value))
        XCTAssertFalse(verdict.grantsAccess)
    }
    func testGracePeriodEdges() throws {
        let value = payload(expiresAt: now)
        let receipt = try sign(value)
        let end = now.addingTimeInterval(3 * day)
        XCTAssertEqual(graceVerifier.verify(receipt, now: now.addingTimeInterval(-1)), .valid(value))
        XCTAssertEqual(graceVerifier.verify(receipt, now: now), .inGracePeriod(value, until: end))
        XCTAssertEqual(graceVerifier.verify(receipt, now: end.addingTimeInterval(-1)), .inGracePeriod(value, until: end))
        XCTAssertEqual(graceVerifier.verify(receipt, now: end), .expired(value))
        XCTAssertTrue(graceVerifier.verify(receipt, now: now).grantsAccess)
    }
    func testNegativeGracePeriodCountsAsNone() throws {
        let strict = ReceiptVerifier(publicKey: signer.publicKey, bundleID: "dev.example.shop", gracePeriod: -day)
        let value = payload(expiresAt: now)
        XCTAssertEqual(strict.verify(try sign(value), now: now), .expired(value))
        XCTAssertEqual(strict.verify(try sign(value), now: now.addingTimeInterval(-1)), .valid(value))
    }
    func testRefundBeatsGracePeriod() throws {
        let value = payload(expiresAt: now, revokedAt: now)
        let verdict = graceVerifier.verify(try sign(value), now: now)
        XCTAssertEqual(verdict, .revoked(value))
        XCTAssertFalse(verdict.grantsAccess)
    }
    func testRevokedWinsOverUnexpired() throws {
        let value = payload(expiresAt: now.addingTimeInterval(60), revokedAt: now)
        XCTAssertEqual(verifier.verify(try sign(value), now: now), .revoked(value))
    }
    func testOtherAppReceiptIsRejected() throws {
        XCTAssertEqual(verifier.verify(try sign(payload(bundleID: "dev.example.other")), now: now), .wrongApp)
    }
    func testTamperedPayloadIsRejected() throws {
        var receipt = try sign(payload(expiresAt: now))
        receipt.payload = try JSONEncoder().encode(payload())
        XCTAssertEqual(verifier.verify(receipt, now: now), .badSignature)
    }
    func testSignedGarbageIsMalformed() throws {
        XCTAssertEqual(verifier.verify(try sign(Data("oops".utf8)), now: now), .malformed)
    }
    func testEncryptedValueCannotMoveToAnotherName() throws {
        let base = MemorySecretStore()
        let store = EncryptedStore(base: base, key: SymmetricKey(size: .bits256))
        let secret = Data("token".utf8)
        try store.write(secret, for: "a")
        XCTAssertEqual(try store.read("a"), secret)
        let raw = try XCTUnwrap(base.read("a"))
        XCTAssertNotEqual(raw, secret)
        base.write(raw, for: "b")
        XCTAssertThrowsError(try store.read("b"))
        try store.delete("a")
        XCTAssertNil(try store.read("a"))
    }
    // On a developer Mac a locked keychain skips this test. On CI it must run, so the same status fails it.
    func testKeychainRoundTrip() throws {
        let store = KeychainSecretStore(service: "dev.example.payguard." + UUID().uuidString)
        // Interaction not allowed, no default keychain, no such keychain.
        let unavailable: [Int32] = [-25308, -25307, -25294]
        let onCI = ProcessInfo.processInfo.environment["CI"] != nil
        do {
            try store.write(Data("one".utf8), for: "k")
        } catch SecretStoreError.keychain(let code) where unavailable.contains(code) && !onCI {
            throw XCTSkip("keychain is not available here, status " + String(code))
        }
        defer { try? store.delete("k") }
        try store.write(Data("two".utf8), for: "k")
        XCTAssertEqual(try store.read("k"), Data("two".utf8))
        try store.delete("k")
        XCTAssertNil(try store.read("k"))
    }
    func testStatusScreenText() throws {
        let utc = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let grace = ReceiptStatus(.inGracePeriod(payload(), until: now.addingTimeInterval(3 * day)), timeZone: utc)
        XCTAssertEqual(grace.detail, "1월 18일까지 그대로 쓸 수 있어요")
        XCTAssertFalse(grace.offersRestore)
        XCTAssertEqual(ReceiptStatus(.valid(payload())).tone, .good)
        XCTAssertEqual(ReceiptStatus(.expired(payload())).title, "기간이 끝났어요")
        XCTAssertTrue(ReceiptStatus(.revoked(payload())).offersRestore)
        XCTAssertEqual(ReceiptStatus(.badSignature), ReceiptStatus(.malformed))
        XCTAssertEqual(ReceiptStatus(.wrongApp).tone, .danger)
    }
    @MainActor func testStatusScreenDraws() throws {
        let verdicts: [ReceiptVerdict] = [.valid(payload()), .inGracePeriod(payload(), until: now), .expired(payload()), .wrongApp]
        for verdict in verdicts {
            let renderer = ImageRenderer(content: ReceiptStatusView(verdict: verdict, onRestore: {}))
            let image = try XCTUnwrap(renderer.cgImage)
            XCTAssertGreaterThan(image.width, 40)
            XCTAssertGreaterThan(image.height, 40)
        }
    }
}
