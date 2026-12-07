import SwiftUI
import UIKit

struct Card<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct CardHeader: View {
    let title: String
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).foregroundStyle(Color.accentColor) }
            Text(title).font(.headline)
            Spacer()
        }
    }
}

struct CategoryIcon: View {
    let category: SpendCategory
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: category.icon)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(category.color.gradient, in: Circle())
    }
}

struct TransactionRow: View {
    let transaction: FinanceTransaction

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: transaction.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.title)
                    .font(.body)
                    .lineLimit(1)
                Text("\(transaction.category.name) · \(transaction.accountName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(Fmt.brl(transaction.amount))
                .font(.body.monospacedDigit().weight(.medium))
                .foregroundStyle(transaction.amount > 0 ? Color.green : Color.primary)
                .strikethrough(transaction.isIgnored)
        }
        .opacity(transaction.isIgnored ? 0.5 : 1)
        .contentShape(Rectangle())
    }
}

struct BudgetProgress: View {
    let spent: Double
    let limit: Double

    private var ratio: Double { limit > 0 ? spent / limit : 0 }
    private var color: Color { ratio >= 1 ? .red : (ratio >= 0.8 ? .orange : .green) }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill))
                Capsule().fill(color.gradient).frame(width: max(6, geo.size.width * min(ratio, 1)))
            }
        }
        .frame(height: 8)
    }
}

struct MonthSwitcher: View {
    @Binding var month: Date

    var body: some View {
        HStack {
            Button {
                withAnimation { month = month.addingMonths(-1).startOfMonth }
            } label: {
                Image(systemName: "chevron.left").padding(8)
            }
            Spacer()
            Text(Fmt.monthTitle(month)).font(.headline)
            Spacer()
            Button {
                withAnimation { month = month.addingMonths(1).startOfMonth }
            } label: {
                Image(systemName: "chevron.right").padding(8)
            }
            .disabled(month.startOfMonth >= Date().startOfMonth)
        }
        .buttonStyle(.borderless)
    }
}

struct StatView: View {
    let title: String
    let value: Double
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(color).font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(Fmt.brl(value)).font(.subheadline.weight(.semibold).monospacedDigit())
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Folha de compartilhamento do iOS.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct ShareFile: Identifiable {
    let id = UUID()
    let url: URL
}
