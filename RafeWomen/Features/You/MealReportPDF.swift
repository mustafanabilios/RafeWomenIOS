import SwiftUI
import SwiftData
import CoreGraphics
import UIKit

@MainActor
enum MealReportPDF {
    private static let pageSize = CGSize(width: 595, height: 842)

    static func fileURL(meals: [Meal], name: String) -> URL? {
        let calendar = Calendar.current
        let entries = meals
            .filter { !$0.isPantryTemplate }
            .sorted { $0.createdAt < $1.createdAt }
            .map { meal in
                MealReportEntry(
                    id: meal.id,
                    date: meal.createdAt,
                    type: meal.mealType.title,
                    iconName: meal.mealType.iconName,
                    title: meal.title,
                    detail: meal.notes?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                        ? meal.notes!.trimmingCharacters(in: .whitespacesAndNewlines)
                        : "No saved detail",
                    calories: meal.calories,
                    protein: meal.proteinGrams,
                    carbohydrates: meal.carbohydrateGrams,
                    fat: meal.fatGrams
                )
            }
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
        let dayBlocks = grouped.keys.sorted().flatMap { date -> [MealReportDay] in
            let dayEntries = (grouped[date] ?? []).sorted { $0.date < $1.date }
            return stride(from: 0, to: dayEntries.count, by: 16).map { start in
                MealReportDay(date: date, meals: Array(dayEntries[start..<min(start + 16, dayEntries.count)]))
            }
        }
        let pages = paginate(dayBlocks)
        let report = MealReportSummary(name: name, entries: entries, calendar: calendar)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rafe-report.pdf")
        try? FileManager.default.removeItem(at: url)

        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else { return nil }
        for (index, days) in pages.enumerated() {
            context.beginPDFPage(nil)
            let page = MealReportPDFPage(
                summary: report,
                days: days,
                pageNumber: index + 1,
                pageCount: pages.count,
                isFirstPage: index == 0
            )
            let renderer = ImageRenderer(content: page)
            renderer.scale = 1
            renderer.isOpaque = true
            renderer.proposedSize = ProposedViewSize(width: pageSize.width, height: pageSize.height)
            renderer.render { _, draw in draw(context) }
            context.endPDFPage()
        }
        context.closePDF()
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private static func paginate(_ days: [MealReportDay]) -> [[MealReportDay]] {
        var pages: [[MealReportDay]] = [[]]
        var used: CGFloat = 0
        var capacity: CGFloat = 540

        for day in days {
            let firstDayInset: CGFloat = pages[0].isEmpty && pages.count == 1 ? 15 : 14
            let gap: CGFloat = pages[pages.count - 1].isEmpty ? firstDayInset : 10
            if !pages[pages.count - 1].isEmpty && used + gap + day.height > capacity {
                pages.append([])
                used = 0
                capacity = 700
            } else if pages.count == 1 && pages[0].isEmpty && day.height + gap > capacity {
                pages.append([])
                used = 0
                capacity = 700
            }

            let pageGap: CGFloat = pages[pages.count - 1].isEmpty ? 14 : 10
            pages[pages.count - 1].append(day)
            used += pageGap + day.height
        }
        return pages
    }
}

private struct MealReportEntry: Identifiable {
    let id: UUID
    let date: Date
    let type: String
    let iconName: String
    let title: String
    let detail: String
    let calories: Double
    let protein: Double
    let carbohydrates: Double
    let fat: Double
}

private struct MealReportDay: Identifiable {
    let date: Date
    let meals: [MealReportEntry]
    var id: String { "\(date.timeIntervalSince1970)-\(meals.first?.id.uuidString ?? "empty")" }
    var height: CGFloat { 26 + CGFloat(meals.count) * 30 }
    var calories: Double { meals.reduce(0) { $0 + $1.calories } }
}

private struct MealReportSummary {
    let name: String
    let entries: [MealReportEntry]
    let calendar: Calendar

    var loggedDays: Int {
        Set(entries.map { calendar.startOfDay(for: $0.date) }).count
    }
    var totalCalories: Double { entries.reduce(0) { $0 + $1.calories } }
    var averageCalories: Double { loggedDays == 0 ? 0 : totalCalories / Double(loggedDays) }
    var averageProtein: Double {
        entries.isEmpty ? 0 : entries.reduce(0) { $0 + $1.protein } / Double(entries.count)
    }
    var dateRange: String {
        guard let first = entries.first?.date, let last = entries.last?.date else { return "No meals logged yet" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        if calendar.isDate(first, inSameDayAs: last) { return formatter.string(from: first) }
        return "\(formatter.string(from: first)) – \(formatter.string(from: last))"
    }
}

private struct MealReportPDFPage: View {
    let summary: MealReportSummary
    let days: [MealReportDay]
    let pageNumber: Int
    let pageCount: Int
    let isFirstPage: Bool

    private let paper = Color(red: 0.99, green: 0.98, blue: 0.955)
    private let ink = Color(red: 0.13, green: 0.22, blue: 0.18)
    private let moss = Color(red: 0.24, green: 0.42, blue: 0.34)
    private let muted = Color(red: 0.40, green: 0.45, blue: 0.41)
    private let rule = Color(red: 0.84, green: 0.84, blue: 0.78)
    private let alternate = Color(red: 0.95, green: 0.95, blue: 0.91)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            pageHeader
            if isFirstPage {
                opening
                summaryCells
                    .padding(.bottom, 15)
            }
            if days.isEmpty {
                Text("Your logged meals will gather here.")
                    .font(.themeSerif(size: 11, weight: .medium).italic())
                    .foregroundStyle(muted)
                    .padding(.top, 20)
            } else {
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    daySection(day)
                        .padding(.top, index == 0 ? 14 : 10)
                }
            }
            Spacer(minLength: 8)
            footer
        }
        .padding(.horizontal, 40)
        .padding(.top, 32)
        .padding(.bottom, 24)
        .frame(width: 595, height: 842, alignment: .topLeading)
        .background(paper)
        .environment(\.colorScheme, .light)
    }

    private var pageHeader: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle().fill(moss)
                Image(systemName: "leaf")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(paper)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("RAFE")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .tracking(2.2)
                    .foregroundStyle(ink)
                Text(isFirstPage ? "A personal meal report" : "Meal report · continued")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(muted)
            }
            Spacer()
            Text("\(pageNumber) / \(pageCount)")
                .font(.system(size: 9, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(muted)
        }
        .frame(height: 34)
        .overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 0.7) }
    }

    private var opening: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Your meals, thoughtfully gathered.")
                .font(.themeSerif(size: 25, weight: .bold))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            Text("Prepared for \(summary.name.isEmpty ? "you" : summary.name)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(moss)
            Text(summary.dateRange)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(muted)
        }
        .padding(.top, 17)
        .padding(.bottom, 14)
    }

    private var summaryCells: some View {
        HStack(spacing: 8) {
            summaryCell(value: "\(summary.entries.count)", label: "MEALS")
            summaryCell(value: "\(summary.loggedDays)", label: "LOGGED DAYS")
            summaryCell(value: summary.entries.isEmpty ? "—" : "\(summary.averageCalories.formatted(.number.precision(.fractionLength(0)))) kcal",
                        label: "AVG. DAILY ENERGY")
            summaryCell(value: summary.entries.isEmpty ? "—" : "\(summary.averageProtein.formatted(.number.precision(.fractionLength(0)))) g",
                        label: "AVG. PROTEIN")
        }
        .frame(height: 58)
    }

    private func summaryCell(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.themeSerif(size: 13, weight: .bold))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(label)
                .font(.system(size: 6.4, weight: .bold, design: .rounded))
                .tracking(0.45)
                .foregroundStyle(muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .frame(height: 58)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(rule.opacity(0.65), lineWidth: 0.6))
    }

    private func daySection(_ day: MealReportDay) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year()))
                    .font(.themeSerif(size: 9.2, weight: .bold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                Spacer(minLength: 3)
                Text("\(day.meals.count) · \(day.calories.formatted(.number.precision(.fractionLength(0)))) kcal")
                    .font(.system(size: 7.6, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(moss)
                    .lineLimit(1)
            }
            .padding(.horizontal, 2)
            .frame(height: 26)
            ForEach(Array(day.meals.enumerated()), id: \.element.id) { index, meal in
                mealRow(meal, alternateFill: index.isMultiple(of: 2))
            }
        }
    }

    private func mealRow(_ meal: MealReportEntry, alternateFill: Bool) -> some View {
        HStack(spacing: 7) {
            Image(systemName: meal.iconName)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(moss)
                .frame(width: 13)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(meal.title.isEmpty ? meal.type : meal.title)
                        .font(.system(size: 8.7, weight: .semibold))
                        .foregroundStyle(ink)
                        .lineLimit(1)
                    Text("· \(meal.type.lowercased())")
                        .font(.system(size: 7, weight: .medium))
                        .foregroundStyle(muted)
                        .lineLimit(1)
                }
                Text(meal.detail)
                    .font(.system(size: 7.1, weight: .regular))
                    .foregroundStyle(muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 3)
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(meal.calories.formatted(.number.precision(.fractionLength(0)))) kcal")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(ink)
                    .lineLimit(1)
                Text("P \(meal.protein.formatted(.number.precision(.fractionLength(0)))) · C \(meal.carbohydrates.formatted(.number.precision(.fractionLength(0)))) · F \(meal.fat.formatted(.number.precision(.fractionLength(0)))) g")
                    .font(.system(size: 6.4, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .frame(width: 133, alignment: .trailing)
        }
        .padding(.horizontal, 7)
        .frame(height: 30)
        .background(alternateFill ? alternate : Color.white.opacity(0.55),
                    in: RoundedRectangle(cornerRadius: 4))
    }

    private var footer: some View {
        HStack {
            Text("Prepared locally · Nothing leaves this device.")
            Spacer()
            Text("RAFE  ·  \(pageNumber) / \(pageCount)")
                .fontWeight(.bold)
        }
        .font(.system(size: 7.5, weight: .medium, design: .rounded))
        .foregroundStyle(muted)
        .padding(.top, 7)
        .overlay(alignment: .top) { Rectangle().fill(rule).frame(height: 0.7) }
    }
}
