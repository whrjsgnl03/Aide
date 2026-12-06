import Foundation

/// 대화방 저장소 (~/Library/Application Support/Aide/conversations.json)
public struct ConversationStore: Codable, Equatable {
    public enum Role: String, Codable { case user, assistant }

    public struct Message: Codable, Equatable, Identifiable {
        public var id = UUID()
        public var role: Role
        public var text: String
        public var date: Date
    }

    public struct Room: Codable, Equatable, Identifiable {
        public var id = UUID()
        public var provider: Provider
        public var title: String
        public var sessionId: String?
        public var messages: [Message] = []
        public var createdAt: Date
        public var updatedAt: Date

        /// 첫 질문이 오기 전 제목 (두 언어 다 알아본다)
        public static var untitled: String { L("새 대화", "New conversation") }
        static let untitledTitles: Set<String> = ["새 대화", "New conversation"]
    }

    public private(set) var rooms: [Room] = []
    public private(set) var currentId: UUID?

    public init() {}

    static let titleLength = 24

    public var current: Room? { currentId.flatMap(room) }
    public func room(_ id: UUID) -> Room? { rooms.first { $0.id == id } }
    public var sortedRooms: [Room] { rooms.sorted { $0.updatedAt > $1.updatedAt } }
    public func latestRoom(for p: Provider) -> Room? { sortedRooms.first { $0.provider == p } }

    @discardableResult
    public mutating func newRoom(provider: Provider, now: Date = Date()) -> UUID {
        dropCurrentIfEmpty()
        let r = Room(provider: provider, title: Room.untitled, createdAt: now, updatedAt: now)
        rooms.append(r)
        currentId = r.id
        return r.id
    }

    public mutating func select(_ id: UUID) {
        guard room(id) != nil, id != currentId else { return }
        dropCurrentIfEmpty()
        currentId = id
    }

    public mutating func delete(_ id: UUID) {
        rooms.removeAll { $0.id == id }
        if currentId == id { currentId = sortedRooms.first?.id }
    }

    public mutating func append(role: Role, text: String, now: Date = Date()) {
        guard let i = currentIndex else { return }
        rooms[i].messages.append(Message(role: role, text: text, date: now))
        rooms[i].updatedAt = now
        if role == .user, Room.untitledTitles.contains(rooms[i].title) {
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            rooms[i].title = t.count > Self.titleLength ? String(t.prefix(Self.titleLength)) + "…" : t
        }
    }

    public mutating func setSession(_ id: String?, now: Date = Date()) {
        guard let i = currentIndex else { return }
        rooms[i].sessionId = id
    }

    private var currentIndex: Int? { rooms.firstIndex { $0.id == currentId } }

    /// 아무 말도 안 한 빈 방은 떠날 때 지운다
    private mutating func dropCurrentIfEmpty() {
        guard let i = currentIndex, rooms[i].messages.isEmpty, rooms[i].sessionId == nil else { return }
        rooms.remove(at: i)
        currentId = nil
    }

    // MARK: 파일

    /// 테스트용 앱(…Aide.dev)은 따로 저장해 실제 대화 목록을 더럽히지 않는다
    public static var defaultURL: URL {
        let dev = Bundle.main.bundleIdentifier?.hasSuffix(".dev") ?? false
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Aide/\(dev ? "conversations-dev.json" : "conversations.json")")
    }

    public func save(to url: URL = ConversationStore.defaultURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(self).write(to: url, options: .atomic)
    }

    public static func load(from url: URL = ConversationStore.defaultURL) throws -> ConversationStore {
        guard FileManager.default.fileExists(atPath: url.path) else { return ConversationStore() }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try dec.decode(ConversationStore.self, from: Data(contentsOf: url))
    }
}
