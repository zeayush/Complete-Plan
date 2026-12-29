import Foundation

/// The care checklist approved on 28 December 2026. Wording comes from the PDF; dates and grouping from that approval.
struct DetailGroup: Codable, Equatable { var title: String, lines: [String] }

/// Something that joins the checklist later. "Start now" moves its date forward.
struct Unlock: Identifiable {
    let id: String, title: String, place: String, date: Day, firstShown: Day
    static let all = [
        Unlock(id: "retinoid", title: "Retinoid", place: "SkinCare, Mon + Fri nights, then Mon/Wed/Fri from 25 Jan", date: Day(2027, 1, 11), firstShown: Day(2027, 1, 11)),
        Unlock(id: "shoes", title: "Clean shoes, iron the week's clothes", place: "Sundays", date: Day(2027, 1, 11), firstShown: Day(2027, 1, 17)),
        Unlock(id: "vitaminC", title: "Vitamin C serum", place: "SkinCare, mornings", date: Day(2027, 1, 25), firstShown: Day(2027, 1, 25)),
        Unlock(id: "bodywash", title: "AHA-BHA body wash on chest and back", place: "SkinCare, MMA days + Sunday", date: Day(2027, 1, 25), firstShown: Day(2027, 1, 26)),
        Unlock(id: "handsFeet", title: "Moisturizer on hands + feet", place: "SkinCare, nights", date: Day(2027, 1, 25), firstShown: Day(2027, 1, 25)),
        Unlock(id: "always", title: "“Always” reminders", place: "Under the checklist, no boxes", date: Day(2027, 1, 25), firstShown: Day(2027, 1, 25)),
        Unlock(id: "brows", title: "Eyebrows, nose + ear hair", place: "Beard + hair trim, on the 1st", date: Day(2027, 1, 11), firstShown: Day(2027, 2, 1)),
        Unlock(id: "exfoliation", title: "Face exfoliation", place: "SkinCare, Sunday nights. Only after 2–3 months on the retinoid", date: Day(2027, 4, 11), firstShown: Day(2027, 4, 11))]
}

/// A task that appears on set dates and then stays until ticked.
struct DueTask { let id: String, title: String, dates: [Day], details: [DetailGroup] }

enum Cooldown {
    static let title = "5-min cooldown"
    static let steps = [("Calf stretch", "30s each leg"), ("Half-kneeling hip flexor stretch", "30s each side"), ("Lying figure-4 stretch", "30s each side"),
                        ("Lying hamstring stretch", "30s each leg"), ("Knees to chest, lying on your back", "30s"), ("Doorway chest stretch", "30s"), ("Child's pose + 10 chin tucks", "30s")]
    static var details: [DetailGroup] { [DetailGroup(title: "", lines: steps.map { "\($0.0): \($0.1)" })] }
}

/// Money as typed in the Spent box: 450, ₹1,200, 1,20,000, 99.50, 450/- or 200+150. Anything else is reported, never guessed.
enum Amount {
    static func parse(_ text: String) -> Double? {
        var sum = 0.0
        for part in text.components(separatedBy: "+") {
            var p = part.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            for x in ["₹", "rs.", "rs"] where p.hasPrefix(x) { p = String(p.dropFirst(x.count)).trimmingCharacters(in: .whitespaces); break }
            if p.hasSuffix("/-") { p = String(p.dropLast(2)) }
            guard p.range(of: #"^([0-9]+|[0-9]{1,3}(,[0-9]{2,3})*,[0-9]{3})(\.[0-9]+)?$"#, options: .regularExpression) != nil, let v = Double(p.replacingOccurrences(of: ",", with: "")) else { return nil }
            sum += v
        }
        return sum
    }
    private static let format: NumberFormatter = { let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "en_IN"); f.maximumFractionDigits = 2; return f }()
    static func text(_ v: Double) -> String { "₹" + (format.string(from: NSNumber(value: v)) ?? "\(v)") }
}
