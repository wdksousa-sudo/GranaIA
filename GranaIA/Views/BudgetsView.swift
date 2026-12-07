import SwiftUI
import SwiftData

struct BudgetsView: View {
    @Query(sort: \Budget.categoryRaw) private var budgets: [Budget]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Environment(\.modelContext) private var context
    @State private var editing: SpendCategory?

    private var monthTx: [FinanceTransaction] { FinanceAnalytics.inMonth(transactions, Date()) }

    var body: some View {
        NavigationStack {
            List {
                let txs = monthTx
                let totalLimit = budgets.reduce(0) { $0 + $1.limit }
                let totalSpent = budgets.reduce(0) { $0 + FinanceAnalytics.spending(txs, category: $1.category) }

                if !budgets.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(Fmt.monthTitle(Date())).font(.subheadline).foregroundStyle(.secondary)
                            HStack(alignment: .firstTextBaseline) {
                                Text(Fmt.brl(totalSpent)).font(.system(size: 30, weight: .bold, design: .rounded))
                                Text("de \(Fmt.brl(totalLimit))").foregroundStyle(.secondary)
                            }
                            BudgetProgress(spent: totalSpent, limit: totalLimit)
                            Text(totalSpent <= totalLimit
                                 ? "Restam \(Fmt.brl(totalLimit - totalSpent)) dentro dos orçamentos."
                                 : "Você passou \(Fmt.brl(totalSpent - totalLimit)) do total planejado.")
                                .font(.footnote)
                                .foregroundStyle(totalSpent <= totalLimit ? Color.secondary : Color.red)
                        }
                        .padding(.vertical, 4)
                    }

                    Section("Seus orçamentos") {
                        ForEach(budgets) { budget in
                            let spent = FinanceAnalytics.spending(txs, category: budget.category)
                            Button { editing = budget.category } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        CategoryIcon(category: budget.category, size: 30)
                                        Text(budget.category.name)
                                        Spacer()
                                        Text("\(Fmt.brl(spent)) / \(Fmt.brl(budget.limit))")
                                            .font(.subheadline.monospacedDigit())
                                            .foregroundStyle(spent > budget.limit ? Color.red : Color.secondary)
                                    }
                                    BudgetProgress(spent: spent, limit: budget.limit)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            for i in offsets { context.delete(budgets[i]) }
                            try? context.save()
                        }
                    }
                }

                Section {
                    let used = Set(budgets.map(\.categoryRaw))
                    ForEach(SpendCategory.expenseCases.filter { !used.contains($0.rawValue) }) { category in
                        let spent = FinanceAnalytics.spending(txs, category: category)
                        Button { editing = category } label: {
                            HStack {
                                CategoryIcon(category: category, size: 30)
                                Text(category.name)
                                Spacer()
                                if spent > 0 {
                                    Text(Fmt.brl(spent)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                                }
                                Image(systemName: "plus.circle").foregroundStyle(Color.accentColor)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text(budgets.isEmpty ? "Crie seu primeiro orçamento" : "Sem orçamento")
                } footer: {
                    Text("Você recebe um aviso ao chegar em 80% e ao passar de 100% (ative as notificações em Ajustes). Dica: peça ao Grana \"monte um orçamento para mim\".")
                }
            }
            .navigationTitle("Orçamentos")
            .sheet(item: $editing) { category in
                BudgetEditor(category: category,
                             suggestion: FinanceAnalytics.averageMonthlySpending(transactions, category: category))
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

struct BudgetEditor: View {
    let category: SpendCategory
    let suggestion: Double

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var budgets: [Budget]
    @State private var text = ""

    private var existing: Budget? { budgets.first { $0.categoryRaw == category.rawValue } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        CategoryIcon(category: category)
                        Text(category.name).font(.headline)
                    }
                }
                Section {
                    HStack {
                        Text("R$").foregroundStyle(.secondary)
                        TextField("Limite mensal", text: $text)
                            .keyboardType(.decimalPad)
                            .font(.title3.monospacedDigit())
                    }
                } footer: {
                    if suggestion > 0 {
                        Text("Sua média nos últimos 3 meses foi \(Fmt.brl(suggestion)).")
                    }
                }
                if suggestion > 0 {
                    Section("Sugestões") {
                        Button("Manter a média (\(Fmt.brl(suggestion.rounded())))") { text = Fmt.amountText(suggestion.rounded()) }
                        Button("Economizar 10% (\(Fmt.brl((suggestion * 0.9).rounded())))") { text = Fmt.amountText((suggestion * 0.9).rounded()) }
                        Button("Economizar 20% (\(Fmt.brl((suggestion * 0.8).rounded())))") { text = Fmt.amountText((suggestion * 0.8).rounded()) }
                    }
                }
                if let existing {
                    Section {
                        Button("Remover orçamento", role: .destructive) {
                            context.delete(existing)
                            try? context.save()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Orçamento mensal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        guard let value = Fmt.parseAmount(text), value > 0 else { return }
                        if let existing { existing.limit = value } else { context.insert(Budget(category: category, limit: value)) }
                        try? context.save()
                        NotificationService.checkBudgets(context: context)
                        dismiss()
                    }
                    .disabled((Fmt.parseAmount(text) ?? 0) <= 0)
                }
            }
            .onAppear {
                if let existing { text = Fmt.amountText(existing.limit) }
            }
        }
    }
}
