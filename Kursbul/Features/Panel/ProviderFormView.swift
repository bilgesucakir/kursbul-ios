import KursbulKit
import SwiftUI

/// Kurum bilgileri: one page that is the form, as on the web. A nil provider creates a new kurum (doc 15).
struct ProviderFormView: View {
    let provider: ProviderSummary?
    var onCreated: (() async -> Void)?
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ProviderDraft()
    /// What is saved, to know whether something would be lost.
    @State private var saved = ProviderDraft()
    @State private var missing: [String] = []
    @State private var logo: ImageResponse?
    @State private var phase = Phase.loading
    @State private var savedTimes = 0
    @State private var runner = ActionRunner()

    private enum Phase { case loading, ready, failed }

    /// Everybody in the kurum may change it; only a yönetici decides about the monthly email (doc 15).
    private var decidesEmail: Bool { provider == nil || provider?.myRole == .owner }

    var body: some View {
        if let provider {
            form
                .pageTitle("kurum.info")
                .asksBeforeLeaving(hasChanges: draft != saved)
                .task { if phase == .loading { await load(provider) } }
        } else {
            form
                .pageTitle("provider.create")
                .asksBeforeClosing(hasChanges: draft != saved)
                .onAppear { phase = .ready }
        }
    }

    private var form: some View {
        KursbulForm {
            switch phase {
            case .loading: ProgressView().frame(maxWidth: .infinity)
            case .failed:
                Text("page.failed")
                Button("action.retry") { Task { if let provider { await load(provider) } } }
            case .ready: sections
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("action.save") { Task { await save() } }
                    .disabled(draft.request.name.isEmpty || runner.isBusy || draft == saved || draft.hours?.isValid == false)
            }
        }
        .sensoryFeedback(.success, trigger: savedTimes)
        .actionAlert(runner)
    }

    // MARK: Sections

    @ViewBuilder private var sections: some View {
        if let provider {
            if !missing.isEmpty { missingSection(provider) }
            Section { NavigationLink { PublicProviderPage(providerId: provider.id) } label: { Label("info.publicPage", systemImage: "building.2") } }
            logoSection(provider)
        }
        basics
        contact
        KursbulSection("info.hours") {
            WorkingHoursEditor(hours: $draft.hours, isSaved: saved.hours != nil)
            TextField("hours.note", text: $draft.request.workingHoursText.orEmpty, axis: .vertical)
        }
        if draft.request.providerType.hasKeyPeople { keyPeople }
        disability
        if let provider {
            Section { NavigationLink { ServiceAreasEditView(providerId: provider.id) } label: { Text("info.serviceAreas") } }
        }
        if decidesEmail { Section { Toggle("settings.summaryEmail", isOn: $draft.request.monthlySummaryEmail.orFalse) } }
    }

    private func missingSection(_ provider: ProviderSummary) -> some View {
        Section {
            Text("info.incomplete").font(KursbulFont.item).foregroundStyle(KursbulColor.warning)
            ForEach(missing, id: \.self) { code in
                let text = catalogText("info.missing." + code, fallback: "")
                if !text.isEmpty { NavigationLink { LocationsPage(provider: provider) } label: { Text(verbatim: text) } }
            }
        }
    }

    private func logoSection(_ provider: ProviderSummary) -> some View {
        KursbulSection("provider.logo") {
            if logo != nil { LogoSquare(name: draft.request.name, url: logo?.urls?.small, color: kurumColor(provider.id)) }
            PhotoUploadButton(title: "provider.logo.upload", runner: runner) { file in
                logo = try await appModel.api.send(ProviderImageEndpoints.putLogo(providerId: provider.id, file: file))
            }
            if logo != nil {
                AsyncButton("photos.delete", role: .destructive, confirm: "photos.delete.confirm", runner: runner) {
                    _ = try await appModel.api.send(ProviderImageEndpoints.deleteLogo(providerId: provider.id))
                    logo = nil
                }
            }
        }
    }

    private var basics: some View {
        KursbulSection("form.basics") {
            EnumPicker(title: "provider.type", selection: $draft.request.providerType)
            TextField("form.name", text: $draft.request.name)
            TextField("form.description", text: $draft.request.description.orEmpty, axis: .vertical).lineLimit(3...8)
            TextField("provider.activities", text: $draft.request.activitiesText.orEmpty, axis: .vertical)
            LabeledField("form.ageMin") { TextField("", text: $draft.request.ageMin.asText).keyboardType(.numberPad) }
            LabeledField("form.ageMax") { TextField("", text: $draft.request.ageMax.asText).keyboardType(.numberPad) }
            LabeledField("provider.athletes") { TextField("", text: $draft.request.activeAthleteCount.asText).keyboardType(.numberPad) }
        }
    }

    @ViewBuilder private var contact: some View {
        Section {
            TextField("provider.phone", text: $draft.request.phone.orEmpty).keyboardType(.phonePad)
            TextField("provider.email", text: $draft.request.email.orEmpty).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            link("provider.website", $draft.request.website.orEmpty)
        } header: { SectionHeading("course.contact") } footer: { Text("info.contactPublic") }
        Section {
            ForEach(ProviderDraft.socialKeys, id: \.self) { key in
                link(LocalizedStringKey("info.social." + key), Binding(get: { draft.request.socialLinks?[key] ?? "" }, set: { draft.setSocial(key, $0) }))
            }
        } header: { SectionHeading("info.social") } footer: { Text("info.social.hint") }
    }

    private func link(_ title: LocalizedStringKey, _ text: Binding<String>) -> some View {
        TextField(title, text: text).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
    }

    @ViewBuilder private var keyPeople: some View {
        ForEach($draft.people) { $person in
            Section {
                TextField("info.keyPeople.name", text: $person.value.name).textContentType(.name)
                TextField("info.keyPeople.title", text: $person.value.title.orEmpty)
                TextField("provider.phone", text: $person.value.phone.orEmpty).keyboardType(.phonePad)
                TextField("provider.email", text: $person.value.email.orEmpty).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("info.keyPeople.remove", role: .destructive) { draft.people.removeAll { $0.id == person.id } }
            } header: { if person.id == draft.people.first?.id { SectionHeading("info.keyPeople") } }
        }
        Section {
            Button("info.keyPeople.add", systemImage: "plus") { draft.people.append(.init(value: KeyPersonRequest(name: ""))) }
                .disabled(draft.people.count >= ProviderDraft.mostPeople)
        } header: { if draft.people.isEmpty { SectionHeading("info.keyPeople") } } footer: { Text("info.keyPeople.hint") }
    }

    private var disability: some View {
        KursbulSection("course.accessibility") {
            Toggle("provider.worksWithDisabilities", isOn: $draft.request.worksWithDisabilities.orFalse)
            if draft.request.worksWithDisabilities == true {
                OptionalEnumPicker(title: "provider.approach", selection: $draft.request.disabilityApproach)
                EnumMultiSelect(selection: $draft.request.disabilityTypes)
                if draft.request.disabilityTypes?.contains(.other) == true { TextField("info.disabilityOther", text: $draft.request.disabilityOtherText.orEmpty) }
                TextField("provider.staffExperience", text: $draft.request.staffExperienceText.orEmpty, axis: .vertical)
                TextField("info.disabilityNotes", text: $draft.request.disabilityNotes.orEmpty, axis: .vertical)
            }
        }
    }

    // MARK: Load and save

    private func load(_ provider: ProviderSummary) async {
        phase = .loading
        do {
            show(try await appModel.api.send(FullReadEndpoints.provider(provider.id)))
            phase = .ready
        } catch { phase = .failed }
    }

    private func show(_ answer: ProviderResponse) {
        draft = ProviderDraft(answer)
        saved = draft
        logo = answer.logo
        missing = answer.completeness?.complete == false ? answer.completeness?.missing ?? [] : []
    }

    private func save() async {
        let body = draft.cleaned(decidesEmail: decidesEmail)
        let done = await runner.run {
            if let provider {
                show(try await appModel.api.send(ProviderEndpoints.update(providerId: provider.id, body)))
            } else {
                do { _ = try await appModel.api.send(ProviderEndpoints.create(body)) } catch let error as APIError where error.code == "ALREADY_PROVIDER_MEMBER" {
                    // The kurum is there already (an earlier answer was lost): open it.
                }
            }
        }
        guard done else { return }
        savedTimes += 1
        if provider == nil {
            saved = draft
            await onCreated?()
            dismiss()
        }
    }
}

extension ProviderType {
    /// Kilit kişiler exist only for clubs and schools (the API refuses them for others).
    var hasKeyPeople: Bool { self == .club || self == .school }
}

/// What is on the form.
struct ProviderDraft: Equatable {
    struct Person: Identifiable, Equatable {
        let id = UUID()
        var value: KeyPersonRequest
        static func == (a: Person, b: Person) -> Bool { a.value == b.value }
    }

    static let socialKeys = ["instagram", "facebook", "x", "youtube", "tiktok", "linkedin", "other"]
    static let mostPeople = 20

    var request = ProviderRequest(providerType: .club, name: "")
    var hours: WorkingHoursForm?
    var people: [Person] = []

    init() {}

    init(_ r: ProviderResponse) {
        request = ProviderRequest(
            version: r.version, providerType: r.providerType ?? .club, name: r.name ?? "", description: r.description,
            phone: r.phone, email: r.email, website: r.website, socialLinks: r.socialLinks, workingHoursText: r.workingHoursText,
            ageMin: r.ageMin, ageMax: r.ageMax, activitiesText: r.activitiesText, activeAthleteCount: r.activeAthleteCount,
            worksWithDisabilities: r.worksWithDisabilities, disabilityApproach: r.disabilityApproach,
            disabilityTypes: r.disabilityTypes, disabilityOtherText: r.disabilityOtherText,
            staffExperienceText: r.staffExperienceText, disabilityNotes: r.disabilityNotes, monthlySummaryEmail: r.monthlySummaryEmail)
        hours = WorkingHoursForm(r.workingHours)
        people = (r.keyPeople ?? []).map { Person(value: KeyPersonRequest(name: $0.name ?? "", title: $0.title, phone: $0.phone, email: $0.email)) }
    }

    /// An empty link is no link, so clearing a field nobody filled is no change.
    mutating func setSocial(_ key: String, _ text: String) {
        var links = request.socialLinks ?? [:]
        links[key] = text.isEmpty ? nil : text
        request.socialLinks = links.isEmpty ? nil : links
    }

    /// What the API takes: no details without their question, no links or people that are empty (the same as web `formToRequest`).
    func cleaned(decidesEmail: Bool) -> ProviderRequest {
        func trimmed(_ text: String?) -> String? {
            let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }
        var body = request
        body.name = trimmed(request.name) ?? ""
        body.phone = trimmed(request.phone)
        body.email = trimmed(request.email)
        body.website = trimmed(request.website)
        body.socialLinks = (request.socialLinks ?? [:]).compactMapValues(trimmed)
        if request.worksWithDisabilities != true { (body.disabilityApproach, body.disabilityTypes) = (nil, []) }
        if body.disabilityTypes?.contains(.other) != true { body.disabilityOtherText = nil }
        body.keyPeople = request.providerType.hasKeyPeople
            ? people.map(\.value).map { KeyPersonRequest(name: trimmed($0.name) ?? "", title: trimmed($0.title), phone: trimmed($0.phone), email: trimmed($0.email)) }
                .filter { $0 != KeyPersonRequest(name: "") }
            : []
        // Left out, the API keeps what it has.
        body.workingHours = hours?.request
        if !decidesEmail { body.monthlySummaryEmail = nil }
        return body
    }
}
