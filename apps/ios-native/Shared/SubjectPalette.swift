import Foundation

/// Stabiler Platz eines Fachs in der Palette wie `subjectTintFor` in Flutter; die Farben dazu stehen je Look in `Looks`.
enum SubjectPalette {
    static let count = 9

    /// FNV-1a über die UTF-16-Einheiten (wie `String.codeUnits` in Dart).
    static func fnv1a(_ input: String) -> UInt32 {
        var hash: UInt32 = 0x811C9DC5
        for unit in input.utf16 {
            hash ^= UInt32(unit)
            hash = hash &* 0x01000193
        }
        return hash
    }

    /// Leeres Fach ergibt Index 7.
    static func index(for subject: String) -> Int {
        let key = subject.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return key.isEmpty ? 7 : Int(fnv1a(key) % UInt32(count))
    }
}
