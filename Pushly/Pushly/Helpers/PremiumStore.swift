import Foundation
import StoreKit

@Observable
@MainActor
final class PremiumStore {
    static let shared = PremiumStore()

    #if DEBUG
    private(set) var isUnlocked: Bool = true  // デバッグ時は全機能解放
    /// Debug ビルド限定: 設定画面の隠しスイッチから「未購入状態」をシミュレートする。
    /// このプロパティとそれに伴う分岐は Release ビルドには一切含まれない（本番影響なし）。
    var debugSimulateUnpurchased: Bool = false {
        didSet { updateUnlockState() }
    }
    #else
    private(set) var isUnlocked: Bool = false
    #endif
    /// 買い切りを購入済みか（最上位プラン）
    private(set) var isLifetime: Bool = false
    /// サブスクリプションが有効か
    private(set) var isSubscribed: Bool = false
    private(set) var lifetimeProduct: Product?
    private(set) var monthlyProduct: Product?
    private(set) var isPurchasing: Bool = false
    private(set) var errorMessage: String?

    static let lifetimeProductID = "com.natomi.pushly.premium"
    static let monthlyProductID = "com.natomi.pushly.premium.monthly"

    private var updateTask: Task<Void, Never>?

    private init() {
        updateTask = Task { [weak self] in
            guard let self else { return }
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    if transaction.revocationDate != nil {
                        // 返金・取り消しはここでのみ解放を引き下げる
                        self.handleRevocation(transaction)
                    } else {
                        self.applyVerifiedTransaction(transaction)
                    }
                    await transaction.finish()
                    await self.refreshEntitlement()
                }
            }
        }
    }

    // MARK: - Load Products

    func loadProduct() async {
        do {
            let products = try await Product.products(for: [Self.lifetimeProductID, Self.monthlyProductID])
            for product in products {
                if product.id == Self.lifetimeProductID {
                    lifetimeProduct = product
                } else if product.id == Self.monthlyProductID {
                    monthlyProduct = product
                }
            }
        } catch {
            errorMessage = "製品情報の取得に失敗しました"
        }
    }

    // MARK: - Check Entitlement

    func checkEntitlement() async {
        await refreshEntitlement()
    }

    private func refreshEntitlement() async {
        var lifetimeSeen = false
        var subscribed = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                // 買い切り：取り消されていなければ有効
                if transaction.productID == Self.lifetimeProductID && transaction.revocationDate == nil {
                    lifetimeSeen = true
                }
                // 月額：取り消されておらず有効期限内なら有効
                if transaction.productID == Self.monthlyProductID && transaction.revocationDate == nil {
                    if let expirationDate = transaction.expirationDate, expirationDate > .now {
                        subscribed = true
                    }
                }
            }
        }
        // 買い切りは「一度 true になったら、明示的な取り消し(返金)以外で下げない」。
        // currentEntitlements は同期前のコールドローンチ等で一時的に空を返すことがあり、
        // ここで true→false に倒すと購入済みユーザーが再ロックされてしまうため。
        // 取り消しの反映は Transaction.updates 経由の handleRevocation でのみ行う。
        if lifetimeSeen { isLifetime = true }
        // サブスクは期限ベースで自然に失効するため毎回再計算してよい。
        isSubscribed = subscribed
        updateUnlockState()
    }

    private func applyVerifiedTransaction(_ transaction: Transaction) {
        guard transaction.revocationDate == nil else { return }

        // 解放は「引き上げる」方向にのみ更新する（再ロックを防ぐ）
        if transaction.productID == Self.lifetimeProductID {
            isLifetime = true
        }

        if transaction.productID == Self.monthlyProductID {
            if let expirationDate = transaction.expirationDate {
                if expirationDate > .now { isSubscribed = true }
            } else {
                isSubscribed = true
            }
        }

        updateUnlockState()
    }

    /// 返金・取り消し時にのみ解放状態を引き下げる
    private func handleRevocation(_ transaction: Transaction) {
        if transaction.productID == Self.lifetimeProductID {
            isLifetime = false
        }
        if transaction.productID == Self.monthlyProductID {
            isSubscribed = false
        }
        updateUnlockState()
    }

    private func updateUnlockState() {
        #if DEBUG
        // 隠しスイッチが ON のときだけ未購入をシミュレート。通常は従来どおり全解放。
        isUnlocked = debugSimulateUnpurchased ? false : true
        #else
        isUnlocked = isLifetime || isSubscribed
        #endif
    }

    // MARK: - Purchase

    func purchaseLifetime() async {
        await purchase(product: lifetimeProduct)
    }

    func purchaseMonthly() async {
        await purchase(product: monthlyProduct)
    }

    private func purchase(product: Product?) async {
        guard let product else { return }
        isPurchasing = true
        errorMessage = nil

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    applyVerifiedTransaction(transaction)
                    await transaction.finish()
                    await refreshEntitlement()
                }
            case .userCancelled:
                break
            case .pending:
                errorMessage = "購入が保留中です"
            @unknown default:
                break
            }
        } catch {
            errorMessage = "購入に失敗しました"
        }

        isPurchasing = false
    }

    // MARK: - Restore

    func restore() async {
        errorMessage = nil
        do {
            try await AppStore.sync()
            await refreshEntitlement()
        } catch let error as StoreKitError {
            // ユーザーキャンセル時はエラー表示しない
            if case .userCancelled = error { return }
            errorMessage = "復元に失敗しました"
        } catch {
            errorMessage = "復元に失敗しました"
        }
    }

    /// エラーメッセージを手動でクリアする（画面表示前などに使用）
    func clearError() {
        errorMessage = nil
    }
}
