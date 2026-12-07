import SwiftUI
import SwiftData

struct TransactionsView: View {
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Environment(\.modelContext) private var context
    @State private var search = ""
    @State private var month = Date().startOfMonth
    @State private var allPeriods = false
    @State private var categoryFilter: SpendCategory?
    @State private var typeFilter = 0 // 0 todas, 1 gastos, 2 receitas
    @State private var editing: FinanceTransaction?
    @State private var showingNew = false

    private var filtered: [FinanceTransaction] {
        var list = allPeriods ? transactions : transactions.filter { $0.date >= month.startOfMonth && $0.date < month.endOfMonth }
        if let categoryFilter { list = list.filter { $0.category == categoryFilter } }
        if typeFilter == 1 { list = list.filter { $0.amount < 0 } }
        if typeFilter == 2 { list = list.filter { $0.amount > 0 } }
        let q = search.trimmed
        if !q.isEmpty {
            let key = q.normalizedForMatching
            list = list.filter {
                $0.title.normalizedForMatching.contains(key) || $0.notes.folded.contains(q.folded) ||
                $0.category.name.folded.contains(q.folded)
            }
        }
        return list
    }

    private var grouped: [(day: Date, items: [FinanceTransaction])] {
        let cal = Calendar.current
        return Dictionary(grouping: filtered) { cal.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }
            .map { (day: $0.key, items: $0.value) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if allPeriods {
                        Text("Todo o período").font(.headline).frame(maxWidth: .infinity)
                    } else {
                        MonthSwitcher(month: $month)
                    }
                    let list = filtered
                    HStack {
                        StatView(title: "Entradas", value: list.filter { $0.amount > 0 && !$0.isIgnored }.reduce(0) { $0 + $1.amount },
                                 icon: "arrow.down.circle.fill", color: .green)
                        StatView(title: "Saídas", value: list.filter { $0.amount < 0 && !$0.isIgnored }.reduce(0) { $0 - $1.amount },
                                 icon: "arrow.up.circle.fill", color: .red)
                    }
                }

                ForEach(grouped, id: \.day) { group in
                    Section {
                        ForEach(group.items) { tx in
                            Button { editing = tx } label: { TransactionRow(transaction: tx) }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        context.delete(tx)
                                        try? context.save()
                                    } label: { Label("Apagar", systemImage: "trash") }
                                }
                                .swipeActions(edge: .leading) {
                                    Button {
                                        tx.isIgnored.toggle()
                                        try? context.save()
                                    } label: {
                                        Label(tx.isIgnored ? "Considerar" : "Ignorar",
                                              systemImage: tx.isIgnored ? "eye" : "eye.slash")
                                    }
                                    .tint(.gray)
                                }
                        }
                    } header: {
                        HStack {
                            Text(Fmt.dayTitle(group.day))
                            Spacer()
                            let dayTotal = group.items.filter { !$0.isIgnored }.reduce(0) { $0 + $1.amount }
                            Text(Fmt.brl(dayTotal)).monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle("Transações")
            .searchable(text: $search, prompt: "Buscar descrição, categoria…")
            .overlay {
                if filtered.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "Nenhuma transação" : "Nada encontrado",
                                           systemImage: "tray",
                                           description: Text(search.isEmpty ? "Toque em + para registrar um gasto." : "Tente outro termo."))
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Toggle("Todo o período", isOn: $allPeriods)
                        Picker("Tipo", selection: $typeFilter) {
                            Text("Todas").tag(0)
                            Text("Só gastos").tag(1)
                            Text("Só receitas").tag(2)
                        }
                        Picker("Categoria", selection: $categoryFilter) {
                            Text("Todas as categorias").tag(SpendCategory?.none)
                            ForEach(SpendCategory.allCases) { c in
                                Label(c.name, systemImage: c.icon).tag(SpendCategory?.some(c))
                            }
                        }
                    } label: {
                        Image(systemName: (categoryFilter != nil || typeFilter != 0 || allPeriods)
                              ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingNew = true } label: { Image(systemName: "plus.circle.fill") }
                }
            }
            .sheet(item: $editing) { tx in TransactionFormView(transaction: tx) }
            .sheet(isPresented: $showingNew) { TransactionFormView(transaction: nil) }
        }
    }
}

struct TransactionFormView: View {
    let transaction: FinanceTransaction?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title: String
    @State private var amountText: String
    @State private var isExpense: Bool
    @State private var category: SpendCategory
    @State private var date: Date
    @State private var notes: String
    @State private var isIgnored: Bool
    @State private var applyToSimilar = true
    @State private var userPickedCategory = false
    @State private var confirmDelete = false

    init(transaction: FinanceTransaction?) {
        self.transaction = transaction
        _title = State(initialValue: transaction?.title ?? "")
        _amountText = State(initialValue: transaction.map { Fmt.amountText(abs($0.amount)) } ?? "")
        _isExpense = State(initialValue: (transaction?.amount ?? -1) < 0)
        _category = State(initialValue: transaction?.category ?? .outros)
        _date = State(initialValue: transaction?.date ?? .now)
        _notes = State(initialValue: transaction?.notes ?? "")
        _isIgnored = State(initialValue: transaction?.isIgnored ?? false)
    }

    private var amount: Double? { Fmt.parseAmount(amountText) }
    private var categoryChanged: Bool { transaction != nil && transaction?.category != category }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tipo", selection: $isExpense) {
                        Text("Gasto").tag(true)
                        Text("Receita").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    HStack {
                        Text("R$").foregroundStyle(.secondary)
                        TextField("0,00", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.title2.monospacedDigit())
                    }
                    TextField("Descrição (ex.: Almoço)", text: $title)
                        .textInputAutocapitalization(.sentences)
                }

                Section {
                    Picker("Categoria", selection: Binding(get: { category }, set: { category = $0; userPickedCategory = true })) {
                        ForEach(SpendCategory.allCases) { c in
                            Label(c.name, systemImage: c.icon).tag(c)
                        }
                    }
                    DatePicker("Data", selection: $date, displayedComponents: .date)
                    TextField("Observações", text: $notes, axis: .vertical)
                        .lineLimit(1...4)
                }

                if let transaction {
                    Section {
                        Toggle("Ignorar nos relatórios", isOn: $isIgnored)
                        if categoryChanged {
                            Toggle("Aplicar a transações parecidas", isOn: $applyToSimilar)
                        }
                    } footer: {
                        if categoryChanged && applyToSimilar {
                            Text("Todas as transações de \"\(transaction.title.merchantKey)\" passam a ser \(category.name), inclusive as futuras.")
                        }
                    }
                    Section {
                        Button("Apagar transação", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(transaction == nil ? "Nova transação" : "Editar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", action: save)
                        .disabled(title.trimmed.isEmpty || (amount ?? 0) <= 0)
                }
            }
            .onChange(of: title) { _, newValue in
                guard transaction == nil, !userPickedCategory else { return }
                category = Categorizer.categorize(description: newValue, amount: isExpense ? -1 : 1, providerCategory: nil)
            }
            .confirmationDialog("Apagar esta transação?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Apagar", role: .destructive) {
                    if let transaction { context.delete(transaction) }
                    try? context.save()
                    dismiss()
                }
            }
        }
    }

    private func save() {
        guard let value = amount, value > 0 else { return }
        let signed = isExpense ? -value : value
        if let transaction {
            if categoryChanged && applyToSimilar {
                let key = transaction.title.merchantKey
                if !key.isEmpty {
                    let all = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
                    for t in all where t.title.merchantKey == key { t.category = category }
                    Categorizer.learn(description: transaction.title, category: category)
                }
            }
            transaction.title = title.trimmed
            transaction.amount = signed
            transaction.category = category
            transaction.date = date
            transaction.notes = notes
            transaction.isIgnored = isIgnored
        } else {
            context.insert(FinanceTransaction(date: date, title: title.trimmed, amount: signed,
                                              category: category, notes: notes))
        }
        try? context.save()
        NotificationService.checkBudgets(context: context)
        dismiss()
    }
}
