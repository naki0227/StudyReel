import Foundation
import SwiftData

// iCloud Drive への手動・自動バックアップ。無料で使えて、最初からオン
// ファイルアプリの「StudyReel」フォルダに出るので、そこから家族と共有もできる
// 記録は backup.json に、サムネイルと動画は Media フォルダにコピーする
@MainActor
final class CloudBackup: ObservableObject {
    static let shared = CloudBackup()

    static let autoBackupKey = "icloud_auto_backup"
    static let lastBackupKey = "icloud_last_backup"
    static let containerIdentifier = "iCloud.com.ni.StudyTimerAndVideo"

    @Published private(set) var isWorking = false
    @Published private(set) var lastBackupDate: Date?

    private init() {
        lastBackupDate = UserDefaults.standard.object(forKey: Self.lastBackupKey) as? Date
    }

    static var isAutoBackupEnabled: Bool {
        UserDefaults.standard.object(forKey: autoBackupKey) as? Bool ?? true
    }

    // iCloud にサインインしていて、iCloud Drive が使えるか
    static var isAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    static let needsBackupKey = "icloud_needs_backup"

    // 記録が増えたり変わったりしたときに呼ぶ。次の自動バックアップで必ず送る
    static func markChanged() {
        UserDefaults.standard.set(true, forKey: needsBackupKey)
    }

    // アプリが裏に回ったときや、記録を保存したあとに呼ぶ。変更がなければ1日1回まで
    static func backupIfNeeded(context: ModelContext) {
        guard isAutoBackupEnabled, isAvailable else { return }
        let hasChanges = UserDefaults.standard.bool(forKey: needsBackupKey)
        if !hasChanges, let last = shared.lastBackupDate, Calendar.current.isDateInToday(last) { return }
        Task { @MainActor in
            try? await shared.backupNow(context: context)
        }
    }

    func backupNow(context: ModelContext) async throws {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }

        let snapshot = try BackupSnapshot(context: context)
        try await Task.detached(priority: .utility) {
            try CloudBackupFiles.write(snapshot)
        }.value

        let now = Date()
        lastBackupDate = now
        UserDefaults.standard.set(now, forKey: Self.lastBackupKey)
        UserDefaults.standard.set(false, forKey: Self.needsBackupKey)
    }

    // バックアップの内容を今の記録に足す。同じ記録は二重に入れない。戻した記録の数を返す
    @discardableResult
    func restore(context: ModelContext) async throws -> Int {
        guard !isWorking else { return 0 }
        isWorking = true
        defer { isWorking = false }

        let snapshot = try await Task.detached(priority: .userInitiated) {
            try CloudBackupFiles.read()
        }.value

        let restored = try snapshot.merge(into: context)
        try context.save()
        return restored
    }
}

enum CloudBackupError: LocalizedError {
    case notSignedIn
    case noBackup
    case failed

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return L10n.string("iCloudにサインインしてください。")
        case .noBackup: return L10n.string("バックアップが見つかりません。")
        case .failed: return L10n.string("バックアップできませんでした。iCloudの空き容量を確認してください。")
        }
    }
}

// MARK: - 保存する中身

struct BackupSnapshot: Codable {
    struct SessionRecord: Codable {
        let id: UUID
        let date: Date
        let duration: Int
        let subject: String
        let recordedAt: Date?
        let title: String?
        let memo: String?
        let thumbnailFileName: String?
        let videoFileName: String?
        let tagNames: [String]
        // 1.6 で追加。古いバックアップにはない
        let materialID: UUID?
        // 1.11 で追加
        var awaySeconds: Int?
        // 2.3 で追加。古いバックアップにはない（nil は勉強の記録）
        var isBreak: Bool?
        var startedAt: Date?
        var endedAt: Date?
        // 3.1 で追加
        var note: String?
        var hidesSubject: Bool?
    }

    struct MaterialRecord: Codable {
        let id: UUID
        let name: String
        let subject: String
        let isbn: String?
        let author: String?
        let coverFileName: String?
        let createdAt: Date
        let finishedAt: Date?
    }

    struct TagRecord: Codable {
        let name: String
        let colorHex: String
    }

    struct GoalRecord: Codable {
        let date: Date
        let targetDuration: Int
    }

    // 1.6 で追加。長い目標
    struct StudyGoalRecord: Codable {
        let id: UUID
        let title: String
        let deadline: Date
        let targetScore: Int?
        let maxScore: Int?
        let targetHours: Int?
        let materialIDsRaw: String
        let note: String
        let createdAt: Date
        let achievedAt: Date?
        let achievedScore: Int?
        let archivedAt: Date?
    }

    // 1.6 で追加。過去問・模試の結果
    struct PaperRecord: Codable {
        let id: UUID
        let paperName: String
        let date: Date
        let score: Int?
        let maxScore: Int?
        let outcomeRaw: String
        let durationSeconds: Int?
        let memo: String
        let partsJSON: String
        let materialID: UUID?
    }

    var version = 1
    var createdAt = Date()
    var sessions: [SessionRecord]
    var tags: [TagRecord]
    var goals: [GoalRecord]
    // 古いバックアップにはないので省略できるようにしておく
    var materials: [MaterialRecord]?
    var studyGoals: [StudyGoalRecord]?
    var papers: [PaperRecord]?

    var mediaFileNames: [String] {
        sessions.flatMap { [$0.thumbnailFileName, $0.videoFileName].compactMap { $0 } }
            + (materials ?? []).compactMap(\.coverFileName)
    }

    @MainActor
    init(context: ModelContext) throws {
        let sessions = try context.fetch(FetchDescriptor<StudySession>())
        let tags = try context.fetch(FetchDescriptor<Tag>())
        let goals = try context.fetch(FetchDescriptor<DailyGoal>())
        let materials = try context.fetch(FetchDescriptor<StudyMaterial>())
        let studyGoals = try context.fetch(FetchDescriptor<StudyGoal>())
        let papers = try context.fetch(FetchDescriptor<PastPaperResult>())

        self.sessions = sessions.map {
            SessionRecord(
                id: $0.id,
                date: $0.date,
                duration: $0.duration,
                subject: $0.subject,
                recordedAt: $0.recordedAt,
                title: $0.title,
                memo: $0.memo,
                thumbnailFileName: $0.thumbnailFileName,
                videoFileName: $0.videoFileName,
                tagNames: ($0.tags ?? []).map(\.name),
                materialID: $0.materialID,
                awaySeconds: $0.awaySeconds,
                isBreak: $0.isBreak ? true : nil,
                startedAt: $0.startedAt,
                endedAt: $0.endedAt,
                note: $0.note,
                hidesSubject: $0.hidesSubject ? true : nil
            )
        }
        self.tags = tags.map { TagRecord(name: $0.name, colorHex: $0.colorHex) }
        self.goals = goals.map { GoalRecord(date: $0.date, targetDuration: $0.targetDuration) }
        self.materials = materials.map {
            MaterialRecord(
                id: $0.id,
                name: $0.name,
                subject: $0.subject,
                isbn: $0.isbn,
                author: $0.author,
                coverFileName: $0.coverFileName,
                createdAt: $0.createdAt,
                finishedAt: $0.finishedAt
            )
        }
        self.studyGoals = studyGoals.map {
            StudyGoalRecord(
                id: $0.id, title: $0.title, deadline: $0.deadline, targetScore: $0.targetScore, maxScore: $0.maxScore,
                targetHours: $0.targetHours, materialIDsRaw: $0.materialIDsRaw, note: $0.note, createdAt: $0.createdAt,
                achievedAt: $0.achievedAt, achievedScore: $0.achievedScore, archivedAt: $0.archivedAt
            )
        }
        self.papers = papers.map {
            PaperRecord(
                id: $0.id, paperName: $0.paperName, date: $0.date, score: $0.score, maxScore: $0.maxScore,
                outcomeRaw: $0.outcomeRaw, durationSeconds: $0.durationSeconds, memo: $0.memo,
                partsJSON: $0.partsJSON, materialID: $0.materialID
            )
        }
    }

    // 記録は id、タグは名前、目標は日付で照らし合わせて、ないものだけ足す
    @MainActor
    func merge(into context: ModelContext) throws -> Int {
        var tagsByName: [String: Tag] = [:]
        for tag in try context.fetch(FetchDescriptor<Tag>()) {
            tagsByName[tag.name] = tag
        }
        for record in tags where tagsByName[record.name] == nil {
            let tag = Tag(name: record.name, colorHex: record.colorHex)
            context.insert(tag)
            tagsByName[record.name] = tag
        }

        let calendar = Calendar.current
        let goalDays = try Set(context.fetch(FetchDescriptor<DailyGoal>()).map { calendar.startOfDay(for: $0.date) })
        for record in goals where !goalDays.contains(calendar.startOfDay(for: record.date)) {
            context.insert(DailyGoal(date: record.date, targetDuration: record.targetDuration))
        }

        let materialIDs = try Set(context.fetch(FetchDescriptor<StudyMaterial>()).map(\.id))
        for record in materials ?? [] where !materialIDs.contains(record.id) {
            context.insert(StudyMaterial(
                id: record.id,
                name: record.name,
                subject: record.subject,
                isbn: record.isbn,
                author: record.author,
                coverFileName: MediaStore.videoURL(named: record.coverFileName) == nil ? nil : record.coverFileName,
                createdAt: record.createdAt,
                finishedAt: record.finishedAt
            ))
        }

        let goalIDs = try Set(context.fetch(FetchDescriptor<StudyGoal>()).map(\.id))
        for record in studyGoals ?? [] where !goalIDs.contains(record.id) {
            let goal = StudyGoal(
                id: record.id, title: record.title, deadline: record.deadline, targetScore: record.targetScore,
                maxScore: record.maxScore, targetHours: record.targetHours, note: record.note, createdAt: record.createdAt,
                achievedAt: record.achievedAt, achievedScore: record.achievedScore, archivedAt: record.archivedAt
            )
            goal.materialIDsRaw = record.materialIDsRaw
            context.insert(goal)
        }

        let paperIDs = try Set(context.fetch(FetchDescriptor<PastPaperResult>()).map(\.id))
        for record in papers ?? [] where !paperIDs.contains(record.id) {
            let paper = PastPaperResult(
                id: record.id, paperName: record.paperName, date: record.date, score: record.score,
                maxScore: record.maxScore, durationSeconds: record.durationSeconds, memo: record.memo,
                materialID: record.materialID
            )
            paper.outcomeRaw = record.outcomeRaw
            paper.partsJSON = record.partsJSON
            context.insert(paper)
        }

        let existingIDs = try Set(context.fetch(FetchDescriptor<StudySession>()).map(\.id))
        var restored = 0
        for record in sessions where !existingIDs.contains(record.id) {
            let session = StudySession(
                id: record.id,
                date: record.date,
                duration: record.duration,
                subject: record.subject,
                tags: [],
                recordedAt: record.recordedAt,
                title: record.title,
                memo: record.memo,
                thumbnailFileName: MediaStore.videoURL(named: record.thumbnailFileName) == nil ? nil : record.thumbnailFileName,
                videoFileName: MediaStore.videoURL(named: record.videoFileName) == nil ? nil : record.videoFileName,
                materialID: record.materialID,
                awaySeconds: record.awaySeconds,
                isBreak: record.isBreak ?? false,
                startedAt: record.startedAt,
                endedAt: record.endedAt,
                note: record.note,
                hidesSubject: record.hidesSubject ?? false
            )
            context.insert(session)
            session.tags = record.tagNames.compactMap { tagsByName[$0] }
            restored += 1
        }
        return restored
    }
}

// MARK: - ファイルの読み書き（メインスレッド以外で呼ぶ）

enum CloudBackupFiles {
    private static let backupFileName = "backup.json"

    private static func rootURL() throws -> URL {
        guard FileManager.default.ubiquityIdentityToken != nil,
              let container = FileManager.default.url(forUbiquityContainerIdentifier: CloudBackup.containerIdentifier) else {
            throw CloudBackupError.notSignedIn
        }
        let root = container
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("StudyReel", isDirectory: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Media", isDirectory: true), withIntermediateDirectories: true)
        return root
    }

    static func write(_ snapshot: BackupSnapshot) throws {
        let root = try rootURL()
        let media = root.appendingPathComponent("Media", isDirectory: true)

        // サムネイルと動画は、まだないものか大きさが変わったものだけ送る
        for name in snapshot.mediaFileNames {
            let source = MediaStore.url(for: name)
            guard FileManager.default.fileExists(atPath: source.path) else { continue }
            let destination = media.appendingPathComponent(name)
            if fileSize(destination) == fileSize(source) { continue }
            try coordinatedCopy(from: source, to: destination)
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot)
        try coordinatedWrite(data, to: root.appendingPathComponent(backupFileName))
    }

    static func read() throws -> BackupSnapshot {
        let root = try rootURL()
        let url = root.appendingPathComponent(backupFileName)
        guard let data = try coordinatedRead(url) else { throw CloudBackupError.noBackup }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(BackupSnapshot.self, from: data) else { throw CloudBackupError.noBackup }

        // 端末にないサムネイルと動画を iCloud から戻す。読み込みの協調でダウンロードも待つ
        let media = root.appendingPathComponent("Media", isDirectory: true)
        for name in snapshot.mediaFileNames {
            let local = MediaStore.url(for: name)
            if FileManager.default.fileExists(atPath: local.path) { continue }
            try? coordinatedCopy(from: media.appendingPathComponent(name), to: local, readingCloud: true)
        }
        return snapshot
    }

    private static func fileSize(_ url: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
    }

    private static func coordinatedWrite(_ data: Data, to url: URL) throws {
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { target in
            do {
                try data.write(to: target, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if coordinationError != nil || writeError != nil { throw CloudBackupError.failed }
    }

    private static func coordinatedRead(_ url: URL) throws -> Data? {
        var coordinationError: NSError?
        var data: Data?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { target in
            data = try? Data(contentsOf: target)
        }
        if coordinationError != nil { throw CloudBackupError.noBackup }
        return data
    }

    // readingCloud が true のときは iCloud 側を読み、false のときは iCloud 側へ書く
    private static func coordinatedCopy(from source: URL, to destination: URL, readingCloud: Bool = false) throws {
        var coordinationError: NSError?
        var copyError: Error?
        let coordinator = NSFileCoordinator()
        let copy: (URL, URL) -> Void = { from, to in
            do {
                if FileManager.default.fileExists(atPath: to.path) {
                    try FileManager.default.removeItem(at: to)
                }
                try FileManager.default.copyItem(at: from, to: to)
            } catch {
                copyError = error
            }
        }

        if readingCloud {
            coordinator.coordinate(readingItemAt: source, options: [], error: &coordinationError) { cloud in
                copy(cloud, destination)
            }
        } else {
            coordinator.coordinate(writingItemAt: destination, options: .forReplacing, error: &coordinationError) { cloud in
                copy(source, cloud)
            }
        }
        if coordinationError != nil || copyError != nil { throw CloudBackupError.failed }
    }
}
