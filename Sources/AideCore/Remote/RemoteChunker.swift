import Foundation

public enum RemoteChunker {
    public static let maxFrame = 256 * 1024
    public static let maxFile = 100 * 1024 * 1024
    /// 원본 180KB → base64 240KB + JSON·암호 머리 < 256KB (192KB 는 base64 만으로 256KB 가 돼 넘친다)
    public static let chunkSize = 180 * 1024

    public static func chunks(of data: Data, size: Int = chunkSize) -> [Data] {
        guard !data.isEmpty else { return [] }
        return stride(from: 0, to: data.count, by: size).map {
            data.subdata(in: data.startIndex + $0 ..< data.startIndex + min($0 + size, data.count))
        }
    }
}
