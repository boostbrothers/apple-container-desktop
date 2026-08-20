import Foundation

/// 파이프에서 줄 단위로 읽는 스트림.
///
/// `FileHandle.bytes.lines`를 쓰지 않는 이유: AsyncBytes는 **현재 실행자에서 블로킹
/// 읽기**를 수행한다. actor의 직렬 실행자에서 stdout과 stderr를 동시에 읽으면
/// 데이터가 오지 않는 쪽(보통 stderr)이 실행자를 붙잡아 다른 쪽 전달을 굶긴다 —
/// `container logs -f`가 줄을 쏟고 있는데도 라인이 0개로 관측되는 원인이었다.
/// GCD `readabilityHandler`는 전용 큐에서 이벤트로 도착하므로 실행자와 무관하다.
///
/// 스트림은 EOF에서 끝나고, 소비자가 취소하면 핸들러를 해제한다.
func lineStream(_ handle: FileHandle) -> AsyncStream<String> {
    AsyncStream { continuation in
        // readabilityHandler는 전용 직렬 큐에서만 호출되므로 이 버퍼는 경합이 없다.
        let pending = PendingBytes()

        handle.readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { // EOF
                handle.readabilityHandler = nil
                if let last = pending.flush() { continuation.yield(last) }
                continuation.finish()
                return
            }
            for line in pending.append(chunk) { continuation.yield(line) }
        }

        continuation.onTermination = { _ in handle.readabilityHandler = nil }
    }
}

/// 청크 경계에 걸친 부분 줄을 보관한다.
private final class PendingBytes: @unchecked Sendable {
    private var buffer = Data()

    /// 청크를 더하고 완성된 줄만 반환한다.
    func append(_ chunk: Data) -> [String] {
        buffer.append(chunk)
        var lines: [String] = []
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            lines.append(Self.decode(line))
        }
        return lines
    }

    /// 개행 없이 끝난 마지막 조각.
    func flush() -> String? {
        guard !buffer.isEmpty else { return nil }
        let last = Self.decode(buffer)
        buffer.removeAll()
        return last
    }

    private static func decode(_ bytes: Data) -> String {
        var text = String(decoding: bytes, as: UTF8.self)
        if text.hasSuffix("\r") { text.removeLast() } // CRLF 정리
        return text
    }
}
