import Foundation
import StoreKit

@Observable
@MainActor
final class PremiumStore {
    static let shared = PremiumStore()

    #if DEBUG
    private(set) var isUnlocked: Bool = true  // デバッグ時は全機能解放
    #else
    private(set) var isUnlocked: Bool = false
    #endif
    private(set) var product: Product?
    private(set) var isPurchasing: Bool = false
    private(set) var errorMessage: String?

    static let productID = "com.natomi.pushly.premium"

    private var updateTask: Task<Void, Never>?

    private init() {
        updateTask = Task { [weak self] in
            guard let self else { return }
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    if transaction.productID == Self.productID {
                        self.isUnlocked = transaction.revocationDate == nil
                    }
                    await transaction.finish()
                }
            }
        }
    }

    // MARK: - Load Product

    func loadProduct() async {
        do {
            let products = try await Product.products(for: [Self.productID])
            product = products.first
        } catch {
            errorMessage = "製品情報の取得に失敗しました"
        }
    }

    // MARK: - Check Entitlement

    func checkEntitlement() async {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                if transaction.productID == Self.productID && transaction.revocationDate == nil {
                    isUnlocked = true
                    return
                }
            }
        }
        isUnlocked = false
    }

    // MARK: - Purchase

    func purchase() async {
        guard let product else { return }
        isPurchasing = true
        errorMessage = nil

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    isUnlocked = true
                    await transaction.finish()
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
        do {
            try await AppStore.sync()
            await checkEntitlement()
        } catch {
            errorMessage = "復元に失敗しました"
        }
    }
}
