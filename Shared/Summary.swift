import SwiftUI

/// One month at a time, like a calendar. Words on the Mac, symbols on the iPhone.
struct SummaryView: View {
    @EnvironmentObject var m: Model
    private var first: Day { let d = m.month ?? m.today; return Day(d.y, d.m, 1) }
    private var firstMonth: Day { Day(Plan.begins.y, Plan.begins.m, 1) }
    var body: some View {
        let t = m.tallies, days = t.filter { $0.key < m.today }, all = Tally.total(Array(days.values))
        let recent = days.filter { $0.key >= m.today.adding(days: -28) }.map(\.value), bw = Tally.bestAndWorst(recent)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                card("Daily habits done", all.total == 0 ? "Starts tomorrow" : "\(Int((all.share * 100).rounded()))%", all.total == 0 ? "Each day is counted once it's over" : "\(all.done) of \(all.total)")
                card("Going well", bw.best?.0.name ?? "–", bw.best.map { recentText($0.1) } ?? "Shows after 3 days")
                card("Work on this", bw.worst?.0.name ?? "–", bw.worst.map { recentText($0.1) } ?? (recent.count < 3 ? "Shows after 3 days" : "Nothing is slipping"))
            }
            HStack(spacing: 8) {
                Text("\(Day.months[first.m - 1]) \(String(first.y))").font(.title2.weight(.semibold)).lineLimit(1)
                Spacer()
                if first != Day(m.today.y, m.today.m, 1) { Button("Today") { m.month = nil } }
                Button { move(-1) } label: { arrow("chevron.left") }.disabled(first <= firstMonth).accessibilityLabel("Previous month")
                Button { move(1) } label: { arrow("chevron.right") }.accessibilityLabel("Next month")
            }
            month(t)
            foot
        }.padding(.horizontal, Size.side).padding(.vertical, Size.side * 0.8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    func arrow(_ n: String) -> some View { Image(systemName: n).frame(minWidth: Size.tick, minHeight: Size.tick).contentShape(Rectangle()) }
    func move(_ n: Int) { let d = first.adding(months: n); if d >= firstMonth { m.month = d } }
    func recentText(_ c: Count) -> String { "\(c.done) of \(c.total)" + Size.fourWeeks }
    func card(_ a: String, _ b: String, _ c: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(a).font(.caption).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.8); Text(b).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6); Text(c).font(.caption).foregroundColor(.secondary).lineLimit(Size.cardLines).minimumScaleFactor(0.8)
        }.padding(.horizontal, Size.side * 0.6).padding(.vertical, 8).frame(maxWidth: .infinity, maxHeight: Size.cardHeight, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05))).accessibilityElement(children: .combine)
    }
    func month(_ t: [Day: DayTally]) -> some View {
        let lead = first.weekdayIndex, count = first.adding(months: 1).days(since: first), rows = (lead + count + 6) / 7, gap: CGFloat = 4
        return VStack(spacing: gap) {
            HStack(spacing: gap) { ForEach(Day.names, id: \.self) { Text($0).font(.caption).foregroundColor(.secondary).frame(maxWidth: .infinity) } }
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(0..<7, id: \.self) { c in
                        let n = r * 7 + c - lead
                        if n >= 0 && n < count { cell(first.adding(days: n), t) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity) }
                    }
                }
            }
        }.frame(maxHeight: .infinity)
            #if os(iOS)
            .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { v in if abs(v.translation.width) > abs(v.translation.height) * 1.5 { move(v.translation.width < 0 ? 1 : -1) } })
            #endif
    }
    func cell(_ d: Day, _ t: [Day: DayTally]) -> some View {
        let now = d == m.today, open = d >= Plan.begins && d <= m.today, trained = open ? m.trained(on: d) : [], x = open ? t[d] : nil
        return Button { m.open(d) } label: {
            GeometryReader { g in DayCell(day: d, tally: x, trained: trained, size: g.size) }
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(open ? 0.05 : 0.02)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(now ? Color.accent2 : .clear, lineWidth: 1.5)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!open)
            .accessibilityLabel(d.long + (x.map { let c = Tally.total([$0]); return ", \(c.done) of \(c.total) habits done" } ?? "") + (trained.isEmpty ? "" : ", " + trained.joined(separator: ", ")))
    }
    var foot: some View {
        let n = m.workouts.count, w = m.builder.planWeek(on: m.today)
        return VStack(alignment: .leading, spacing: 6) {
            #if os(iOS)
            HStack(spacing: 8) { ForEach(Habit.allCases) { h in HStack(spacing: 3) { Image(systemName: h.icon); Text(h == .other ? "Other" : h.name) } } }.font(.caption).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            #endif
            Text((w.map { "Week \($0.week)" } ?? "All workouts done") + " · \(n) workout\(n == 1 ? "" : "s") done").font(.callout)
        }
    }
}

/// What was done on one day. Done is green with a tick or a filled symbol; anything else is only pale.
struct DayCell: View {
    let day: Day, tally: DayTally?, trained: [String], size: CGSize
    var body: some View {
        #if os(macOS)
        let words = tally.map(lines) ?? [], font = max(8, min(12, (size.height - 8) / CGFloat(max(words.count, 5)) / 1.28))
        HStack(alignment: .top, spacing: 4) {
            Text("\(day.d)").font(.system(size: 12, weight: .medium)).foregroundColor(tally == nil ? .secondary : .primary).frame(width: 18, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(words.indices, id: \.self) { i in
                    Text((words[i].1 ? "✓ " : "") + words[i].0).font(.system(size: font)).foregroundColor(words[i].1 ? .done : .secondary.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.75)
                }
            }
        }.padding(.horizontal, 6).padding(.vertical, 4).frame(width: size.width, height: size.height, alignment: .topLeading)
        #else
        let side = max(8, min((size.width - 6) / 3, (size.height - 18) / 2 - 2, 17))
        VStack(spacing: 2) {
            Text("\(day.d)").font(.system(size: 12, weight: .medium)).foregroundColor(tally == nil ? .secondary : .primary)
            if let t = tally { mark(t, [.sleep, .skincare, .reading], side); mark(t, [.training, .other], side) }
        }.padding(.top, 3).frame(width: size.width, height: size.height, alignment: .top)
        #endif
    }
    #if os(macOS)
    func lines(_ t: DayTally) -> [(String, Bool)] {
        let habits = [Habit.sleep, .skincare, .reading].compactMap { h in t[h].map { (h.name, $0.done == $0.total) } }
        let other = t[.other].map { [($0.done == $0.total ? "Other" : "Other \($0.done)/\($0.total)", $0.done == $0.total)] } ?? []
        return habits + trained.map { ($0.hasPrefix("Treadmill walk") ? $0.replacingOccurrences(of: "Treadmill walk", with: "Walk").replacingOccurrences(of: " + Novice 0", with: " + gym") : $0, true) } + other
    }
    #else
    func mark(_ t: DayTally, _ hs: [Habit], _ side: CGFloat) -> some View {
        HStack(spacing: 1) {
            ForEach(hs.filter { t[$0] != nil }) { h in
                let s = t[h]!.share
                Image(systemName: h.icon).resizable().scaledToFit().padding(side * 0.16).frame(width: side, height: side)
                    .foregroundColor(s == 1 ? .onDone : s > 0 ? .done : .secondary.opacity(0.5))
                    .background(RoundedRectangle(cornerRadius: side * 0.22).fill(Color.done.opacity(s == 1 ? 1 : s > 0 ? 0.28 : 0)))
            }
        }
    }
    #endif
}
