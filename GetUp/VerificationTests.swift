import Foundation
import CryptoKit

// Mocking the logic from NFCService.swift
func generateTagHash(from identifier: String) -> String {
    let data = Data(identifier.utf8)
    let hash = SHA256.hash(data: data)
    return hash.compactMap { String(format: "%02x", $0) }.joined()
}

func verifyTag(scannedHash: String, expectedHash: String) -> Bool {
    guard scannedHash.count == expectedHash.count else { return false }
    var result: UInt8 = 0
    for (a, b) in zip(scannedHash.utf8, expectedHash.utf8) {
        result |= a ^ b
    }
    return result == 0
}

func parseGetUpNFCTagID(from url: URL) -> String? {
    guard let scheme = url.scheme?.lowercased() else { return nil }

    let tagID: String?
    if scheme == "https" {
        let host = url.host?.lowercased()
        guard host == "getupapp.de" || host == "www.getupapp.de" else { return nil }
        let components = url.pathComponents.filter { $0 != "/" }
        guard components.count >= 2, components[0] == "nfc" else { return nil }
        tagID = components[1]
    } else if scheme == "getup", url.host?.lowercased() == "nfc" {
        tagID = url.pathComponents.filter { $0 != "/" }.first
    } else {
        return nil
    }

    guard let tagID, (6...96).contains(tagID.count) else { return nil }
    guard tagID.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
    return tagID
}

// Tests
print("🧪 Running Unit Tests for Hashing & Verification...")

let testTagId = "MOCK-TAG-123"
let hash = generateTagHash(from: testTagId)
print("1. Hashing logic: \(hash.prefix(16))...")

// Test 1: Determinism
let hash2 = generateTagHash(from: testTagId)
assert(hash == hash2, "❌ Hashing is not deterministic")
print("✅ Test 1: Hashing is deterministic")

// Test 2: Verification (Success)
let isVerified = verifyTag(scannedHash: hash, expectedHash: hash2)
assert(isVerified == true, "❌ Verification failed for matching hashes")
print("✅ Test 2: Verification succeeds for matching hashes")

// Test 3: Verification (Failure)
let wrongHash = generateTagHash(from: "WRONG-TAG")
let isVerifiedWrong = verifyTag(scannedHash: wrongHash, expectedHash: hash)
assert(isVerifiedWrong == false, "❌ Verification succeeded for non-matching hashes")
print("✅ Test 3: Verification fails for non-matching hashes")

// Test 4: Privacy (No raw ID in hash)
assert(!hash.contains(testTagId), "❌ Hash contains raw identifier")
print("✅ Test 4: Privacy check - hash does not contain raw identifier")

// Test 5: HTTPS NFC URL parsing
let nfcURL = URL(string: "https://getupapp.de/nfc/getup-demo-001")!
assert(parseGetUpNFCTagID(from: nfcURL) == "getup-demo-001", "❌ Failed to parse production NFC URL")
print("✅ Test 5: Production NFC URL parses")

// Test 6: Custom scheme debug URL parsing
let debugURL = URL(string: "getup://nfc/local-test-001")!
assert(parseGetUpNFCTagID(from: debugURL) == "local-test-001", "❌ Failed to parse debug NFC URL")
print("✅ Test 6: Debug NFC URL parses")

// Test 7: Reject non-GetUp domain
let foreignURL = URL(string: "https://example.com/nfc/getup-demo-001")!
assert(parseGetUpNFCTagID(from: foreignURL) == nil, "❌ Accepted foreign NFC URL")
print("✅ Test 7: Foreign URL rejected")

print("\n🎉 All logic tests passed!")
