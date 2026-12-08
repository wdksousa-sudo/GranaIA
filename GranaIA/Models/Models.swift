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

/// Conta fixa com vencimento mensal (aluguel, luz, internet…), no estilo "schedules" do Actual.
@Model
final class ScheduledBill {
    @Attribute(.unique) var id: UUID
    var name: String
    /// Valor esperado (positivo)
    var amount: Double
    /// Dia do vencimento (1–31; em meses curtos vira o último dia)
    var dayOfMonth: Int
    var categoryRaw: String
    /// Trecho da descrição no extrato que identifica o pagamento
    var matchText: String
    var isIncome: Bool
    /// Dias de antecedência do lembrete (0 = sem lembrete)
    var remindDaysBefore: Int
    var isActive: Bool
    var isSample: Bool
    var createdAt: Date

    init(name: String, amount: Double, dayOfMonth: Int, category: SpendCategory, matchText: String,
         isIncome: Bool = false, remindDaysBefore: Int = 2, isActive: Bool = true, isSample: Bool = false) {
        self.id = UUID()
        self.name = name
        self.amount = amount
        self.dayOfMonth = dayOfMonth
        self.categoryRaw = category.rawValue
        self.matchText = matchText
        self.isIncome = isIncome
        self.remindDaysBefore = remindDaysBefore
        self.isActive = isActive
        self.isSample = isSample
        self.createdAt = .now
    }

    var category: SpendCategory {
        get { SpendCategory(rawValue: categoryRaw) ?? .outros }
        set { categoryRaw = newValue.rawValue }
    }
}

/// Meta de economia ("juntar R$ X até tal mês").
@Model
final class SavingsGoal {
    @Attribute(.unique) var id: UUID
    var name: String
    var emoji: String
    var target: Double
    var saved: Double
    var deadline: Date?
    var isSample: Bool
    var createdAt: Date

    init(name: String, emoji: String = "🎯", target: Double, saved: Double = 0, deadline: Date? = nil, isSample: Bool = false) {
        self.id = UUID()
        self.name = name
        self.emoji = emoji
        self.target = target
        self.saved = saved
        self.deadline = deadline
        self.isSample = isSample
        self.createdAt = .now
    }
}

/// Regra automática aplicada às transações importadas: "se a descrição contém X → renomear/categorizar/ignorar".
@Model
final class TransactionRule {
    @Attribute(.unique) var id: UUID
    var matchText: String
    /// Faixa de valor (absoluto) opcional
    var minAmount: Double?
    var maxAmount: Double?
    var renameTo: String
    /// "" = não muda a categoria
    var setCategoryRaw: String
    var markIgnored: Bool
    var isActive: Bool
    var isSample: Bool
    var createdAt: Date

    init(matchText: String, minAmount: Double? = nil, maxAmount: Double? = nil, renameTo: String = "",
         setCategory: SpendCategory? = nil, markIgnored: Bool = false, isActive: Bool = true, isSample: Bool = false) {
        self.id = UUID()
        self.matchText = matchText
        self.minAmount = minAmount
        self.maxAmount = maxAmount
        self.renameTo = renameTo
        self.setCategoryRaw = setCategory?.rawValue ?? ""
        self.markIgnored = markIgnored
        self.isActive = isActive
        self.isSample = isSample
        self.createdAt = .now
    }

    var setCategory: SpendCategory? {
        get { SpendCategory(rawValue: setCategoryRaw) }
        set { setCategoryRaw = newValue?.rawValue ?? "" }
    }

    /// Ex.: "contém “uber trip” → renomear para “Uber” · Transporte"
    var summary: String {
        var condition = "contém “\(matchText)”"
        if let minAmount, let maxAmount { condition += " · entre \(Fmt.brl(minAmount)) e \(Fmt.brl(maxAmount))" }
        else if let minAmount { condition += " · a partir de \(Fmt.brl(minAmount))" }
        else if let maxAmount { condition += " · até \(Fmt.brl(maxAmount))" }
        var actions: [String] = []
        if !renameTo.isEmpty { actions.append("renomear para “\(renameTo)”") }
        if let setCategory { actions.append(setCategory.name) }
        if markIgnored { actions.append("ignorar") }
        return condition + " → " + (actions.isEmpty ? "nada" : actions.joined(separator: " · "))
    }
}
