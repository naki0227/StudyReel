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
        pause(3)
        shot("save-06-arrived")

        tap(app.buttons["film.stack"])
        pause(2)
        shot("save-07-vlog")
    }
}
