import XCTest

// 3.1：撮影ボタン → 開始 → 終了 → 保存 の4回で、記録がホームに入るところまでを通す（layout-check.yml が画面も録画する）
final class SaveFlowTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ element: XCUIElement, timeout: Double = 10) {
        XCTAssert(element.waitForExistence(timeout: timeout), "見つかりません: \(element)")
        element.tap()
    }

    // 写真への追加の許可などが出たら許可する
    private func allowSystemAlert() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for title in ["Allow", "許可", "OK", "フルアクセスを許可", "Allow Full Access"] where springboard.buttons[title].exists {
            springboard.buttons[title].tap()
            return
        }
    }

    @MainActor
    func testRecordAndSave() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-StudyReelDemo", "-StudyReelDemoGoal", "-StudyReelDemoFlow", "-StudyReelDemoOrientation", "portrait",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        pause(5)
        shot("save-01-home")

        tap(app.buttons["新しい記録"])
        XCTAssert(app.buttons["rec.setup"].waitForExistence(timeout: 10), "撮影の画面がすぐ開きません")
        pause(1)
        shot("save-02-camera")

        // 時間を変えられる
        tap(app.buttons["rec.setup"])
        tap(app.buttons["50分"])
        pause(0.5)
        shot("save-03-setup")
        tap(app.buttons["完了"])
        XCTAssert(app.staticTexts["50分"].waitForExistence(timeout: 5) || app.buttons["rec.setup"].label.contains("50分"), "選んだ時間になりません")
        pause(0.5)

        tap(app.buttons["開始"])
        pause(4)
        tap(app.buttons["終了して保存"])
        XCTAssert(app.buttons["review.subject"].waitForExistence(timeout: 15), "確認画面に教科がありません")
        pause(3)
        shot("save-04-review")

        tap(app.buttons["保存"].firstMatch)
        // 「保存完了」のお知らせも保存画面も挟まずに、ホームへ戻る
        let home = app.buttons["新しい記録"]
        let deadline = Date().addingTimeInterval(240)
        while !home.isHittable && Date() < deadline {
            allowSystemAlert()
            pause(0.2)
        }
        XCTAssert(home.isHittable, "ホームに戻りません")
        XCTAssertFalse(app.alerts.firstMatch.exists, "お知らせが残っています")
        pause(0.3)
        shot("save-05-arriving")
        pause(4)
        shot("save-06-arrived")

        tap(app.buttons["film.stack"])
        pause(2)
        shot("save-07-vlog")
    }

    // 目標に届いた回
    @MainActor
    func testReachGoal() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-StudyReelDemo", "-StudyReelDemoGoal", "-StudyReelDemoFlow", "-StudyReelDemoNearGoal", "-StudyReelDemoOrientation", "portrait",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        pause(4)
        tap(app.buttons["新しい記録"])
        XCTAssert(app.buttons["開始"].waitForExistence(timeout: 10))
        tap(app.buttons["開始"])
        pause(3)
        tap(app.buttons["終了して保存"])
        XCTAssert(app.buttons["review.subject"].waitForExistence(timeout: 15))
        tap(app.buttons["保存"].firstMatch)
        let message = app.staticTexts["reel.message"]
        let deadline = Date().addingTimeInterval(240)
        while !message.exists && Date() < deadline {
            allowSystemAlert()
            pause(0.1)
        }
        XCTAssert(message.exists, "ゲージの画面が出ません")
        pause(1)
        shot("goal-03-gauge")
        let home = app.buttons["新しい記録"]
        let back = Date().addingTimeInterval(30)
        while !home.isHittable && Date() < back { pause(0.2) }
        XCTAssert(home.isHittable, "ホームに戻りません")
        pause(1)
        shot("goal-04-home")
        // 画面の録画が遅れて届くので、達成の演出が切れないように待つ
        pause(15)
    }

    // 休憩は勉強中と同じ操作で撮れて、カメラだけオフにできる
    @MainActor
    func testMomentAndBreak() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-StudyReelDemo", "-StudyReelDemoGoal", "-StudyReelDemoFlow", "-StudyReelDemoOrientation", "portrait",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        pause(4)
        tap(app.buttons["新しい記録"])
        tap(app.buttons["開始"])
        tap(app.buttons["rec.moment"])
        pause(1)
        shot("goal-01-moment")
        tap(app.buttons["rec.moment"])
        tap(app.buttons["休憩"].firstMatch)
        XCTAssert(app.buttons["rec.moment"].waitForExistence(timeout: 5), "休憩中も動画を撮れるはずです")
        tap(app.buttons["rec.breakCamera"])
        pause(0.5)
        shot("goal-02-break")
        tap(app.buttons["rec.breakCamera"])
        tap(app.buttons["休憩おわり"])
        pause(2)
        XCTAssert(app.buttons["休憩"].firstMatch.waitForExistence(timeout: 5), "勉強に戻りません")
    }

    private func point(_ element: XCUIElement, _ x: Double) -> XCUICoordinate {
        element.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
    }

    // 撮った動画を、1本の帯で分ける・消す・縮める
    @MainActor
    func testEditReview() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-StudyReelDemo", "-StudyReelDemoGoal", "-StudyReelDemoFlow", "-StudyReelDemoOrientation", "portrait",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        pause(4)
        tap(app.buttons["新しい記録"])
        tap(app.buttons["開始"])
        pause(2)
        tap(app.buttons["終了して保存"])
        let strip = app.descendants(matching: .any)["review.strip"].firstMatch
        XCTAssert(strip.waitForExistence(timeout: 15), "編集の帯がありません")
        let length = app.staticTexts["review.length"]
        pause(4)
        shot("edit-01-review")
        XCTAssertEqual(length.label, "0:08")

        // なぞって場所を決めて、2か所で分ける
        point(strip, 0.12).press(forDuration: 0.1, thenDragTo: point(strip, 0.35), withVelocity: .slow, thenHoldForDuration: 0.3)
        tap(app.buttons["review.split"])
        pause(0.6)
        point(strip, 0.35).press(forDuration: 0.1, thenDragTo: point(strip, 0.65), withVelocity: .slow, thenHoldForDuration: 0.3)
        tap(app.buttons["review.split"])
        pause(0.8)
        shot("edit-02-split")
        // 真ん中を消す
        point(strip, 0.5).tap()
        tap(app.buttons["review.remove"])
        pause(0.8)
        shot("edit-03-removed")
        XCTAssertNotEqual(length.label, "0:08", "消しても長さが変わりません")
        tap(app.buttons["review.play"])
        pause(5)
        // 元に戻してから、モザイクを真ん中だけ外す
        tap(app.buttons["review.undo"])
        pause(0.6)
        XCTAssertEqual(length.label, "0:08")
        tap(app.buttons["review.tool.mosaic"])
        pause(1)
        point(strip, 0.5).tap()
        tap(app.switches["review.pieceMosaic"].switches.firstMatch)
        pause(1)
        shot("edit-04-mosaic")
        tap(app.buttons["review.tool.filter"])
        pause(1)
        tap(app.buttons["Film"].firstMatch)
        pause(1)
        shot("edit-05-filter")
        tap(app.buttons["review.tool.music"])
        pause(1)
        shot("edit-06-music")
        tap(app.buttons["review.tool.music"])
        // 端を引いて縮める
        point(strip, 0.99).press(forDuration: 0.1, thenDragTo: point(strip, 0.8), withVelocity: .slow, thenHoldForDuration: 0.3)
        pause(1)
        shot("edit-07-trim")
        XCTAssertNotEqual(length.label, "0:08", "端を引いても長さが変わりません")
        pause(15)
    }

    // Vlog は開くとすぐ再生されて、場面の削除・並べ替え・文字がその場で映る
    @MainActor
    func testEditVlog() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-StudyReelDemo", "-StudyReelDemoGoal", "-StudyReelDemoFlow", "-StudyReelDemoOrientation", "portrait",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        pause(4)
        tap(app.buttons["film.stack"])
        let first = app.descendants(matching: .any)["vlog.scene.0"].firstMatch
        // 週のはじめは今週の記録が少ないので、先週で試す
        if first.waitForExistence(timeout: 60), !app.descendants(matching: .any)["vlog.scene.2"].firstMatch.exists {
            tap(app.buttons["先週"])
            pause(2)
        }
        XCTAssert(first.waitForExistence(timeout: 60), "場面が並びません")
        let preview = app.descendants(matching: .any)["vlog.preview"].firstMatch
        let length = app.staticTexts["vlog.length"]
        // オープニングの用意ができると、ひとりでに再生が始まる
        let deadline = Date().addingTimeInterval(120)
        while preview.label != "一時停止" && Date() < deadline { pause(0.3) }
        XCTAssertEqual(preview.label, "一時停止", "再生が始まりません")
        shot("vlog-01-opening")
        pause(8)
        shot("vlog-02-playing")

        // 2つ目の場面を消す
        let before = length.label
        app.descendants(matching: .any)["vlog.scene.1"].firstMatch.tap()
        pause(1)
        shot("vlog-03-selected")
        tap(app.buttons["vlog.scene.remove"])
        pause(1)
        shot("vlog-04-removed")
        XCTAssertNotEqual(length.label, before, "消しても長さが変わりません")

        // 1つ目を後ろへ
        first.press(forDuration: 1.0, thenDragTo: app.descendants(matching: .any)["vlog.scene.2"].firstMatch, withVelocity: .slow, thenHoldForDuration: 0.5)
        pause(1.5)
        shot("vlog-05-moved")

        tap(app.buttons["vlog.tool.text"])
        pause(1)
        tap(app.buttons["教科"])
        pause(1)
        shot("vlog-06-text")
        tap(app.buttons["教科"])
        // ひとことを書くと、その場面にすぐ映る
        let note = app.textFields["words.note"].firstMatch
        tap(note)
        note.typeText("1次関数、難しかった\n")
        pause(1.5)
        shot("vlog-06b-note")
        tap(app.buttons["vlog.tool.music"])
        pause(1)
        shot("vlog-07-music")
        tap(app.buttons["vlog.tool.music"])
        preview.tap()
        pause(6)
        shot("vlog-08-play")
        XCTAssert(app.buttons["vlog.share"].isEnabled)
        pause(15)
    }

    // 録画の一場面に、文字と、描いたスタンプと、記録のスタンプをのせてサムネイルにする
    @MainActor
    func testThumbnail() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-StudyReelDemo", "-StudyReelDemoGoal", "-StudyReelDemoFlow", "-StudyReelDemoOrientation", "portrait",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        pause(4)
        tap(app.buttons["film.stack"])
        tap(app.buttons["vlog.thumbnail"])
        XCTAssert(app.buttons["thumb.share"].waitForExistence(timeout: 10), "サムネイルの画面が開きません")
        pause(3)
        shot("thumb-01-start")

        // 横にして、使うコマを選ぶ
        tap(app.buttons["thumb.tool.shape"])
        tap(app.buttons["横"])
        pause(0.8)
        tap(app.buttons["thumb.tool.scene"])
        let strip = app.descendants(matching: .any)["thumb.frames"].firstMatch
        if strip.waitForExistence(timeout: 15) {
            point(strip, 0.5).press(forDuration: 0.1, thenDragTo: point(strip, 0.15), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        pause(1)
        shot("thumb-02-wide")

        // 星を描いて、スタンプにする
        tap(app.buttons["thumb.tool.sticker"])
        pause(0.5)
        shot("thumb-03-stickers")
        tap(app.buttons["thumb.sticker.draw"])
        tap(app.buttons["draw.ink.1"])
        let canvas = app.descendants(matching: .any)["draw.canvas"].firstMatch
        XCTAssert(canvas.waitForExistence(timeout: 5))
        let corners = [(0.5, 0.15), (0.71, 0.8), (0.16, 0.4), (0.84, 0.4), (0.29, 0.8), (0.5, 0.15)]
            .map { canvas.coordinate(withNormalizedOffset: CGVector(dx: $0.0, dy: $0.1)) }
        for (from, to) in zip(corners, corners.dropFirst()) {
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0.05)
        }
        pause(0.5)
        shot("thumb-04-draw")
        tap(app.buttons["draw.done"])
        XCTAssert(app.buttons["thumb.remove"].waitForExistence(timeout: 5), "描いたスタンプが貼られません")
        pause(1)
        shot("thumb-05-star")
        // つまみで大きさを変えて、端へ動かす
        let knob = app.descendants(matching: .any)["thumb.resize"].firstMatch
        let middle = knob.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: -18, dy: -18)), withVelocity: .slow, thenHoldForDuration: 0.2)
        pause(0.5)

        // 記録のスタンプ
        tap(app.buttons["thumb.sticker.streak"])
        pause(0.8)
        tap(app.buttons["thumb.sticker.dday"])
        pause(0.8)
        shot("thumb-06-records")
        tap(app.buttons["thumb.undo"])
        pause(0.8)

        // 文字を足して、色を変える
        tap(app.buttons["thumb.tool.text"])
        pause(0.5)
        shot("thumb-07-text")
        tap(app.buttons["thumb.color.sky"])
        pause(0.5)
        tap(app.buttons["thumb.color.white"])
        let field = app.descendants(matching: .any)["thumb.text.field"].firstMatch
        tap(field)
        field.typeText("!")
        pause(1)
        shot("thumb-08-typing")
        tap(app.buttons["thumb.text.done"])
        pause(0.5)

        tap(app.buttons["thumb.share"])
        pause(4)
        shot("thumb-09-share")
        pause(12)
    }

    // ポモドーロの休憩も撮り続けて、そのまま保存できる
    @MainActor
    func testPomodoroBreak() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-StudyReelDemo", "-StudyReelDemoGoal", "-StudyReelDemoFlow", "-StudyReelDemoShortPomodoro", "-pomodoro_plan", "classic",
            "-StudyReelDemoOrientation", "portrait", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        pause(4)
        tap(app.buttons["新しい記録"])
        tap(app.buttons["開始"])
        let isResting = Date().addingTimeInterval(25)
        while !app.buttons["休憩をおわる"].exists && Date() < isResting {
            allowSystemAlert()
            pause(0.2)
        }
        XCTAssert(app.buttons["休憩をおわる"].exists, "休憩になりません")
        XCTAssert(app.buttons["rec.breakCamera"].exists && app.buttons["rec.moment"].exists, "休憩中も撮れるはずです")
        shot("pomodoro-01-break")
        tap(app.buttons["rec.breakCamera"])
        tap(app.buttons["rec.breakCamera"])
        pause(8)
        if app.buttons["休憩をおわる"].exists { app.buttons["休憩をおわる"].tap() }
        pause(3)
        shot("pomodoro-02-focus")
        tap(app.buttons["終了して保存"])
        XCTAssert(app.buttons["review.subject"].waitForExistence(timeout: 15), "教科を1つにできません")
        tap(app.buttons["保存"].firstMatch)
        let home = app.buttons["新しい記録"]
        let deadline = Date().addingTimeInterval(240)
        while !home.isHittable && Date() < deadline {
            allowSystemAlert()
            pause(0.2)
        }
        XCTAssert(home.isHittable, "ホームに戻りません")
    }

    // 目標の Vlog。その目標の教科だけを集めて、最後にカードを出す
    @MainActor
    func testGoalVlog() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-StudyReelDemo", "-StudyReelDemoGoal", "-StudyReelDemoFlow", "-StudyReelDemoOrientation", "portrait",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        pause(4)
        shot("goalvlog-00-home")
        tap(app.buttons["home.goal.vlog"])
        XCTAssert(app.buttons["vlog.scene.0"].waitForExistence(timeout: 60), "場面が並びません")
        pause(5)
        shot("goalvlog-01-play")
        tap(app.buttons["vlog.tool.subjects"])
        pause(1)
        shot("goalvlog-02-subjects")
        tap(app.buttons["vlog.subject.数学"])
        pause(4)
        tap(app.buttons["vlog.tool.card"])
        pause(1)
        // 終わり近くへ動かして、カードを見る
        let preview = app.descendants(matching: .any)["vlog.preview"].firstMatch
        let length = app.staticTexts["vlog.length"]
        XCTAssert(length.waitForExistence(timeout: 5))
        let bar = length.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: -24, dy: 0))
        bar.tap()
        pause(1.5)
        shot("goalvlog-03-card")
        XCTAssert(preview.exists)
        XCTAssert(app.buttons["vlog.share"].isEnabled)
        pause(12)
    }
}
