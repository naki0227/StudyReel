import SwiftUI
import SwiftData

// 録画後の保存画面（タイトル・日付・時間・教科・タグ・メモ）
struct SessionSaveView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var storeKit: StoreKitManager

    @Query(filter: StudySession.studyOnly, sort: \StudySession.date, order: .reverse) private var sessions: [StudySession]
    @ObservedObject var subjectManager: SubjectManager

    @Query private var tags: [Tag]
    @Query private var materials: [StudyMaterial]
    @State private var materialID: UUID?
    @State private var selectedTags: Set<Tag> = []
    @State private var showTagManager = false
    @State private var showSubjectManager = false
    @State private var showDiscardConfirm = false

    @State private var title = ""
    @State private var memo = ""
    @State private var selectedSubject: String = ""
    @State private var duration: Int
    @State private var date: Date = Date()
    @State private var didSave = false
    // 2.3：勉強時間に数えない「休憩」として保存する（ご飯中なども撮って、今日の Vlog にだけ入れる）
    @State private var isBreak = false

    private let media: SessionMedia
    private let initialDate: Date
    private let pickedSubject: String?
    private let onSaved: (StudySession?) -> Void
    // 撮影した時間帯。日時を直したときは使わない（直した日時と食い違うので）
    private let recordedFrom: Date?
    private let recordedUntil: Date?
    // 2.3：撮影中に区切った区間。2つ以上なら、区間ごとに記録を分けて保存する
    private let segments: [RecordedSegment]
    // 区間ごとの教科。空は「上で選んだ教科」（撮影中に選ばなかった区間）
    @State private var segmentSubjects: [String]
    // 区間ごとの休憩かどうか。確認画面で勉強・休憩を入れ替えられる
    @State private var segmentIsBreak: [Bool]
    @State private var showSegmentReview = false
    @State private var didReviewSegments = false

    init(
        subjectManager: SubjectManager,
        duration: Int,
        media: SessionMedia = SessionMedia(),
        // 記録の日時（始めた時刻）。nil なら撮影を始めた時刻（SessionStart）
        date: Date? = nil,
        materialID: UUID? = nil,
        recordedFrom: Date? = nil,
        recordedUntil: Date? = nil,
        segments: [RecordedSegment] = [],
        // 3.1：確認画面で選んだ教科。教材の教科より優先する
        subject: String? = nil,
        onSaved: @escaping (StudySession?) -> Void = { _ in }
    ) {
        pickedSubject = subject
        self.onSaved = onSaved
        self.subjectManager = subjectManager
        self.media = media
        let start = SessionStart.initialDate(explicit: date, recordedFrom: recordedFrom, duration: duration)
        initialDate = start
        self.recordedFrom = recordedFrom
        self.recordedUntil = recordedUntil
        self.segments = segments
        _segmentSubjects = State(initialValue: segments.map { $0.subject ?? "" })
        _segmentIsBreak = State(initialValue: segments.map(\.isBreak))
        _duration = State(initialValue: duration)
        _date = State(initialValue: start)
        _materialID = State(initialValue: materialID)
        // 区切らなかったときは、撮影中に選んだ教科・休憩をそのまま使う
        if segments.count == 1, let only = segments.first {
            _isBreak = State(initialValue: only.isBreak)
            _selectedSubject = State(initialValue: only.subject ?? "")
        }
    }

    private var isSegmented: Bool { segments.count > 1 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    titleCard
                    if isSegmented {
                        MaterialChooserRow(selection: $materialID)
                        segmentsCard
                        tagCard
                    } else {
                        breakCard
                        if !isBreak {
                            MaterialChooserRow(selection: $materialID)
                        }
                        detailCard
                        if !isBreak {
                            tagCard
                        }
                    }
                    memoCard
                }
                .padding(16)
            }
            .background(ReelTheme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.string("保存しない")) {
                        showDiscardConfirm = true
                    }
                    .foregroundColor(ReelTheme.secondary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.string("保存")) {
                        save()
                    }
                    .font(ReelTheme.sans(15, weight: .semibold))
                    .foregroundColor(ReelTheme.accentDeep)
                    .disabled(!canSave)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled()
            .alert(L10n.string("この記録を保存せずに閉じますか？"), isPresented: $showDiscardConfirm) {
                Button(L10n.string("戻る"), role: .cancel) {}
                Button(L10n.string("保存しない"), role: .destructive) {
                    dismiss()
                }
            }
            .onAppear {
                // 撮影中に選んだ教科があれば、それを使う
                if selectedSubject.isEmpty || !subjectManager.subjects.contains(selectedSubject) {
                    updateDefaultSubject()
                }
                if let pickedSubject, subjectManager.subjects.contains(pickedSubject) {
                    selectedSubject = pickedSubject
                } else {
                    applyMaterialSubject()
                }
                // 本番の時間で解いた回は、科目の名前をタイトルに入れておく
                if title.isEmpty, let drill = ExamDrill.pending {
                    title = drill.paperName
                }
            }
            .onChange(of: materialID) {
                applyMaterialSubject()
            }
            .task {
                // 区切って撮ったときは、まず区間を確かめてもらう
                if isSegmented && !didReviewSegments {
                    showSegmentReview = true
                }
            }
            .sheet(isPresented: $showSegmentReview) {
                SegmentReviewSheet(
                    subjectManager: subjectManager,
                    segments: segments,
                    subjects: $segmentSubjects,
                    isBreak: $segmentIsBreak,
                    defaultSubject: selectedSubject,
                    onConfirm: { didReviewSegments = true }
                )
            }
            .onDisappear {
                if !didSave {
                    media.discard()
                }
            }
            .onChange(of: subjectManager.subjects) {
                let subjects = subjectManager.subjects
                guard !subjects.isEmpty else {
                    selectedSubject = ""
                    return
                }
                if !subjects.contains(selectedSubject) {
                    updateDefaultSubject()
                }
            }
            .sheet(isPresented: $showTagManager) {
                TagManagerView()
            }
            .sheet(isPresented: $showSubjectManager) {
                SubjectEditView(subjectManager: subjectManager)
            }
        }
    }

    private var titleCard: some View {
        HStack(spacing: 12) {
            SessionThumbnail(fileName: media.thumbnailFileName, subject: selectedSubject)
                .frame(width: 88, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack {
                TextField(L10n.string("タイトル（例：図書館で数学）"), text: $title)
                    .font(ReelTheme.sans(15))
                    .foregroundColor(ReelTheme.ink)
                if !title.isEmpty {
                    Button {
                        title = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(ReelTheme.line)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(ReelTheme.line, lineWidth: 1)
            )
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.card))
    }

    private var detailCard: some View {
        VStack(spacing: 0) {
            ReelRow(systemImage: "calendar", title: L10n.string("日時")) {
                DatePicker("", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .tint(ReelTheme.accentDeep)
            }
            Divider().padding(.leading, 50)
            ReelRow(systemImage: "clock", title: formattedDuration(duration)) {
                EmptyView()
            }
            if let away = media.awaySeconds {
                Divider().padding(.leading, 50)
                FocusTimeRow(duration: duration, awaySeconds: away, isPro: storeKit.isProUnlocked)
            }
            if !isBreak {
                Divider().padding(.leading, 50)
                ReelRow(systemImage: "book.closed", title: L10n.string("教科")) {
                    Menu {
                        ForEach(subjectManager.subjects, id: \.self) { subject in
                            Button(subject) { selectedSubject = subject }
                        }
                        Divider()
                        Button(L10n.string("教科を編集")) { showSubjectManager = true }
                    } label: {
                        HStack(spacing: 4) {
                            Text(selectedSubject.isEmpty ? L10n.string("選択") : selectedSubject)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2)
                        }
                        .font(ReelTheme.sans(14))
                        .foregroundColor(ReelTheme.secondary)
                    }
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.card))
    }

    // MARK: - 区間ごとに保存する（2.3）

    private var canSave: Bool {
        if isSegmented {
            return segments.indices.allSatisfy { segmentIsBreakNow($0) || !effectiveSubject(at: $0).isEmpty }
        }
        return !selectedSubject.isEmpty || isBreak
    }

    // 撮影中に教科を選ばなかった区間は、上で選んだ教科（教材の教科・いつもの教科）にする
    private func effectiveSubject(at index: Int) -> String {
        let chosen = index < segmentSubjects.count ? segmentSubjects[index] : ""
        return chosen.isEmpty ? selectedSubject : chosen
    }

    private func segmentIsBreakNow(_ index: Int) -> Bool {
        index < segmentIsBreak.count ? segmentIsBreak[index] : segments[index].isBreak
    }

    private func segmentSeconds(_ index: Int) -> Int {
        SegmentText.seconds(segments[index], isBreak: segmentIsBreakNow(index))
    }

    // 区間の一覧。直すときは確認画面を開き直す
    private var segmentsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReelRow(systemImage: "rectangle.split.3x1", title: L10n.format("%d つの区間に分けて保存", segments.count)) {
                Button(L10n.string("直す")) { showSegmentReview = true }
                    .font(ReelTheme.sans(13))
                    .foregroundColor(ReelTheme.accentDeep)
            }
            ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                Divider().padding(.leading, 50)
                HStack(spacing: 10) {
                    Image(systemName: segmentIsBreakNow(index) ? "cup.and.saucer" : "book.closed")
                        .foregroundColor(ReelTheme.secondary)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(SegmentText.timeRange(segment))
                            .font(ReelTheme.sans(14))
                            .foregroundColor(ReelTheme.ink)
                            .monospacedDigit()
                        Text(SegmentText.duration(segmentSeconds(index)))
                            .font(ReelTheme.sans(12))
                            .foregroundColor(ReelTheme.secondary)
                    }
                    Spacer()
                    let subject = segmentIsBreakNow(index) ? L10n.string("休憩") : effectiveSubject(at: index)
                    Text(subject.isEmpty ? L10n.string("選択") : subject)
                        .font(ReelTheme.sans(14))
                        .foregroundColor(ReelTheme.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
                .onTapGesture { showSegmentReview = true }
            }
        }
        .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.card))
    }

    // 区間ごとに記録を作る。動画とサムネイルは区間ごとに切り分けたものを使う
    private func saveSegments() {
        let trimmedMemo = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let files = media.segments
        let firstStudy = segments.indices.first { !segmentIsBreakNow($0) }
        let material = materialID.flatMap { id in materials.first { $0.id == id } }
        // 教材は、その教材の教科の区間につける。なければ最初の勉強の区間
        let materialIndex = material.flatMap { material in
            segments.indices.first { !segmentIsBreakNow($0) && effectiveSubject(at: $0) == material.subject }
        } ?? firstStudy
        var studySeconds = 0
        var inserted: [StudySession] = []

        for (index, segment) in segments.enumerated() {
            let breakNow = segmentIsBreakNow(index)
            let seconds = segmentSeconds(index)
            var thumbnail = index < files.count ? files[index].thumbnailFileName : nil
            var video = index < files.count ? files[index].videoFileName : nil
            // 切り分けられなかったときは、元の1本を最初の区間（勉強の区間があればそこ）につける
            if files.isEmpty && index == (firstStudy ?? 0) {
                thumbnail = media.thumbnailFileName
                video = media.videoFileName
            }
            // 時間も動画もない区間は残さない
            guard seconds > 0 || video != nil else {
                MediaStore.delete(thumbnail)
                continue
            }
            let session = StudySession(
                date: SessionStart.date(of: segment),
                duration: seconds,
                subject: breakNow ? L10n.string("休憩") : effectiveSubject(at: index),
                tags: breakNow ? [] : Array(selectedTags),
                recordedAt: Date(),
                title: trimmedTitle,
                memo: trimmedMemo.isEmpty ? nil : trimmedMemo,
                thumbnailFileName: thumbnail,
                videoFileName: video,
                materialID: index == materialIndex ? materialID : nil,
                awaySeconds: index == firstStudy ? media.awaySeconds : nil,
                isBreak: breakNow,
                startedAt: segment.startedAt,
                endedAt: segment.endedAt
            )
            modelContext.insert(session)
            inserted.append(session)
            if !breakNow { studySeconds += seconds }
        }
        // 区間ごとのサムネイルを使ったときは、全体のサムネイルは要らない
        if !files.isEmpty {
            MediaStore.delete(media.thumbnailFileName)
        }

        didSave = true
        StudySaveEffects.didSave(inserted: inserted, existing: sessions, context: modelContext, isPro: storeKit.isProUnlocked)
        if studySeconds > 0 {
            ExamDrill.markSaved(seconds: studySeconds)
        }
        onSaved(inserted.last { !$0.isBreak })
        dismiss()
    }

    // 休憩として保存する。勉強時間・目標・連続日数には数えず、今日の Vlog にだけ入る
    private var breakCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $isBreak) {
                HStack(spacing: 10) {
                    Image(systemName: "cup.and.saucer")
                        .foregroundColor(ReelTheme.secondary)
                        .frame(width: 22)
                    Text(L10n.string("休憩として保存"))
                        .font(ReelTheme.sans(15))
                        .foregroundColor(ReelTheme.ink)
                }
            }
            .tint(ReelTheme.accent)
            Text(L10n.string("勉強時間には数えず、今日の Vlog にだけ入ります。ご飯中などに。"))
                .font(ReelTheme.sans(12))
                .foregroundColor(ReelTheme.secondary)
                .padding(.leading, 32)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.card))
    }

    private var tagCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ReelRow(systemImage: "tag", title: L10n.string("タグ")) {
                Button(L10n.string("編集")) { showTagManager = true }
                    .font(ReelTheme.sans(13))
                    .foregroundColor(ReelTheme.accentDeep)
            }

            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(tags) { tag in
                            let isOn = selectedTags.contains(tag)
                            Button {
                                if isOn {
                                    selectedTags.remove(tag)
                                } else {
                                    selectedTags.insert(tag)
                                }
                            } label: {
                                Text("#\(tag.name)")
                                    .font(ReelTheme.sans(12))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .foregroundColor(isOn ? ReelTheme.accentDeep : ReelTheme.secondary)
                                    .background(Capsule().fill(isOn ? ReelTheme.accentSoft : ReelTheme.background))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 12)
            }
        }
        .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.card))
    }

    private var memoCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "pencil")
                .font(.system(size: 15, weight: .light))
                .foregroundColor(ReelTheme.secondary)
                .frame(width: 22)
                .padding(.top, 2)
            TextField(L10n.string("メモ（任意）"), text: $memo, axis: .vertical)
                .font(ReelTheme.sans(14))
                .foregroundColor(ReelTheme.ink)
                .lineLimit(4...10)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous).fill(ReelTheme.card))
    }

    private func save() {
        if isSegmented {
            saveSegments()
            return
        }
        let trimmedMemo = memo.trimmingCharacters(in: .whitespacesAndNewlines)
        let keepsRecordedTimes = date == initialDate
        let session = StudySession(
            date: date,
            duration: duration,
            subject: isBreak ? L10n.string("休憩") : selectedSubject,
            tags: isBreak ? [] : Array(selectedTags),
            recordedAt: Date(),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            memo: trimmedMemo.isEmpty ? nil : trimmedMemo,
            thumbnailFileName: media.thumbnailFileName,
            videoFileName: media.videoFileName,
            materialID: isBreak ? nil : materialID,
            awaySeconds: media.awaySeconds,
            isBreak: isBreak,
            startedAt: keepsRecordedTimes ? recordedFrom : nil,
            endedAt: keepsRecordedTimes ? recordedUntil : nil
        )
        modelContext.insert(session)
        didSave = true
        // 休憩は通知に渡す記録から除かれるので、勉強のリマインドは変わらない
        StudySaveEffects.didSave(inserted: [session], existing: sessions, context: modelContext, isPro: storeKit.isProUnlocked)
        // 休憩は勉強ではないので、過去問の点数の記録は動かさない
        if !isBreak {
            ExamDrill.markSaved(seconds: duration)
        }
        onSaved(session)
        dismiss()
    }

    // 教材を選んだら、その教材の教科に合わせる
    private func applyMaterialSubject() {
        guard let materialID, let material = materials.first(where: { $0.id == materialID }) else { return }
        subjectManager.add(material.subject)
        selectedSubject = material.subject
    }

    private func formattedDuration(_ seconds: Int) -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        return h > 0 ? L10n.format("%d時間%d分", h, m) : L10n.format("%d分", m)
    }

    private var mostRecentSubject: String? {
        sessions.first?.subject
    }

    private var suggestedSubjects: [String] {
        let sameHourSubjects = sessions
            .filter { Calendar.current.component(.hour, from: $0.date) == Calendar.current.component(.hour, from: date) }
            .map(\.subject)

        let recentSubjects = sessions.prefix(5).map(\.subject)
        let candidates = sameHourSubjects + recentSubjects + [mostRecentSubject].compactMap { $0 }

        var seen = Set<String>()
        return candidates
            .filter { subjectManager.subjects.contains($0) }
            .filter { seen.insert($0).inserted }
            .prefix(4)
            .map { $0 }
    }

    private func updateDefaultSubject() {
        if let recent = mostRecentSubject, subjectManager.subjects.contains(recent) {
            selectedSubject = recent
        } else if let suggested = suggestedSubjects.first {
            selectedSubject = suggested
        } else if let first = subjectManager.subjects.first {
            selectedSubject = first
        }
    }
}
