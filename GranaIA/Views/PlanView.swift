import SwiftUI
import SwiftData

/// Aba "Planejar": orçamentos, contas fixas e metas.
struct PlanView: View {
    @State private var section: Int

    init() {
        // -uiPlan N (testes automáticos) abre direto numa seção
        _section = State(initialValue: min(max(UserDefaults.standard.integer(forKey: "uiPlan"), 0), 2))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Seção", selection: $section) {
                    Text("Orçamentos").tag(0)
                    Text("Contas fixas").tag(1)
                    Text("Metas").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)

                switch section {
                case 1: BillsView()
                case 2: GoalsView()
                default: BudgetsView()
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Planejar")
        }
    }
}

// MARK: - Contas fixas

struct BillsView: View {
    @Query(sort: \ScheduledBill.dayOfMonth) private var bills: [ScheduledBill]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Environment(\.modelContext) private var context
    @State private var editing: ScheduledBill?
    @State private var creating: BillDraft?

    var body: some View {
        let occurrences = Planning.occurrences(bills, transactions, month: Date())
        let expenses = occurrences.filter { !$0.bill.isIncome }
        let total = expenses.reduce(0) { $0 + $1.bill.amount }
        let paid = expenses.filter(\.isPaid).reduce(0) { $0 + abs($1.payment?.amount ?? 0) }
        let pending = expenses.filter { !$0.isPaid }.reduce(0) { $0 + $1.bill.amount }
        let existingKeys = Set(bills.map { $0.matchText.normalizedForMatching })
        let suggestions = FinanceAnalytics.recurringCharges(transactions)
            .filter { charge in !existingKeys.contains(where: { !$0.isEmpty && charge.id.contains($0) || $0.contains(charge.id) }) }

        List {
            if !bills.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Contas de \(Fmt.monthTitle(Date()).lowercased())").font(.subheadline).foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline) {
                            Text(Fmt.brl(pending)).font(.system(size: 30, weight: .bold, design: .rounded))
                            Text("a pagar").foregroundStyle(.secondary)
                        }
                        BudgetProgress(spent: paid, limit: max(total, 1))
                        Text("\(Fmt.brl(paid)) já pagos de \(Fmt.brl(total)) previstos.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("Este mês") {
                    ForEach(occurrences) { occurrence in
                        Button { editing = occurrence.bill } label: { BillRow(occurrence: occurrence) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button(role: .destructive) {
                                    context.delete(occurrence.bill)
                                    try? context.save()
                                } label: { Label("Apagar", systemImage: "trash") }
                            }
                    }
                }
            }

            if !suggestions.isEmpty {
                Section {
                    ForEach(suggestions.prefix(8)) { charge in
                        HStack(spacing: 12) {
                            CategoryIcon(category: charge.category, size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(charge.name).lineLimit(1)
                                Text("~\(Fmt.brl(charge.averageAmount)) todo dia \(Calendar.current.component(.day, from: charge.lastDate))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                creating = BillDraft(name: charge.name, amount: charge.averageAmount,
                                                     day: Calendar.current.component(.day, from: charge.lastDate),
                                                     category: charge.category, matchText: charge.id)
                            } label: {
                                Image(systemName: "plus.circle.fill").font(.title3)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                } header: {
                    Text("Encontrei estas cobranças mensais")
                } footer: {
                    Text("Transforme em conta fixa para acompanhar o vencimento e receber lembrete.")
                }
            }

            Section {
                Button { creating = BillDraft() } label: {
                    Label("Nova conta fixa", systemImage: "plus")
                }
            } footer: {
                Text("O app marca a conta como paga sozinho quando encontra no extrato uma transação com o texto indicado e valor parecido (até 25% de diferença), perto do vencimento.")
            }
        }
        .overlay {
            if bills.isEmpty && suggestions.isEmpty {
                ContentUnavailableView("Nenhuma conta fixa", systemImage: "calendar.badge.clock",
                                       description: Text("Cadastre aluguel, luz, internet… para saber o que vence e o que já foi pago."))
            }
        }
        .sheet(item: $editing) { bill in BillEditor(bill: bill, draft: nil) }
        .sheet(item: $creating) { draft in BillEditor(bill: nil, draft: draft) }
    }
}

struct BillRow: View {
    let occurrence: BillOccurrence

    private var statusColor: Color {
        if occurrence.isPaid { return .green }
        if occurrence.isOverdue { return .red }
        return occurrence.daysUntil <= 3 ? .orange : .secondary
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                CategoryIcon(category: occurrence.bill.category)
                Image(systemName: occurrence.isPaid ? "checkmark.circle.fill" : (occurrence.isOverdue ? "exclamationmark.circle.fill" : "clock.fill"))
                    .font(.caption)
                    .foregroundStyle(statusColor)
                    .background(Circle().fill(Color(.systemBackground)))
                    .offset(x: 4, y: 4)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(occurrence.bill.name).lineLimit(1)
                Text(occurrence.statusText).font(.caption).foregroundStyle(statusColor)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.brl(occurrence.payment.map { abs($0.amount) } ?? occurrence.bill.amount))
                    .font(.body.monospacedDigit())
                Text("dia \(occurrence.bill.dayOfMonth)").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

struct BillDraft: Identifiable {
    let id = UUID()
    var name = ""
    var amount = 0.0
    var day = 10
    var category: SpendCategory = .contas
    var matchText = ""
}

struct BillEditor: View {
    let bill: ScheduledBill?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var transactions: [FinanceTransaction]

    @State private var name: String
    @State private var amountText: String
    @State private var day: Int
    @State private var category: SpendCategory
    @State private var matchText: String
    @State private var isIncome: Bool
    @State private var remind: Int
    @State private var isActive: Bool

    init(bill: ScheduledBill?, draft: BillDraft?) {
        self.bill = bill
        let d = draft ?? BillDraft()
        _name = State(initialValue: bill?.name ?? d.name)
        _amountText = State(initialValue: Fmt.amountText(bill?.amount ?? d.amount))
        _day = State(initialValue: bill?.dayOfMonth ?? d.day)
        _category = State(initialValue: bill?.category ?? d.category)
        _matchText = State(initialValue: bill?.matchText ?? (d.matchText.isEmpty ? d.name.merchantKey : d.matchText))
        _isIncome = State(initialValue: bill?.isIncome ?? false)
        _remind = State(initialValue: bill?.remindDaysBefore ?? 2)
        _isActive = State(initialValue: bill?.isActive ?? true)
    }

    private var matchCount: Int {
        let key = matchText.normalizedForMatching
        guard !key.isEmpty else { return 0 }
        return transactions.filter { $0.title.normalizedForMatching.contains(key) }.count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome (ex.: Aluguel)", text: $name)
                    HStack {
                        Text("R$").foregroundStyle(.secondary)
                        TextField("Valor", text: $amountText).keyboardType(.decimalPad)
                    }
                    Picker("Vence todo dia", selection: $day) {
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Picker("Categoria", selection: $category) {
                        ForEach(SpendCategory.allCases) { c in Label(c.name, systemImage: c.icon).tag(c) }
                    }
                    Toggle("É uma receita (ex.: salário)", isOn: $isIncome)
                }
                Section {
                    TextField("Texto no extrato (ex.: enel)", text: $matchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Como reconhecer o pagamento")
                } footer: {
                    Text(matchText.trimmed.isEmpty ? "Sem texto, a conta nunca é marcada como paga automaticamente."
                         : "\(matchCount) transação(ões) do seu histórico contêm esse texto.")
                }
                Section {
                    Picker("Lembrete", selection: $remind) {
                        Text("Sem lembrete").tag(0)
                        Text("1 dia antes").tag(1)
                        Text("2 dias antes").tag(2)
                        Text("3 dias antes").tag(3)
                        Text("5 dias antes").tag(5)
                        Text("7 dias antes").tag(7)
                    }
                    Toggle("Ativa", isOn: $isActive)
                } footer: {
                    Text("Os lembretes precisam das notificações ligadas em Ajustes.")
                }
                if let bill {
                    Section {
                        Button("Apagar conta fixa", role: .destructive) {
                            context.delete(bill)
                            try? context.save()
                            Task { await Planning.rescheduleBillReminders(context: context) }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(bill == nil ? "Nova conta fixa" : "Conta fixa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", action: save)
                        .disabled(name.trimmed.isEmpty || (Fmt.parseAmount(amountText) ?? 0) <= 0)
                }
            }
        }
    }

    private func save() {
        guard let amount = Fmt.parseAmount(amountText), amount > 0 else { return }
        let target = bill ?? {
            let new = ScheduledBill(name: name, amount: amount, dayOfMonth: day, category: category, matchText: matchText)
            context.insert(new)
            return new
        }()
        target.name = name.trimmed
        target.amount = amount
        target.dayOfMonth = day
        target.category = category
        target.matchText = matchText.trimmed
        target.isIncome = isIncome
        target.remindDaysBefore = remind
        target.isActive = isActive
        try? context.save()
        Task { await Planning.rescheduleBillReminders(context: context) }
        dismiss()
    }
}

// MARK: - Metas

struct GoalsView: View {
    @Query(sort: \SavingsGoal.createdAt) private var goals: [SavingsGoal]
    @State private var editing: SavingsGoal?
    @State private var creating = false
    @State private var contributing: SavingsGoal?

    var body: some View {
        let monthly = goals.compactMap { Planning.monthlyNeeded($0) }.reduce(0, +)
        let savedTotal = goals.reduce(0) { $0 + $1.saved }

        List {
            if !goals.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Total guardado").font(.subheadline).foregroundStyle(.secondary)
                        Text(Fmt.brl(savedTotal)).font(.system(size: 30, weight: .bold, design: .rounded))
                        if monthly > 0 {
                            Text("Para cumprir os prazos, guarde \(Fmt.brl(monthly)) por mês.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("Suas metas") {
                    ForEach(goals) { goal in
                        GoalRow(goal: goal, onContribute: { contributing = goal })
                            .contentShape(Rectangle())
                            .onTapGesture { editing = goal }
                    }
                }
            }
            Section {
                Button { creating = true } label: { Label("Nova meta", systemImage: "plus") }
            } footer: {
                Text("Ex.: reserva de emergência, viagem, troca de celular. Dica: diga ao Grana “guardei R$ 300 na meta da viagem”.")
            }
        }
        .overlay {
            if goals.isEmpty {
                ContentUnavailableView("Nenhuma meta ainda", systemImage: "target",
                                       description: Text("Defina quanto quer juntar e até quando. O app calcula quanto guardar por mês."))
            }
        }
        .sheet(item: $editing) { goal in GoalEditor(goal: goal) }
        .sheet(isPresented: $creating) { GoalEditor(goal: nil) }
        .sheet(item: $contributing) { goal in
            ContributionSheet(goal: goal).presentationDetents([.height(320)])
        }
    }
}

struct GoalRow: View {
    let goal: SavingsGoal
    var onContribute: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(goal.emoji.isEmpty ? "🎯" : goal.emoji).font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.name).font(.headline).lineLimit(1)
                    Text("\(Fmt.brl(goal.saved)) de \(Fmt.brl(goal.target))")
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onContribute) {
                    Label("Guardar", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
            }
            GoalProgressBar(progress: Planning.progress(goal))
            Text(Planning.goalStatus(goal)).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct GoalProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill))
                Capsule().fill(Color.accentColor.gradient).frame(width: max(6, geo.size.width * progress))
            }
        }
        .frame(height: 8)
    }
}

struct GoalEditor: View {
    let goal: SavingsGoal?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name: String
    @State private var emoji: String
    @State private var targetText: String
    @State private var savedText: String
    @State private var hasDeadline: Bool
    @State private var deadline: Date

    init(goal: SavingsGoal?) {
        self.goal = goal
        _name = State(initialValue: goal?.name ?? "")
        _emoji = State(initialValue: goal?.emoji ?? "🎯")
        _targetText = State(initialValue: goal.map { Fmt.amountText($0.target) } ?? "")
        _savedText = State(initialValue: goal.map { Fmt.amountText($0.saved) } ?? "")
        _hasDeadline = State(initialValue: goal?.deadline != nil || goal == nil)
        _deadline = State(initialValue: goal?.deadline ?? Date().addingMonths(12))
    }

    private var preview: String? {
        guard let target = Fmt.parseAmount(targetText), target > 0, hasDeadline else { return nil }
        let saved = Fmt.parseAmount(savedText) ?? 0
        let months = max((Calendar.current.dateComponents([.month], from: Date().startOfMonth, to: deadline.startOfMonth).month ?? 0) + 1, 1)
        let monthly = max(target - saved, 0) / Double(months)
        return "Guardando \(Fmt.brl(monthly)) por mês, você chega lá em \(months) mês(es)."
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("🎯", text: $emoji)
                            .frame(width: 44)
                            .font(.title2)
                            .multilineTextAlignment(.center)
                        TextField("Nome (ex.: Viagem)", text: $name)
                    }
                    HStack {
                        Text("Meta R$").foregroundStyle(.secondary)
                        TextField("0,00", text: $targetText).keyboardType(.decimalPad)
                    }
                    HStack {
                        Text("Já guardado R$").foregroundStyle(.secondary)
                        TextField("0,00", text: $savedText).keyboardType(.decimalPad)
                    }
                }
                Section {
                    Toggle("Tem prazo", isOn: $hasDeadline)
                    if hasDeadline {
                        DatePicker("Até", selection: $deadline, in: Date()..., displayedComponents: .date)
                    }
                } footer: {
                    if let preview { Text(preview) }
                }
                if let goal {
                    Section {
                        Button("Apagar meta", role: .destructive) {
                            context.delete(goal)
                            try? context.save()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(goal == nil ? "Nova meta" : "Meta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", action: save)
                        .disabled(name.trimmed.isEmpty || (Fmt.parseAmount(targetText) ?? 0) <= 0)
                }
            }
        }
    }

    private func save() {
        guard let target = Fmt.parseAmount(targetText), target > 0 else { return }
        let saved = Fmt.parseAmount(savedText) ?? 0
        let item = goal ?? {
            let new = SavingsGoal(name: name, target: target)
            context.insert(new)
            return new
        }()
        item.name = name.trimmed
        item.emoji = String(emoji.trimmed.prefix(2))
        item.target = target
        item.saved = max(saved, 0)
        item.deadline = hasDeadline ? deadline : nil
        try? context.save()
        dismiss()
    }
}

struct ContributionSheet: View {
    let goal: SavingsGoal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var amountText = ""
    @State private var withdraw = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Tipo", selection: $withdraw) {
                    Text("Guardar").tag(false)
                    Text("Retirar").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                HStack {
                    Text("R$").foregroundStyle(.secondary)
                    TextField("0,00", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.title2.monospacedDigit())
                }
            }
            .navigationTitle("\(goal.emoji) \(goal.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Confirmar") {
                        guard let value = Fmt.parseAmount(amountText), value > 0 else { return }
                        goal.saved = max(goal.saved + (withdraw ? -value : value), 0)
                        try? context.save()
                        dismiss()
                    }
                    .disabled((Fmt.parseAmount(amountText) ?? 0) <= 0)
                }
            }
        }
    }
}
