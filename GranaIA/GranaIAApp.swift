import SwiftUI
import SwiftData
import UserNotifications

@main
struct GranaIAApp: App {
    @StateObject private var lock = AppLock()
    @StateObject private var sync = SyncService()
    @StateObject private var assistant = FinanceAssistant()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(lock)
                .environmentObject(sync)
                .environmentObject(assistant)
        }
        .modelContainer(for: [BankAccount.self, FinanceTransaction.self, Budget.self, ChatEntry.self,
                             ScheduledBill.self, SavingsGoal.self, TransactionRule.self])
    }
}

struct RootView: View {
    @AppStorage(PrefKey.didOnboard) private var didOnboard = false
    @AppStorage(PrefKey.lockEnabled) private var lockEnabled = false
    @EnvironmentObject private var lock: AppLock
    @EnvironmentObject private var sync: SyncService
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @State private var tab = UserDefaults.standard.integer(forKey: "uiTab")

    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                DashboardView(openChat: { tab = 2 })
                    .tabItem { Label("Início", systemImage: "house.fill") }
                    .tag(0)
                TransactionsView()
                    .tabItem { Label("Transações", systemImage: "list.bullet.rectangle.fill") }
                    .tag(1)
                ChatView()
                    .tabItem { Label("Grana IA", systemImage: "sparkles") }
                    .tag(2)
                PlanView()
                    .tabItem { Label("Planejar", systemImage: "calendar.badge.checkmark") }
                    .tag(3)
                SettingsView()
                    .tabItem { Label("Ajustes", systemImage: "gearshape.fill") }
                    .tag(4)
            }

            if lockEnabled && lock.isLocked {
                LockView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: lock.isLocked)
        .fullScreenCover(isPresented: Binding(get: { !didOnboard }, set: { if !$0 { didOnboard = true } })) {
            OnboardingView()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                lock.lockIfEnabled()
            case .active:
                Task {
                    await sync.syncIfStale(context: context)
                    await Planning.rescheduleBillReminders(context: context)
                }
            default:
                break
            }
        }
        .task {
            applyTestArguments()
            if lockEnabled && lock.isLocked { await lock.unlock() }
        }
    }

    /// Para testes automáticos no simulador: `-uiDemo YES` pula a apresentação e carrega dados de exemplo;
    /// `-uiTab N` abre direto na aba N.
    private func applyTestArguments() {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "uiDemo") {
            didOnboard = true
            let count = (try? context.fetchCount(FetchDescriptor<FinanceTransaction>())) ?? 0
            if count == 0 { SampleData.load(into: context) }
        }
        if defaults.object(forKey: "uiTab") != nil {
            tab = defaults.integer(forKey: "uiTab")
        }
    }
}

struct LockView: View {
    @EnvironmentObject private var lock: AppLock

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 52))
                .foregroundStyle(Color.accentColor)
            Text("Grana IA bloqueado")
                .font(.title2.bold())
            Text("Suas finanças ficam protegidas.")
                .foregroundStyle(.secondary)
            Button {
                Task { await lock.unlock() }
            } label: {
                Label("Desbloquear com \(lock.biometryName)", systemImage: "faceid")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 40)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThickMaterial)
    }
}
