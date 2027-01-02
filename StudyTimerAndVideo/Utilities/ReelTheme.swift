import SwiftUI

// 参考デザインに合わせた、明るく透明感のある見た目。ダークモードには切り替えない
enum ReelTheme {
    static let background = Color(red: 0.953, green: 0.965, blue: 0.976)   // #F3F6F9
    static let card = Color.white
    static let ink = Color(red: 0.180, green: 0.227, blue: 0.275)          // #2E3A46
    static let secondary = Color(red: 0.380, green: 0.440, blue: 0.500)    // #617080（明朝は線が細いので、前より濃くする）
    static let line = Color(red: 0.890, green: 0.914, blue: 0.937)         // #E3E9EF
    // 主役の色は設定のテーマカラーに合わせる（ThemeColor）
    static var accent: Color { ThemeColor.active.accent }
    static var accentSoft: Color { ThemeColor.active.accentSoft }
    static var accentDeep: Color { ThemeColor.active.accentDeep }

    // タイトルや大きな数字に使う明朝・セリフ体
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    // 3.1：アプリの書体は明朝ひとつにそろえる。本文や小さい字もこれを使う（小さい字は細くて読みにくいので、少し太くする）
    static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: size < 15 && weight == .regular ? .medium : weight, design: .serif)
    }

    static let cornerRadius: CGFloat = 12

    // 画面の題名や切り替えのような、システムの部品の文字も明朝にする
    @MainActor static func applySystemFonts() {
        func font(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            return base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? base
        }
        UINavigationBar.appearance().titleTextAttributes = [.font: font(17, .semibold)]
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: font(30, .semibold)]
        UISegmentedControl.appearance().setTitleTextAttributes([.font: font(13, .medium)], for: .normal)
        UISegmentedControl.appearance().setTitleTextAttributes([.font: font(13, .semibold)], for: .selected)
        UIBarButtonItem.appearance().setTitleTextAttributes([.font: font(16, .regular)], for: .normal)
    }
}

// 白いカード
struct ReelCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous)
                    .fill(ReelTheme.card)
            )
    }
}

// 設定や編集画面で使う「アイコン・ラベル・値・>」の1行
struct ReelRow<Trailing: View>: View {
    let systemImage: String
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .light))
                .foregroundColor(ReelTheme.secondary)
                .frame(width: 22)
            Text(title)
                .font(ReelTheme.sans(14))
                .foregroundColor(ReelTheme.ink)
            Spacer()
            trailing
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
    }
}
