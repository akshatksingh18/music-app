import Foundation
import MusicCore
import SwiftUI
import Translation

/// A second line under each lyric line: how to say it in Latin letters (Pronunciation) or what
/// it means in the phone's language (Translation, with Apple's on-device Translation framework;
/// iOS asks before downloading a language). Chosen from the lyrics' button and kept.
enum LyricsExtraMode: String, CaseIterable {
    /// Kept: the pronunciation or translation shows in place of the line, not under it.
    static let aloneKey = "lyricsExtraAlone"

    case off = ""
    case pronunciation
    case translation

    var title: String {
        switch self {
        case .off: "Lyrics only"
        case .pronunciation: "Pronunciation"
        case .translation: "Translation"
        }
    }
}

/// A lyric line and its index: a timed line's own index, or a plain line's number.
struct IndexedLyricLine: Identifiable {
    let index: Int
    let text: String
    var id: Int { index }
}

extension MusicService.SongLyrics {
    /// Every line by its index.
    var indexedLines: [IndexedLyricLine] {
        if let synced { return synced.lines.map { IndexedLyricLine(index: $0.index, text: $0.text) } }
        return (plain ?? "").components(separatedBy: .newlines).enumerated().map { IndexedLyricLine(index: $0.offset, text: $0.element) }
    }

    /// Whether any line is in a script other than Latin.
    var needsPronunciation: Bool { indexedLines.contains { LyricsPronunciation.applies(to: $0.text) } }
}

/// Lines in Latin letters: Hindi and Punjabi with `IndicRomanizer` (everyday spelling), Japanese
/// with the system tokenizer's readings, other scripts (Korean, Chinese, Cyrillic, Greek, Arabic…)
/// with iOS's own transliteration, accents taken off.
enum LyricsPronunciation {
    static func applies(to text: String) -> Bool {
        text.unicodeScalars.contains(where: isNonLatinLetter)
    }

    /// The line in Latin letters, or nil when it already is (or nothing changed).
    static func line(_ text: String) -> String? {
        guard applies(to: text) else { return nil }
        var result = IndicRomanizer.applies(to: text) ? IndicRomanizer.romanize(text) : text
        if result.unicodeScalars.contains(where: isKana) {
            result = japanese(result)
        }
        if applies(to: result) {
            result = result.applyingTransform(.toLatin, reverse: false) ?? result
            result = result.applyingTransform(.stripDiacritics, reverse: false) ?? result
        }
        let trimmed = result.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || trimmed == text ? nil : trimmed
    }

    static func lines(_ lyrics: MusicService.SongLyrics) -> [Int: String] {
        var extras: [Int: String] = [:]
        for entry in lyrics.indexedLines {
            if let spoken = line(entry.text) { extras[entry.index] = spoken }
        }
        return extras
    }

    /// Japanese words by their readings (kanji included), joined with spaces.
    private static func japanese(_ text: String) -> String {
        let string = text as NSString
        let range = CFRange(location: 0, length: string.length)
        let locale = Locale(identifier: "ja") as CFLocale
        guard let tokenizer = CFStringTokenizerCreate(nil, text as CFString, range, kCFStringTokenizerUnitWord, locale) else { return text }
        var words: [String] = []
        while CFStringTokenizerAdvanceToNextToken(tokenizer) != [] {
            let tokenRange = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            if let latin = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String {
                words.append(latin)
            } else {
                words.append(string.substring(with: NSRange(location: tokenRange.location, length: tokenRange.length)))
            }
        }
        return words.isEmpty ? text : words.joined(separator: " ")
    }

    private static func isKana(_ scalar: Unicode.Scalar) -> Bool {
        (0x3040...0x30FF).contains(scalar.value)
    }

    /// A letter outside Latin (Basic, Latin-1, Extended A/B and Additional).
    private static func isNonLatinLetter(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        guard scalar.properties.isAlphabetic, value > 0x024F else { return false }
        return !(0x1E00...0x1EFF).contains(value) && !(0x0300...0x036F).contains(value)
    }
}

/// Fills `extras` for the lyrics shown: pronunciation at once, translation through a
/// `TranslationSession` (the source language detected, the target the phone's own). Results are
/// kept per song for this run of the app.
struct LyricsExtrasLoader: ViewModifier {
    let lyrics: MusicService.SongLyrics?
    let videoId: String?
    let mode: LyricsExtraMode
    @Binding var extras: [Int: String]
    @Binding var note: String?
    @State private var configuration: TranslationSession.Configuration?

    @MainActor private static var cache: [String: [Int: String]] = [:]

    private var key: String { "\(mode.rawValue)|\(videoId ?? "")|\(lyrics?.source ?? "")" }

    func body(content: Content) -> some View {
        content
            .task(id: key) { load() }
            .translationTask(configuration) { session in
                await translate(with: session)
            }
    }

    private func load() {
        extras = [:]
        note = nil
        guard let lyrics, !lyrics.instrumental, mode != .off else { return }
        if let cached = Self.cache[key] {
            extras = cached
            return
        }
        switch mode {
        case .off:
            break
        case .pronunciation:
            let lines = LyricsPronunciation.lines(lyrics)
            extras = lines
            Self.cache[key] = lines
            if lines.isEmpty { note = "These lyrics are already in Latin letters." }
        case .translation:
            note = "Translating…"
            if configuration == nil {
                configuration = TranslationSession.Configuration(source: nil, target: Locale.current.language)
            } else {
                configuration?.invalidate()
            }
        }
    }

    private func translate(with session: TranslationSession) async {
        guard mode == .translation, let lyrics else { return }
        let wanted = key
        let requests = lyrics.indexedLines
            .filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { TranslationSession.Request(sourceText: $0.text, clientIdentifier: String($0.index)) }
        guard !requests.isEmpty else { return }
        do {
            let responses = try await session.translations(from: requests)
            guard wanted == key else { return }
            var lines: [Int: String] = [:]
            for response in responses {
                guard let id = response.clientIdentifier, let index = Int(id) else { continue }
                let text = response.targetText.trimmingCharacters(in: .whitespaces)
                if text != response.sourceText.trimmingCharacters(in: .whitespaces) { lines[index] = text }
            }
            extras = lines
            Self.cache[wanted] = lines
            note = lines.isEmpty ? "These lyrics are already in your language." : "Translated on this iPhone"
        } catch {
            guard wanted == key else { return }
            note = "Translation is not available for these lyrics."
        }
    }
}

/// The lyrics' button for the second line.
struct LyricsExtraMenu: View {
    let lyrics: MusicService.SongLyrics
    @Binding var mode: LyricsExtraMode
    @AppStorage(LyricsExtraMode.aloneKey) private var alone = false

    var body: some View {
        Menu {
            Picker("Under each line", selection: $mode) {
                Text(LyricsExtraMode.off.title).tag(LyricsExtraMode.off)
                if lyrics.needsPronunciation || mode == .pronunciation {
                    Text(LyricsExtraMode.pronunciation.title).tag(LyricsExtraMode.pronunciation)
                }
                Text(LyricsExtraMode.translation.title).tag(LyricsExtraMode.translation)
            }
            if mode != .off {
                Toggle("Hide the original lines", systemImage: "eye.slash", isOn: $alone)
            }
        } label: {
            Label("Translation and pronunciation", systemImage: mode == .off ? "character.bubble" : "character.bubble.fill")
        }
        // Drawn like the lyrics' other round buttons.
        .menuStyle(.button)
        .accessibilityValue(mode.title)
    }
}
