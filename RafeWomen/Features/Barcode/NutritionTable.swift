//
//  NutritionTable.swift
//  RafeWomen
//
//  Rows, columns and the sum that has to add up. See NutritionLabelParser.
//

import Foundation

struct NutritionTable {

    // MARK: - Parts

    /// A row's name and where it stands.
    private struct Label {
        let row: TableRow
        let line: TableLine
        let isArabic: Bool
        var y: Double { line.y }
    }

    /// A box of numbers that names nothing itself.
    private struct Cell {
        let numbers: [PrintedNumber]
        let line: TableLine
        let x: Double

        /// Only calories or kilojoules: it holds the energy row in place.
        var isEnergy: Bool { numbers.allSatisfy { $0.unit == .kcal || $0.unit == .kilojoules } }

        /// The same value is often printed twice, in two scripts, and one of
        /// them may have lost its point.
        var value: PrintedNumber? {
            let plain = numbers.filter { $0.unit != .kcal && $0.unit != .kilojoules }
            for number in plain {
                for twin in plain where twin.id != number.id && twin.hasPoint && number.value > 0 {
                    if abs(number.value - 10 * twin.value) < 0.01 { return twin }
                }
            }
            let inGrams = plain.filter { $0.unit == .grams }
            let good = inGrams.isEmpty ? plain : inGrams
            return good.first(where: \.hasPoint) ?? good.first
        }
    }

    private struct Energy {
        enum Kind { case kcal, kilojoules, unknown }

        let number: PrintedNumber
        let x: Double
        let kind: Kind
    }

    /// What a heading says the numbers are for.
    private enum Amount { case hundred, serving, unknown }

    private struct Heading {
        let amount: Amount
        let x: Double
    }

    /// One way to read one column.
    private struct Column {
        var values: [TableRow: PrintedNumber]
        let x: Double
        let isInline: Bool
        /// How badly the numbers stand beside their rows, 0 for perfectly.
        let cost: Double
        /// 0 for the first number of each line, 1 for the second.
        var rank = 0
        var energy: [Energy] = []
        var amount = Amount.unknown

        func isSamePlace(as other: Column) -> Bool {
            !isInline && !other.isInline && abs(x - other.x) < 1e-6
        }
    }

    private struct Reading {
        var score = -Double.infinity
        var kcal: Double?
        var values: [TableRow: Double] = [:]
        var mended: Set<TableRow> = []
        var workedOut: TableRow?
        var addsUp = false
        var column: Column?
        var amount = Amount.unknown
    }

    private static let macros: [TableRow] = [.protein, .carbs, .fat]

    private let lines: [TableLine]
    private var labels: [Label] = []
    private var cells: [Cell] = []
    private var energies: [Energy] = []
    /// For each row, the numbers printed on its own line, top line first.
    private var inline: [TableRow: [(y: Double, numbers: [PrintedNumber])]] = [:]
    private var headings: [Heading] = []
    private var servingGrams: Double?

    private var saysHundred: Bool { headings.contains { $0.amount == .hundred } }
    private var saysServing: Bool { headings.contains { $0.amount == .serving } }

    init(lines: [TableLine]) {
        self.lines = lines
        sortOut()
        readHeadings()
        servingGrams = readServing()
    }

    // MARK: - Sorting the page out

    private mutating func sortOut() {
        for line in lines where !line.isNoise {
            let text = line.text
            let headingRanges = TableText.hundred.all(in: text).map(\.range)
                + TableText.perAmount.all(in: text).map { $0.range(at: 1) }
            var numbers = line.numbers.filter { number in
                // A heading's own numbers, percentages, milligrams and the
                // day's reference (2000 kcal, 8400 kJ) are no food.
                !headingRanges.contains { NSIntersectionRange($0, number.range).length > 0 }
                    && number.unit != .percent && number.unit != .milligrams
                    && ![2000, 8400, 8700].contains(number.value)
            }
            let namesFood = line.names.contains { $0.row != .other }
            if line.namesServing, !namesFood {
                numbers = numbers.filter { $0.unit == .kcal || $0.unit == .kilojoules }
            }
            for name in line.names {
                labels.append(Label(row: name.row, line: line,
                                    isArabic: (0x0621...0x064A).contains(text.character(at: name.range.location))))
            }
            guard !numbers.isEmpty else { continue }
            if line.names.isEmpty {
                addCells(numbers, of: line)
            } else {
                addInline(numbers, of: line)
            }
        }
        for row in inline.keys { inline[row]?.sort { $0.y < $1.y } }
    }

    /// "Total fat 8 g": each number belongs to the name before it.
    private mutating func addInline(_ numbers: [PrintedNumber], of line: TableLine) {
        var owned: [Int: [PrintedNumber]] = [:]
        for number in numbers {
            if let owner = line.names.lastIndex(where: { $0.range.location < number.range.location }) {
                owned[owner, default: []].append(number)
            }
        }
        // "8 g fat": or right before the first name.
        for number in numbers where number.range.location <= line.names[0].range.location {
            if owned[0] == nil, line.names[0].range.location - NSMaxRange(number.range) <= 8 { owned[0] = [number] }
        }
        for (owner, numbers) in owned.sorted(by: { $0.key < $1.key }) {
            let row = line.names[owner].row
            if row == .other { continue }
            if row == .energy {
                energies += numbers.compactMap { Self.energy($0, x: $0.x, named: line.text) }
            } else {
                inline[row, default: []].append((line.y, numbers.filter { $0.unit != .kcal && $0.unit != .kilojoules }))
                energies += numbers.filter { $0.unit == .kcal || $0.unit == .kilojoules }
                    .compactMap { Self.energy($0, x: $0.x, named: line.text) }
            }
        }
    }

    private mutating func addCells(_ numbers: [PrintedNumber], of line: TableLine) {
        let ofEnergy = numbers.filter { $0.unit == .kcal || $0.unit == .kilojoules }
        let others = numbers.filter { $0.unit != .kcal && $0.unit != .kilojoules }
        let middle = (line.left + line.right) / 2
        energies += ofEnergy.compactMap { Self.energy($0, x: $0.x, named: line.text) }
        guard let first = others.first else {
            if !ofEnergy.isEmpty { cells.append(Cell(numbers: ofEnergy, line: line, x: middle)) }
            return
        }
        guard TableText.lettersBesideNumbers(in: line.text) <= 6 else { return }
        // Two numbers far apart in one box are two columns.
        var groups = [[first]]
        for number in others.dropFirst() {
            if !line.isArabic, let last = groups.last?.last, abs(number.x - last.x) > 5 * line.height {
                groups.append([number])
            } else {
                groups[groups.count - 1].append(number)
            }
        }
        for group in groups {
            let x = groups.count == 1 ? middle : group.reduce(0) { $0 + $1.x } / Double(group.count)
            cells.append(Cell(numbers: group, line: line, x: x))
        }
    }

    private static func energy(_ number: PrintedNumber, x: Double, named text: NSString) -> Energy? {
        switch number.unit {
        case .kcal: return Energy(number: number, x: x, kind: .kcal)
        case .kilojoules: return Energy(number: number, x: x, kind: .kilojoules)
        case .grams, .millilitres: return nil
        default:
            let (kilojoules, kcal) = (TableText.kilojoules.matches(text), TableText.kcal.matches(text))
            return Energy(number: number, x: x, kind: kilojoules == kcal ? .unknown : kcal ? .kcal : .kilojoules)
        }
    }

    // MARK: - Headings

    private mutating func readHeadings() {
        for line in lines {
            var found = false
            for match in TableText.hundred.all(in: line.text) {
                headings.append(Heading(amount: .hundred, x: line.place(of: match.range)))
                found = true
            }
            for match in TableText.perAmount.all(in: line.text)
            where Double(line.text.substring(with: match.range(at: 1))) != 100 {
                headings.append(Heading(amount: .serving, x: line.place(of: match.range)))
                found = true
            }
            if found, line.text.length < 14 { continue }
            for match in TableText.serving.all(in: line.text) {
                headings.append(Heading(amount: .serving, x: line.place(of: match.range)))
            }
        }
    }

    /// The weight of one serving, on the line that names it, beside it or
    /// right under it.
    private func readServing() -> Double? {
        func grams(_ match: NSTextCheckingResult, in text: NSString) -> Double? {
            guard let value = Double(text.substring(with: match.range(at: 1))), (1...1000).contains(value) else { return nil }
            return value
        }
        var nearest: (isUnder: Bool, distance: Double, grams: Double)?
        for line in lines where line.namesServing {
            let hundreds = TableText.hundred.all(in: line.text).map(\.range)
            for match in TableText.amount.all(in: line.text)
            where !hundreds.contains(where: { NSLocationInRange(match.range.location, $0) }) {
                if let value = grams(match, in: line.text) { return value }
            }
            for other in lines
            where other.index != line.index && other.names.isEmpty && !TableText.hundred.matches(other.text) {
                guard let match = TableText.amount.first(in: other.text),
                      let value = grams(match, in: other.text) else { continue }
                let down = other.y - line.y
                let height = max(line.height, other.height)
                let isBeside = abs(down) <= 0.7 * height
                let isUnder = down > 0 && down <= 2.4 * height && other.left < line.right && other.right > line.left
                guard isBeside || isUnder else { continue }
                if let held = nearest,
                   (held.isUnder ? 1 : 0, held.distance) <= (isBeside ? 0 : 1, abs(down)) { continue }
                nearest = (!isBeside, abs(down), value)
            }
        }
        return nearest?.grams
    }

    // MARK: - Columns

    private func columnsOfCells() -> [[Cell]] {
        var columns: [[Cell]] = []
        for cell in cells.sorted(by: { $0.x < $1.x }) {
            if let last = columns.last?.last, cell.x - last.x <= 1.3 * max(cell.line.height, last.line.height) {
                columns[columns.count - 1].append(cell)
            } else {
                columns.append([cell])
            }
        }
        return columns.map { $0.sorted { $0.line.y < $1.line.y } }
    }

    /// Which row each number of a column belongs to. The column may sit a
    /// little higher, lower or wider than the words, so every small warp is
    /// tried and the closest few are kept for the calories to choose from.
    private func fits(_ column: [Cell]) -> [Column] {
        let heights = column.map(\.line.height).sorted()
        let height = heights[heights.count / 2]
        let x = column.reduce(0) { $0 + $1.x } / Double(column.count)
        var sets = [labels]
        for isArabic in [false, true] {
            let part = labels.filter { $0.isArabic == isArabic }
            if part.count >= 3, part.count < labels.count { sets.append(part) }
        }

        var order: [[Int]] = []
        var found: [[Int]: Column] = [:]
        for rows in sets {
            guard let top = rows.map(\.y).min(), let bottom = rows.map(\.y).max() else { continue }
            let used = column.filter { ($0.line.y >= top - 2 * height) && ($0.line.y <= bottom + 2 * height) }
            guard !used.isEmpty else { continue }
            let middle = used.reduce(0) { $0 + $1.line.y } / Double(used.count)
            let energyRows = rows.indices.filter { rows[$0].row == .energy }
            for stretch in -4...4 where used.count >= 4 || stretch == 0 {
                for shift in -5...5 {
                    let down = Double(shift) * 0.25 * height
                    let wider = Double(stretch) * 0.02
                    var cost = 0.0
                    var owners: [(cell: Cell, row: Label, distance: Double)] = []
                    for cell in used {
                        let y = cell.line.y + down + wider * (cell.line.y - middle)
                        let candidates = cell.isEnergy ? energyRows : Array(rows.indices)
                        guard let nearest = candidates.min(by: { abs(y - rows[$0].y) < abs(y - rows[$1].y) }) else {
                            cost += 0.4
                            continue
                        }
                        let distance = abs(y - rows[nearest].y) / height
                        cost += (cell.isEnergy ? 0.5 : 1) * min(0.8, distance)
                        if !cell.isEnergy, distance <= 0.75 { owners.append((cell, rows[nearest], distance)) }
                    }
                    cost = cost / Double(used.count)
                        + 0.0125 * Double(abs(shift)) * (used.count > 3 ? 1 : 3)
                        + 0.4 * abs(wider)
                    let read = makeColumn(from: owners, x: x, cost: cost)
                    let key = (Self.macros + [.fiber]).map { read.values[$0]?.id ?? -1 } + read.energy.map(\.number.id)
                    if let held = found[key] {
                        if cost < held.cost { found[key] = read }
                    } else {
                        found[key] = read
                        order.append(key)
                    }
                }
            }
        }
        let ranked = order.enumerated()
            .compactMap { index, key in found[key].map { (index, $0) } }
            .sorted { ($0.1.cost, $0.0) < ($1.1.cost, $1.0) }
            .map(\.1)
        guard let best = ranked.first else { return [] }
        return Array(ranked.prefix { $0.cost <= best.cost + 0.25 }.prefix(8))
    }

    private func makeColumn(from owners: [(cell: Cell, row: Label, distance: Double)], x: Double, cost: Double) -> Column {
        var byRow: [TableRow: [(distance: Double, cell: Cell, number: PrintedNumber, y: Double)]] = [:]
        var energy: [Energy] = []
        for (cell, label, distance) in owners {
            guard let number = cell.value, label.row != .other else { continue }
            if label.row == .energy {
                if let read = Self.energy(number, x: cell.x, named: label.line.text) { energy.append(read) }
            } else if number.value <= 100 || !number.alternatives.isEmpty {
                byRow[label.row, default: []].append((distance, cell, number, label.y))
            }
        }
        var values: [TableRow: PrintedNumber] = [:]
        for (row, candidates) in byRow {
            // A name that comes back further down belongs to something else.
            guard let top = candidates.map(\.y).min() else { continue }
            values[row] = candidates
                .filter { $0.y <= top + 0.5 * $0.cell.line.height }
                .min { $0.distance < $1.distance }?.number
        }
        return Column(values: values, x: x, isInline: false, cost: cost, energy: energy)
    }

    private func allColumns() -> [Column] {
        var columns = labels.isEmpty ? [] : columnsOfCells().flatMap(fits)
        let depth = inline.values.flatMap { $0.map(\.numbers.count) }.max() ?? 0
        for rank in 0..<depth {
            var values: [TableRow: PrintedNumber] = [:]
            for (row, entries) in inline {
                values[row] = entries.first { $0.numbers.count > rank }?.numbers[rank]
            }
            guard !values.isEmpty else { continue }
            let x = values.values.reduce(0) { $0 + $1.x } / Double(values.count)
            columns.append(Column(values: values, x: x, isInline: true, cost: 0.1 * Double(rank), rank: rank))
        }
        for index in columns.indices { columns[index].amount = amount(of: columns[index]) }
        return columns
    }

    /// What a column counts: the heading above it says.
    private func amount(of column: Column) -> Amount {
        guard let nearest = headings.min(by: { abs($0.x - column.x) < abs($1.x - column.x) }) else { return .unknown }
        if saysHundred, !saysServing { return .hundred }
        if column.isInline {
            if !saysHundred { return .serving }
            return column.rank == 0 ? .hundred : .serving
        }
        return nearest.amount
    }

    // MARK: - Choosing

    /// The reading that adds up, or the fullest one.
    func best() -> ParsedNutritionLabel {
        let columns = allColumns()
        let named = Set(labels.map(\.row))
        var best = Reading()
        for column in columns {
            let values = filled(column, from: columns)
            var energy: [(kcal: Double?, cost: Double)] = calories(for: column, among: columns).map { ($0.kcal, $0.cost) }
            if energy.isEmpty { energy = [(nil, 0)] }
            for (kcal, cost) in energy {
                let reading = read(values, kcal: kcal, energyCost: cost, column: column, named: named)
                if reading.score > best.score { best = reading }
            }
        }
        if columns.isEmpty {
            best.kcal = energies.compactMap { energy in
                let kcal = energy.kind == .kilojoules ? energy.number.value / 4.184 : energy.number.value
                return kcal <= 905 ? Self.rounded(kcal) : nil
            }.first
            best.amount = saysHundred ? .hundred : saysServing ? .serving : .unknown
        }
        return label(from: best, columns: columns)
    }

    /// The column's numbers, and those only another copy of it shows: the
    /// Arabic half of the table, or the lines that carry their own number.
    private func filled(_ column: Column, from columns: [Column]) -> [TableRow: PrintedNumber] {
        var values = column.values
        for row in Self.macros where values[row] == nil {
            for other in columns where !other.isSamePlace(as: column) {
                guard let number = other.values[row],
                      !(other.isInline && column.isInline && other.rank == column.rank) else { continue }
                let shared = Self.macros.filter { values[$0] != nil && other.values[$0] != nil }
                let agree = shared.contains { abs(values[$0]!.value - other.values[$0]!.value) < 0.05 && values[$0]!.value > 0 }
                if agree || (shared.isEmpty && (other.isInline || column.isInline) && other.amount == column.amount) {
                    values[row] = number
                    break
                }
            }
        }
        return values
    }

    /// Every number that could be the column's calories, the likeliest first.
    private func calories(for column: Column, among columns: [Column]) -> [(kcal: Double, cost: Double)] {
        let byDistance = energies.enumerated()
            .sorted { (abs($0.element.x - column.x), $0.offset) < (abs($1.element.x - column.x), $1.offset) }
            .prefix(8).map(\.element)
        let elsewhere = columns.filter { !$0.isSamePlace(as: column) }.compactMap(\.energy.first)
        var found: [(kcal: Double, cost: Double)] = []
        for (index, energy) in (column.energy + byDistance + elsewhere).enumerated() {
            let far = 0.5 * Double(index)
            let value = energy.number.value
            if energy.kind == .kilojoules || (value > 905 && energy.kind == .unknown) {
                found.append((value / 4.184, 1 + far))
            } else {
                found.append((value, far))
                // No unit anywhere: it may be the kilojoules.
                if energy.kind == .unknown, value > 60 { found.append((value / 4.184, 2 + far)) }
            }
        }
        return found.filter { $0.kcal <= 1900 }.map { (Self.rounded($0.kcal), $0.cost) }
    }

    private func read(_ numbers: [TableRow: PrintedNumber], kcal: Double?, energyCost: Double,
                      column: Column, named: Set<TableRow>) -> Reading {
        var reading = Reading()
        reading.column = column
        reading.amount = column.amount
        reading.kcal = kcal
        let fiber = numbers[.fiber]?.value ?? 0
        for row in Self.macros { reading.values[row] = numbers[row]?.value }
        reading.score = 10 * Double(reading.values.count) + (kcal == nil ? 0 : 10) - 2 * energyCost - 20 * column.cost

        if let kcal {
            let missing = Self.macros.filter { reading.values[$0] == nil }
            if missing.isEmpty, Self.addsUp(kcal, reading.values, fiber: fiber) {
                reading.addsUp = true
                reading.score += Self.addsUp(kcal, reading.values, fiber: fiber, closely: true) ? 30 : 25
            } else if kcal >= 10, missing.count < 3 {
                if let mended = mend(numbers, kcal: kcal, fiber: fiber, named: named) {
                    reading.values = mended.values
                    reading.mended = mended.rows
                    reading.score += 34 - 14 * mended.cost
                } else if missing.count == 1, let row = missing.first {
                    // Three numbers and the calories say the fourth. Fibre
                    // stands apart from the carbs in tables that count 100 g.
                    let counted = reading.values.reduce(0) { $0 + $1.value * ($1.key == .fat ? 9 : 4) }
                    let rest = kcal - counted - (column.amount == .hundred ? 2 * fiber : 0)
                    let value = Self.rounded(rest / (row == .fat ? 9 : 4))
                    if value > 0.3 {
                        reading.values[row] = value
                        reading.workedOut = row
                        reading.score += 10
                    }
                }
            }
        }

        // Nothing holds more than itself.
        let mass = reading.values.values.reduce(0, +)
        switch column.amount {
        case .hundred:
            reading.score += mass > 103 || (kcal ?? 0) > 905 ? -38 : 2
        case .serving:
            if let servingGrams, mass > 1.06 * servingGrams || (kcal ?? 0) > 9.2 * servingGrams { reading.score -= 25 }
        case .unknown:
            break
        }
        return reading
    }

    /// The smallest slip of the reader that explains the calories: a "g" read
    /// as a 9, a missed point, or a lone 0 it skipped.
    private func mend(_ numbers: [TableRow: PrintedNumber], kcal: Double, fiber: Double,
                      named: Set<TableRow>) -> (values: [TableRow: Double], rows: Set<TableRow>, cost: Double)? {
        func options(_ row: TableRow) -> [(value: Double, cost: Double)] {
            guard let number = numbers[row] else { return [(0, named.contains(row) ? 1 : 2.5)] }
            return [(number.value, 0)] + number.alternatives.map { ($0, 1) }
        }
        var best: (values: [TableRow: Double], rows: Set<TableRow>, cost: Double, off: Double)?
        for protein in options(.protein) {
            for carbs in options(.carbs) {
                for fat in options(.fat) {
                    let cost = protein.cost + carbs.cost + fat.cost
                    let values: [TableRow: Double] = [.protein: protein.value, .carbs: carbs.value, .fat: fat.value]
                    guard cost > 0, Self.addsUp(kcal, values, fiber: fiber, closely: true) else { continue }
                    let off = abs(kcal - 4 * protein.value - 4 * carbs.value - 9 * fat.value)
                    if let best, (best.cost, best.off) <= (cost, off) { continue }
                    var rows: Set<TableRow> = []
                    if protein.cost > 0 { rows.insert(.protein) }
                    if carbs.cost > 0 { rows.insert(.carbs) }
                    if fat.cost > 0 { rows.insert(.fat) }
                    best = (values, rows, cost, off)
                }
            }
        }
        return best.map { ($0.values, $0.rows, $0.cost) }
    }

    /// Protein and carbs are 4 kcal a gram and fat is 9. Fibre counts 2 where
    /// the table keeps it apart from the carbs.
    private static func addsUp(_ kcal: Double, _ values: [TableRow: Double], fiber: Double, closely: Bool = false) -> Bool {
        let counted = 4 * (values[.protein] ?? 0) + 4 * (values[.carbs] ?? 0) + 9 * (values[.fat] ?? 0)
        return [counted, counted + 2 * fiber].contains { sum in
            let larger = max(kcal, sum)
            return abs(kcal - sum) <= (closely ? max(3, 0.05 * larger) : max(6, 0.12 * larger))
        }
    }

    // MARK: - The answer

    private func label(from reading: Reading, columns: [Column]) -> ParsedNutritionLabel {
        var reading = reading
        var grams = servingGrams
        compareColumns(&reading, grams: &grams, columns: columns)

        var label = ParsedNutritionLabel()
        label.basis = reading.amount == .serving ? .perServing : .per100g
        label.isBasisGuessed = reading.amount == .unknown
        label.servingGrams = grams
        label.kcal = reading.kcal.flatMap { (0...(label.basis == .per100g ? 950 : 2500)).contains($0) ? $0 : nil }
        label.protein = reading.values[.protein]
        label.carbs = reading.values[.carbs]
        label.fat = reading.values[.fat]
        label.fiber = reading.column?.values[.fiber].flatMap { $0.value <= 100 ? $0.value : nil }
        label.addsUp = reading.addsUp
        label.workedOut = reading.workedOut.flatMap(Self.key)
        label.lowConfidence = Set(reading.mended.compactMap(Self.key))
        if let workedOut = label.workedOut { label.lowConfidence.insert(workedOut) }

        let mass = (label.protein ?? 0) + (label.carbs ?? 0) + (label.fat ?? 0)
        let most = label.basis == .per100g ? 105 : 1.1 * (label.servingGrams ?? 1000)
        if mass > most {
            // Impossible together, so none of them can be trusted.
            (label.protein, label.carbs, label.fat) = (nil, nil, nil)
            label.lowConfidence.formUnion(["protein", "carbs", "fat"])
            label.workedOut = nil
            label.addsUp = false
        }
        if label.kcal == nil, let protein = label.protein, let carbs = label.carbs, let fat = label.fat, mass > 0 {
            label.kcal = Self.rounded(4 * protein + 4 * carbs + 9 * fat)
            label.workedOut = "kcal"
            label.lowConfidence.insert("kcal")
        }

        let texts = lines.map(\.text)
        label.isLiquid = texts.contains(where: TableText.hundredMillilitres.matches)
            && !texts.contains { text in
                TableText.hundred.matches(text) && !TableText.hundredMillilitres.matches(text)
            }
        return label
    }

    /// Two columns tell each other's amount: the fuller one is 100 g, unless
    /// the serving is bigger than that.
    private func compareColumns(_ reading: inout Reading, grams: inout Double?, columns: [Column]) {
        guard saysHundred || reading.amount == .unknown, let mine = reading.column else { return }
        for other in columns.enumerated().sorted(by: { ($0.element.cost, $0.offset) < ($1.element.cost, $1.offset) }).map(\.element)
        where !other.isSamePlace(as: mine) {
            let ratios = Self.macros.compactMap { row -> Double? in
                guard !reading.mended.contains(row), reading.workedOut != row,
                      let here = reading.values[row], let there = other.values[row]?.value,
                      here >= 0.5, there >= 0.5 else { return nil }
                return there / here
            }.sorted()
            guard ratios.count >= 2, let least = ratios.first, let most = ratios.last, most <= 1.18 * least else { continue }
            let ratio = ratios[ratios.count / 2]
            guard ratio <= 0.87 || ratio >= 1.15 else { continue }
            let mass = reading.values.values.reduce(0, +)
            let otherMass = Self.macros.reduce(0) { $0 + (other.values[$1]?.value ?? 0) }
            if let stated = grams, stated > 100, abs(ratio - stated / 100) < 0.12 * stated / 100 {
                reading.amount = .hundred
            } else if ratio > 1, otherMass <= 103 {
                reading.amount = .serving
                let weight = (100 / ratio).rounded()
                if grams == nil || abs((grams ?? 0) - weight) > 0.12 * weight { grams = weight }
            } else if ratio < 1, mass <= 103, (reading.kcal ?? 0) <= 905 {
                reading.amount = .hundred
            }
            return
        }
    }

    private static func key(_ row: TableRow) -> String? {
        switch row {
        case .energy: "kcal"
        case .protein: "protein"
        case .carbs: "carbs"
        case .fat: "fat"
        case .fiber: "fiber"
        case .other: nil
        }
    }

    private static func rounded(_ value: Double) -> Double { (value * 10).rounded() / 10 }
}
