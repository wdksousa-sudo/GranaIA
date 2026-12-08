import Foundation
import SwiftData

/// Ferramentas que a IA pode chamar para consultar e alterar as finanças do usuário.
@MainActor
struct FinanceTools {
    let context: ModelContext

    // MARK: - Definições (JSON Schema enviado à API)

    static let definitions: [[String: Any]] = [
        tool("resumo_mensal",
             "Resumo de um mês: receitas, gastos, resultado, gastos por categoria (com orçamento), maiores gastos e comparação com o mês anterior.",
             ["mes": str("Mês no formato AAAA-MM. Padrão: mês atual.")]),
        tool("buscar_transacoes",
             "Busca transações por texto, categoria, período e tipo. Retorna a soma e a lista (mais recentes primeiro).",
             ["texto": str("Trecho da descrição, ex.: 'ifood', 'uber'."),
              "categoria": str("Id da categoria, ex.: 'alimentacao'."),
              "de": str("Data inicial AAAA-MM-DD (inclusive)."),
              "ate": str("Data final AAAA-MM-DD (inclusive)."),
              "tipo": ["type": "string", "enum": ["despesa", "receita", "todas"], "description": "Filtra gastos ou receitas."] as [String: Any],
              "limite": ["type": "integer", "description": "Máximo de transações listadas (padrão 30, máx. 200)."]]),
        tool("listar_assinaturas",
             "Lista assinaturas e cobranças recorrentes detectadas automaticamente, com valor médio e próxima cobrança.", [:]),
        tool("saldo_contas",
             "Saldos das contas bancárias e faturas de cartão conectadas.", [:]),
        tool("projecao_mes",
             "Projeção de gastos do mês atual, quanto ainda dá para gastar e situação de cada orçamento.", [:]),
        tool("gastos_por_mes",
             "Histórico de receitas e gastos mês a mês (opcionalmente de uma categoria).",
             ["meses": ["type": "integer", "description": "Quantos meses para trás (padrão 6)."],
              "categoria": str("Id da categoria (opcional).")]),
        tool("adicionar_transacao",
             "Registra um gasto ou receita manual.",
             ["descricao": str("Descrição, ex.: 'Almoço'."),
              "valor": ["type": "number", "description": "Valor positivo em reais."],
              "tipo": ["type": "string", "enum": ["despesa", "receita"]] as [String: Any],
              "categoria": str("Id da categoria (opcional; se omitido, é inferido)."),
              "data": str("Data AAAA-MM-DD (padrão: hoje).")],
             required: ["descricao", "valor", "tipo"]),
        tool("definir_orcamento",
             "Cria ou altera o orçamento mensal de uma categoria. Use limite 0 para remover.",
             ["categoria": str("Id da categoria."),
              "limite": ["type": "number", "description": "Limite mensal em reais."]],
             required: ["categoria", "limite"]),
        tool("recategorizar",
             "Muda a categoria de todas as transações cuja descrição contém um texto, e memoriza a regra para o futuro.",
             ["texto": str("Trecho da descrição, ex.: 'padaria do joão'."),
              "categoria": str("Id da nova categoria.")],
             required: ["texto", "categoria"]),
        tool("contas_fixas",
             "Contas fixas (aluguel, luz, internet…): situação de cada uma no mês (paga, a vencer, atrasada) e o que vence nos próximos dias.",
             ["dias": ["type": "integer", "description": "Janela de próximos vencimentos em dias (padrão 30)."]]),
        tool("criar_conta_fixa",
             "Cadastra uma conta fixa mensal com dia de vencimento e lembrete.",
             ["nome": str("Ex.: 'Aluguel'."),
              "valor": ["type": "number", "description": "Valor esperado em reais."],
              "dia": ["type": "integer", "description": "Dia do vencimento (1 a 31)."],
              "categoria": str("Id da categoria (opcional)."),
              "texto_extrato": str("Trecho que aparece no extrato quando a conta é paga (opcional; padrão: o nome)."),
              "lembrete_dias": ["type": "integer", "description": "Dias de antecedência do lembrete (padrão 2; 0 = sem lembrete)."]],
             required: ["nome", "valor", "dia"]),
        tool("metas",
             "Lista as metas de economia com quanto já foi guardado, quanto falta e quanto guardar por mês.", [:]),
        tool("criar_meta",
             "Cria uma meta de economia.",
             ["nome": str("Ex.: 'Viagem para o Chile'."),
              "valor_alvo": ["type": "number", "description": "Quanto quer juntar, em reais."],
              "prazo": str("Mês limite AAAA-MM (opcional)."),
              "ja_guardado": ["type": "number", "description": "Quanto já tem guardado (opcional)."],
              "emoji": str("Um emoji para a meta (opcional).")],
             required: ["nome", "valor_alvo"]),
        tool("guardar_na_meta",
             "Registra dinheiro guardado (valor positivo) ou retirado (valor negativo) de uma meta.",
             ["meta": str("Nome ou parte do nome da meta."),
              "valor": ["type": "number", "description": "Valor em reais; negativo para retirar."]],
             required: ["meta", "valor"]),
        tool("criar_regra",
             "Cria uma regra automática: quando a descrição contém um texto (e opcionalmente o valor está numa faixa), renomeia, muda a categoria e/ou ignora a transação. Vale para as próximas importações e, por padrão, para as existentes.",
             ["contem": str("Texto que a descrição deve conter."),
              "renomear_para": str("Novo nome (opcional)."),
              "categoria": str("Id da categoria (opcional)."),
              "ignorar": ["type": "boolean", "description": "Ignorar nos relatórios (opcional)."],
              "valor_min": ["type": "number", "description": "Valor mínimo absoluto (opcional)."],
              "valor_max": ["type": "number", "description": "Valor máximo absoluto (opcional)."],
              "aplicar_existentes": ["type": "boolean", "description": "Aplicar às transações já existentes (padrão true)."]],
             required: ["contem"]),
    ]

    private static func tool(_ name: String, _ description: String, _ properties: [String: Any],
                             required: [String] = []) -> [String: Any] {
        ["name": name,
         "description": description,
         "input_schema": ["type": "object", "properties": properties, "required": required] as [String: Any]]
    }

    private static func str(_ description: String) -> [String: Any] {
        ["type": "string", "description": description]
    }

    static func statusLabel(_ name: String) -> String {
        switch name {
        case "resumo_mensal": return "Calculando o resumo do mês…"
        case "buscar_transacoes": return "Procurando transações…"
        case "listar_assinaturas": return "Verificando assinaturas…"
        case "saldo_contas": return "Consultando saldos…"
        case "projecao_mes": return "Projetando o mês…"
        case "gastos_por_mes": return "Olhando o histórico…"
        case "adicionar_transacao": return "Registrando transação…"
        case "definir_orcamento": return "Ajustando orçamento…"
        case "recategorizar": return "Recategorizando…"
        case "contas_fixas": return "Conferindo vencimentos…"
        case "criar_conta_fixa": return "Cadastrando conta fixa…"
        case "metas": return "Olhando suas metas…"
        case "criar_meta": return "Criando meta…"
        case "guardar_na_meta": return "Atualizando meta…"
        case "criar_regra": return "Criando regra…"
        default: return "Pensando…"
        }
    }

    // MARK: - Execução

    func run(name: String, input: [String: Any]) -> String {
        do {
            let result: [String: Any]
            switch name {
            case "resumo_mensal": result = try monthlySummary(input)
            case "buscar_transacoes": result = try search(input)
            case "listar_assinaturas": result = try subscriptions()
            case "saldo_contas": result = try balances()
            case "projecao_mes": result = try projection()
            case "gastos_por_mes": result = try history(input)
            case "adicionar_transacao": result = try addTransaction(input)
            case "definir_orcamento": result = try setBudget(input)
            case "recategorizar": result = try recategorize(input)
            case "contas_fixas": result = try bills(input)
            case "criar_conta_fixa": result = try createBill(input)
            case "metas": result = try goals()
            case "criar_meta": result = try createGoal(input)
            case "guardar_na_meta": result = try contribute(input)
            case "criar_regra": result = try createRule(input)
            default: result = ["erro": "Ferramenta desconhecida: \(name)"]
            }
            return Self.json(result)
        } catch {
            return Self.json(["erro": error.localizedDescription])
        }
    }

    static func json(_ object: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    // MARK: - Helpers

    private func allTransactions() throws -> [FinanceTransaction] {
        try context.fetch(FetchDescriptor<FinanceTransaction>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
    }

    private func allBudgets() throws -> [Budget] {
        try context.fetch(FetchDescriptor<Budget>())
    }

    private func r(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    private func number(_ any: Any?) -> Double? {
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String { return Fmt.parseAmount(s) }
        return nil
    }

    private func day(_ any: Any?) -> Date? {
        guard let s = any as? String, !s.isEmpty else { return nil }
        return Fmt.isoDayFormatter.date(from: String(s.prefix(10)))
    }

    private func month(_ any: Any?) -> Date {
        if let s = any as? String, let d = Fmt.monthKeyFormatter.date(from: String(s.prefix(7))) { return d.startOfMonth }
        return Date().startOfMonth
    }

    private func dict(_ t: FinanceTransaction) -> [String: Any] {
        ["data": t.date.isoDay, "descricao": t.title, "valor": r(t.amount),
         "categoria": t.category.rawValue, "conta": t.accountName]
    }

    private func notFound(_ text: String) -> ClaudeError {
        ClaudeError(message: "Categoria '\(text)' não existe. Use um destes ids: " +
                    SpendCategory.allCases.map(\.rawValue).joined(separator: ", "))
    }

    // MARK: - Ferramentas

    private func monthlySummary(_ input: [String: Any]) throws -> [String: Any] {
        let all = try allTransactions()
        let m = month(input["mes"])
        let txs = FinanceAnalytics.inMonth(all, m)
        let previous = FinanceAnalytics.inMonth(all, m.addingMonths(-1))
        let budgets = try allBudgets()
        let income = FinanceAnalytics.income(txs)
        let spent = FinanceAnalytics.spending(txs)

        let categories: [[String: Any]] = FinanceAnalytics.byCategory(txs).map { c in
            var item: [String: Any] = ["categoria": c.category.rawValue, "nome": c.category.name, "total": r(c.total)]
            if let b = budgets.first(where: { $0.categoryRaw == c.category.rawValue }) {
                item["orcamento"] = r(b.limit)
                item["percentual_orcamento"] = b.limit > 0 ? Int((c.total / b.limit * 100).rounded()) : 0
            }
            return item
        }
        return [
            "mes": m.monthKey,
            "receitas": r(income),
            "gastos": r(spent),
            "resultado": r(income - spent),
            "quantidade_transacoes": txs.count,
            "gastos_por_categoria": categories,
            "maiores_gastos": FinanceAnalytics.topExpenses(txs, limit: 8).map(dict),
            "mes_anterior": ["receitas": r(FinanceAnalytics.income(previous)),
                             "gastos": r(FinanceAnalytics.spending(previous))],
        ]
    }

    private func search(_ input: [String: Any]) throws -> [String: Any] {
        var txs = try allTransactions().filter { !$0.isIgnored }
        if let text = input["texto"] as? String, !text.trimmed.isEmpty {
            let q = text.normalizedForMatching
            txs = txs.filter { $0.title.normalizedForMatching.contains(q) || $0.notes.folded.contains(text.folded) }
        }
        if let c = input["categoria"] as? String, !c.isEmpty {
            guard let cat = SpendCategory.from(c) else { throw notFound(c) }
            txs = txs.filter { $0.category == cat }
        }
        if let from = day(input["de"]) { txs = txs.filter { $0.date >= from } }
        if let to = day(input["ate"]) { txs = txs.filter { $0.date < to.addingDays(1) } }
        switch input["tipo"] as? String {
        case "despesa": txs = txs.filter { $0.amount < 0 }
        case "receita": txs = txs.filter { $0.amount > 0 }
        default: break
        }
        let limit = min(max(Int(number(input["limite"]) ?? 30), 1), 200)
        let expenses = txs.filter { $0.amount < 0 }.reduce(0) { $0 - $1.amount }
        let incomes = txs.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }
        return [
            "quantidade": txs.count,
            "total_gastos": r(expenses),
            "total_receitas": r(incomes),
            "mostrando": min(limit, txs.count),
            "transacoes": txs.prefix(limit).map(dict),
        ]
    }

    private func subscriptions() throws -> [String: Any] {
        let items = FinanceAnalytics.recurringCharges(try allTransactions())
        let total = items.reduce(0) { $0 + $1.averageAmount }
        return [
            "total_mensal": r(total),
            "total_anual": r(total * 12),
            "cobrancas": items.map { ["nome": $0.name, "valor_medio": r($0.averageAmount),
                                      "ultima": $0.lastDate.isoDay, "proxima_prevista": $0.nextDate.isoDay,
                                      "vezes_nos_ultimos_4_meses": $0.occurrences,
                                      "categoria": $0.category.rawValue] as [String: Any] },
        ]
    }

    private func balances() throws -> [String: Any] {
        let accounts = try context.fetch(FetchDescriptor<BankAccount>())
        let bank = accounts.filter { !$0.isCreditCard }.reduce(0) { $0 + $1.balance }
        let cards = accounts.filter { $0.isCreditCard }.reduce(0) { $0 + $1.balance }
        return [
            "saldo_em_contas": r(bank),
            "faturas_cartao": r(cards),
            "contas": accounts.map { ["nome": $0.displayName, "tipo": $0.isCreditCard ? "cartao" : "conta",
                                      "saldo": r($0.balance),
                                      "atualizado_em": $0.lastSync.map { $0.isoDay } ?? "manual"] as [String: Any] },
            "observacao": accounts.isEmpty ? "Nenhuma conta conectada ainda." : "Para cartões, o saldo é o valor da fatura em aberto.",
        ]
    }

    private func projection() throws -> [String: Any] {
        let all = try allTransactions()
        let m = Date().startOfMonth
        let txs = FinanceAnalytics.inMonth(all, m)
        let cal = Calendar.current
        let days = cal.range(of: .day, in: .month, for: m)?.count ?? 30
        let today = cal.component(.day, from: .now)
        let spent = FinanceAnalytics.spending(txs)
        let income = FinanceAnalytics.income(txs)
        let projected = FinanceAnalytics.projectedSpending(all, month: m) ?? spent
        let budgets = try allBudgets()
        let budgetStatus: [[String: Any]] = budgets.map { b in
            let used = FinanceAnalytics.spending(txs, category: b.category)
            return ["categoria": b.categoryRaw, "limite": r(b.limit), "gasto": r(used),
                    "restante": r(b.limit - used),
                    "percentual": b.limit > 0 ? Int((used / b.limit * 100).rounded()) : 0]
        }
        let totalBudget = budgets.reduce(0) { $0 + $1.limit }
        return [
            "dia_atual": today,
            "dias_no_mes": days,
            "dias_restantes": days - today,
            "gasto_ate_agora": r(spent),
            "receitas_ate_agora": r(income),
            "projecao_gastos_fim_do_mes": r(projected),
            "media_mensal_ultimos_3_meses": r(FinanceAnalytics.averageMonthlySpending(all, category: nil)),
            "orcamento_total": r(totalBudget),
            "pode_gastar_por_dia_ate_fim_do_mes": days - today > 0 && income > spent
                ? r((income - spent) / Double(days - today)) : 0,
            "orcamentos": budgetStatus,
        ]
    }

    private func history(_ input: [String: Any]) throws -> [String: Any] {
        let all = try allTransactions()
        let count = min(max(Int(number(input["meses"]) ?? 6), 1), 24)
        var category: SpendCategory?
        if let c = input["categoria"] as? String, !c.isEmpty {
            guard let cat = SpendCategory.from(c) else { throw notFound(c) }
            category = cat
        }
        let current = Date().startOfMonth
        let months: [[String: Any]] = (0..<count).reversed().map { i in
            let m = current.addingMonths(-i)
            let txs = FinanceAnalytics.inMonth(all, m)
            var item: [String: Any] = ["mes": m.monthKey,
                                       "receitas": r(FinanceAnalytics.income(txs)),
                                       "gastos": r(FinanceAnalytics.spending(txs))]
            if let category { item["gastos_categoria"] = r(FinanceAnalytics.spending(txs, category: category)) }
            return item
        }
        return ["meses": months, "categoria": category?.rawValue ?? "todas"]
    }

    private func addTransaction(_ input: [String: Any]) throws -> [String: Any] {
        guard let description = (input["descricao"] as? String)?.trimmed, !description.isEmpty,
              let value = number(input["valor"]), value != 0 else {
            throw ClaudeError(message: "Informe descrição e valor.")
        }
        let isIncome = (input["tipo"] as? String) == "receita"
        let amount = isIncome ? abs(value) : -abs(value)
        var category = Categorizer.categorize(description: description, amount: amount, providerCategory: nil)
        if let c = input["categoria"] as? String, !c.isEmpty {
            guard let cat = SpendCategory.from(c) else { throw notFound(c) }
            category = cat
        }
        let base = day(input["data"]) ?? Date()
        let date = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: base) ?? base
        let tx = FinanceTransaction(date: date, title: description, amount: amount, category: category)
        context.insert(tx)
        try context.save()
        NotificationService.checkBudgets(context: context)
        return ["ok": true, "transacao": dict(tx)]
    }

    private func setBudget(_ input: [String: Any]) throws -> [String: Any] {
        guard let c = input["categoria"] as? String, let category = SpendCategory.from(c) else {
            throw notFound((input["categoria"] as? String) ?? "")
        }
        let limit = number(input["limite"]) ?? 0
        let existing = try allBudgets().first { $0.categoryRaw == category.rawValue }
        if limit <= 0 {
            if let existing { context.delete(existing) }
            try context.save()
            return ["ok": true, "removido": category.rawValue]
        }
        if let existing { existing.limit = limit } else { context.insert(Budget(category: category, limit: limit)) }
        try context.save()
        return ["ok": true, "categoria": category.rawValue, "limite": r(limit)]
    }

    private func recategorize(_ input: [String: Any]) throws -> [String: Any] {
        guard let text = (input["texto"] as? String)?.trimmed, !text.isEmpty else {
            throw ClaudeError(message: "Informe o texto da descrição.")
        }
        guard let c = input["categoria"] as? String, let category = SpendCategory.from(c) else {
            throw notFound((input["categoria"] as? String) ?? "")
        }
        let q = text.normalizedForMatching
        let matches = try allTransactions().filter { $0.title.normalizedForMatching.contains(q) }
        for t in matches { t.category = category }
        if let first = matches.first { Categorizer.learn(description: first.title, category: category) }
        try context.save()
        return ["ok": true, "alteradas": matches.count, "categoria": category.rawValue]
    }

    // MARK: - Planejamento (contas fixas, metas, regras)

    private func bills(_ input: [String: Any]) throws -> [String: Any] {
        let bills = try context.fetch(FetchDescriptor<ScheduledBill>(sortBy: [SortDescriptor(\.dayOfMonth)]))
        let txs = try allTransactions()
        let days = min(max(Int(number(input["dias"]) ?? 30), 1), 60)
        func item(_ o: BillOccurrence) -> [String: Any] {
            var d: [String: Any] = ["nome": o.bill.name, "valor_previsto": r(o.bill.amount), "vencimento": o.dueDate.isoDay,
                                    "situacao": o.isPaid ? "paga" : (o.isOverdue ? "atrasada" : "a vencer"),
                                    "categoria": o.bill.categoryRaw]
            if let p = o.payment { d["pago_em"] = p.date.isoDay; d["valor_pago"] = r(abs(p.amount)) }
            if !o.isPaid { d["dias_ate_vencer"] = o.daysUntil }
            return d
        }
        let month = Planning.occurrences(bills, txs, month: Date()).filter { !$0.bill.isIncome }
        return [
            "total_contas": bills.count,
            "mes_atual": month.map(item),
            "total_previsto_mes": r(month.reduce(0) { $0 + $1.bill.amount }),
            "falta_pagar_mes": r(month.filter { !$0.isPaid }.reduce(0) { $0 + $1.bill.amount }),
            "proximos_vencimentos": Planning.upcoming(bills, txs, days: days).map(item),
            "observacao": bills.isEmpty ? "Nenhuma conta fixa cadastrada. Use listar_assinaturas para sugerir e criar_conta_fixa para cadastrar." : "",
        ]
    }

    private func createBill(_ input: [String: Any]) throws -> [String: Any] {
        guard let name = (input["nome"] as? String)?.trimmed, !name.isEmpty,
              let value = number(input["valor"]), value > 0,
              let day = number(input["dia"]).map({ Int($0) }), (1...31).contains(day) else {
            throw ClaudeError(message: "Informe nome, valor e dia (1 a 31).")
        }
        var category = Categorizer.categorize(description: name, amount: -value, providerCategory: nil)
        if let c = input["categoria"] as? String, !c.isEmpty {
            guard let cat = SpendCategory.from(c) else { throw notFound(c) }
            category = cat
        }
        let match = (input["texto_extrato"] as? String)?.trimmed
        let bill = ScheduledBill(name: name, amount: value, dayOfMonth: day, category: category,
                                 matchText: (match?.isEmpty == false ? match! : name.merchantKey),
                                 remindDaysBefore: Int(number(input["lembrete_dias"]) ?? 2))
        context.insert(bill)
        try context.save()
        let ctx = context
        Task { await Planning.rescheduleBillReminders(context: ctx) }
        return ["ok": true, "nome": name, "valor": r(value), "dia": day, "categoria": category.rawValue,
                "texto_extrato": bill.matchText]
    }

    private func goalDict(_ g: SavingsGoal) -> [String: Any] {
        var d: [String: Any] = ["nome": g.name, "emoji": g.emoji, "alvo": r(g.target), "guardado": r(g.saved),
                                "falta": r(Planning.remaining(g)),
                                "progresso_percentual": Int((Planning.progress(g) * 100).rounded())]
        if let deadline = g.deadline { d["prazo"] = deadline.monthKey }
        if let monthly = Planning.monthlyNeeded(g) { d["guardar_por_mes"] = r(monthly) }
        if let months = Planning.monthsLeft(g) { d["meses_restantes"] = months }
        return d
    }

    private func goals() throws -> [String: Any] {
        let goals = try context.fetch(FetchDescriptor<SavingsGoal>(sortBy: [SortDescriptor(\.createdAt)]))
        return ["metas": goals.map(goalDict),
                "total_guardado": r(goals.reduce(0) { $0 + $1.saved }),
                "guardar_por_mes_total": r(goals.compactMap { Planning.monthlyNeeded($0) }.reduce(0, +))]
    }

    private func createGoal(_ input: [String: Any]) throws -> [String: Any] {
        guard let name = (input["nome"] as? String)?.trimmed, !name.isEmpty,
              let target = number(input["valor_alvo"]), target > 0 else {
            throw ClaudeError(message: "Informe nome e valor_alvo.")
        }
        var deadline: Date?
        if let p = input["prazo"] as? String, !p.isEmpty {
            guard let d = Fmt.monthKeyFormatter.date(from: String(p.prefix(7))) else {
                throw ClaudeError(message: "Prazo deve ser AAAA-MM.")
            }
            deadline = d.endOfMonth.addingDays(-1)
        }
        let emoji = (input["emoji"] as? String)?.trimmed
        let goal = SavingsGoal(name: name, emoji: (emoji?.isEmpty == false ? String(emoji!.prefix(2)) : "🎯"),
                               target: target, saved: max(number(input["ja_guardado"]) ?? 0, 0), deadline: deadline)
        context.insert(goal)
        try context.save()
        return ["ok": true, "meta": goalDict(goal)]
    }

    private func contribute(_ input: [String: Any]) throws -> [String: Any] {
        guard let query = (input["meta"] as? String)?.folded.trimmed, !query.isEmpty,
              let value = number(input["valor"]), value != 0 else {
            throw ClaudeError(message: "Informe a meta e o valor.")
        }
        let goals = try context.fetch(FetchDescriptor<SavingsGoal>())
        guard let goal = goals.first(where: { $0.name.folded == query }) ?? goals.first(where: { $0.name.folded.contains(query) || query.contains($0.name.folded) }) else {
            throw ClaudeError(message: "Meta não encontrada. Metas existentes: " + goals.map(\.name).joined(separator: ", "))
        }
        goal.saved = max(goal.saved + value, 0)
        try context.save()
        return ["ok": true, "meta": goalDict(goal)]
    }

    private func createRule(_ input: [String: Any]) throws -> [String: Any] {
        guard let text = (input["contem"] as? String)?.trimmed, !text.isEmpty else {
            throw ClaudeError(message: "Informe o texto que a descrição deve conter.")
        }
        var category: SpendCategory?
        if let c = input["categoria"] as? String, !c.isEmpty {
            guard let cat = SpendCategory.from(c) else { throw notFound(c) }
            category = cat
        }
        let rename = ((input["renomear_para"] as? String) ?? "").trimmed
        let ignore = (input["ignorar"] as? Bool) ?? false
        guard !rename.isEmpty || category != nil || ignore else {
            throw ClaudeError(message: "A regra precisa de pelo menos uma ação: renomear_para, categoria ou ignorar.")
        }
        let rule = TransactionRule(matchText: text, minAmount: number(input["valor_min"]), maxAmount: number(input["valor_max"]),
                                   renameTo: rename, setCategory: category, markIgnored: ignore)
        context.insert(rule)
        try context.save()
        let applied = ((input["aplicar_existentes"] as? Bool) ?? true) ? RuleEngine.applyToExisting(rule, context: context) : 0
        return ["ok": true, "regra": rule.summary, "transacoes_alteradas": applied]
    }
}
