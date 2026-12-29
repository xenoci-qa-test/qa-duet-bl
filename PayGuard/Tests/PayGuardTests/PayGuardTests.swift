import CryptoKit
import XCTest
import PayGuardCore
import PayGuardUI
final class PayGuardTests: XCTestCase {
    private let signer = P256.Signing.PrivateKey()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var verifier: ReceiptVerifier { ReceiptVerifier(publicKey: signer.publicKey, bundleID: "dev.example.shop") }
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
    func testExpiresExactlyNow() throws {
        let value = payload(expiresAt: now)
        XCTAssertEqual(verifier.verify(try sign(value), now: now), .expired(value))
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
    }
    func testKeychainRoundTrip() throws {
        let store = KeychainSecretStore(service: "dev.example.payguard." + UUID().uuidString)
        // Interaction not allowed, no default keychain, no such keychain.
        let unavailable: [Int32] = [-25308, -25307, -25294]
        do {
            try store.write(Data("one".utf8), for: "k")
        } catch SecretStoreError.keychain(let code) where unavailable.contains(code) {
            throw XCTSkip("keychain is not available here, status " + String(code))
        }
        defer { try? store.delete("k") }
        try store.write(Data("two".utf8), for: "k")
        XCTAssertEqual(try store.read("k"), Data("two".utf8))
        try store.delete("k")
        XCTAssertNil(try store.read("k"))
    }
    func testStatusScreenText() {
        XCTAssertEqual(ReceiptStatus(.valid(payload())).tone, .good)
        XCTAssertEqual(ReceiptStatus(.expired(payload())).title, "기간이 끝났어요")
        XCTAssertEqual(ReceiptStatus(.badSignature), ReceiptStatus(.malformed))
        XCTAssertEqual(ReceiptStatus(.wrongApp).tone, .danger)
    }
}
