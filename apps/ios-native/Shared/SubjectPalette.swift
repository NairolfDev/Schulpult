import Foundation

/// Stabile Fachfarben wie `subjectTintFor` in `lib/core/theme/app_theme.dart` (nur kühle Töne, nie Lila).
enum SubjectPalette {
    /// Streifen hell, Text hell, Streifen dunkel, Text dunkel (RGB-Hexwerte).
    static let hues: [(UInt32, UInt32, UInt32, UInt32)] = [
        (0x2563EB, 0x1E3A8A, 0x60A5FA, 0xBFDBFE),
        (0x0284C7, 0x0C4A6E, 0x38BDF8, 0xBAE6FD),
        (0x0891B2, 0x164E63, 0x22D3EE, 0xA5F3FC),
        (0x0D9488, 0x134E4A, 0x2DD4BF, 0x99F6E4),
        (0x059669, 0x064E3B, 0x34D399, 0xA7F3D0),
        (0x16A34A, 0x14532D, 0x4ADE80, 0xBBF7D0),
        (0x65A30D, 0x365314, 0xA3E635, 0xD9F99D),
        (0x475569, 0x1E293B, 0x94A3B8, 0xE2E8F0),
        (0x78716C, 0x292524, 0xA8A29E, 0xE7E5E4),
    ]

    /// FNV-1a über die UTF-16-Einheiten (wie `String.codeUnits` in Dart).
    static func fnv1a(_ input: String) -> UInt32 {
        var hash: UInt32 = 0x811C9DC5
        for unit in input.utf16 {
            hash ^= UInt32(unit)
            hash = hash &* 0x01000193
        }
        return hash
    }

    /// Leeres Fach ergibt Slate (Index 7).
    static func index(for subject: String) -> Int {
        let key = subject.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return key.isEmpty ? 7 : Int(fnv1a(key) % UInt32(hues.count))
    }
}
