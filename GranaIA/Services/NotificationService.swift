import Foundation
import SwiftData
import UserNotifications

/// Mostra as notificações mesmo com o app aberto.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

enum NotificationService {
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// Avisa uma vez por mês quando um orçamento passa de 80% e de 100%.
    @MainActor
    static func checkBudgets(context: ModelContext) {
        guard UserDefaults.standard.bool(forKey: PrefKey.notificationsEnabled) else { return }
        let budgets = (try? context.fetch(FetchDescriptor<Budget>())) ?? []
        let all = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        let txs = FinanceAnalytics.inMonth(all, Date())
        let month = Date().monthKey

        for budget in budgets where budget.limit > 0 {
            let spent = FinanceAnalytics.spending(txs, category: budget.category)
            let ratio = spent / budget.limit
            let threshold = ratio >= 1 ? 100 : (ratio >= 0.8 ? 80 : 0)
            guard threshold > 0 else { continue }
            let key = "alert-\(budget.categoryRaw)-\(month)-\(threshold)"
            guard !UserDefaults.standard.bool(forKey: key) else { continue }
            UserDefaults.standard.set(true, forKey: key)

            let title = threshold == 100 ? "Orçamento estourado" : "Atenção ao orçamento"
            let body = threshold == 100
                ? "Você passou do limite de \(budget.category.name): \(Fmt.brl(spent)) de \(Fmt.brl(budget.limit))."
                : "Você já usou \(Int((ratio * 100).rounded()))% do orçamento de \(budget.category.name) este mês."
            post(id: key, title: title, body: body)
        }
    }

    /// Lembrete semanal (domingo, 19h) para revisar a semana com a IA.
    static func scheduleWeeklySummary(_ enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["weekly-summary"])
        guard enabled else { return }
        let content = UNMutableNotificationContent()
        content.title = "Sua semana financeira 💸"
        content.body = "Abra o Grana IA e pergunte: \"como foi minha semana?\""
        content.sound = .default
        var components = DateComponents()
        components.weekday = 1
        components.hour = 19
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        center.add(UNNotificationRequest(identifier: "weekly-summary", content: content, trigger: trigger))
    }
}
