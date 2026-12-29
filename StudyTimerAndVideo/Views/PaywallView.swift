import SwiftUI
import StoreKit

struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var storeKit: StoreKitManager
    private let privacyPolicyURL = URL(string: "https://enludus.com/products/studyreel-privacy")!
    private let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    #if DEBUG
    @State private var showDebugTools = false
    #endif

    @State private var selectedProductID: String?
    // 開いたきっかけ（最初のタイムラプスを見返した直後など）。上に一言だけ出す
    private let lead: String?

    init(lead: String? = nil) {
        self.lead = lead
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ReelTheme.background
                .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let lead {
                            Text(lead)
                                .font(ReelTheme.sans(14, weight: .medium))
                                .foregroundColor(ReelTheme.accentDeep)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        heroCard
                        comparisonCard
                        productCard
                        legalFooter
                        #if DEBUG
                        debugCard
                        #endif
                    }
                    .padding(20)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.string("閉じる")) { dismiss() }
                        .foregroundColor(ReelTheme.ink)
                }
            }
            .task {
                if storeKit.products.isEmpty {
                    await storeKit.refresh()
                }
            }
            .alert(L10n.string("購入エラー"), isPresented: Binding(
                get: { storeKit.purchaseErrorMessage != nil },
                set: { if !$0 { storeKit.purchaseErrorMessage = nil } }
            )) {
                Button(L10n.string("OK"), role: .cancel) {
                    storeKit.purchaseErrorMessage = nil
                }
            } message: {
                Text(storeKit.purchaseErrorMessage ?? "")
            }
        }
    }

    // 空の色のヘッダーに、明朝体のひとこと
    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("StudyReel Pro")
                .font(ReelTheme.serif(15))
                .foregroundColor(ReelTheme.accentDeep)

            Text(L10n.string("努力を、見返したくなる記録に。"))
                .font(ReelTheme.serif(26))
                .foregroundColor(ReelTheme.ink)

            Text(L10n.string("教科ごとの先週比と集中しやすい時間帯、ロゴなしの動画、勉強仲間のグループを5つまで作れる。"))
                .font(ReelTheme.sans(13))
                .foregroundColor(ReelTheme.secondary)

            if storeKit.isProUnlocked {
                Label(L10n.string("Proが有効です"), systemImage: "checkmark.seal")
                    .font(ReelTheme.sans(13, weight: .medium))
                    .foregroundColor(ReelTheme.accentDeep)
                    .padding(.top, 4)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ReelTheme.cornerRadius, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.918, green: 0.953, blue: 0.976), Color(red: 0.800, green: 0.882, blue: 0.945)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
        )
    }

    private var comparisonCard: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Text(L10n.string("Free"))
                    .frame(width: 52)
                Text(L10n.string("Pro"))
                    .frame(width: 52)
                    .foregroundColor(ReelTheme.accentDeep)
            }
            .font(.caption.weight(.bold))
            .foregroundColor(.secondary)
            .padding(.bottom, 8)

            // 価値の高い順。App Store の説明（docs/app-store-connect-pro.md）もこの並びに合わせる
            ForEach(Array(ProFeature.rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { Divider() }
                comparisonRow(row.title, free: row.free)
            }
        }
        .padding(20)
        .background(cardBackground)
    }

    private func comparisonRow(_ title: String, free: Bool) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: free ? "checkmark" : "minus")
                .foregroundColor(free ? .primary : .secondary)
                .frame(width: 52)
            Image(systemName: "checkmark")
                .foregroundColor(ReelTheme.accentDeep)
                .frame(width: 52)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.vertical, 10)
    }

    private var productCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if storeKit.isLoading && storeKit.products.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else if storeKit.products.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.string("プランを読み込めませんでした"))
                        .font(.headline)
                    Button(L10n.string("再読み込み")) {
                        Task {
                            await storeKit.refresh()
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                }
            } else {
                ForEach(storeKit.products, id: \.id) { product in
                    planRow(product)
                }

                // App Store Connect でファミリー共有をオンにしたプランだけ（docs/app-store-connect-pro.md）
                if storeKit.products.contains(where: \.isFamilyShareable) {
                    Label(L10n.string("ファミリー共有で、家族も Pro を使えます（最大6人）"), systemImage: "person.2")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                billingTerms
                purchaseButton
            }

            Button(L10n.string("購入を復元")) {
                Task {
                    await storeKit.restorePurchases()
                }
            }
            .font(.footnote.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
        .padding(20)
        .background(cardBackground)
    }

    private func planRow(_ product: Product) -> some View {
        let isSelected = selectedProduct?.id == product.id

        return Button {
            selectedProductID = product.id
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundColor(isSelected ? ReelTheme.accentDeep : .secondary)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(planTitle(for: product))
                            .font(.headline)
                        if isRecommended(product) {
                            Text(L10n.string("おすすめ"))
                                .font(.caption2.weight(.bold))
                                .foregroundColor(ReelTheme.accentDeep)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(ReelTheme.accentSoft)
                                .clipShape(Capsule())
                        }
                    }
                    if let detail = planDetail(for: product) {
                        Text(detail)
                            .font(.caption)
                            .multilineTextAlignment(.leading)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                Text(priceLabel(for: product))
                    .font(.headline.weight(.bold))
                    .monospacedDigit()
            }
            .foregroundColor(.primary)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? ReelTheme.accentSoft : ReelTheme.background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? ReelTheme.accentDeep : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    // 無料期間の長さと、そのあと自動で請求される金額を、ボタンのすぐ上にはっきり出す
    // （3.0 の審査で、小さい注意書きだけでは分かりにくいと指摘された。ガイドライン 3.1.2(c)）
    @ViewBuilder
    private var billingTerms: some View {
        if !storeKit.isProUnlocked, let product = selectedProduct, let period = storeKit.freeTrialPeriod(for: product) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.format("%@は無料です。無料期間が終わると、自動で %@ が請求され、解約するまで更新されます。", periodText(period), priceLabel(for: product)))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)
                Text(L10n.string("無料期間が終わる24時間前までに解約すれば、料金はかかりません。"))
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
        }
    }

    private var purchaseButton: some View {
        Button {
            guard let product = selectedProduct else { return }
            Task {
                await storeKit.purchase(product)
            }
        } label: {
            Text(purchaseButtonTitle)
                .font(ReelTheme.sans(15, weight: .medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .foregroundColor(.white)
                .background(Capsule().fill(ReelTheme.accentDeep))
        }
        .disabled(storeKit.isProUnlocked || selectedProduct == nil)
        .opacity(storeKit.isProUnlocked ? 0.6 : 1)
        .padding(.top, 4)
    }

    private var legalFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.string("月額・年額は自動更新のサブスクリプションです。購入確定時（無料期間がある場合は終了時）にApple IDへ請求され、期間終了の24時間前までに解約しない限り自動で更新されます。解約はApple IDの設定からいつでもできます。"))
                .font(.caption2)
                .foregroundColor(.secondary)

            HStack(spacing: 16) {
                Link(L10n.string("利用規約"), destination: termsOfUseURL)
                Link(L10n.string("プライバシーポリシー"), destination: privacyPolicyURL)
            }
            .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 4)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(ReelTheme.card)
    }

    private var selectedProduct: Product? {
        if let selectedProductID, let product = storeKit.products.first(where: { $0.id == selectedProductID }) {
            return product
        }
        return storeKit.products.first(where: { isRecommended($0) }) ?? storeKit.products.first
    }

    private var purchaseButtonTitle: String {
        if storeKit.isProUnlocked {
            return L10n.string("Proは有効です")
        }
        if let product = selectedProduct, let period = storeKit.freeTrialPeriod(for: product) {
            return L10n.format("%@無料で試す", periodText(period))
        }
        return L10n.string("Proを始める")
    }

    private func planDetail(for product: Product) -> String? {
        var parts: [String] = []
        if let period = storeKit.freeTrialPeriod(for: product) {
            parts.append(L10n.format("最初の%@は無料、その後 %@", periodText(period), priceLabel(for: product)))
        }
        if let monthly = monthlyEquivalent(for: product) {
            parts.append(L10n.format("月あたり %@", monthly))
        }
        if product.id == StoreKitManager.lifetimeID {
            parts.append(L10n.string("一度の購入でずっと使える"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }

    private func periodText(_ period: Product.SubscriptionPeriod) -> String {
        switch period.unit {
        case .day:
            return period.value == 7 ? L10n.string("1週間") : L10n.format("%d日間", period.value)
        case .week:
            return L10n.format("%d週間", period.value)
        case .month:
            return L10n.format("%dか月", period.value)
        case .year:
            return L10n.format("%d年", period.value)
        @unknown default:
            return L10n.format("%d日間", period.value)
        }
    }

    private func planTitle(for product: Product) -> String {
        if product.id == StoreKitManager.lifetimeID {
            return L10n.string("買い切り")
        }
        if product.id.contains("yearly") {
            return L10n.string("年額プラン")
        }
        if product.id.contains("monthly") {
            return L10n.string("月額プラン")
        }
        return product.displayName
    }

    private func priceLabel(for product: Product) -> String {
        if product.id == StoreKitManager.lifetimeID {
            return product.displayPrice
        }
        if product.id.contains("yearly") {
            return L10n.format("%@ / 年", product.displayPrice)
        }
        if product.id.contains("monthly") {
            return L10n.format("%@ / 月", product.displayPrice)
        }
        return product.displayPrice
    }

    private func monthlyEquivalent(for product: Product) -> String? {
        guard product.id.contains("yearly") else { return nil }
        return (product.price / 12).formatted(product.priceFormatStyle)
    }

    private func isRecommended(_ product: Product) -> Bool {
        product.id.contains("yearly")
    }

    #if DEBUG
    private var debugCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(showDebugTools ? L10n.string("開発テストを隠す") : L10n.string("開発テストを表示")) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showDebugTools.toggle()
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundColor(.blue)

            if showDebugTools {
                Text(L10n.string("simulator や開発ビルドで、購入なしに Pro 導線を確認できます。"))
                    .font(.caption)
                    .foregroundColor(.secondary)

                Button(storeKit.isDebugProUnlocked ? L10n.string("開発用Proを解除する") : L10n.string("開発用にProを有効化")) {
                    if storeKit.isDebugProUnlocked {
                        storeKit.disableDebugPro()
                    } else {
                        storeKit.enableDebugPro()
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(storeKit.isDebugProUnlocked ? Color.red.opacity(0.9) : Color.blue)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }
    #endif
}

// Free と Pro の違いの一覧。ペイウォールの表と説明文の正本
enum ProFeature {
    struct Row {
        let title: String
        let free: Bool
    }

    static var rows: [Row] {
        [
            Row(title: L10n.string("机を離れていた時間を引いた、本当の勉強時間"), free: false),
            Row(title: L10n.string("試験日までの「今日あと何分」"), free: false),
            Row(title: L10n.string("教科ごとの1週間の目標"), free: false),
            Row(title: L10n.string("ウィジェット：今日の目標まであと何分"), free: false),
            Row(title: L10n.string("記録を CSV・PDF で書き出す"), free: false),
            Row(title: L10n.string("週の振り返りに先週比・よく勉強した時間帯"), free: false),
            Row(title: L10n.string("教科別の内訳・先週比・集中しやすい時間帯"), free: false),
            Row(title: L10n.string("ロゴなしで保存"), free: false),
            Row(title: L10n.format("勉強仲間のグループを %d つまで作れる", BuddyCloud.proOwnedLimit), free: false),
            Row(title: L10n.string("保護者：教科ごとの時間・4週間の推移"), free: false),
            Row(title: L10n.string("全部録画（等速）・区間ごとに速さを変えて保存"), free: false),
            Row(title: L10n.string("時刻のフォント・色・飾り・自分で書いた数字"), free: false),
            Row(title: L10n.string("顔をスタンプで隠す"), free: false),
            Row(title: L10n.string("BGM 全4曲"), free: false),
            Row(title: L10n.string("テーマカラーを選ぶ"), free: false),
            Row(title: L10n.string("時刻入りのタイムラプス"), free: true),
            Row(title: L10n.string("顔にモザイク（時間を選んで外せる）"), free: true),
            Row(title: L10n.string("カット・フィルター・BGM 2曲"), free: true),
            // 3.0 から Vlog（今日・週・月・年）はすべて無料
            Row(title: L10n.string("今年の勉強を1本の Vlog に"), free: true),
            Row(title: L10n.string("統計・カレンダー・推移グラフ"), free: true),
            Row(title: L10n.string("iCloud にバックアップ"), free: true),
            Row(title: L10n.format("勉強仲間（グループを1つ作れる・参加は%dまで）", BuddyCloud.joinLimit), free: true),
            Row(title: L10n.string("保護者・塾に共有（今日・今週・連続日数）"), free: true),
        ]
    }
}

// 最初のタイムラプスを保存して見返した直後に、1回だけ Pro を見せる。
// アプリを開いたときより、よさを感じた直後のほうが試してもらいやすい（docs/research/market.md）
enum FirstVideoOffer {
    private static let shownKey = "paywall_first_video_shown"

    static func shouldShow(videoSessionCount: Int, isPro: Bool) -> Bool {
        guard !isPro, !DemoMode.isActive, videoSessionCount == 1 else { return false }
        return !UserDefaults.standard.bool(forKey: shownKey)
    }

    static func markShown() {
        UserDefaults.standard.set(true, forKey: shownKey)
    }
}
