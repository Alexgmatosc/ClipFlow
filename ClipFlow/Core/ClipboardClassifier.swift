import Foundation

enum ClipboardClassifier: Sendable {
    static func classify(text: String) -> ClipboardItemType {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .text }

        if isURL(trimmed) {
            return .url
        }

        if isCode(trimmed) {
            return .code
        }

        return .text
    }

    private static func isURL(_ text: String) -> Bool {
        guard !text.contains(where: \.isNewline),
              !text.contains(where: \.isWhitespace) else {
            return false
        }

        guard let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty else {
            return false
        }

        return host.contains(".") || host.lowercased() == "localhost"
    }

    private static func isCode(_ text: String) -> Bool {
        let lines = text.components(separatedBy: .newlines)

        // Strong single-line or multi-line code prefixes / patterns
        let codePrefixes = [
            "func ", "class ", "struct ", "enum ", "protocol ", "import ",
            "const ", "let ", "var ", "function ", "export ", "async ",
            "def ", "from ", "return ", "public ", "private ", "internal ",
            "#!/", "SELECT ", "INSERT ", "UPDATE ", "DELETE ", "CREATE TABLE "
        ]

        let firstTrimmed = lines.first?.trimmingCharacters(in: .whitespaces) ?? ""
        if codePrefixes.contains(where: { firstTrimmed.hasPrefix($0) }) {
            return true
        }

        // Code-specific operators or syntax
        let strongTokens = ["->", "=>", "===", "!==", "::", "```", "</", "/>"]
        let hasStrongToken = strongTokens.contains(where: { text.contains($0) })

        if lines.count >= 2 {
            let indentedLines = lines.filter { $0.hasPrefix("  ") || $0.hasPrefix("\t") }.count
            let hasBracesOrSemicolons = (text.contains("{") && text.contains("}")) || text.contains(";\n")
            if hasBracesOrSemicolons || (indentedLines >= 1 && hasStrongToken) || indentedLines >= 2 {
                return true
            }
        }

        // Single-line statement ending with semicolon and containing assignment or parens
        if text.hasSuffix(";"), (text.contains("=") || text.contains("(")) {
            return true
        }

        return false
    }
}
