import CryptoKit
import Foundation
public struct ReceiptPayload: Codable, Equatable {
    public var transactionID: String
    public var productID: String
    public var bundleID: String
    public var expiresAt: Date?
    public var revokedAt: Date?
    public init(transactionID: String, productID: String, bundleID: String, expiresAt: Date? = nil, revokedAt: Date? = nil) {
        self.transactionID = transactionID
        self.productID = productID
        self.bundleID = bundleID
        self.expiresAt = expiresAt
        self.revokedAt = revokedAt
    }
}
public struct SignedReceipt: Equatable {
    public var payload: Data
    public var signature: Data
    public init(payload: Data, signature: Data) {
        self.payload = payload
        self.signature = signature
    }
}
public enum ReceiptVerdict: Equatable {
    case valid(ReceiptPayload)
    case inGracePeriod(ReceiptPayload, until: Date)
    case expired(ReceiptPayload)
    case revoked(ReceiptPayload)
    case wrongApp
    case badSignature
    case malformed
    public var grantsAccess: Bool {
        switch self {
        case .valid, .inGracePeriod: return true
        case .expired, .revoked, .wrongApp, .badSignature, .malformed: return false
        }
    }
}
public struct ReceiptVerifier {
    private let publicKey: P256.Signing.PublicKey
    private let bundleID: String
    private let gracePeriod: TimeInterval
    public init(publicKey: P256.Signing.PublicKey, bundleID: String, gracePeriod: TimeInterval = 0) {
        self.publicKey = publicKey
        self.bundleID = bundleID
        self.gracePeriod = max(0, gracePeriod)
    }
    // The signature is checked before any field is read, and a refund always beats the grace period.
    public func verify(_ receipt: SignedReceipt, now: Date = Date()) -> ReceiptVerdict {
        guard let signature = try? P256.Signing.ECDSASignature(derRepresentation: receipt.signature),
              publicKey.isValidSignature(signature, for: receipt.payload) else { return .badSignature }
        guard let payload = try? JSONDecoder().decode(ReceiptPayload.self, from: receipt.payload) else { return .malformed }
        guard payload.bundleID == bundleID else { return .wrongApp }
        if payload.revokedAt != nil { return .revoked(payload) }
        guard let expiresAt = payload.expiresAt, expiresAt <= now else { return .valid(payload) }
        let graceEnd = expiresAt.addingTimeInterval(gracePeriod)
        return now < graceEnd ? .inGracePeriod(payload, until: graceEnd) : .expired(payload)
    }
}
