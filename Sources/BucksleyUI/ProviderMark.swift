import SwiftUI
import BucksleyKit
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// The mark of whoever answers Ask: Apple Intelligence, Claude, Codex/OpenAI or Gemini.
/// The marks are the same ones Inkspring uses.
public struct ProviderMark: View {
    let provider: AskProvider
    var size: CGFloat
    var tint: Color?

    /// `tint` overrides the brand color, for marks on a filled background.
    public init(_ provider: AskProvider, size: CGFloat = 14, tint: Color? = nil) {
        self.provider = provider; self.size = size; self.tint = tint
    }

    static let claudeOrange = Color(red: 217.0 / 255, green: 119.0 / 255, blue: 87.0 / 255)

    static func asset(_ provider: AskProvider) -> String? {
        switch provider {
        case .apple: nil
        case .claude, .claudeCode: "claude-mark"
        case .openai, .codex: "openai-mark"
        case .gemini: "gemini"
        }
    }

    static func image(_ name: String) -> Image? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "png") else { return nil }
        #if canImport(AppKit)
        return NSImage(contentsOf: url).map { Image(nsImage: $0) }
        #else
        return UIImage(contentsOfFile: url.path).map { Image(uiImage: $0) }
        #endif
    }

    static var appleSymbol: String {
        #if canImport(AppKit)
        NSImage(systemSymbolName: "apple.intelligence", accessibilityDescription: nil) == nil ? "sparkles" : "apple.intelligence"
        #else
        UIImage(systemName: "apple.intelligence") == nil ? "sparkles" : "apple.intelligence"
        #endif
    }

    public var body: some View {
        Group {
            if let name = Self.asset(provider), let image = Self.image(name) {
                image.renderingMode(.template).resizable().scaledToFit()
                    .frame(width: size, height: size)
                    // The Claude asset has transparent padding; Gemini is drawn a little light.
                    .scaleEffect(name == "claude-mark" ? 1.5 : name == "gemini" ? 1.15 : 1)
                    .foregroundStyle(tint ?? (name == "claude-mark" ? Self.claudeOrange : Color.primary))
            } else {
                Image(systemName: Self.appleSymbol).resizable().scaledToFit()
                    .frame(width: size, height: size)
                    .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(LinearGradient(
                        colors: [.orange, .pink, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)))
            }
        }
        .accessibilityHidden(true)
    }
}
