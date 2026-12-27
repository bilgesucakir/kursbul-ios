import KursbulKit
import SwiftUI

/// The saved hours as rows, with the holidays and the note.
struct WorkingHoursRows: View {
    let hours: WorkingHoursResponse?
    let note: String?

    var body: some View {
        if let hours {
            ForEach(WorkingHoursForm.lines(hours), id: \.days) { line in
                ValueRow(verbatim: name(line.days), value: line.hours?.text ?? String(localized: "info.closed"))
            }
            if hours.publicHolidaysClosed { Text("info.holidaysClosed").font(KursbulFont.body) }
        }
        if let note, !note.isEmpty { Text(verbatim: note).font(KursbulFont.body) }
    }

    private func name(_ days: ClosedRange<Int>) -> String {
        if let choice = WorkingHoursForm.Days.allCases.first(where: { $0.covered == days }) { return catalogText("hours.days.\(choice.rawValue)", fallback: choice.rawValue) }
        let week = WorkingHoursForm.week
        return days.count == 1 ? enumText(week[days.lowerBound]) : "\(enumText(week[days.lowerBound])) – \(enumText(week[days.upperBound]))"
    }
}

/// Çalışma saatleri in the kurum form: nothing until it is added; then the days, their hours and the holidays.
struct WorkingHoursEditor: View {
    @Binding var hours: WorkingHoursForm?
    /// The API cannot remove saved hours, so "Vazgeç" is only for hours that were just added.
    let isSaved: Bool

    var body: some View {
        if let form = Binding($hours) {
            Picker("hours.days", selection: Binding(get: { form.wrappedValue.choice }, set: { form.wrappedValue.choose($0) })) {
                ForEach(WorkingHoursForm.Days.allCases, id: \.self) { Text(verbatim: catalogText("hours.days.\($0.rawValue)", fallback: $0.rawValue)).tag($0) }
            }
            if form.wrappedValue.choice == .custom {
                ForEach(form.days) { $day in
                    Toggle(enumText(WorkingHoursForm.week[day.id]), isOn: $day.isOpen)
                    if day.isOpen { times($day.hours) }
                }
            } else {
                times(form.range)
            }
            Toggle("info.holidaysClosed", isOn: form.closedOnHolidays)
            if !isSaved { Button("action.cancel") { hours = nil } }
        } else {
            Button("hours.add", systemImage: "plus") { hours = WorkingHoursForm() }
        }
    }

    @ViewBuilder private func times(_ hours: Binding<WorkingHoursForm.Hours>) -> some View {
        DatePicker("hours.opens", selection: time(hours.opens), displayedComponents: .hourAndMinute)
        DatePicker("hours.closes", selection: time(hours.closes), displayedComponents: .hourAndMinute)
        if !hours.wrappedValue.isInOrder { Text("hours.order").font(KursbulFont.small).foregroundStyle(KursbulColor.error) }
    }

    /// Minutes of a day as a time of today, for the picker.
    private func time(_ minutes: Binding<Int>) -> Binding<Date> {
        let calendar = Calendar.current
        return Binding(get: { calendar.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: Date()) ?? Date() },
                       set: { minutes.wrappedValue = calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0) })
    }
}
