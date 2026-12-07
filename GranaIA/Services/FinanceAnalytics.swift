import Foundation

struct CategoryTotal: Identifiable {
    let category: SpendCategory
    let total: Double
    var id: String { category.rawValue }
}

struct DailyTotal: Identifiable {
    let day: Date
    let total: Double
    var id: Date { day }
}

struct RecurringCharge: Identifiable {
    let id: String
    let name: String
    let averageAmount: Double
    let lastDate: Date
    let nextDate: Date
    let occurrences: Int
    let category: SpendCategory
}

struct Insight: Identifiable {
    let id = UUID()
    let icon: String
    let text: String
    let isWarning: Bool
}

/// Cálculos usados pelo painel e pelas ferramentas da IA.
enum FinanceAnalytics {
    static func inMonth(_ txs: [FinanceTransaction], _ month: Date) -> [FinanceTransaction] {
        let start = month.startOfMonth, end = month.endOfMonth
        return txs.filter { $0.date >= start && $0.date < end && !$0.isIgnored }
    }

    static func inRange(_ txs: [FinanceTransaction], from: Date, to: Date) -> [FinanceTransaction] {
        txs.filter { $0.date >= from && $0.date < to && !$0.isIgnored }
    }

    static func income(_ txs: [FinanceTransaction]) -> Double {
        txs.filter { $0.amount > 0 && !$0.isIgnored && $0.category.countsAsIncome }
            .reduce(0) { $0 + $1.amount }
    }

    static func spending(_ txs: [FinanceTransaction]) -> Double {
        txs.filter { $0.amount < 0 && !$0.isIgnored && $0.category.countsAsSpending }
            .reduce(0) { $0 - $1.amount }
    }

    static func spending(_ txs: [FinanceTransaction], category: SpendCategory) -> Double {
        txs.filter { $0.amount < 0 && !$0.isIgnored && $0.category == category }
            .reduce(0) { $0 - $1.amount }
    }

    static func byCategory(_ txs: [FinanceTransaction]) -> [CategoryTotal] {
        var totals: [SpendCategory: Double] = [:]
        for t in txs where t.amount < 0 && !t.isIgnored && t.category.countsAsSpending {
            totals[t.category, default: 0] += -t.amount
        }
        return totals.map { CategoryTotal(category: $0.key, total: $0.value) }
            .sorted { $0.total > $1.total }
    }

    static func topExpenses(_ txs: [FinanceTransaction], limit: Int = 10) -> [FinanceTransaction] {
        Array(txs.filter { $0.amount < 0 && !$0.isIgnored && $0.category.countsAsSpending }
            .sorted { $0.amount < $1.amount }
            .prefix(limit))
    }

    static func daily(_ txs: [FinanceTransaction], month: Date) -> [DailyTotal] {
        let cal = Calendar.current
        var totals: [Date: Double] = [:]
        for t in txs where t.amount < 0 && !t.isIgnored && t.category.countsAsSpending {
            totals[cal.startOfDay(for: t.date), default: 0] += -t.amount
        }
        let tomorrow = cal.startOfDay(for: .now).addingDays(1)
        let end = min(month.endOfMonth, tomorrow)
        var result: [DailyTotal] = []
        var day = month.startOfMonth
        while day < end {
            result.append(DailyTotal(day: day, total: totals[day] ?? 0))
            day = day.addingDays(1)
        }
        return result
    }

    static func isCurrentMonth(_ month: Date) -> Bool {
        month.startOfMonth == Date().startOfMonth
    }

    /// Projeção simples: média diária até hoje × dias do mês.
    static func projectedSpending(_ all: [FinanceTransaction], month: Date) -> Double? {
        guard isCurrentMonth(month) else { return nil }
        let cal = Calendar.current
        let spent = spending(inMonth(all, month))
        let today = cal.component(.day, from: .now)
        let days = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        guard today >= 3 else { return nil }
        return spent / Double(today) * Double(days)
    }

    static func averageMonthlySpending(_ all: [FinanceTransaction], category: SpendCategory?, months: Int = 3) -> Double {
        let current = Date().startOfMonth
        var total = 0.0
        var counted = 0
        for i in 1...months {
            let txs = inMonth(all, current.addingMonths(-i))
            guard !txs.isEmpty else { continue }
            counted += 1
            if let category { total += spending(txs, category: category) } else { total += spending(txs) }
        }
        return counted > 0 ? total / Double(counted) : 0
    }

    /// Detecta assinaturas e cobranças mensais (mesmo estabelecimento, valor parecido, ~1x por mês).
    static func recurringCharges(_ all: [FinanceTransaction]) -> [RecurringCharge] {
        let cutoff = Date().addingMonths(-4)
        let recent = Date().addingDays(-45)
        let candidates = all.filter {
            $0.amount < 0 && !$0.isIgnored && $0.date >= cutoff &&
            $0.category != .transferencias && $0.category != .investimentos
        }
        let groups = Dictionary(grouping: candidates) { $0.title.merchantKey }
        var result: [RecurringCharge] = []

        for (key, txs) in groups where !key.isEmpty {
            let sorted = txs.sorted { $0.date < $1.date }
            guard let last = sorted.last, last.date >= recent else { continue }
            let months = Set(sorted.map { $0.date.monthKey })
            let amounts = sorted.map { -$0.amount }
            let avg = amounts.reduce(0, +) / Double(amounts.count)
            guard avg > 0 else { continue }
            let maxDeviation = amounts.map { abs($0 - avg) / avg }.max() ?? 0

            let looksMonthly = months.count >= 2 && sorted.count <= months.count + 1 && maxDeviation <= 0.2
            let isSubscription = last.category == .assinaturas && sorted.count <= months.count + 1 && maxDeviation <= 0.3
            guard looksMonthly || isSubscription else { continue }

            result.append(RecurringCharge(id: key, name: last.title, averageAmount: avg,
                                          lastDate: last.date, nextDate: last.date.addingMonths(1),
                                          occurrences: sorted.count, category: last.category))
        }
        return result.sorted { $0.averageAmount > $1.averageAmount }
    }

    /// Frases curtas no estilo "assistente": comparações, projeções e alertas.
    static func insights(_ all: [FinanceTransaction], month: Date, budgets: [Budget]) -> [Insight] {
        let cal = Calendar.current
        var out: [Insight] = []
        let monthTx = inMonth(all, month)
        let spent = spending(monthTx)
        let earned = income(monthTx)

        if isCurrentMonth(month) {
            let today = cal.component(.day, from: .now)
            let previous = inMonth(all, month.addingMonths(-1)).filter { cal.component(.day, from: $0.date) <= today }
            let previousSpent = spending(previous)
            if previousSpent > 0 && spent > 0 {
                let pct = (spent - previousSpent) / previousSpent * 100
                if pct >= 5 {
                    out.append(Insight(icon: "arrow.up.right",
                                       text: "Você gastou \(Int(pct.rounded()))% a mais que no mesmo período do mês passado.",
                                       isWarning: true))
                } else if pct <= -5 {
                    out.append(Insight(icon: "arrow.down.right",
                                       text: "Você gastou \(Int((-pct).rounded()))% a menos que no mesmo período do mês passado. Boa!",
                                       isWarning: false))
                }
            }
            if let projection = projectedSpending(all, month: month), projection > 0 {
                let over = earned > 0 && projection > earned
                let text = over
                    ? "No ritmo atual, os gastos chegam a \(Fmt.brl(projection)) — acima das receitas do mês (\(Fmt.brl(earned)))."
                    : "No ritmo atual, você deve fechar o mês com cerca de \(Fmt.brl(projection)) em gastos."
                out.append(Insight(icon: "chart.line.uptrend.xyaxis", text: text, isWarning: over))
            }
        }

        if let top = byCategory(monthTx).first, spent > 0 {
            out.append(Insight(icon: top.category.icon,
                               text: "\(top.category.name) é sua maior categoria: \(Fmt.brl(top.total)) (\(Int((top.total / spent * 100).rounded()))% dos gastos).",
                               isWarning: false))
        }

        for budget in budgets where budget.limit > 0 {
            let used = spending(monthTx, category: budget.category)
            let ratio = used / budget.limit
            if ratio >= 1 {
                out.append(Insight(icon: "exclamationmark.triangle.fill",
                                   text: "Orçamento de \(budget.category.name) estourado: \(Fmt.brl(used)) de \(Fmt.brl(budget.limit)).",
                                   isWarning: true))
            } else if ratio >= 0.8 {
                out.append(Insight(icon: "exclamationmark.circle.fill",
                                   text: "Você já usou \(Int((ratio * 100).rounded()))% do orçamento de \(budget.category.name).",
                                   isWarning: true))
            }
        }

        let recurring = recurringCharges(all)
        if !recurring.isEmpty {
            let total = recurring.reduce(0) { $0 + $1.averageAmount }
            out.append(Insight(icon: "repeat",
                               text: "\(recurring.count) cobranças recorrentes somam \(Fmt.brl(total))/mês (\(Fmt.brl(total * 12)) por ano).",
                               isWarning: false))
        }
        return out
    }
}
