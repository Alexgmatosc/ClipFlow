#!/usr/bin/env swift
import CryptoKit
import Foundation

enum SignToolError: Error, CustomStringConvertible {
    case invalidArguments(String)
    case missingPrivateKey(String)
    case invalidKeyFormat
    case signatureVerificationFailed

    var description: String {
        switch self {
        case .invalidArguments(let msg): return "Invalid arguments: \(msg)"
        case .missingPrivateKey(let path): return "Private key not found at \(path) and CLIPFLOW_ED25519_PRIVATE_KEY is unset."
        case .invalidKeyFormat: return "Invalid Ed25519 key or signature format."
        case .signatureVerificationFailed: return "Ed25519 signature verification failed."
        }
    }
}

func defaultKeyPath() -> URL {
    URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent(".config/clipflow/ed25519.key", isDirectory: false)
}

func sha256Digest(of fileURL: URL) throws -> SHA256.Digest {
    let data = try Data(contentsOf: fileURL)
    return SHA256.hash(data: data)
}

func sha256Hex(of digest: SHA256.Digest) -> String {
    digest.map { String(format: "%02x", $0) }.joined()
}

func runKeygen(customPath: String?) throws {
    let keyURL = customPath.map { URL(fileURLWithPath: $0) } ?? defaultKeyPath()
    let dirURL = keyURL.deletingLastPathComponent()
    let fm = FileManager.default

    if !fm.fileExists(atPath: dirURL.path) {
        try fm.createDirectory(at: dirURL, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    } else {
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dirURL.path)
    }

    let privateKey = Curve25519.Signing.PrivateKey()
    let privateBase64 = privateKey.rawRepresentation.base64EncodedString()
    let publicBase64 = privateKey.publicKey.rawRepresentation.base64EncodedString()

    try privateBase64.write(to: keyURL, atomically: true, encoding: .utf8)
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyURL.path)

    print("Private key saved securely (0600) at: \(keyURL.path)")
    print("Public key (Base64 for AppConstants.updateSigningPublicKeyBase64):")
    print(publicBase64)
}

func loadPrivateKey(keyFilePath: String?) throws -> Curve25519.Signing.PrivateKey {
    let rawBase64: String
    if let envKey = ProcessInfo.processInfo.environment["CLIPFLOW_ED25519_PRIVATE_KEY"],
       !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        rawBase64 = envKey.trimmingCharacters(in: .whitespacesAndNewlines)
    } else {
        let keyURL = keyFilePath.map { URL(fileURLWithPath: $0) } ?? defaultKeyPath()
        guard FileManager.default.fileExists(atPath: keyURL.path) else {
            throw SignToolError.missingPrivateKey(keyURL.path)
        }
        rawBase64 = try String(contentsOf: keyURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    guard let rawData = Data(base64Encoded: rawBase64) else {
        throw SignToolError.invalidKeyFormat
    }
    return try Curve25519.Signing.PrivateKey(rawRepresentation: rawData)
}

func runSign(filePath: String, keyFilePath: String?) throws {
    let fileURL = URL(fileURLWithPath: filePath)
    let privateKey = try loadPrivateKey(keyFilePath: keyFilePath)
    let digest = try sha256Digest(of: fileURL)
    let digestData = Data(digest)
    let signature = try privateKey.signature(for: digestData)

    let sigURL = URL(fileURLWithPath: filePath + ".sig")
    try signature.base64EncodedString().write(to: sigURL, atomically: true, encoding: .utf8)

    let shaURL = URL(fileURLWithPath: filePath + ".sha256")
    let hex = sha256Hex(of: digest)
    let shaLine = "\(hex)  \(fileURL.lastPathComponent)\n"
    try shaLine.write(to: shaURL, atomically: true, encoding: .utf8)

    print("Signed \(fileURL.lastPathComponent)")
    print("  SHA-256:   \(hex)")
    print("  Signature: \(sigURL.path)")
    print("  Checksum:  \(shaURL.path)")
}

func runVerify(filePath: String, sigPath: String, publicKeyBase64: String) throws {
    let fileURL = URL(fileURLWithPath: filePath)
    let sigURL = URL(fileURLWithPath: sigPath)

    guard let pubKeyData = Data(base64Encoded: publicKeyBase64.trimmingCharacters(in: .whitespacesAndNewlines)),
          let sigBase64 = try? String(contentsOf: sigURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
          let sigData = Data(base64Encoded: sigBase64) else {
        throw SignToolError.invalidKeyFormat
    }

    let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: pubKeyData)
    let digest = try sha256Digest(of: fileURL)
    guard publicKey.isValidSignature(sigData, for: Data(digest)) else {
        throw SignToolError.signatureVerificationFailed
    }
    print("Signature verified OK for \(fileURL.lastPathComponent)")
}

do {
    let args = Array(CommandLine.arguments.dropFirst())
    guard let command = args.first else {
        throw SignToolError.invalidArguments("Usage: sign_release.swift <keygen|sign|verify> ...")
    }

    switch command {
    case "keygen":
        let customPath = args.count > 1 ? args[1] : nil
        try runKeygen(customPath: customPath)
    case "sign":
        guard args.count >= 2 else {
            throw SignToolError.invalidArguments("Usage: sign_release.swift sign <file> [--key-file <path>]")
        }
        var keyFile: String?
        if args.count >= 4, args[2] == "--key-file" {
            keyFile = args[3]
        }
        try runSign(filePath: args[1], keyFilePath: keyFile)
    case "verify":
        guard args.count == 4 else {
            throw SignToolError.invalidArguments("Usage: sign_release.swift verify <file> <sigFile> <publicKeyBase64>")
        }
        try runVerify(filePath: args[1], sigPath: args[2], publicKeyBase64: args[3])
    default:
        throw SignToolError.invalidArguments("Unknown subcommand '\(command)'")
    }
} catch {
    fputs("Error: \(error)\n", stderr)
    exit(1)
}
