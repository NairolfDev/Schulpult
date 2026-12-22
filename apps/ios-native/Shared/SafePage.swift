import Foundation

/// Baut aus fremdem HTML (Kursseiten, Testfragen) ein Dokument ohne Netz: keine fremden Skripte, Bilder nur als `data:`.
/// Die eigentliche Sperre ist die Content-Security-Policy; das Säubern davor ist die zweite Schicht.
enum SafePage {
    static let maxImageBytes = 5 * 1024 * 1024

    // MARK: Bilder

    /// Adressen der Bilder in der Reihenfolge des Textes, jede einmal.
    static func imageSources(_ html: String) -> [String] {
        var out: [String] = []
        for match in matches(#"<img\b[^>]*>"#, html) {
            let address = withoutToken(source(of: match))
            if !address.isEmpty, !address.hasPrefix("data:"), !out.contains(address) { out.append(address) }
        }
        return out
    }

    /// `nil`, wenn es kein Bild ist oder zu groß.
    static func dataURI(_ data: Data) -> String? {
        guard !data.isEmpty, data.count <= maxImageBytes else { return nil }
        let head = [UInt8](data.prefix(12)), start = String(decoding: data.prefix(400), as: UTF8.self)
        let type: String
        if head.starts(with: [0x89, 0x50, 0x4E, 0x47]) { type = "png" }
        else if head.starts(with: [0xFF, 0xD8, 0xFF]) { type = "jpeg" }
        else if head.starts(with: Array("GIF8".utf8)) { type = "gif" }
        else if head.starts(with: Array("RIFF".utf8)), head.count == 12, Array(head[8...]) == Array("WEBP".utf8) { type = "webp" }
        else if start.contains("<svg") { type = "svg+xml" }
        else { return nil }
        return "data:image/\(type);base64,\(data.base64EncodedString())"
    }

    /// Entfernt Aktives und setzt geladene Bilder ein. Bilder ohne Daten werden durch ihren Ersatztext ersetzt.
    static func clean(_ html: String, images: [String: String] = [:]) -> String {
        var text = html
        for tag in ["script", "iframe", "object", "noscript", "style"] {
            text = replace("<\(tag)\\b[^>]*>.*?</\(tag)\\s*>", in: text) { _ in "" }
        }
        text = replace(#"</?(script|iframe|object|embed|base|meta|link|form|frame|frameset|noscript)\b[^>]*>"#, in: text) { _ in "" }
        // Nur in Tags und nie in Antwortfeldern: Dort bleibt jedes Zeichen, wie es ist.
        text = replace(#"<(?!(?:input|option|select|textarea)\b)[a-z][^>]*>"#, in: text) { tag in
            let quiet = replace(#"\son[a-z]+\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)"#, in: tag) { _ in "" }
            return replace(#"\s(src|srcset|href|poster|action)\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)"#, in: quiet, withoutToken)
        }
        return replace(#"<img\b[^>]*>"#, in: text) { tag in
            let address = source(of: tag)
            if let data = address.hasPrefix("data:image/") ? address : images[address] {
                let rest = replace(#"\s(src|srcset)\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)"#, in: tag) { _ in "" }
                return "<img src=\"\(escape(data))\"" + String(rest.dropFirst(4))
            }
            let label = attribute("alt", in: tag)
            return label.isEmpty || address.contains("/theme/") ? "" : "<em>[\(escape(label))]</em>"
        }
    }

    /// Ein Token hat im HTML nichts verloren, auch wenn der Server es in eine Adresse geschrieben hat.
    private static func withoutToken(_ text: String) -> String {
        replace(#"token(pluginfile\.php/|=)[^&"'\s<>/]+"#, in: text) { $0.lowercased().contains("pluginfile") ? "tokenpluginfile.php/" : "token=" }
    }

    // MARK: Dokument

    static func document(_ body: String, css: String, language: String, nonce: String? = nil) -> String {
        let script = nonce.map { "'nonce-\($0)'" } ?? "'none'"
        return """
        <!DOCTYPE html><html lang="\(language)"><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src \(script); form-action 'none'; base-uri 'none'">
        <meta name="viewport" content="width=device-width, initial-scale=1"><style>\(css)</style></head><body>\(body)</body></html>
        """
    }

    /// Testseite: jede Frage in einem eigenen Block, dazu `form.js` und die Brücke, die nur das Ergebnis von `collect` liefert.
    /// Fragen, die die App nicht kann, werden durch einen Hinweis ersetzt und senden nichts.
    static func quiz(_ questions: [QuizQuestion], images: [String: String], script: String, nonce: String, css: String, language: String) -> String {
        let hint = language == "en" ? "This question only works in the browser." : "Diese Frage geht nur im Browser."
        let label = language == "en" ? "Question" : "Frage"
        let blocks = questions.map { question -> String in
            let title = question.type == "description" ? "" : "<h2>\(label) \(escape(question.number))</h2>"
            return "<section>\(title)<div data-q=\"\(question.isNative ? "app" : "browser")\">\(clean(question.html, images: images))</div></section>"
        }.joined()
        let bridge = """
        (function () {
          const root = document.getElementById("schulpult"), api = SchulpultQuiz;
          for (const el of root.querySelectorAll("[data-q]")) {
            if (el.dataset.q === "app" && !api.needsBrowser(el)) continue;
            const note = document.createElement("p"); note.className = "hint"; note.textContent = \(json(hint)); el.replaceChildren(note);
          }
          const send = (kind, fields) => window.webkit.messageHandlers.quiz.postMessage({ kind, fields });
          globalThis.schulpultRestore = (saved) => { api.restore(root, saved); return api.collect(root); };
          globalThis.schulpultRead = (html) => api.collect(new DOMParser().parseFromString(html, "text/html"));
          api.watch(root, (fields) => send("input", fields));
          send("ready", api.collect(root));
        })();
        """
        let body = "<main id=\"schulpult\">\(blocks)</main><script nonce=\"\(nonce)\">\(script)</script><script nonce=\"\(nonce)\">\(bridge)</script>"
        return document(body, css: css, language: language, nonce: nonce)
    }

    /// Text als JavaScript-Literal; `/` ist maskiert, damit nie ein Tag endet.
    static func json(_ value: some Encodable) -> String {
        (try? JSONEncoder().encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? "null"
    }

    /// Farben und Formen des Looks, hell und dunkel.
    static func css(look: Look, amoled: Bool, dark: Bool?) -> String {
        func roles(_ t: LookTokens) -> String {
            [("bg", t.canvas), ("surface", t.surface), ("nested", t.nested), ("border", t.border), ("text", t.text1), ("soft", t.text2),
             ("accent", t.accent)].map { "--\($0.0):" + String(format: "#%06X", $0.1) }.joined(separator: ";")
        }
        let light = roles(Looks.tokens(look, dark: false)), night = roles(Looks.tokens(look, dark: true, amoled: amoled))
        let radius = Int(Looks.radius(look).control)
        let colors: String
        switch dark {
        case .some(let dark): colors = ":root{color-scheme:\(dark ? "dark" : "light");\(dark ? night : light)}"
        case .none: colors = ":root{color-scheme:light dark;\(light)}@media(prefers-color-scheme:dark){:root{\(night)}}"
        }
        return colors + """
        html{font:-apple-system-body}body{margin:0;padding:16px;background:var(--bg);color:var(--text);\
        font-family:"\(Looks.textFace(look, weight: 400))",-apple-system,sans-serif;line-height:1.5;overflow-wrap:anywhere}\
        h1,h2,h3{line-height:1.25}h2{font-size:1.1em}a{color:var(--accent)}img{max-width:100%;height:auto}\
        table{display:block;overflow-x:auto;border-collapse:collapse}td,th{border:1px solid var(--border);padding:6px}\
        pre,code{white-space:pre-wrap}section{border-bottom:1px solid var(--border);padding:8px 0 20px}.hint{color:var(--soft)}\
        input,select,textarea{font:inherit;color:var(--text);background:var(--surface);border:1px solid var(--soft);border-radius:\(radius)px;padding:10px;max-width:100%;box-sizing:border-box}\
        textarea{width:100%;min-height:9em}select{min-height:44px}\
        input[type=radio],input[type=checkbox]{width:24px;height:24px;margin:10px 10px 10px 0;padding:0;vertical-align:middle;accent-color:var(--accent)}\
        .questionflag,.submitbtns,.im-controls,.info .state,.info .editquestion{display:none}.accesshide,.sr-only{position:absolute;left:-9999px}
        """
    }

    // MARK: Hilfen

    static func escape(_ text: String) -> String {
        EduvidualOnlineTextStatus.encode(text).replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func source(of tag: String) -> String {
        attribute("src", in: tag).replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func attribute(_ name: String, in tag: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\s\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))", options: .caseInsensitive),
              let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)) else { return "" }
        for index in 1...3 { if let range = Range(match.range(at: index), in: tag) { return String(tag[range]) } }
        return ""
    }

    private static func matches(_ pattern: String, _ text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    private static func replace(_ pattern: String, in text: String, _ change: (String) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return text }
        var out = "", from = text.startIndex
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            out += text[from..<range.lowerBound]
            out += change(String(text[range]))
            from = range.upperBound
        }
        return out + text[from...]
    }
}
