import AppKit
import CoreGraphics
import CoreText
import Darwin
import Foundation
import ImageIO
import SwiftUI
import UIBase
import UniformTypeIdentifiers
import WorkshopTheme
import WorkshopUI

// MARK: - Workspace Jail Environment & Strict O_NOFOLLOW Verifier

public extension EnvironmentValues {
    /// Canonical local directory roots permitted for workspace-jailed Generative UI media
    /// (`Image`, `BeforeAfter`, `DocumentPreview`). Defaults to empty (fail-closed) until
    /// explicitly supplied by the host workspace or test fixture.
    @Entry var panelMediaAllowedRoots: [URL] = []
}

/// Fail-closed denial reasons returned by `PanelLocalMediaJail`.
public enum PanelMediaJailDenialReason: String, Sendable, Equatable, Codable, Error {
    case emptyPath
    case remoteURLDenied
    case noAllowedRoots
    case outsideWorkspaceJail
    case symlinkDenied
    case notRegularFile
    case fileTooLarge
    case unreadable

    /// Human-first fallback description avoiding raw paths or machine noise.
    public var userFacingMessage: String {
        switch self {
        case .emptyPath:
            return "No local asset specified."
        case .remoteURLDenied:
            return "Remote URLs are blocked in offline workspace mode."
        case .noAllowedRoots:
            return "Local media preview requires an active workspace root."
        case .outsideWorkspaceJail:
            return "Media outside the active workspace is blocked."
        case .symlinkDenied:
            return "Symbolic links are blocked by the workspace media jail."
        case .notRegularFile:
            return "Media target is not a readable regular file."
        case .fileTooLarge:
            return "Local asset exceeds the preview size limit."
        case .unreadable:
            return "Local media asset could not be read."
        }
    }
}

/// Verified result of inspecting a candidate local media path.
public enum PanelMediaPathValidation: Sendable, Equatable {
    case allowed(canonicalURL: URL)
    case denied(PanelMediaJailDenialReason)
}

/// Strict workspace-jailed local media verifier and reader using `O_NOFOLLOW` descriptor traversal
/// (`openat`) and kernel `F_GETPATH` verification. Unconditionally rejects remote URLs, path
/// traversal (`..`), symlinks, non-regular files, and paths outside declared workspace/artifact roots.
public enum PanelLocalMediaJail: Sendable {
    public static let maxImageBytes = 16 * 1024 * 1024
    public static let maxDocumentBytes = 8 * 1024 * 1024

    private static let deniedSchemes: [String] = [
        "http://", "https://", "ws://", "wss://", "ftp://", "ftps://",
        "ssh://", "data:", "blob:", "javascript:", "about:",
    ]

    /// Validates a path against `allowedRoots` using `O_NOFOLLOW` descriptor walking without
    /// reading file contents.
    public static func validatePath(
        _ rawPath: String,
        allowedRoots: [URL]
    ) -> PanelMediaPathValidation {
        switch openVerifiedDescriptor(rawPath: rawPath, allowedRoots: allowedRoots, maxBytes: maxImageBytes) {
        case .success(let opened):
            Darwin.close(opened.fd)
            return .allowed(canonicalURL: opened.canonicalURL)
        case .failure(let reason):
            return .denied(reason)
        }
    }

    /// Validates and reads bytes atomically from the exact `O_NOFOLLOW` descriptor verified inside
    /// `allowedRoots` (eliminating TOCTOU swap races).
    public static func loadVerifiedData(
        _ rawPath: String,
        allowedRoots: [URL],
        maxBytes: Int = maxImageBytes
    ) -> Result<(url: URL, data: Data), PanelMediaJailDenialReason> {
        switch openVerifiedDescriptor(rawPath: rawPath, allowedRoots: allowedRoots, maxBytes: maxBytes) {
        case .failure(let reason):
            return .failure(reason)
        case .success(let opened):
            defer { Darwin.close(opened.fd) }
            let targetCap = max(1, min(maxBytes, Int(opened.fileSize)))
            var data = Data()
            data.reserveCapacity(targetCap)
            var buffer = [UInt8](repeating: 0, count: 16_384)
            while true {
                let bytesRead = buffer.withUnsafeMutableBytes { rawBuf -> ssize_t in
                    guard let base = rawBuf.baseAddress else { return -1 }
                    return Darwin.read(opened.fd, base, rawBuf.count)
                }
                if bytesRead < 0 {
                    if errno == EINTR { continue }
                    return .failure(.unreadable)
                }
                if bytesRead == 0 {
                    break
                }
                if data.count + bytesRead > maxBytes {
                    return .failure(.fileTooLarge)
                }
                data.append(buffer, count: bytesRead)
            }
            return .success((url: opened.canonicalURL, data: data))
        }
    }

    /// Loads and safely downsamples a workspace-jailed local image via ImageIO.
    public static func loadVerifiedThumbnail(
        _ rawPath: String,
        allowedRoots: [URL],
        maxPixelSize: Int = 1024
    ) -> Result<NSImage, PanelMediaJailDenialReason> {
        switch loadVerifiedData(rawPath, allowedRoots: allowedRoots, maxBytes: maxImageBytes) {
        case .failure(let reason):
            return .failure(reason)
        case .success(let loaded):
            guard let source = CGImageSourceCreateWithData(loaded.data as CFData, nil) else {
                return .failure(.unreadable)
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(64, maxPixelSize),
            ]
            if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
                return .success(image)
            }
            if let fallback = NSImage(data: loaded.data) {
                return .success(fallback)
            }
            return .failure(.unreadable)
        }
    }

    // MARK: - Internal Descriptor Traversal

    private struct OpenedFile {
        let fd: Int32
        let canonicalURL: URL
        let fileSize: Int64
    }

    private static func openVerifiedDescriptor(
        rawPath: String,
        allowedRoots: [URL],
        maxBytes: Int
    ) -> Result<OpenedFile, PanelMediaJailDenialReason> {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.emptyPath) }
        guard !trimmed.contains("\0") else { return .failure(.outsideWorkspaceJail) }

        let lowered = trimmed.lowercased()
        for scheme in deniedSchemes where lowered.hasPrefix(scheme) {
            return .failure(.remoteURLDenied)
        }
        if lowered.hasPrefix("//") {
            return .failure(.remoteURLDenied)
        }

        let candidatePath: String
        if lowered.hasPrefix("file://") {
            guard let parsed = URL(string: trimmed), parsed.isFileURL else {
                return .failure(.remoteURLDenied)
            }
            if let host = parsed.host, !host.isEmpty && host != "localhost" {
                return .failure(.remoteURLDenied)
            }
            candidatePath = parsed.path
        } else if lowered.contains("://") {
            return .failure(.remoteURLDenied)
        } else {
            candidatePath = trimmed
        }

        guard !allowedRoots.isEmpty else { return .failure(.noAllowedRoots) }

        // Reject explicit traversal components unconditionally before touching the filesystem.
        let rawSegments = candidatePath.split(separator: "/").map(String.init)
        if rawSegments.contains("..") {
            return .failure(.outsideWorkspaceJail)
        }

        var canonicalRoots: [String] = []
        for root in allowedRoots {
            if let resolved = canonicalExistingDirectory(root.path) {
                canonicalRoots.append(resolved)
            }
        }
        guard !canonicalRoots.isEmpty else { return .failure(.noAllowedRoots) }

        var lastDenial: PanelMediaJailDenialReason = .outsideWorkspaceJail

        for rootPath in canonicalRoots {
            let relativeComponents: [String]
            if candidatePath.hasPrefix("/") {
                if let stripped = stripRootPrefix(candidatePath: candidatePath, canonicalRoot: rootPath) {
                    relativeComponents = stripped
                } else {
                    continue
                }
            } else {
                relativeComponents = rawSegments.filter { !$0.isEmpty && $0 != "." }
            }

            guard !relativeComponents.isEmpty else {
                lastDenial = .notRegularFile
                continue
            }

            switch openRelativeNoFollow(rootPath: rootPath, components: relativeComponents, maxBytes: maxBytes) {
            case .success(let opened):
                return .success(opened)
            case .failure(let reason):
                // Preserve high-signal security denials (symlink / size / non-regular) over generic outside-jail.
                if reason == .symlinkDenied || reason == .fileTooLarge || reason == .notRegularFile {
                    return .failure(reason)
                }
                lastDenial = reason
            }
        }

        return .failure(lastDenial)
    }

    private static func canonicalExistingDirectory(_ path: String) -> String? {
        var resolvedBuf = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard let ptr = realpath(path, &resolvedBuf) else { return nil }
        let resolved = String(cString: ptr)
        var st = stat()
        guard stat(resolved, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { return nil }
        return resolved == "/" ? "/" : resolved.trimmingCharacters(in: CharacterSet(charactersIn: "/")).isEmpty
            ? "/"
            : (resolved.hasSuffix("/") ? String(resolved.dropLast()) : resolved)
    }

    private static func stripRootPrefix(candidatePath: String, canonicalRoot: String) -> [String]? {
        // Normalize candidate prefix against canonical root (handling macOS /var -> /private/var on parent root).
        let normalizedCandidate = URL(filePath: candidatePath).standardizedFileURL.path
        let prefixes: [String]
        if canonicalRoot.hasPrefix("/private/") {
            let unprefixed = String(canonicalRoot.dropFirst("/private".count))
            prefixes = [canonicalRoot, unprefixed]
        } else {
            prefixes = [canonicalRoot]
        }
        for prefix in prefixes {
            let expected = prefix == "/" ? "/" : prefix + "/"
            if normalizedCandidate.hasPrefix(expected) {
                let tail = String(normalizedCandidate.dropFirst(expected.count))
                let parts = tail.split(separator: "/").map(String.init).filter { !$0.isEmpty && $0 != "." }
                if !parts.isEmpty && !parts.contains("..") {
                    return parts
                }
            }
        }
        return nil
    }

    private static func openRelativeNoFollow(
        rootPath: String,
        components: [String],
        maxBytes: Int
    ) -> Result<OpenedFile, PanelMediaJailDenialReason> {
        var currentFD = Darwin.open(rootPath, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard currentFD >= 0 else { return .failure(.unreadable) }

        for dirComponent in components.dropLast() {
            let nextFD = Darwin.openat(currentFD, dirComponent, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            if nextFD < 0 {
                let openErr = errno
                var linkStat = stat()
                let isSymlink = openErr == ELOOP
                    || (fstatat(currentFD, dirComponent, &linkStat, AT_SYMLINK_NOFOLLOW) == 0
                        && (linkStat.st_mode & S_IFMT) == S_IFLNK)
                Darwin.close(currentFD)
                return .failure(isSymlink ? .symlinkDenied : .unreadable)
            }
            Darwin.close(currentFD)
            currentFD = nextFD
        }

        guard let leaf = components.last else {
            Darwin.close(currentFD)
            return .failure(.notRegularFile)
        }

        let leafFD = Darwin.openat(currentFD, leaf, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        if leafFD < 0 {
            let openErr = errno
            var linkStat = stat()
            let isSymlink = openErr == ELOOP
                || (fstatat(currentFD, leaf, &linkStat, AT_SYMLINK_NOFOLLOW) == 0
                    && (linkStat.st_mode & S_IFMT) == S_IFLNK)
            Darwin.close(currentFD)
            return .failure(isSymlink ? .symlinkDenied : .unreadable)
        }
        Darwin.close(currentFD)

        var st = stat()
        guard fstat(leafFD, &st) == 0 else {
            Darwin.close(leafFD)
            return .failure(.unreadable)
        }
        guard (st.st_mode & S_IFMT) == S_IFREG else {
            Darwin.close(leafFD)
            return .failure(.notRegularFile)
        }
        guard st.st_size <= Int64(maxBytes) else {
            Darwin.close(leafFD)
            return .failure(.fileTooLarge)
        }

        var kernelPath = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard fcntl(leafFD, F_GETPATH, &kernelPath) == 0 else {
            Darwin.close(leafFD)
            return .failure(.unreadable)
        }
        let nullIndex = kernelPath.firstIndex(of: 0) ?? kernelPath.endIndex
        let resolvedKernelPath = String(decoding: kernelPath[..<nullIndex].map { UInt8(bitPattern: $0) }, as: UTF8.self)
        let requiredPrefix = rootPath == "/" ? "/" : rootPath + "/"
        guard resolvedKernelPath.hasPrefix(requiredPrefix) else {
            Darwin.close(leafFD)
            return .failure(.outsideWorkspaceJail)
        }

        return .success(OpenedFile(
            fd: leafFD,
            canonicalURL: URL(filePath: resolvedKernelPath),
            fileSize: st.st_size
        ))
    }
}

// MARK: - Zero-Execution CoreGraphics / CoreText Document Page Renderer

/// Metadata + thumbnail rendered locally for `PanelDocumentPreviewView` without executing scripts or links.
public struct PanelDocumentPreviewResult: Sendable {
    public let kindLabel: String
    public let pageCount: Int
    public let byteCount: Int
    public let cgImage: CGImage

    public init(kindLabel: String, pageCount: Int, byteCount: Int, cgImage: CGImage) {
        self.kindLabel = kindLabel
        self.pageCount = pageCount
        self.byteCount = byteCount
        self.cgImage = cgImage
    }
}

/// Zero-execution CoreGraphics (`CGPDFDocument`) and CoreText (`CTFramesetter`) local document page
/// previewer mirroring `ThreadArtifactPage` directly inside `WorkshopPanelsV4` with strict workspace
/// jail enforcement.
public enum PanelDocumentThumbnailRenderer: Sendable {
    private static let maxTextPreviewBytes = 4_096
    private static let pageSide: CGFloat = 280
    private static let pageMargin: CGFloat = 20

    public static func render(
        rawPath: String,
        allowedRoots: [URL],
        maxPixels: Int = 360
    ) -> Result<PanelDocumentPreviewResult, PanelMediaJailDenialReason> {
        let ext = URL(filePath: rawPath).pathExtension.lowercased()
        let isPDF = ext == "pdf"
        let byteCap = isPDF ? PanelLocalMediaJail.maxDocumentBytes : maxTextPreviewBytes
        let clampedPixels = max(96, min(maxPixels, 720))

        switch PanelLocalMediaJail.loadVerifiedData(rawPath, allowedRoots: allowedRoots, maxBytes: isPDF ? byteCap : PanelLocalMediaJail.maxDocumentBytes) {
        case .failure(let reason):
            return .failure(reason)
        case .success(let loaded):
            if isPDF {
                guard let provider = CGDataProvider(data: loaded.data as CFData),
                      let document = CGPDFDocument(provider),
                      document.isUnlocked,
                      let firstPage = document.page(at: 1),
                      let image = drawPDFPage(firstPage, maxPixels: clampedPixels) else {
                    return .failure(.unreadable)
                }
                return .success(PanelDocumentPreviewResult(
                    kindLabel: "PDF",
                    pageCount: max(1, document.numberOfPages),
                    byteCount: loaded.data.count,
                    cgImage: image
                ))
            }

            guard let utType = UTType(filenameExtension: ext),
                  utType.conforms(to: .text),
                  ![UTType.html, .rtf].contains(where: utType.conforms(to:)) else {
                return .failure(.unreadable)
            }

            let slice = loaded.data.prefix(maxTextPreviewBytes)
            guard !slice.contains(0) else { return .failure(.unreadable) }
            let text = String(decoding: slice, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return .failure(.unreadable) }

            let isMarkdown = ext == "md" || ext == "markdown"
            guard let image = drawTextPage(text, isMarkdown: isMarkdown, maxPixels: clampedPixels) else {
                return .failure(.unreadable)
            }
            return .success(PanelDocumentPreviewResult(
                kindLabel: isMarkdown ? "Markdown" : "Text",
                pageCount: 1,
                byteCount: loaded.data.count,
                cgImage: image
            ))
        }
    }

    private static func drawPDFPage(_ page: CGPDFPage, maxPixels: Int) -> CGImage? {
        let box = page.getBoxRect(.cropBox)
        let isTurned = abs(page.rotationAngle) % 180 == 90
        let shape = isTurned ? CGSize(width: box.height, height: box.width) : box.size
        guard shape.width > 0, shape.height > 0 else { return nil }
        let scale = CGFloat(maxPixels) / max(shape.width, shape.height)
        let size = CGSize(
            width: max(1, (shape.width * scale).rounded()),
            height: max(1, (shape.height * scale).rounded())
        )
        guard let context = paperContext(size) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.concatenate(page.getDrawingTransform(
            .cropBox,
            rect: CGRect(origin: .zero, size: shape),
            rotate: 0,
            preserveAspectRatio: true
        ))
        context.drawPDFPage(page)
        return context.makeImage()
    }

    private static func drawTextPage(_ text: String, isMarkdown: Bool, maxPixels: Int) -> CGImage? {
        guard let context = paperContext(CGSize(width: maxPixels, height: maxPixels)) else { return nil }
        context.scaleBy(x: CGFloat(maxPixels) / pageSide, y: CGFloat(maxPixels) / pageSide)
        let attributed = NSMutableAttributedString()
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).prefix(60) {
            let (shown, fontSize) = isMarkdown ? plainMarkdownLine(String(line)) : (String(line), CGFloat(11))
            let uiFontType: CTFontUIFontType = fontSize > 11 ? .emphasizedSystem : .system
            let font = CTFontCreateUIFontForLanguage(uiFontType, fontSize, nil)
            let gray: CGFloat = fontSize > 11 ? 0.1 : 0.3
            attributed.append(NSAttributedString(string: shown + "\n", attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font as Any,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: gray, alpha: 1),
            ]))
        }
        let area = CGRect(x: 0, y: 0, width: pageSide, height: pageSide).insetBy(dx: pageMargin, dy: pageMargin)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: area, transform: nil), nil)
        CTFrameDraw(frame, context)
        return context.makeImage()
    }

    private static func plainMarkdownLine(_ line: String) -> (String, CGFloat) {
        let marks = line.prefix { $0 == "#" }.count
        let isHeading = (1...6).contains(marks) && line.dropFirst(marks).first == " "
        var words = isHeading ? String(line.dropFirst(marks + 1)) : line
        for mark in ["- ", "* "] where words.hasPrefix(mark) {
            words = "• " + words.dropFirst(2)
        }
        for mark in ["**", "`"] {
            words = words.replacingOccurrences(of: mark, with: "")
        }
        return (words, isHeading ? (marks == 1 ? 20 : 14) : 11)
    }

    private static func paperContext(_ size: CGSize) -> CGContext? {
        let context = CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )
        context?.setFillColor(CGColor(gray: 1, alpha: 1))
        context?.fill(CGRect(origin: .zero, size: size))
        return context
    }
}

// MARK: - Bounded Local Media Memory Cache

/// Main-actor bounded memory cache for verified local thumbnails so SwiftUI redraws stay O(1)
/// and tests can deterministically preload verified media before `ImageRenderer` snapshots.
@MainActor
public final class PanelLocalMediaCache {
    public static let shared = PanelLocalMediaCache()

    private let imageCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 64
        return cache
    }()

    private var documentCache: [String: PanelDocumentPreviewResult] = [:]

    public init() {}

    public func cacheKey(path: String, allowedRoots: [URL], variant: String) -> String {
        let rootsKey = allowedRoots.map(\.path).sorted().joined(separator: ";")
        return "\(variant)|\(rootsKey)|\(path)"
    }

    public func cachedImage(path: String, allowedRoots: [URL]) -> NSImage? {
        let key = cacheKey(path: path, allowedRoots: allowedRoots, variant: "img")
        return imageCache.object(forKey: key as NSString)
    }

    public func cachedDocument(path: String, allowedRoots: [URL]) -> PanelDocumentPreviewResult? {
        let key = cacheKey(path: path, allowedRoots: allowedRoots, variant: "doc")
        return documentCache[key]
    }

    public func loadImage(
        path: String,
        allowedRoots: [URL],
        maxPixelSize: Int = 1024
    ) async -> Result<NSImage, PanelMediaJailDenialReason> {
        let key = cacheKey(path: path, allowedRoots: allowedRoots, variant: "img")
        if let existing = imageCache.object(forKey: key as NSString) {
            return .success(existing)
        }
        let outcome = await Task.detached(priority: .userInitiated) {
            PanelLocalMediaJail.loadVerifiedThumbnail(path, allowedRoots: allowedRoots, maxPixelSize: maxPixelSize)
        }.value
        if case .success(let img) = outcome {
            imageCache.setObject(img, forKey: key as NSString)
        }
        return outcome
    }

    public func loadDocument(
        path: String,
        allowedRoots: [URL],
        maxPixels: Int = 360
    ) async -> Result<PanelDocumentPreviewResult, PanelMediaJailDenialReason> {
        let key = cacheKey(path: path, allowedRoots: allowedRoots, variant: "doc")
        if let existing = documentCache[key] {
            return .success(existing)
        }
        let outcome = await Task.detached(priority: .userInitiated) {
            PanelDocumentThumbnailRenderer.render(rawPath: path, allowedRoots: allowedRoots, maxPixels: maxPixels)
        }.value
        if case .success(let preview) = outcome {
            if documentCache.count >= 32 {
                documentCache.removeAll(keepingCapacity: true)
            }
            documentCache[key] = preview
        }
        return outcome
    }

    public func removeAll() {
        imageCache.removeAllObjects()
        documentCache.removeAll()
    }
}

// MARK: - Shared Purposeful Fallback Poster (Molecule)

private struct PanelMediaFallbackPoster: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    let nodeID: String
    let symbolName: String
    let title: String
    let message: String
    let tone: PolyglotTone

    var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-media-fallback.\(nodeID)",
            name: title,
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    var componentBody: some View {
        VStack(alignment: .center, spacing: theme.space.s1_5) {
            Image(systemName: symbolName)
                .font(theme.font(\.title))
                .foregroundStyle(tone.color(in: theme))
                .accessibilityHidden(true)
            Text(verbatim: title)
                .font(theme.font(\.small, weight: .semibold))
                .foregroundStyle(theme.colors.text100.color)
                .multilineTextAlignment(.center)
            Text(verbatim: message)
                .font(theme.font(\.caption))
                .foregroundStyle(theme.colors.text200.color)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(theme.space.s4)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .center)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .fill(theme.colors.bg200.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
    }
}

// MARK: - 1. Workspace-Jailed Image View (Molecule)

/// Displays a verified local workspace/worktree/artifact image with strict `O_NOFOLLOW` jail
/// enforcement (zero remote URLs) and purposeful static fallback posters.
public struct PanelImageView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.panelMediaAllowedRoots) private var envAllowedRoots

    public let node: PolyglotPanelNode
    public let explicitAllowedRoots: [URL]?

    @State private var loadedImage: NSImage?
    @State private var denialReason: PanelMediaJailDenialReason?

    public init(node: PolyglotPanelNode, allowedRoots: [URL]? = nil) {
        self.node = node
        self.explicitAllowedRoots = allowedRoots
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-image.\(node.id)",
            name: caption ?? node.title ?? "Image",
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    private var rawPath: String {
        node.props?["path"]?.stringValue
            ?? node.props?["src"]?.stringValue
            ?? node.props?["url"]?.stringValue
            ?? node.text
            ?? ""
    }

    private var caption: String? {
        node.props?["caption"]?.stringValue ?? node.title
    }

    private var altText: String {
        node.props?["alt"]?.stringValue ?? caption ?? "Workspace image"
    }

    private var maxHeight: CGFloat {
        CGFloat(max(80, min(480, node.props?["maxHeight"]?.doubleValue ?? node.props?["height"]?.doubleValue ?? 260)))
    }

    private var fillAspect: Bool {
        (node.props?["aspectMode"]?.stringValue ?? "fit").lowercased() == "fill"
    }

    private var effectiveRoots: [URL] {
        explicitAllowedRoots ?? envAllowedRoots
    }

    public var componentBody: some View {
        let roots = effectiveRoots
        let cached = PanelLocalMediaCache.shared.cachedImage(path: rawPath, allowedRoots: roots)
        let displayImage = loadedImage ?? cached
        let syncValidation = displayImage == nil ? PanelLocalMediaJail.validatePath(rawPath, allowedRoots: roots) : nil
        let effectiveDenial: PanelMediaJailDenialReason? = {
            if let denialReason { return denialReason }
            if case .denied(let reason) = syncValidation { return reason }
            return nil
        }()

        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            if let displayImage {
                Image(nsImage: displayImage)
                    .resizable()
                    .aspectRatio(contentMode: fillAspect ? .fill : .fit)
                    .frame(maxWidth: .infinity, maxHeight: maxHeight)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: theme.radius.sm))
                    .accessibilityLabel(altText)
            } else if let effectiveDenial {
                PanelMediaFallbackPoster(
                    nodeID: node.id,
                    symbolName: effectiveDenial == .remoteURLDenied ? "shield.lefthalf.filled" : "photo.badge.exclamationmark",
                    title: caption ?? "Image unavailable",
                    message: effectiveDenial.userFacingMessage,
                    tone: effectiveDenial == .remoteURLDenied || effectiveDenial == .symlinkDenied || effectiveDenial == .outsideWorkspaceJail
                        ? .warning
                        : .neutral
                )
            } else {
                PanelMediaFallbackPoster(
                    nodeID: node.id,
                    symbolName: "photo",
                    title: caption ?? "Loading local image",
                    message: "Verifying workspace asset…",
                    tone: .neutral
                )
            }

            if let caption, !caption.isEmpty, displayImage != nil {
                Text(verbatim: caption)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text200.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(theme.space.s2_5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
        .task(id: "\(rawPath)|\(roots.map(\.path).joined(separator: ";"))") {
            let outcome = await PanelLocalMediaCache.shared.loadImage(path: rawPath, allowedRoots: roots)
            switch outcome {
            case .success(let image):
                loadedImage = image
                denialReason = nil
            case .failure(let reason):
                loadedImage = nil
                denialReason = reason
            }
        }
    }
}

// MARK: - 2. Before/After Split Comparison Slider (Organism)

/// Pure, testable split slider state for `PanelBeforeAfterView`.
public struct PanelBeforeAfterState: Sendable, Equatable {
    public static let minRatio: Double = 0.05
    public static let maxRatio: Double = 0.95

    public private(set) var ratio: Double

    public init(initialRatio: Double = 0.5) {
        self.ratio = Self.clamp(initialRatio)
    }

    public static func clamp(_ value: Double) -> Double {
        max(minRatio, min(maxRatio, value))
    }

    public mutating func setRatio(_ value: Double) {
        ratio = Self.clamp(value)
    }

    public mutating func step(by delta: Double) {
        ratio = Self.clamp(ratio + delta)
    }

    public var percentageText: String {
        "\(Int((ratio * 100).rounded()))%"
    }
}

/// Draggable split before/after local image comparison view with keyboard/accessible step controls
/// and strict workspace-jail fallback when either image is unavailable or blocked.
public struct PanelBeforeAfterView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.panelMediaAllowedRoots) private var envAllowedRoots

    public let node: PolyglotPanelNode
    public let explicitAllowedRoots: [URL]?

    @State private var splitState: PanelBeforeAfterState
    @State private var beforeImage: NSImage?
    @State private var afterImage: NSImage?
    @State private var beforeDenial: PanelMediaJailDenialReason?
    @State private var afterDenial: PanelMediaJailDenialReason?

    public init(node: PolyglotPanelNode, allowedRoots: [URL]? = nil) {
        self.node = node
        self.explicitAllowedRoots = allowedRoots
        let initial = node.props?["initialSplit"]?.doubleValue ?? 0.5
        self._splitState = State(initialValue: PanelBeforeAfterState(initialRatio: initial))
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-before-after.\(node.id)",
            name: node.title ?? "Before / After Comparison",
            atomicLevel: .organism,
            kind: .surface
        )
    }

    private var beforePath: String {
        node.props?["beforePath"]?.stringValue ?? node.props?["before"]?.stringValue ?? ""
    }

    private var afterPath: String {
        node.props?["afterPath"]?.stringValue ?? node.props?["after"]?.stringValue ?? ""
    }

    private var beforeLabel: String {
        node.props?["beforeLabel"]?.stringValue ?? "Before"
    }

    private var afterLabel: String {
        node.props?["afterLabel"]?.stringValue ?? "After"
    }

    private var stageHeight: CGFloat {
        CGFloat(max(120, min(420, node.props?["height"]?.doubleValue ?? 220)))
    }

    private var effectiveRoots: [URL] {
        explicitAllowedRoots ?? envAllowedRoots
    }

    public var componentBody: some View {
        let roots = effectiveRoots
        let resolvedBefore = beforeImage ?? PanelLocalMediaCache.shared.cachedImage(path: beforePath, allowedRoots: roots)
        let resolvedAfter = afterImage ?? PanelLocalMediaCache.shared.cachedImage(path: afterPath, allowedRoots: roots)
        let effectiveBeforeDenial: PanelMediaJailDenialReason? = {
            if resolvedBefore != nil { return nil }
            if let beforeDenial { return beforeDenial }
            if case .denied(let r) = PanelLocalMediaJail.validatePath(beforePath, allowedRoots: roots) { return r }
            return nil
        }()
        let effectiveAfterDenial: PanelMediaJailDenialReason? = {
            if resolvedAfter != nil { return nil }
            if let afterDenial { return afterDenial }
            if case .denied(let r) = PanelLocalMediaJail.validatePath(afterPath, allowedRoots: roots) { return r }
            return nil
        }()

        VStack(alignment: .leading, spacing: theme.space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: theme.space.s2) {
                Text(verbatim: node.title ?? "\(beforeLabel) / \(afterLabel)")
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
                    .lineLimit(1)
                Spacer(minLength: theme.space.s1)
                if resolvedBefore != nil && resolvedAfter != nil {
                    HStack(spacing: theme.space.s1) {
                        Button("−") {
                            stepSplit(-0.1)
                        }
                        .buttonStyle(.workshop(.quiet, size: .small))
                        .accessibilityLabel("Show less \(beforeLabel)")

                        Text(verbatim: splitState.percentageText)
                            .font(theme.monospaced(\.caption))
                            .foregroundStyle(theme.colors.text300.color)
                            .frame(minWidth: 36, alignment: .center)

                        Button("+") {
                            stepSplit(0.1)
                        }
                        .buttonStyle(.workshop(.quiet, size: .small))
                        .accessibilityLabel("Show more \(beforeLabel)")
                    }
                }
            }

            if let resolvedBefore, let resolvedAfter {
                comparisonStage(before: resolvedBefore, after: resolvedAfter)
                    .frame(height: stageHeight)
            } else if let reason = effectiveBeforeDenial ?? effectiveAfterDenial {
                let side = effectiveBeforeDenial != nil ? beforeLabel : afterLabel
                PanelMediaFallbackPoster(
                    nodeID: node.id,
                    symbolName: "rectangle.split.2x1",
                    title: "\(side) image unavailable",
                    message: reason.userFacingMessage,
                    tone: reason == .remoteURLDenied || reason == .symlinkDenied || reason == .outsideWorkspaceJail
                        ? .warning
                        : .neutral
                )
            } else {
                PanelMediaFallbackPoster(
                    nodeID: node.id,
                    symbolName: "rectangle.split.2x1",
                    title: "Preparing comparison",
                    message: "Verifying local workspace images…",
                    tone: .neutral
                )
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
        .task(id: "\(beforePath)|\(afterPath)|\(roots.map(\.path).joined(separator: ";"))") {
            async let bOutcome = PanelLocalMediaCache.shared.loadImage(path: beforePath, allowedRoots: roots)
            async let aOutcome = PanelLocalMediaCache.shared.loadImage(path: afterPath, allowedRoots: roots)
            let (bRes, aRes) = await (bOutcome, aOutcome)
            switch bRes {
            case .success(let img):
                beforeImage = img
                beforeDenial = nil
            case .failure(let err):
                beforeImage = nil
                beforeDenial = err
            }
            switch aRes {
            case .success(let img):
                afterImage = img
                afterDenial = nil
            case .failure(let err):
                afterImage = nil
                afterDenial = err
            }
        }
    }

    private func comparisonStage(before: NSImage, after: NSImage) -> some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let splitX = width * CGFloat(splitState.ratio)

            ZStack(alignment: .leading) {
                Image(nsImage: after)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: geo.size.width, height: geo.size.height)

                Image(nsImage: before)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .mask(
                        HStack(spacing: 0) {
                            Rectangle().frame(width: splitX)
                            Spacer(minLength: 0)
                        }
                    )

                // Vertical comparison divider + draggable thumb
                Rectangle()
                    .fill(theme.colors.accent.color)
                    .frame(width: 2, height: geo.size.height)
                    .offset(x: splitX - 1)

                Circle()
                    .fill(theme.colors.bg000.color)
                    .overlay(
                        Circle()
                            .stroke(theme.colors.accent.color, lineWidth: 2)
                    )
                    .overlay(
                        Image(systemName: "chevron.left.chevron.right")
                            .font(theme.font(\.axis, weight: .semibold))
                            .foregroundStyle(theme.colors.accentText.color)
                    )
                    .frame(width: 24, height: 24)
                    .offset(x: splitX - 12)

                // Corner labels (strictly 2 labels max)
                VStack {
                    HStack {
                        Tag(beforeLabel, tone: .neutral, preserveCase: true)
                        Spacer(minLength: 0)
                        Tag(afterLabel, tone: .accent, preserveCase: true)
                    }
                    .padding(theme.space.s2)
                    Spacer(minLength: 0)
                }
            }
            .background(theme.colors.bg000.color)
            .clipShape(RoundedRectangle(cornerRadius: theme.radius.sm))
            .overlay(
                RoundedRectangle(cornerRadius: theme.radius.sm)
                    .stroke(theme.colors.line200.color, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        splitState.setRatio(Double(value.location.x / width))
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(beforeLabel) and \(afterLabel) comparison slider")
            .accessibilityValue(splitState.percentageText)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    stepSplit(0.05)
                case .decrement:
                    stepSplit(-0.05)
                @unknown default:
                    break
                }
            }
        }
    }

    private func stepSplit(_ delta: Double) {
        if reduceMotion {
            splitState.step(by: delta)
        } else {
            withAnimation(theme.animation(\.fast, reduceMotion: false)) {
                splitState.step(by: delta)
            }
        }
    }
}

// MARK: - 3. Paged Carousel (Organism — reuses UIBase.PagedSlice + WorkshopUI.PaginationBar)

/// Structured slide item used when `PanelCarouselView` receives `props["items"]` instead of child nodes.
public struct PanelCarouselSlide: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let path: String?
    public let badge: String?
    public let tone: PolyglotTone?

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        path: String? = nil,
        badge: String? = nil,
        tone: PolyglotTone? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.path = path
        self.badge = badge
        self.tone = tone
    }
}

/// Paged media/card carousel reusing `UIBase.PagedSlice` and `WorkshopUI.PaginationBar`.
/// Renders whole items only and hides pagination controls automatically when `totalPages <= 1`.
public struct PanelCarouselView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme

    public let node: PolyglotPanelNode
    public let store: PanelProjectionStore
    public let dispatcher: (any PanelCommandDispatching)?
    public let registry: PanelNodeRendererRegistry
    public let onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)?
    public let ownerPluginID: String?
    public let enforceConfirmForThirdParty: Bool

    @State private var page = 0
    @State private var containerWidth: CGFloat = 0

    public init(
        node: PolyglotPanelNode,
        store: PanelProjectionStore = PanelProjectionStore(),
        dispatcher: (any PanelCommandDispatching)? = nil,
        registry: PanelNodeRendererRegistry = .shared,
        onInteract: ((String, String, [String: PolyglotJSONValue]) -> Void)? = nil,
        ownerPluginID: String? = nil,
        enforceConfirmForThirdParty: Bool = false
    ) {
        self.node = node
        self.store = store
        self.dispatcher = dispatcher
        self.registry = registry
        self.onInteract = onInteract
        self.ownerPluginID = ownerPluginID
        self.enforceConfirmForThirdParty = enforceConfirmForThirdParty
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "organism.panel-carousel.\(node.id)",
            name: node.title ?? "Carousel",
            atomicLevel: .organism,
            kind: .panel
        )
    }

    private var requestedPageSize: Int {
        max(1, min(node.props?["pageSize"]?.intValue ?? 1, 4))
    }

    private var itemLabel: String {
        node.props?["itemLabel"]?.stringValue ?? "slides"
    }

    private var effectivePageSize: Int {
        guard containerWidth > 0 else { return requestedPageSize }
        let maxFit = PagedSlice<Int>.responsiveColumnCount(
            availableWidth: containerWidth,
            minimumColumnWidth: 240,
            spacing: theme.space.s2,
            maximumColumns: requestedPageSize
        )
        return max(1, min(requestedPageSize, maxFit))
    }

    private var slideItems: [PanelCarouselSlide] {
        let raw = node.props?["items"]?.arrayValue ?? []
        return raw.enumerated().compactMap { index, entry in
            if let obj = entry.objectValue {
                let id = obj["id"]?.stringValue ?? "slide-\(index)"
                let title = obj["title"]?.stringValue ?? obj["label"]?.stringValue ?? "Slide \(index + 1)"
                return PanelCarouselSlide(
                    id: id,
                    title: title,
                    subtitle: obj["subtitle"]?.stringValue ?? obj["detail"]?.stringValue,
                    path: obj["path"]?.stringValue ?? obj["src"]?.stringValue,
                    badge: obj["badge"]?.stringValue ?? obj["tag"]?.stringValue,
                    tone: obj["tone"]?.stringValue.flatMap(PolyglotTone.parse)
                )
            }
            if let text = entry.stringValue, !text.isEmpty {
                return PanelCarouselSlide(id: "slide-\(index)", title: text)
            }
            return nil
        }
    }

    public var componentBody: some View {
        let childNodes = node.children ?? []
        VStack(alignment: .leading, spacing: theme.space.s2) {
            if let title = node.title, !title.isEmpty {
                Text(verbatim: title)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
            }

            if !childNodes.isEmpty {
                let slice = PagedSlice(allItems: childNodes, page: page, pageSize: effectivePageSize)
                let cols = Array(
                    repeating: GridItem(.flexible(minimum: 160), spacing: theme.space.s2, alignment: .top),
                    count: max(1, slice.items.count)
                )
                LazyVGrid(columns: cols, alignment: .leading, spacing: theme.space.s2) {
                    ForEach(slice.items) { child in
                        PolyglotPanelNodeView(
                            node: child,
                            store: store,
                            dispatcher: dispatcher,
                            registry: registry,
                            onInteract: onInteract,
                            ownerPluginID: ownerPluginID,
                            enforceConfirmForThirdParty: enforceConfirmForThirdParty
                        )
                    }
                }
                if slice.isPaginationVisible {
                    PaginationBar(slice: slice, itemLabel: itemLabel, availableWidth: containerWidth > 0 ? containerWidth : nil) { next in
                        page = next
                        onInteract?(node.id, "selectCarouselPage", ["page": .int(next)])
                    }
                }
            } else if !slideItems.isEmpty {
                let slice = PagedSlice(allItems: slideItems, page: page, pageSize: effectivePageSize)
                let cols = Array(
                    repeating: GridItem(.flexible(minimum: 160), spacing: theme.space.s2, alignment: .top),
                    count: max(1, slice.items.count)
                )
                LazyVGrid(columns: cols, alignment: .leading, spacing: theme.space.s2) {
                    ForEach(slice.items) { slide in
                        carouselSlideCard(slide)
                    }
                }
                if slice.isPaginationVisible {
                    PaginationBar(slice: slice, itemLabel: itemLabel, availableWidth: containerWidth > 0 ? containerWidth : nil) { next in
                        page = next
                        onInteract?(node.id, "selectCarouselPage", ["page": .int(next)])
                    }
                }
            } else {
                Text(verbatim: "No slides available.")
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text300.color)
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if newWidth > 0, abs(newWidth - containerWidth) >= 2 {
                containerWidth = newWidth
            }
        }
    }

    private func carouselSlideCard(_ slide: PanelCarouselSlide) -> some View {
        VStack(alignment: .leading, spacing: theme.space.s1_5) {
            if let path = slide.path, !path.isEmpty {
                PanelImageView(
                    node: PolyglotPanelNode(
                        id: "\(node.id)-\(slide.id)-img",
                        kind: .image,
                        title: nil,
                        props: ["path": .string(path), "maxHeight": .double(180)]
                    )
                )
            }
            HStack(spacing: theme.space.s1_5) {
                Text(verbatim: slide.title)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let badge = slide.badge, !badge.isEmpty {
                    Tag(badge, tone: (slide.tone ?? .neutral).tagTone, preserveCase: true)
                }
            }
            if let subtitle = slide.subtitle, !subtitle.isEmpty {
                Text(verbatim: subtitle)
                    .font(theme.font(\.caption))
                    .foregroundStyle(theme.colors.text200.color)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(theme.space.s2_5)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .fill(theme.colors.bg000.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .stroke(theme.colors.line100.color, lineWidth: 1)
        )
    }
}

// MARK: - 4. Zero-Execution Local Document Preview (Molecule)

/// Zero-execution CoreGraphics / CoreText local PDF, Markdown, and plain-text page thumbnail preview
/// strictly enforced through `PanelLocalMediaJail` (`O_NOFOLLOW`, zero remote URLs, zero `ADERuntimeHost` import).
public struct PanelDocumentPreviewView: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.panelMediaAllowedRoots) private var envAllowedRoots

    public let node: PolyglotPanelNode
    public let explicitAllowedRoots: [URL]?

    @State private var previewResult: PanelDocumentPreviewResult?
    @State private var denialReason: PanelMediaJailDenialReason?

    public init(node: PolyglotPanelNode, allowedRoots: [URL]? = nil) {
        self.node = node
        self.explicitAllowedRoots = allowedRoots
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.panel-document-preview.\(node.id)",
            name: displayTitle,
            atomicLevel: .molecule,
            kind: .surface
        )
    }

    private var rawPath: String {
        node.props?["path"]?.stringValue
            ?? node.props?["filePath"]?.stringValue
            ?? node.text
            ?? ""
    }

    private var displayTitle: String {
        if let title = node.title, !title.isEmpty { return title }
        if let explicit = node.props?["title"]?.stringValue, !explicit.isEmpty { return explicit }
        return "Document Preview"
    }

    private var effectiveRoots: [URL] {
        explicitAllowedRoots ?? envAllowedRoots
    }

    public var componentBody: some View {
        let roots = effectiveRoots
        let resolvedPreview = previewResult ?? PanelLocalMediaCache.shared.cachedDocument(path: rawPath, allowedRoots: roots)
        let effectiveDenial: PanelMediaJailDenialReason? = {
            if resolvedPreview != nil { return nil }
            if let denialReason { return denialReason }
            if case .denied(let reason) = PanelLocalMediaJail.validatePath(rawPath, allowedRoots: roots) {
                return reason
            }
            return nil
        }()

        VStack(alignment: .leading, spacing: theme.space.s2) {
            HStack(spacing: theme.space.s2) {
                Text(verbatim: displayTitle)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.colors.text100.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: theme.space.s1)
                if let resolvedPreview {
                    Tag(resolvedPreview.kindLabel, tone: .neutral, preserveCase: true)
                }
            }

            if let resolvedPreview {
                HStack(alignment: .top, spacing: theme.space.s3) {
                    Image(nsImage: NSImage(
                        cgImage: resolvedPreview.cgImage,
                        size: NSSize(width: resolvedPreview.cgImage.width, height: resolvedPreview.cgImage.height)
                    ))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 112, height: 140)
                    .clipShape(RoundedRectangle(cornerRadius: theme.radius.xs))
                    .overlay(
                        RoundedRectangle(cornerRadius: theme.radius.xs)
                            .stroke(theme.colors.line200.color, lineWidth: 1)
                    )

                    VStack(alignment: .leading, spacing: theme.space.s1) {
                        Text(verbatim: resolvedPreview.pageCount > 1 ? "Page 1 of \(resolvedPreview.pageCount)" : "Page 1 preview")
                            .font(theme.font(\.caption, weight: .medium))
                            .foregroundStyle(theme.colors.text100.color)
                        Text(verbatim: formatByteCount(resolvedPreview.byteCount))
                            .font(theme.monospaced(\.caption))
                            .foregroundStyle(theme.colors.text300.color)
                        Text(verbatim: "Rendered locally without executing links or scripts.")
                            .font(theme.font(\.caption))
                            .foregroundStyle(theme.colors.text200.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            } else if let effectiveDenial {
                PanelMediaFallbackPoster(
                    nodeID: node.id,
                    symbolName: effectiveDenial == .remoteURLDenied ? "shield.lefthalf.filled" : "doc.text.magnifyingglass",
                    title: displayTitle,
                    message: effectiveDenial.userFacingMessage,
                    tone: effectiveDenial == .remoteURLDenied || effectiveDenial == .symlinkDenied || effectiveDenial == .outsideWorkspaceJail
                        ? .warning
                        : .neutral
                )
            } else {
                PanelMediaFallbackPoster(
                    nodeID: node.id,
                    symbolName: "doc.text",
                    title: displayTitle,
                    message: "Rendering local page thumbnail…",
                    tone: .neutral
                )
            }
        }
        .padding(theme.space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .fill(theme.colors.bg100.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: theme.radius.md)
                .stroke(theme.colors.line200.color, lineWidth: 1)
        )
        .task(id: "\(rawPath)|\(roots.map(\.path).joined(separator: ";"))") {
            let outcome = await PanelLocalMediaCache.shared.loadDocument(path: rawPath, allowedRoots: roots)
            switch outcome {
            case .success(let preview):
                previewResult = preview
                denialReason = nil
            case .failure(let reason):
                previewResult = nil
                denialReason = reason
            }
        }
    }

    private func formatByteCount(_ bytes: Int) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return String(format: "%.1f KB", Double(bytes) / 1024.0) }
        return String(format: "%.1f MB", Double(bytes) / (1024.0 * 1024.0))
    }
}
