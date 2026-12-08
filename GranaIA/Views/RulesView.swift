import SwiftUI
import SwiftData

/// Regras automáticas (estilo "rules" do Actual) + categorias aprendidas.
struct RulesView: View {
    @Query(sort: \TransactionRule.createdAt) private var rules: [TransactionRule]
    @Environment(\.modelContext) private var context
    @State private var editing: TransactionRule?
    @State private var creating = false
    @State private var learned: [(key: String, category: SpendCategory)] = []

    var body: some View {
        List {
            Section {
                ForEach(rules) { rule in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "wand.and.stars")
                            .foregroundStyle(rule.isActive ? Color.accentColor : Color.secondary)
                            .frame(width: 24)
                            .padding(.top, 2)
                        Text(rule.summary)
                            .font(.subheadline)
                            .foregroundStyle(rule.isActive ? Color.primary : Color.secondary)
                        Spacer(minLength: 4)
                        Toggle("", isOn: Binding(get: { rule.isActive }, set: { rule.isActive = $0; try? context.save() }))
                            .labelsHidden()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { editing = rule }
                }
                .onDelete { offsets in
                    for i in offsets { context.delete(rules[i]) }
                    try? context.save()
                }
                Button { creating = true } label: { Label("Nova regra", systemImage: "plus") }
            } header: {
                Text("Regras")
            } footer: {
                Text("Valem para tudo que chega do Open Finance ou de extratos OFX, na ordem em que foram criadas. Ex.: “PAG*JOSEDASILVA” → renomear para “Feira do Zé” e categoria Mercado.")
            }

            if !learned.isEmpty {
                Section {
                    ForEach(learned, id: \.key) { item in
                        HStack {
                            CategoryIcon(category: item.category, size: 26)
                            Text(item.key).font(.subheadline)
                            Spacer()
                            Text(item.category.name).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets { Categorizer.forget(key: learned[i].key) }
                        loadLearned()
                    }
                } header: {
                    Text("Categorias aprendidas")
                } footer: {
                    Text("Criadas quando você muda a categoria de uma transação e escolhe aplicar às parecidas.")
                }
            }
        }
        .navigationTitle("Regras automáticas")
        .onAppear(perform: loadLearned)
        .sheet(item: $editing) { rule in RuleEditor(rule: rule) }
        .sheet(isPresented: $creating) { RuleEditor(rule: nil) }
    }

    private func loadLearned() {
        learned = Categorizer.learnedRules()
            .compactMap { key, raw in SpendCategory(rawValue: raw).map { (key: key, category: $0) } }
            .sorted { $0.key < $1.key }
    }
}

struct RuleEditor: View {
    let rule: TransactionRule?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var transactions: [FinanceTransaction]

    @State private var matchText: String
    @State private var minText: String
    @State private var maxText: String
    @State private var renameTo: String
    @State private var category: SpendCategory?
    @State private var markIgnored: Bool
    @State private var applyExisting = true
    @State private var result: String?

    init(rule: TransactionRule?) {
        self.rule = rule
        _matchText = State(initialValue: rule?.matchText ?? "")
        _minText = State(initialValue: rule?.minAmount.map(Fmt.amountText) ?? "")
        _maxText = State(initialValue: rule?.maxAmount.map(Fmt.amountText) ?? "")
        _renameTo = State(initialValue: rule?.renameTo ?? "")
        _category = State(initialValue: rule?.setCategory)
        _markIgnored = State(initialValue: rule?.markIgnored ?? false)
    }

    private var matching: [FinanceTransaction] {
        let key = matchText.normalizedForMatching
        guard !key.isEmpty else { return [] }
        let minAmount = Fmt.parseAmount(minText)
        let maxAmount = Fmt.parseAmount(maxText)
        return transactions.filter {
            guard $0.title.normalizedForMatching.contains(key) else { return false }
            let value = abs($0.amount)
            if let minAmount, value < minAmount { return false }
            if let maxAmount, value > maxAmount { return false }
            return true
        }
        .sorted { $0.date > $1.date }
    }

    private var hasAction: Bool { !renameTo.trimmed.isEmpty || category != nil || markIgnored }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("A descrição contém… (ex.: uber trip)", text: $matchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    HStack {
                        TextField("Valor mín.", text: $minText).keyboardType(.decimalPad)
                        Text("até").foregroundStyle(.secondary)
                        TextField("Valor máx.", text: $maxText).keyboardType(.decimalPad)
                    }
                } header: {
                    Text("Se")
                } footer: {
                    Text("Faixa de valor é opcional. Maiúsculas e acentos não importam.")
                }

                Section("Então") {
                    TextField("Renomear para (opcional)", text: $renameTo)
                    Picker("Categoria", selection: $category) {
                        Text("Não mudar").tag(SpendCategory?.none)
                        ForEach(SpendCategory.allCases) { c in
                            Label(c.name, systemImage: c.icon).tag(SpendCategory?.some(c))
                        }
                    }
                    Toggle("Ignorar nos relatórios", isOn: $markIgnored)
                }

                Section {
                    Toggle("Aplicar às transações que já existem", isOn: $applyExisting)
                    ForEach(matching.prefix(5)) { t in
                        HStack {
                            Text(t.title).font(.caption).lineLimit(1)
                            Spacer()
                            Text(Fmt.brl(t.amount)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Prévia: \(matching.count) transação(ões)")
                }

                if let rule {
                    Section {
                        Button("Apagar regra", role: .destructive) {
                            context.delete(rule)
                            try? context.save()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(rule == nil ? "Nova regra" : "Regra")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", action: save)
                        .disabled(matchText.trimmed.isEmpty || !hasAction)
                }
            }
        }
    }

    private func save() {
        let item = rule ?? {
            let new = TransactionRule(matchText: matchText)
            context.insert(new)
            return new
        }()
        item.matchText = matchText.trimmed
        item.minAmount = Fmt.parseAmount(minText)
        item.maxAmount = Fmt.parseAmount(maxText)
        item.renameTo = renameTo.trimmed
        item.setCategory = category
        item.markIgnored = markIgnored
        try? context.save()
        if applyExisting { RuleEngine.applyToExisting(item, context: context) }
        dismiss()
    }
}
