import Foundation
import SwiftData

/// Gera 4 meses de dados fictícios realistas para testar o app sem conectar banco.
@MainActor
enum SampleData {
    static func load(into context: ModelContext) {
        remove(from: context)

        let checking = BankAccount(id: "demo-conta", name: "Conta corrente", institution: "Banco Exemplo",
                                   type: "BANK", balance: 4870.35, source: "demo", lastSync: .now)
        let card = BankAccount(id: "demo-cartao", name: "Cartão de crédito", institution: "Banco Exemplo",
                               type: "CREDIT", balance: 2312.90, source: "demo", lastSync: .now)
        context.insert(checking)
        context.insert(card)

        var rng = SeededRandom(seed: 2026)
        var counter = 0
        let now = Date()
        let cal = Calendar.current

        for offset in (0...3).reversed() {
            let monthStart = now.startOfMonth.addingMonths(-offset)
            let daysInMonth = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30

            func add(_ title: String, _ amount: Double, day: Int, account: BankAccount, _ category: SpendCategory? = nil) {
                let d = min(max(day, 1), daysInMonth)
                let date = monthStart.addingDays(d - 1).addingTimeInterval(Double(9 + (counter % 12)) * 3600)
                guard date <= now else { return }
                counter += 1
                let value = (amount * 100).rounded() / 100
                let cat = category ?? Categorizer.categorize(description: title, amount: value, providerCategory: nil)
                context.insert(FinanceTransaction(id: "demo-\(counter)", date: date, title: title, amount: value,
                                                  category: cat, accountId: account.id,
                                                  accountName: account.displayName, source: "demo"))
            }

            add("Salário Empresa Exemplo Ltda", 7200, day: 5, account: checking, .salario)
            add("Aluguel Apartamento", -2100, day: 10, account: checking, .moradia)
            add("Condomínio Edifício Aurora", -520, day: 10, account: checking)
            add("Enel Distribuição", -rng.range(150, 230), day: 12, account: checking)
            add("Vivo Fibra", -119.99, day: 15, account: checking)
            add("Sabesp", -rng.range(70, 110), day: 18, account: checking)
            add("Pagamento de fatura", -rng.range(1900, 2700), day: 7, account: checking, .transferencias)
            add("Aplicação CDB", -500, day: 6, account: checking, .investimentos)
            if offset % 2 == 0 { add("Pix recebido Cliente Freela", rng.range(600, 1400), day: 20, account: checking, .outrasReceitas) }

            // Assinaturas (algumas "esquecidas")
            add("Netflix.com", -44.90, day: 8, account: card)
            add("Spotify", -21.90, day: 14, account: card)
            add("Amazon Prime", -19.90, day: 20, account: card)
            add("Globoplay", -24.90, day: 23, account: card)
            add("Smart Fit", -129.90, day: 3, account: card)
            add("ChatGPT Plus OpenAI", -104.90, day: 22, account: card)
            add("Google One", -9.99, day: 26, account: card)

            for _ in 0..<rng.int(9, 14) {
                add(rng.pick(["iFood *Restaurante Sabor", "iFood *Pizzaria Bella", "Zé Delivery", "McDonald's",
                              "Padaria Pão Quente", "Starbucks", "Restaurante Sabor Caseiro", "Uber Eats"]),
                    -rng.range(25, 110), day: rng.int(1, 28), account: card)
            }
            for _ in 0..<rng.int(6, 11) {
                add(rng.pick(["Uber *Trip", "99 Pop", "Uber *Trip"]), -rng.range(14, 48), day: rng.int(1, 28), account: card)
            }
            add("Posto Shell", -rng.range(180, 260), day: rng.int(2, 26), account: card)
            for _ in 0..<rng.int(4, 6) {
                add(rng.pick(["Supermercado Pão de Açúcar", "Carrefour", "Assaí Atacadista", "Hortifruti"]),
                    -rng.range(110, 480), day: rng.int(1, 28), account: card)
            }
            for _ in 0..<rng.int(1, 3) {
                add(rng.pick(["Drogasil", "Droga Raia", "Pague Menos"]), -rng.range(25, 160), day: rng.int(1, 28), account: card)
            }
            for _ in 0..<rng.int(2, 4) {
                add(rng.pick(["Amazon Marketplace", "Mercado Livre", "Shopee", "Renner"]), -rng.range(40, 320),
                    day: rng.int(1, 28), account: card)
            }
            for _ in 0..<rng.int(1, 3) {
                add(rng.pick(["Cinemark", "Sympla Ingressos", "Steam", "Bar do Zé"]), -rng.range(35, 180),
                    day: rng.int(1, 28), account: card)
            }
            add("Petz", -rng.range(80, 190), day: rng.int(1, 28), account: card)
            add("Barbearia Corte Fino", -55, day: rng.int(1, 28), account: card)
            if offset == 1 { add("IOF Compra Internacional", -12.40, day: 16, account: card) }
        }

        let budgets: [(SpendCategory, Double)] = [
            (.alimentacao, 900), (.mercado, 1400), (.transporte, 650), (.lazer, 300), (.compras, 500), (.assinaturas, 300),
        ]
        let existing = Set(((try? context.fetch(FetchDescriptor<Budget>())) ?? []).map(\.categoryRaw))
        for (category, limit) in budgets where !existing.contains(category.rawValue) {
            context.insert(Budget(category: category, limit: limit))
        }

        // Contas fixas, metas e uma regra de exemplo
        let bills: [(String, Double, Int, SpendCategory, String, Bool)] = [
            ("Salário", 7200, 5, .salario, "salario", true),
            ("Aluguel", 2100, 10, .moradia, "aluguel", false),
            ("Condomínio", 520, 10, .moradia, "condominio", false),
            ("Luz (Enel)", 190, 12, .contas, "enel", false),
            ("Internet (Vivo Fibra)", 119.99, 15, .contas, "vivo fibra", false),
            ("Água (Sabesp)", 90, 18, .contas, "sabesp", false),
            ("Smart Fit", 129.90, 3, .saude, "smart fit", false),
        ]
        for (name, amount, day, category, match, income) in bills {
            context.insert(ScheduledBill(name: name, amount: amount, dayOfMonth: day, category: category, matchText: match,
                                         isIncome: income, remindDaysBefore: income ? 0 : 2, isSample: true))
        }
        let nextJuly = cal.date(from: DateComponents(year: cal.component(.year, from: now) + 1, month: 7, day: 28)) ?? now.addingMonths(7)
        context.insert(SavingsGoal(name: "Viagem para o Chile", emoji: "✈️", target: 8000, saved: 2350,
                                   deadline: nextJuly, isSample: true))
        context.insert(SavingsGoal(name: "Reserva de emergência", emoji: "🛟", target: 20000, saved: 6400,
                                   deadline: now.addingMonths(18), isSample: true))
        context.insert(SavingsGoal(name: "Celular novo", emoji: "📱", target: 4500, saved: 900, isSample: true))
        let rule = TransactionRule(matchText: "uber trip", renameTo: "Uber", setCategory: .transporte, isSample: true)
        context.insert(rule)

        try? context.save()
        RuleEngine.applyToExisting(rule, context: context)
    }

    static func remove(from context: ModelContext) {
        try? context.delete(model: FinanceTransaction.self, where: #Predicate { $0.source == "demo" })
        try? context.delete(model: BankAccount.self, where: #Predicate { $0.source == "demo" })
        try? context.delete(model: ScheduledBill.self, where: #Predicate { $0.isSample == true })
        try? context.delete(model: SavingsGoal.self, where: #Predicate { $0.isSample == true })
        try? context.delete(model: TransactionRule.self, where: #Predicate { $0.isSample == true })
        try? context.save()
    }

    static func hasDemoData(_ context: ModelContext) -> Bool {
        let descriptor = FetchDescriptor<BankAccount>(predicate: #Predicate { $0.source == "demo" })
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0
    }
}

/// Gerador determinístico (os dados de exemplo ficam iguais a cada carga).
struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }

    mutating func range(_ low: Double, _ high: Double) -> Double { low + (high - low) * next() }
    mutating func int(_ low: Int, _ high: Int) -> Int { low + Int(next() * Double(high - low + 1)) % (high - low + 1) }
    mutating func pick<T>(_ items: [T]) -> T { items[int(0, items.count - 1)] }
}
