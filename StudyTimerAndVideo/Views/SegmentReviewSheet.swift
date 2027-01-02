import SwiftUI

// 2.3：撮影中に区切った区間を、保存の前に確かめて直す画面
// 「この区間はこれで合っていますか？」と区間ごとに教科（または休憩）を見せ、違えば選び直せる
struct SegmentReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var subjectManager: SubjectManager

    let segments: [RecordedSegment]
    @Binding var subjects: [String]
    @Binding var isBreak: [Bool]
    // 3.1：Vlog に出すひとことと、教科を出さない印
    @Binding var notes: [String]
    @Binding var hidesSubject: [Bool]
    // 教科を選ばなかった区間に使う教科
    let defaultSubject: String
    let onConfirm: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                        row(index: index, segment: segment)
                    }
                }
                .padding(16)
            }
            .background(ReelTheme.background.ignoresSafeArea())
            .navigationTitle(L10n.string("区間の確認"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button {
                    onConfirm()
                    dismiss()
                } label: {
                    Text(L10n.string("これで合っている"))
                        .font(ReelTheme.sans(16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.accentDeep))
                }
                .disabled(!isComplete)
                .opacity(isComplete ? 1 : 0.5)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(ReelTheme.background)
            }
        }
        .tint(ReelTheme.accentDeep)
    }

    private var isComplete: Bool {
        segments.indices.allSatisfy { kindIsBreak($0) || !subject(at: $0).isEmpty }
    }

    private func kindIsBreak(_ index: Int) -> Bool {
        index < isBreak.count ? isBreak[index] : segments[index].isBreak
    }

    private func subject(at index: Int) -> String {
        let chosen = index < subjects.count ? subjects[index] : ""
        return chosen.isEmpty ? defaultSubject : chosen
    }

    private func row(index: Int, segment: RecordedSegment) -> some View {
        let breakNow = kindIsBreak(index)
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
            Image(systemName: breakNow ? "cup.and.saucer" : "book.closed")
                .foregroundColor(ReelTheme.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(SegmentText.timeRange(segment))
                    .font(ReelTheme.sans(15))
                    .foregroundColor(ReelTheme.ink)
                    .monospacedDigit()
                Text(SegmentText.duration(SegmentText.seconds(segment, isBreak: breakNow)))
                    .font(ReelTheme.sans(12))
                    .foregroundColor(ReelTheme.secondary)
            }
            Spacer()
            Menu {
                ForEach(subjectManager.subjects, id: \.self) { item in
                    Button {
                        set(index: index, subject: item, isBreak: false)
                    } label: {
                        if !breakNow && subject(at: index) == item {
                            Label(item, systemImage: "checkmark")
                        } else {
                            Text(item)
                        }
                    }
                }
                Divider()
                Button {
                    set(index: index, subject: "", isBreak: true)
                } label: {
                    if breakNow {
                        Label(L10n.string("休憩"), systemImage: "checkmark")
                    } else {
                        Text(L10n.string("休憩"))
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    let current = breakNow ? L10n.string("休憩") : subject(at: index)
                    Text(current.isEmpty ? L10n.string("選択") : current)
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                }
                .font(ReelTheme.sans(14, weight: .medium))
                .foregroundColor(ReelTheme.accentDeep)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(Capsule().fill(ReelTheme.accentSoft))
            }
            }
            if index < notes.count, index < hidesSubject.count {
                ClipWordsRow(
                    note: $notes[index],
                    hidesSubject: $hidesSubject[index],
                    subject: subject(at: index),
                    isBreak: breakNow
                )
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.card))
    }

    private func set(index: Int, subject: String, isBreak value: Bool) {
        guard index < subjects.count, index < isBreak.count else { return }
        subjects[index] = subject
        isBreak[index] = value
    }
}

// 3.1：Vlog に出す言葉。勉強はひとことと、教科を出すか。休憩は「休憩」の代わりの言葉
struct ClipWordsRow: View {
    @Binding var note: String
    @Binding var hidesSubject: Bool
    let subject: String
    let isBreak: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField(isBreak ? L10n.string("休憩") : L10n.string("ひとこと"), text: $note)
                .font(ReelTheme.sans(16))
                .foregroundColor(ReelTheme.ink)
                .submitLabel(.done)
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ReelTheme.background))
                .accessibilityIdentifier("words.note")
            if !isBreak, !subject.isEmpty {
                EditChip(title: subject, icon: hidesSubject ? "eye.slash" : "eye", isSelected: !hidesSubject) { hidesSubject.toggle() }
                    .fixedSize()
                    .accessibilityIdentifier("words.subject")
            }
        }
    }
}

// 区間の時間帯と長さの書き方。確認画面と保存画面で同じにする
enum SegmentText {
    static func timeRange(_ segment: RecordedSegment) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        return "\(formatter.string(from: segment.startedAt))–\(formatter.string(from: segment.endedAt))"
    }

    // 撮影中と同じ扱いならその時間。勉強と休憩を入れ替えたときは、区間の始まりから終わりまでの時間にする
    // （休憩の間はタイマーを止めていたので、勉強に直したときは時計の時間を使うしかない）
    static func seconds(_ segment: RecordedSegment, isBreak: Bool) -> Int {
        if isBreak == segment.isBreak { return segment.seconds }
        return max(0, Int(segment.endedAt.timeIntervalSince(segment.startedAt)))
    }

    static func duration(_ seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        return h > 0 ? L10n.format("%d時間%d分", h, m) : L10n.format("%d分", m)
    }
}
