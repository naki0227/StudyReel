import Foundation
import SwiftData
import SwiftUI

@Model
class StudySession {
    var id: UUID
    var date: Date
    var duration: Int
    var subject: String
    var recordedAt: Date?
    // 1.5 で追加。既存の記録は nil のまま
    var title: String?
    var memo: String?
    var thumbnailFileName: String?
    var videoFileName: String?
    // 1.6 で追加。使った教材（StudyMaterial.id）
    var materialID: UUID?
    // 1.11 で追加。撮影中に机を離れていた時間（秒）。カメラなしの記録や古い記録は nil
    var awaySeconds: Int?
    // 2.3 で追加。勉強時間に数えない「休憩」の記録（ご飯中なども撮って、今日の Vlog にだけ入れる）
    // 勉強時間を足す画面は @Query で休憩を除く（StudySession.studyOnly）。既定値があるので既存の記録は false になる
    var isBreak: Bool = false
    // 2.3 で追加。撮影した時刻（始めた・終えた）。Vlog に時間帯を出すのに使う。手で足した記録や古い記録は nil
    var startedAt: Date?
    var endedAt: Date?
    // 3.1 で追加。Vlog に出すひとこと（休憩では「休憩」の代わりの言葉）と、Vlog に教科を出さない印
    var note: String?
    var hidesSubject: Bool = false
    
    @Relationship(inverse: \Tag.sessions)
    var tags: [Tag]? = []
    
    init(
        id: UUID = UUID(),
        date: Date = Date(),
        duration: Int,
        subject: String,
        tags: [Tag] = [],
        recordedAt: Date? = nil,
        title: String? = nil,
        memo: String? = nil,
        thumbnailFileName: String? = nil,
        videoFileName: String? = nil,
        materialID: UUID? = nil,
        awaySeconds: Int? = nil,
        isBreak: Bool = false,
        startedAt: Date? = nil,
        endedAt: Date? = nil,
        note: String? = nil,
        hidesSubject: Bool = false
    ) {
        self.id = id
        self.date = date
        self.duration = duration
        self.subject = subject
        self.tags = tags
        self.recordedAt = recordedAt
        self.title = title
        self.memo = memo
        self.thumbnailFileName = thumbnailFileName
        self.videoFileName = videoFileName
        self.materialID = materialID
        self.awaySeconds = awaySeconds
        self.isBreak = isBreak
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.note = note
        self.hidesSubject = hidesSubject
    }

    // タイトルが空なら教科名を見出しにする
    var displayTitle: String {
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? subject : trimmed
    }
}

extension StudySession {
    // 勉強の記録だけ（休憩を除く）。勉強時間・連続日数・目標などを数える @Query はこれを使う
    static var studyOnly: Predicate<StudySession> {
        #Predicate<StudySession> { session in
            !session.isBreak
        }
    }
}

@Model
class Tag {
    var name: String
    var colorHex: String
    var sessions: [StudySession]? = []
    
    init(name: String, colorHex: String) {
        self.name = name
        self.colorHex = colorHex
    }
    
    var color: Color {
        Color(hex: colorHex) ?? .blue
    }
}

// 勉強に使う教材（参考書・問題集・教科書など）。記録とは id でつなぐ
@Model
class StudyMaterial {
    var id: UUID
    var name: String
    var subject: String
    var isbn: String?
    var author: String?
    // 表紙の画像（MediaStore に保存したファイル名）
    var coverFileName: String?
    var createdAt: Date
    // 「やり終えた」を押した日
    var finishedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        subject: String,
        isbn: String? = nil,
        author: String? = nil,
        coverFileName: String? = nil,
        createdAt: Date = Date(),
        finishedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.subject = subject
        self.isbn = isbn
        self.author = author
        self.coverFileName = coverFileName
        self.createdAt = createdAt
        self.finishedAt = finishedAt
    }

    var isFinished: Bool { finishedAt != nil }
}

@Model
class DailyGoal {
    var date: Date // The date this goal applies to (normalized to start of day)
    var targetDuration: Int // In seconds
    
    init(date: Date, targetDuration: Int) {
        self.date = date
        self.targetDuration = targetDuration
    }
}

// Helper for Color <-> Hex
extension Color {
    init?(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")

        var rgb: UInt64 = 0

        var r: CGFloat = 0.0
        var g: CGFloat = 0.0
        var b: CGFloat = 0.0
        var a: CGFloat = 1.0

        let length = hexSanitized.count

        guard Scanner(string: hexSanitized).scanHexInt64(&rgb) else { return nil }

        if length == 6 {
            r = CGFloat((rgb & 0xFF0000) >> 16) / 255.0
            g = CGFloat((rgb & 0x00FF00) >> 8) / 255.0
            b = CGFloat(rgb & 0x0000FF) / 255.0

        } else if length == 8 {
            r = CGFloat((rgb & 0xFF000000) >> 24) / 255.0
            g = CGFloat((rgb & 0x00FF0000) >> 16) / 255.0
            b = CGFloat((rgb & 0x0000FF00) >> 8) / 255.0
            a = CGFloat(rgb & 0x000000FF) / 255.0

        } else {
            return nil
        }

        self.init(red: r, green: g, blue: b, opacity: a)
    }

    func toHex() -> String? {
        let uic = UIColor(self)
        guard let components = uic.cgColor.components, components.count >= 3 else {
            return nil
        }
        let r = Float(components[0])
        let g = Float(components[1])
        let b = Float(components[2])
        var a = Float(1.0)

        if components.count >= 4 {
            a = Float(components[3])
        }

        if a != 1.0 {
            return String(format: "%02lX%02lX%02lX%02lX", lroundf(r * 255), lroundf(g * 255), lroundf(b * 255), lroundf(a * 255))
        } else {
            return String(format: "%02lX%02lX%02lX", lroundf(r * 255), lroundf(g * 255), lroundf(b * 255))
        }
    }
}
