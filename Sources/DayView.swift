import SwiftUI

struct SummaryScreen: View {
    @EnvironmentObject var m: Model
    var body: some View { if let d = m.openDay { DayView(day: d) } else { SummaryView() } }
}

/// One past day, opened from the Summary: its checklist and what was written.
struct DayView: View {
    @EnvironmentObject var m: Model
    let day: Day
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button { m.openDay = nil } label: { Label("Summary", systemImage: "chevron.left") }.keyboardShortcut(.cancelAction)
                Spacer()
                Button { m.open(day.adding(days: -1)) } label: { Image(systemName: "chevron.left") }.disabled(day <= Plan.begins).accessibilityLabel("Previous day")
                Button { m.open(day.adding(days: 1)) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Next day")
            }
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 12) { DayTitle(day: day); ScrollView { VStack(alignment: .leading, spacing: 0) { Checklist(day: day) }.padding(.trailing, 14) }.id(day) }.frame(maxWidth: 720)
                ScrollView { Boxes(day: day).padding(.trailing, 2) }.frame(width: 290)
            }
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
