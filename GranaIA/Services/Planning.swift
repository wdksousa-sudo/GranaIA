import Foundation
import SwiftData
import UserNotifications

// MARK: - Contas fixas

struct BillOccurrence: Identifiable {
    let bill: ScheduledBill
    let dueDate: Date
    let payment: FinanceTransaction?

    var id: String { "\(bill.id.uuidString)-\(dueDate.isoDay)" }
    var isPaid: Bool { payment != nil }
    var isOverdue: Bool { !isPaid && dueDate < Calendar.current.startOfDay(for: .now) }
    var daysUntil: Int {
        Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: dueDate).day ?? 0
    }

    var statusText: String {
        if let payment { return "Pago em \(Fmt.dayMonth(payment.date))" }
        switch daysUntil {
        case ..<0: return "Atrasada há \(-daysUntil) dia(s)"
        case 0: return "Vence hoje"
        case 1: return "Vence amanhã"
        default: return "Vence em \(daysUntil) dias (\(Fmt.dayMonth(dueDate)))"
        }
    }
}

enum Planning {
    static func dueDate(for bill: ScheduledBill, in month: Date) -> Date {
        let cal = Calendar.current
        let start = month.startOfMonth
        let days = cal.range(of: .day, in: .month, for: start)?.count ?? 30
        let day = min(max(bill.dayOfMonth, 1), days)
        return start.addingDays(day - 1)
    }

    /// O pagamento bate com a conta: mesmo sentido, descrição contém o texto e valor até 25% diferente.
    static func matches(_ t: FinanceTransaction, bill: ScheduledBill) -> Bool {
        guard (t.amount > 0) == bill.isIncome else { return false }
        let key = bill.matchText.normalizedForMatching
        guard !key.isEmpty, t.title.normalizedForMatching.contains(key) else { return false }
        if bill.amount > 0 {
            let difference = abs(abs(t.amount) - bill.amount) / bill.amount
            if difference > 0.25 { return false }
        }
        return true
    }

    static func payment(for bill: ScheduledBill, due: Date, in txs: [FinanceTransaction]) -> FinanceTransaction? {
        let from = due.addingDays(-10)
        let to = due.addingDays(11)
        return txs.first { $0.date >= from && $0.date < to && matches($0, bill: bill) }
    }

    static func occurrences(_ bills: [ScheduledBill], _ txs: [FinanceTransaction], month: Date) -> [BillOccurrence] {
        bills.filter(\.isActive).map { bill in
            let due = dueDate(for: bill, in: month)
            return BillOccurrence(bill: bill, dueDate: due, payment: payment(for: bill, due: due, in: txs))
        }
        .sorted { $0.dueDate < $1.dueDate }
    }

    /// Contas não pagas: atrasadas deste mês + as que vencem nos próximos `days` dias.
    static func upcoming(_ bills: [ScheduledBill], _ txs: [FinanceTransaction], days: Int = 30) -> [BillOccurrence] {
        let now = Date()
        let limit = Calendar.current.startOfDay(for: now).addingDays(days + 1)
        let candidates = occurrences(bills, txs, month: now) + occurrences(bills, txs, month: now.addingMonths(1))
        return candidates
            .filter { !$0.isPaid && $0.dueDate < limit }
            .sorted { $0.dueDate < $1.dueDate }
    }

    // MARK: - Metas

    static func monthsLeft(_ goal: SavingsGoal) -> Int? {
        guard let deadline = goal.deadline else { return nil }
        let months = Calendar.current.dateComponents([.month], from: Date().startOfMonth, to: deadline.startOfMonth).month ?? 0
        return max(months + 1, 1)
    }

    static func remaining(_ goal: SavingsGoal) -> Double { max(goal.target - goal.saved, 0) }

    static func progress(_ goal: SavingsGoal) -> Double {
        goal.target > 0 ? min(goal.saved / goal.target, 1) : 0
    }

    static func monthlyNeeded(_ goal: SavingsGoal) -> Double? {
        guard let months = monthsLeft(goal), remaining(goal) > 0 else { return nil }
        return remaining(goal) / Double(months)
    }

    static func goalStatus(_ goal: SavingsGoal) -> String {
        if remaining(goal) <= 0 { return "Meta concluída! 🎉" }
        if let deadline = goal.deadline, let monthly = monthlyNeeded(goal) {
            return "Faltam \(Fmt.brl(remaining(goal))) · guarde \(Fmt.brl(monthly))/mês até \(Fmt.monthShort(deadline))"
        }
        return "Faltam \(Fmt.brl(remaining(goal)))"
    }

    // MARK: - Lembretes de vencimento

    /// Agenda um lembrete (9h) antes do próximo vencimento ainda não pago de cada conta.
    @MainActor
    static func rescheduleBillReminders(context: ModelContext) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("bill-") })
        guard UserDefaults.standard.bool(forKey: PrefKey.notificationsEnabled) else { return }

        let bills = (try? context.fetch(FetchDescriptor<ScheduledBill>())) ?? []
        let txs = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        let cal = Calendar.current
        let now = Date()

        for bill in bills where bill.isActive && bill.remindDaysBefore > 0 && !bill.isIncome {
            for offset in 0...1 {
                let due = dueDate(for: bill, in: now.addingMonths(offset))
                guard due >= cal.startOfDay(for: now), payment(for: bill, due: due, in: txs) == nil else { continue }
                let day = due.addingDays(-bill.remindDaysBefore)
                guard let fire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: day), fire > now else { continue }

                let content = UNMutableNotificationContent()
                content.title = "\(bill.name) vence \(bill.remindDaysBefore == 1 ? "amanhã" : "em \(bill.remindDaysBefore) dias")"
                content.body = "\(Fmt.brl(bill.amount)) no dia \(Fmt.dayMonth(due)). Se já pagou, pode ignorar."
                content.sound = .default
                let components = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: "bill-\(bill.id.uuidString)-\(offset)",
                                                            content: content, trigger: trigger))
                break
            }
        }
    }
}

// MARK: - Regras automáticas

@MainActor
enum RuleEngine {
    static func activeRules(_ context: ModelContext) -> [TransactionRule] {
        let rules = (try? context.fetch(FetchDescriptor<TransactionRule>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        return rules.filter(\.isActive)
    }

    static func matches(_ rule: TransactionRule, title: String, amount: Double) -> Bool {
        let key = rule.matchText.normalizedForMatching
        guard !key.isEmpty, title.normalizedForMatching.contains(key) else { return false }
        let value = abs(amount)
        if let minAmount = rule.minAmount, value < minAmount { return false }
        if let maxAmount = rule.maxAmount, value > maxAmount { return false }
        return true
    }

    /// Aplica as regras (em ordem de criação) a uma transação. Retorna true se mudou algo.
    @discardableResult
    static func apply(_ rules: [TransactionRule], to t: FinanceTransaction) -> Bool {
        var changed = false
        let originalTitle = t.title
        for rule in rules where rule.isActive && matches(rule, title: originalTitle, amount: t.amount) {
            if !rule.renameTo.isEmpty && t.title != rule.renameTo {
                t.title = rule.renameTo
                changed = true
            }
            if let category = rule.setCategory, t.category != category {
                t.category = category
                changed = true
            }
            if rule.markIgnored && !t.isIgnored {
                t.isIgnored = true
                changed = true
            }
        }
        return changed
    }

    /// Quantas transações existentes a regra afetaria.
    static func preview(_ rule: TransactionRule, context: ModelContext) -> Int {
        let txs = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        return txs.filter { matches(rule, title: $0.title, amount: $0.amount) }.count
    }

    static func count(matchText: String, minAmount: Double?, maxAmount: Double?, in txs: [FinanceTransaction]) -> Int {
        let probe = TransactionRule(matchText: matchText, minAmount: minAmount, maxAmount: maxAmount)
        return txs.filter { matches(probe, title: $0.title, amount: $0.amount) }.count
    }

    /// Aplica uma regra a todas as transações existentes.
    @discardableResult
    static func applyToExisting(_ rule: TransactionRule, context: ModelContext) -> Int {
        let txs = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        var count = 0
        for t in txs where apply([rule], to: t) { count += 1 }
        try? context.save()
        return count
    }
}
