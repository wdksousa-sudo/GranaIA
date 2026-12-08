import SwiftUI
import SwiftData
import Charts

struct DashboardView: View {
    var openChat: () -> Void

    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query(sort: \BankAccount.name) private var accounts: [BankAccount]
    @Query private var budgets: [Budget]
    @Query(sort: \ScheduledBill.dayOfMonth) private var bills: [ScheduledBill]
    @Query(sort: \SavingsGoal.createdAt) private var goals: [SavingsGoal]
    @EnvironmentObject private var sync: SyncService
    @EnvironmentObject private var assistant: FinanceAssistant
    @Environment(\.modelContext) private var context
    @AppStorage(PrefKey.userName) private var userName = ""
    @State private var month = Date().startOfMonth

    private var monthTx: [FinanceTransaction] { FinanceAnalytics.inMonth(transactions, month) }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        let base = hour < 12 ? "Bom dia" : (hour < 18 ? "Boa tarde" : "Boa noite")
        let first = userName.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? base : "\(base), \(first)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if transactions.isEmpty {
                        emptyState
                    } else {
                        MonthSwitcher(month: $month)
                        summaryCard
                        if !bills.isEmpty { billsCard }
                        if !goals.isEmpty { goalsCard }
                        if !accounts.isEmpty { accountsCard }
                        categoriesCard
                        dailyCard
                        insightsCard
                        subscriptionsCard
                    }
                    askCard
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(greeting)
            .refreshable { await sync.sync(context: context) }
            .toolbar {
                if sync.isSyncing {
                    ToolbarItem(placement: .topBarTrailing) { ProgressView() }
                }
            }
        }
    }

    // MARK: Cartões

    private var emptyState: some View {
        Card {
            Image(systemName: "building.columns.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.accentColor)
            Text("Conecte suas finanças")
                .font(.title3.bold())
            Text("Conecte seus bancos via Open Finance (Meu Pluggy), importe um extrato OFX em Ajustes, ou explore com dados de exemplo.")
                .foregroundStyle(.secondary)
            Button {
                SampleData.load(into: context)
            } label: {
                Label("Usar dados de exemplo", systemImage: "wand.and.stars")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.top, 8)
    }

    private var summaryCard: some View {
        let income = FinanceAnalytics.income(monthTx)
        let spent = FinanceAnalytics.spending(monthTx)
        let result = income - spent
        let projection = FinanceAnalytics.projectedSpending(transactions, month: month)

        return Card {
            Text("Resultado do mês")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(Fmt.brl(result))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(result >= 0 ? Color.primary : Color.red)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            HStack {
                StatView(title: "Receitas", value: income, icon: "arrow.down.circle.fill", color: .green)
                StatView(title: "Gastos", value: spent, icon: "arrow.up.circle.fill", color: .red)
            }
            if let projection {
                Label("Projeção de gastos no mês: \(Fmt.brl(projection))", systemImage: "chart.line.uptrend.xyaxis")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var billsCard: some View {
        let upcoming = Planning.upcoming(bills, transactions, days: 15)
        let monthItems = Planning.occurrences(bills, transactions, month: Date()).filter { !$0.bill.isIncome }
        let paidCount = monthItems.filter(\.isPaid).count

        return Card {
            CardHeader(title: "Próximos vencimentos", icon: "calendar.badge.clock")
            if upcoming.isEmpty {
                Label("Nada vencendo nos próximos 15 dias.", systemImage: "checkmark.seal.fill")
                    .font(.subheadline)
                    .foregroundStyle(.green)
            } else {
                ForEach(upcoming.prefix(4)) { occurrence in
                    BillRow(occurrence: occurrence)
                }
            }
            Text("\(paidCount) de \(monthItems.count) contas do mês já pagas")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var goalsCard: some View {
        Card {
            CardHeader(title: "Metas", icon: "target")
            ForEach(goals.prefix(3)) { goal in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(goal.emoji) \(goal.name)").font(.subheadline.weight(.medium)).lineLimit(1)
                        Spacer()
                        Text("\(Int((Planning.progress(goal) * 100).rounded()))%")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    GoalProgressBar(progress: Planning.progress(goal))
                    Text(Planning.goalStatus(goal)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var accountsCard: some View {
        let available = accounts.filter { !$0.isCreditCard }.reduce(0) { $0 + $1.balance }
        let cards = accounts.filter { $0.isCreditCard }.reduce(0) { $0 + $1.balance }

        return Card {
            CardHeader(title: "Contas", icon: "building.columns")
            HStack {
                StatView(title: "Saldo em contas", value: available, icon: "banknote", color: .accentColor)
                if cards != 0 {
                    StatView(title: "Faturas de cartão", value: cards, icon: "creditcard", color: .orange)
                }
            }
            ForEach(accounts) { account in
                HStack {
                    Image(systemName: account.isCreditCard ? "creditcard.fill" : "building.columns.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 22)
                    Text(account.displayName).font(.subheadline).lineLimit(1)
                    Spacer()
                    Text(Fmt.brl(account.balance)).font(.subheadline.monospacedDigit())
                }
            }
            if let last = SyncService.lastSync {
                Text("Atualizado \(last.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var categoriesCard: some View {
        let totals = FinanceAnalytics.byCategory(monthTx)
        let spent = totals.reduce(0) { $0 + $1.total }

        return Card {
            CardHeader(title: "Para onde foi o dinheiro", icon: "chart.pie")
            if totals.isEmpty {
                Text("Sem gastos neste mês.").foregroundStyle(.secondary)
            } else {
                ZStack {
                    Chart(totals) { item in
                        SectorMark(angle: .value("Total", item.total), innerRadius: .ratio(0.62), angularInset: 1.5)
                            .foregroundStyle(item.category.color)
                            .cornerRadius(4)
                    }
                    .frame(height: 210)
                    VStack(spacing: 2) {
                        Text("Gastos").font(.caption).foregroundStyle(.secondary)
                        Text(Fmt.brl(spent)).font(.headline.monospacedDigit())
                    }
                }
                ForEach(totals.prefix(6)) { item in
                    let budget = budgets.first { $0.categoryRaw == item.category.rawValue }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            CategoryIcon(category: item.category, size: 28)
                            Text(item.category.name).font(.subheadline)
                            Spacer()
                            Text(Fmt.brl(item.total)).font(.subheadline.monospacedDigit().weight(.medium))
                            Text("\(Int((item.total / spent * 100).rounded()))%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 36, alignment: .trailing)
                        }
                        if let budget {
                            BudgetProgress(spent: item.total, limit: budget.limit)
                            Text("Orçamento: \(Fmt.brl(budget.limit))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var dailyCard: some View {
        let days = FinanceAnalytics.daily(monthTx, month: month)
        let average = days.isEmpty ? 0 : days.reduce(0) { $0 + $1.total } / Double(days.count)

        return Card {
            CardHeader(title: "Gastos por dia", icon: "chart.bar")
            Chart {
                ForEach(days) { day in
                    BarMark(x: .value("Dia", day.day, unit: .day), y: .value("Gasto", day.total))
                        .foregroundStyle(Color.accentColor.gradient)
                        .cornerRadius(3)
                }
                if average > 0 {
                    RuleMark(y: .value("Média", average))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(.secondary)
                        .annotation(position: .top, alignment: .trailing) {
                            Text("média \(Fmt.brl(average))").font(.caption2).foregroundStyle(.secondary)
                        }
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                    AxisValueLabel(format: .dateTime.day())
                }
            }
            .frame(height: 160)
        }
    }

    private var insightsCard: some View {
        let insights = FinanceAnalytics.insights(transactions, month: month, budgets: budgets)

        return Card {
            CardHeader(title: "Grana percebeu", icon: "sparkles")
            if insights.isEmpty {
                Text("Tudo tranquilo por aqui. 👌").foregroundStyle(.secondary)
            }
            ForEach(insights) { insight in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: insight.icon)
                        .foregroundStyle(insight.isWarning ? Color.orange : Color.accentColor)
                        .frame(width: 22)
                    Text(insight.text).font(.subheadline)
                }
            }
        }
    }

    private var subscriptionsCard: some View {
        let recurring = FinanceAnalytics.recurringCharges(transactions)
        let total = recurring.reduce(0) { $0 + $1.averageAmount }

        return NavigationLink {
            SubscriptionsView()
        } label: {
            Card {
                HStack {
                    Image(systemName: "repeat.circle.fill")
                        .font(.title)
                        .foregroundStyle(.teal)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Assinaturas e recorrentes").font(.headline)
                        Text("\(recurring.count) detectadas · \(Fmt.brl(total))/mês")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var askCard: some View {
        Card {
            CardHeader(title: "Pergunte ao Grana", icon: "bubble.left.and.text.bubble.right")
            ForEach(["O que vence esta semana?", "Tenho alguma assinatura esquecida?", "Como estão minhas metas?"], id: \.self) { question in
                Button {
                    openChat()
                    Task { await assistant.send(question, context: context) }
                } label: {
                    HStack {
                        Text(question).font(.subheadline).multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "arrow.up.circle.fill").foregroundStyle(Color.accentColor)
                    }
                    .padding(12)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct SubscriptionsView: View {
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]

    var body: some View {
        let items = FinanceAnalytics.recurringCharges(transactions)
        let monthly = items.reduce(0) { $0 + $1.averageAmount }

        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Total mensal").font(.subheadline).foregroundStyle(.secondary)
                    Text(Fmt.brl(monthly)).font(.system(size: 32, weight: .bold, design: .rounded))
                    Text("\(Fmt.brl(monthly * 12)) por ano").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            Section {
                ForEach(items) { item in
                    HStack(spacing: 12) {
                        CategoryIcon(category: item.category)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).lineLimit(1)
                            Text("Próxima ~\(Fmt.dayMonth(item.nextDate)) · \(item.occurrences)x em 4 meses")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Fmt.brl(item.averageAmount)).font(.body.monospacedDigit())
                    }
                }
            } header: {
                Text("Cobranças recorrentes")
            } footer: {
                Text("Detectadas automaticamente: mesmo estabelecimento, valor parecido, cerca de uma vez por mês. Não reconhece alguma? Pergunte ao Grana como cancelar.")
            }
        }
        .navigationTitle("Assinaturas")
        .overlay {
            if items.isEmpty {
                ContentUnavailableView("Nenhuma recorrência", systemImage: "repeat",
                                       description: Text("Quando houver cobranças mensais repetidas, elas aparecem aqui."))
            }
        }
    }
}
