import Charts
import SwiftUI

struct Spend: Identifiable, Equatable { let day: Day, amount: Double; var id: Day { day }; var date: Date { day.localStart } }

/// Spent by date, from the Spent box. An empty box is a day without an amount, not ₹0.
struct ExpenditureView: View {
    @EnvironmentObject var m: Model
    @State private var range = 30
    @State private var hovered: Day?
    var body: some View {
        let all = m.spending, start = range == 0 ? nil : m.today.adding(days: 1 - range)
        let shown = all.filter { s in start.map { s.day >= $0 } ?? true }, total = shown.reduce(0) { $0 + $1.amount }
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) { Text("Expenditure").font(.title2.weight(.semibold)); Text("What you entered in Spent each day").foregroundColor(.secondary) }
                Spacer()
                Picker("Range", selection: $range) { Text("30 days").tag(30); Text("90 days").tag(90); Text("All").tag(0) }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            if shown.isEmpty {
                Text(all.isEmpty ? "Nothing here yet. Type an amount in Spent on the Today screen and it appears here." : "No amounts in the last \(range) days.").foregroundColor(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Amount.text(total)).font(.system(size: 28, weight: .semibold))
                    Text("Total over \(shown.count) \(shown.count == 1 ? "day" : "days") with an amount").foregroundColor(.secondary)
                }
                graph(shown).frame(minHeight: 220, maxHeight: 340)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(shown.reversed()) { s in
                            HStack { Text(s.day.medium); Spacer(); Text(Amount.text(s.amount)).monospacedDigit() }.padding(.vertical, 6).accessibilityElement(children: .combine)
                            Divider()
                        }
                    }.padding(.trailing, 14)
                }.frame(minHeight: 90)
            }
            let odd = m.unreadableSpending
            if !odd.isEmpty { Text("Not in the graph, because the amount isn't a number: " + odd.map { "\($0.0.short) (“\($0.1)”)" }.joined(separator: ", ")).font(.caption).foregroundColor(.secondary) }
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    func graph(_ list: [Spend]) -> some View {
        let first = list[0].day, span = max(m.today.days(since: first), 1), top = max(list.map(\.amount).max() ?? 0, 1) * 1.15
        let step = max(1, Int((Double(span) / 6).rounded(.up)))
        let marks = stride(from: 0, through: span, by: step).map { first.adding(days: $0).localStart }
        let picked = list.first { $0.day == hovered }
        return Chart {
            ForEach(list) { s in LineMark(x: .value("Date", s.date), y: .value("Spent", s.amount)).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).foregroundStyle(Color.graph) }
            if list.count <= 45 { ForEach(list) { s in PointMark(x: .value("Date", s.date), y: .value("Spent", s.amount)).symbolSize(50).foregroundStyle(Color.graph) } }
            if let p = picked {
                RuleMark(x: .value("Date", p.date)).lineStyle(StrokeStyle(lineWidth: 1)).foregroundStyle(Color.secondary.opacity(0.5))
                PointMark(x: .value("Date", p.date), y: .value("Spent", p.amount)).symbolSize(110).foregroundStyle(Color.graph)
                    .annotation(position: p.date < marks[marks.count / 2] ? .trailing : .leading, spacing: 8) { tip(p) }
            }
        }
        .chartXScale(domain: first.localStart...first.adding(days: span).localStart, range: .plotDimension(padding: 26))
        .chartYScale(domain: 0...top)
        .chartXAxis { AxisMarks(values: marks) { v in AxisValueLabel(anchor: .top) { if let d = v.as(Date.self) { let x = Day(d); Text("\(x.d) \(String(Day.months[x.m - 1].prefix(3)))").fixedSize() } } } }
        .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
            AxisGridLine().foregroundStyle(Color.primary.opacity(0.1)); AxisValueLabel { if let y = v.as(Double.self) { Text(Amount.text(y)) } }
        } }
        .chartOverlay { proxy in
            GeometryReader { g in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { p in if case .active(let at) = p { pick(at, proxy, g, list) } else { hovered = nil } }
                    .gesture(DragGesture(minimumDistance: 0).onChanged { pick($0.location, proxy, g, list) })
            }
        }
        .accessibilityLabel("Line graph of money spent by date")
    }
    func tip(_ p: Spend) -> some View {
        VStack(alignment: .leading, spacing: 1) { Text(Amount.text(p.amount)).fontWeight(.semibold); Text(p.day.medium).font(.caption).foregroundColor(.secondary) }
            .padding(8).background(RoundedRectangle(cornerRadius: 7).fill(Color.window)).overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.15)))
    }
    func pick(_ at: CGPoint, _ proxy: ChartProxy, _ g: GeometryProxy, _ list: [Spend]) {
        #if TESTHOOKS
        TestHooks.log("graph pointer at \(Int(at.x))")
        #endif
        guard let d: Date = proxy.value(atX: at.x - g[proxy.plotAreaFrame].origin.x) else { return }
        hovered = list.min { abs($0.date.timeIntervalSince(d)) < abs($1.date.timeIntervalSince(d)) }?.day
    }
}
