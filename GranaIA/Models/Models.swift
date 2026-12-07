import Foundation
import SwiftData

@Model
final class BankAccount {
    @Attribute(.unique) var id: String
    var name: String
    var institution: String
    /// "BANK", "CREDIT" ou "MANUAL"
    var type: String
    var balance: Double
    /// "pluggy", "ofx", "demo" ou "manual"
    var source: String
    var lastSync: Date?

    init(id: String = UUID().uuidString, name: String, institution: String, type: String,
         balance: Double, source: String = "manual", lastSync: Date? = nil) {
        self.id = id
        self.name = name
        self.institution = institution
        self.type = type
        self.balance = balance
        self.source = source
        self.lastSync = lastSync
    }

    var isCreditCard: Bool { type == "CREDIT" }
    var displayName: String { institution.isEmpty ? name : "\(institution) · \(name)" }
}

@Model
final class FinanceTransaction {
    @Attribute(.unique) var id: String
    var date: Date
    var title: String
    /// Negativo = gasto, positivo = receita
    var amount: Double
    var categoryRaw: String
    var accountId: String?
    var accountName: String
    var notes: String
    var source: String
    var isIgnored: Bool
    var providerCategory: String?

    init(id: String = UUID().uuidString, date: Date, title: String, amount: Double,
         category: SpendCategory, accountId: String? = nil, accountName: String = "Manual",
         notes: String = "", source: String = "manual", isIgnored: Bool = false,
         providerCategory: String? = nil) {
        self.id = id
        self.date = date
        self.title = title
        self.amount = amount
        self.categoryRaw = category.rawValue
        self.accountId = accountId
        self.accountName = accountName
        self.notes = notes
        self.source = source
        self.isIgnored = isIgnored
        self.providerCategory = providerCategory
    }

    var category: SpendCategory {
        get { SpendCategory(rawValue: categoryRaw) ?? .outros }
        set { categoryRaw = newValue.rawValue }
    }
}

@Model
final class Budget {
    @Attribute(.unique) var categoryRaw: String
    var limit: Double

    init(category: SpendCategory, limit: Double) {
        self.categoryRaw = category.rawValue
        self.limit = limit
    }

    var category: SpendCategory { SpendCategory(rawValue: categoryRaw) ?? .outros }
}

@Model
final class ChatEntry {
    @Attribute(.unique) var id: UUID
    /// "user", "assistant" ou "error"
    var role: String
    var text: String
    var date: Date

    init(role: String, text: String, date: Date = .now) {
        self.id = UUID()
        self.role = role
        self.text = text
        self.date = date
    }
}
