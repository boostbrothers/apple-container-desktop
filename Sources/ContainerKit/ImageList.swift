import Foundation

/// `container image list --format json` 원본 항목 — Apple Container 1.0.0 전용.
/// pre-1.0의 최상위 `reference`/`fullSize`/`descriptor` 폴백은 이관하지 않았다.
public struct ImageListEntry: Decodable {
    public var id: String?
    public var configuration: Config?
    public var variants: [Variant]?

    public struct Config: Decodable {
        /// 이미지 레퍼런스, 예: "docker.io/library/node:24-alpine".
        public var name: String?
        public var creationDate: String?
        public var descriptor: Descriptor?
    }

    public struct Descriptor: Decodable {
        public var digest: String?
        public var size: Int64?
        public var mediaType: String?
    }

    public struct Variant: Decodable {
        /// 플랫폼 변형별 unpacked 크기(바이트).
        public var size: Int64?
    }
}

/// UI 표시용 이미지 모델 (types.rs Image 대응).
/// Rust의 `in_use`(항상 false 고정)는 소비자가 생기면 추가.
public struct Image: Identifiable, Hashable, Sendable {
    public let id: String
    public let repository: String
    public let tag: String
    public let size: String
    public let createdAt: String

    public init(entry: ImageListEntry) {
        let reference = entry.configuration?.name ?? ""

        // "docker.io/library/node:24-alpine" → repository + tag.
        // 레지스트리 포트(localhost:5000/img)는 tag에 '/'가 섞이므로 전체를 repo로.
        if let idx = reference.lastIndex(of: ":") {
            let tagPart = String(reference[reference.index(after: idx)...])
            if tagPart.contains("/") {
                repository = reference
                tag = "latest"
            } else {
                repository = String(reference[..<idx])
                tag = tagPart
            }
        } else {
            repository = reference
            tag = "latest"
        }

        let digest = entry.configuration?.descriptor?.digest ?? ""
        let stripped = digest.hasPrefix("sha256:") ? String(digest.dropFirst(7)) : digest
        id = String(stripped.prefix(12))

        // 1.0.0은 fullSize 제거 — unpacked 크기는 variants 합산.
        let variantBytes = (entry.variants ?? []).reduce(Int64(0)) { $0 + ($1.size ?? 0) }
        size = variantBytes > 0 ? formatBytes(variantBytes) : ""

        createdAt = entry.configuration?.creationDate ?? ""
    }

    /// `container image list --format json` 실행 + 매핑.
    public static func list() throws -> [Image] {
        let entries: [ImageListEntry] =
            try ContainerCLI.runJSONArray(["image", "list", "--format", "json"])
        return entries.map(Image.init(entry:))
    }

    public static func delete(_ id: String) throws {
        try ContainerCLI.run(["image", "delete", id])
    }

    @discardableResult
    public static func prune() throws -> String {
        try ContainerCLI.run(["image", "prune", "-a"])
    }
}
