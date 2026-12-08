import Foundation
import SwiftData

/// Sincroniza contas e transações do Open Finance (via Pluggy) para o banco local (SwiftData).
@MainActor
final class SyncService: ObservableObject {
    @Published var isSyncing = false
    @Published var lastMessage: String?

    static var itemIds: [String] {
        get { UserDefaults.standard.stringArray(forKey: PrefKey.pluggyItemIds) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: PrefKey.pluggyItemIds) }
    }

    static var lastSync: Date? {
        UserDefaults.standard.object(forKey: PrefKey.lastSync) as? Date
    }

    var isConfigured: Bool {
        !KeychainStore.get(SecretKey.pluggyClientId).isEmpty &&
        !KeychainStore.get(SecretKey.pluggyClientSecret).isEmpty &&
        !Self.itemIds.isEmpty
    }

    /// Sincroniza só se a última foi há mais de `hours` horas.
    func syncIfStale(context: ModelContext, hours: Double = 6) async {
        guard isConfigured else { return }
        if let last = Self.lastSync, Date().timeIntervalSince(last) < hours * 3600 { return }
        await sync(context: context)
    }

    func sync(context: ModelContext) async {
        guard !isSyncing else { return }
        let clientId = KeychainStore.get(SecretKey.pluggyClientId)
        let secret = KeychainStore.get(SecretKey.pluggyClientSecret)
        let ids = Self.itemIds
        guard !clientId.isEmpty, !secret.isEmpty else {
            lastMessage = "Configure o Client ID e o Secret do Pluggy em Ajustes."
            return
        }
        guard !ids.isEmpty else {
            lastMessage = "Adicione pelo menos um Item ID do Meu Pluggy em Ajustes."
            return
        }

        isSyncing = true
        defer { isSyncing = false }

        let service = PluggyService(clientId: clientId, clientSecret: secret)
        let from = Date().addingMonths(-12)
        var newCount = 0
        var updatedCount = 0
        var accountCount = 0

        do {
            let existingTx = try context.fetch(FetchDescriptor<FinanceTransaction>())
            var txById = Dictionary(existingTx.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let existingAccounts = try context.fetch(FetchDescriptor<BankAccount>())
            var accountById = Dictionary(existingAccounts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let rules = RuleEngine.activeRules(context)

            for itemId in ids {
                let item = try await service.item(itemId)
                let institution = item.connector?.name ?? "Banco"

                let remoteAccounts = try await service.accounts(itemId: itemId)
                for remote in remoteAccounts {
                    accountCount += 1
                    let name = remote.marketingName ?? remote.name
                    let account: BankAccount
                    if let existing = accountById[remote.id] {
                        account = existing
                    } else {
                        account = BankAccount(id: remote.id, name: name, institution: institution,
                                              type: remote.type, balance: 0, source: "pluggy")
                        context.insert(account)
                        accountById[remote.id] = account
                    }
                    account.name = name
                    account.institution = institution
                    account.type = remote.type
                    account.balance = remote.balance ?? account.balance
                    account.lastSync = .now

                    let isCredit = remote.type == "CREDIT"
                    let remoteTransactions = try await service.transactions(accountId: remote.id, from: from)
                    for t in remoteTransactions {
                        let amount = Self.signedAmount(t, isCredit: isCredit)
                        let date = PluggyService.parseDate(t.date) ?? .now
                        if let existing = txById[t.id] {
                            // Mantém a categoria/edição do usuário; atualiza valor e data
                            if existing.amount != amount || existing.date != date {
                                existing.amount = amount
                                existing.date = date
                                updatedCount += 1
                            }
                        } else {
                            let category = Categorizer.categorize(description: t.description, amount: amount,
                                                                  providerCategory: t.category)
                            let tx = FinanceTransaction(id: t.id, date: date, title: Self.cleanTitle(t.description),
                                                        amount: amount, category: category, accountId: remote.id,
                                                        accountName: "\(institution) · \(name)", source: "pluggy",
                                                        providerCategory: t.category)
                            context.insert(tx)
                            RuleEngine.apply(rules, to: tx)
                            txById[t.id] = tx
                            newCount += 1
                        }
                    }
                }
            }
            try context.save()
            UserDefaults.standard.set(Date(), forKey: PrefKey.lastSync)
            lastMessage = "Sincronizado: \(accountCount) conta(s), \(newCount) nova(s) transação(ões)" +
                (updatedCount > 0 ? ", \(updatedCount) atualizada(s)." : ".")
            NotificationService.checkBudgets(context: context)
            await Planning.rescheduleBillReminders(context: context)
        } catch {
            lastMessage = error.localizedDescription
        }
    }

    /// Gasto = negativo, receita = positivo. O Pluggy informa type DEBIT/CREDIT.
    private static func signedAmount(_ t: PluggyTransaction, isCredit: Bool) -> Double {
        switch t.type?.uppercased() {
        case "DEBIT": return -abs(t.amount)
        case "CREDIT": return abs(t.amount)
        default: return isCredit ? -t.amount : t.amount
        }
    }

    private static func cleanTitle(_ text: String) -> String {
        let collapsed = text.split(separator: " ").joined(separator: " ")
        // Muitos bancos mandam tudo em maiúsculas
        if collapsed == collapsed.uppercased() && collapsed.count > 3 {
            return collapsed.capitalized(with: Fmt.locale)
        }
        return collapsed
    }
}
