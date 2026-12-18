import SwiftUI
import GiroCrabCore
import PDFKit

/// „Notfallmappe“ as a page of its own (docs/NOTFALLMAPPE_UI.md): ten registers like a binder, each
/// entry with a note for the family, „Im Notfall: …“ and a check mark; what changed since the last
/// saved version; „Was zuerst tun“; saved as PDF, on request with a password.
struct EmergencyFolderView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(EmergencyFolder.updatedKey) private var updated = ""
    @State private var data = EmergencyData()
    @State private var orders: [StandingOrderInfo] = []
    @State private var loaded = false
    /// The open register, remembered („first-steps“ = „Was zuerst tun“).
    @AppStorage("emergency.register") private var registerRaw = EmergencyRegister.persons.rawValue
    private var register: EmergencyRegister? {
        get { EmergencyRegister(rawValue: registerRaw) }
        nonmutating set { registerRaw = newValue?.rawValue ?? "first-steps" }
    }
    @State private var newTitle = ""
    @State private var saveOpen = false
    @State private var usePassword = false
    @State private var password = ""
    @State private var saveTask: Task<Void, Never>?
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var compact: Bool { sizeClass == .compact }
    #else
    private var compact: Bool { false }
    #endif

    private var auto: [EmergencyEntry] {
        EmergencyFolder.autoEntries(accounts: model.allAccounts, subscriptions: model.subscriptionItems, orders: orders)
    }

    private func entries(_ r: EmergencyRegister) -> [EmergencyEntry] { EmergencyFolder.entries(r, auto: auto, data: data) }
    private func state(_ r: EmergencyRegister) -> EmergencyRegisterState { EmergencyFolder.state(r, entries: entries(r), data: data) }

    var body: some View {
        let done = EmergencyRegister.allCases.filter { state($0) == .done }.count
        VStack(alignment: .leading, spacing: 12) {
            header
            HStack(spacing: 12) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.border)
                        Capsule().fill(Theme.inflow)
                            .frame(width: geo.size.width * CGFloat(done) / CGFloat(EmergencyRegister.allCases.count))
                    }
                }
                .frame(height: 7)
                Text("\(done) von \(EmergencyRegister.allCases.count) Registern ausgefüllt").appFont(.caption).foregroundStyle(Theme.secondary).fixedSize()
            }
            changesBanner
            sideBySide(compact).callAsFunction {
                if compact { registerMenu } else { registerList.frame(width: 250) }
                Group {
                    if let register { registerPage(register) } else { firstStepsPage }
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            model.ensureSubscriptionsLoaded()
            await load()
        }
        .onChange(of: data) { _, new in if loaded { store(new) } }
    }

    // MARK: - Parts

    private var header: some View {
        // iPhone: title, text and the button one below the other
        sideBySide(compact, spacing: 10).callAsFunction {
            VStack(alignment: .leading, spacing: 3) {
                Text("Notfallmappe").appFont(.title2, weight: .semibold)
                Text("Was deine Angehörigen wissen müssen, wenn dir etwas passiert. Keine PINs, keine Passwörter.")
                    .appFont(.callout).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !compact { Spacer() }
            HStack(spacing: 10) {
                Text(EmergencyFolder.updatedText(updated)).appFont(.caption)
                    .foregroundStyle(EmergencyFolder.isDue(updated) ? Theme.warning : Theme.secondary)
                Button("Als PDF sichern …") { saveOpen = true }
                    .buttonStyle(.borderedProminent)
                    .capturablePopover(isPresented: $saveOpen, arrowEdge: .bottom) { savePopover }
            }
        }
    }

    @ViewBuilder private var changesBanner: some View {
        let c = EmergencyFolder.changes(auto: auto, last: data.lastVersion)
        if !c.added.isEmpty || !c.removed.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Theme.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Seit der letzten Fassung geändert").appFont(.callout, weight: .semibold)
                    if !c.added.isEmpty { Text("Neu: \(c.added.joined(separator: ", "))").appFont(.caption).sensitive() }
                    if !c.removed.isEmpty { Text("Weggefallen: \(c.removed.joined(separator: ", "))").appFont(.caption).sensitive() }
                }
                Spacer()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9).fill(Theme.warning.opacity(0.08)))
        }
    }

    /// iPhone: the registers as a menu above the page.
    private var registerMenu: some View {
        Menu {
            ForEach(EmergencyRegister.allCases) { r in Button("\(r.number) \(r.title)") { register = r } }
            Divider()
            Button("Was zuerst tun (für Angehörige)") { register = nil }
        } label: {
            HStack {
                Text(register.map { "\($0.number) \($0.title)" } ?? String(localized: "Was zuerst tun (für Angehörige)"))
                    .appFont(.headline)
                Image(systemName: "chevron.down").appFont(.caption)
            }
        }
    }

    private var registerList: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(EmergencyRegister.allCases) { r in
                listButton(selected: register == r) { register = r } label: {
                    StateDot(state: state(r))
                    Text("\(r.number) \(r.title)").lineLimit(2)
                }
            }
            Divider().padding(.vertical, 6)
            listButton(selected: register == nil) { register = nil } label: {
                Image(systemName: "checklist").foregroundStyle(Theme.secondary).frame(width: 9)
                Text("Was zuerst tun (für Angehörige)")
            }
        }
    }

    private func listButton(selected: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            HStack(spacing: 8) { label() }
                .appFont(.callout, weight: selected ? .semibold : .regular)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 7).fill(selected ? Theme.accent.opacity(0.12) : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func registerPage(_ r: EmergencyRegister) -> some View {
        let list = entries(r)
        return VStack(alignment: .leading, spacing: 10) {
            Text("\(r.number) \(r.title)").appFont(.headline)
            Text(r.hint).appFont(.caption).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if list.isEmpty {
                        Text("Noch keine Einträge.").appFont(.callout).foregroundStyle(Theme.secondary).padding(.vertical, 8)
                    }
                    ForEach(list) { e in entryRow(e, actions: r.hasActions); Divider() }
                    HStack {
                        TextField("Eintrag hinzufügen …", text: $newTitle).textFieldStyle(.roundedBorder).frame(maxWidth: 280)
                            .onSubmit { add(newTitle, to: r) }
                        Button("Hinzufügen") { add(newTitle, to: r) }.disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                        let missing = r.suggestions.filter { s in !list.contains { $0.title == s } }
                        if !missing.isEmpty {
                            Menu("Vorschläge") { ForEach(missing, id: \.self) { s in Button(s) { add(s, to: r) } } }.fixedSize()
                        }
                    }
                    .padding(.vertical, 10)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Hinweis zu diesem Register").appFont(.caption, weight: .semibold).foregroundStyle(Theme.secondary)
                        TextEditor(text: Binding(get: { data.notes[r.rawValue] ?? "" }, set: { data.notes[r.rawValue] = $0 }))
                            .appFont(.body)
                            .frame(minHeight: 70)
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.border))
                            .sensitive()
                    }
                }
            }
            Text("Haken = für diese Fassung geprüft. Alles wird verschlüsselt im Tresor gespeichert.")
                .appFont(.caption).foregroundStyle(Theme.tertiary)
        }
    }

    private func entryRow(_ e: EmergencyEntry, actions: Bool) -> some View {
        let info = data.info(e.id)
        return HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: Binding(get: { info.checked }, set: { data.entries[e.id, default: .init()].checked = $0 }))
                .labelsHidden()
                .macCheckbox()
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(e.title).appFont(.callout, weight: .semibold).sensitive()
                    if !e.detail.isEmpty { Text("· \(e.detail)").appFont(.caption).foregroundStyle(Theme.secondary).lineLimit(1).sensitive() }
                }
                TextField("Hinweis für Angehörige …", text: Binding(get: { info.note }, set: { data.entries[e.id, default: .init()].note = $0 }))
                    .textFieldStyle(.roundedBorder)
                    .appFont(.callout)
                    .sensitive()
            }
            if actions {
                Picker("Im Notfall", selection: Binding(get: { info.action }, set: { data.entries[e.id, default: .init()].action = $0 })) {
                    Text("Im Notfall …").tag(EmergencyAction?.none)
                    ForEach(EmergencyAction.allCases) { Text($0.title).tag(EmergencyAction?.some($0)) }
                }
                .labelsHidden()
                .frame(width: 160)
            }
            Text(e.amount).appFont(.callout, monospacedDigit: true).sensitive(.amounts).frame(minWidth: 90, alignment: .trailing)
            if e.custom {
                Button { remove(e.id) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).foregroundStyle(Theme.tertiary).help("Eintrag entfernen")
            }
        }
        .padding(.vertical, 8)
    }

    private var firstStepsPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Was zuerst tun").appFont(.headline)
            Text("Diese Liste steht auch in der gedruckten Mappe – für die Menschen, die sich im Notfall kümmern.")
                .appFont(.caption).foregroundStyle(Theme.secondary)
            ForEach(Array(EmergencyFolder.firstSteps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(i + 1).").appFont(.callout, weight: .semibold).frame(width: 20, alignment: .trailing)
                    Text(step).appFont(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
        }
    }

    private var savePopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Notfallmappe sichern").appFont(.headline)
            Toggle("Mit Passwort schützen", isOn: $usePassword).macCheckbox()
            if usePassword {
                SecureField("Passwort für die PDF-Datei", text: $password).textFieldStyle(.roundedBorder)
                Text("Gib das Passwort deinen Vertrauenspersonen getrennt von der Datei.").appFont(.caption).foregroundStyle(Theme.secondary)
            }
            HStack {
                Spacer()
                Button("Sichern …") { saveOpen = false; savePDF() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(usePassword && password.isEmpty)
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private func savePDF() {
        let date = Date().formatted(date: .long, time: .omitted)
        let all = auto
        let sections = EmergencyFolder.printSections(auto: all, data: data)
        let pages = EmergencyFolder.pages(sections, perPage: 24)
        var views: [AnyView] = [AnyView(EmergencyFolderCover(notes: data.notes[EmergencyRegister.persons.rawValue] ?? "", date: date))]
        views += pages.enumerated().map { i, p in AnyView(EmergencyFolderPage(sections: p, number: i + 2, date: date)) }
        views.append(AnyView(EmergencyFolderPage(
            sections: [.init(title: String(localized: "Was zuerst tun"),
                             rows: EmergencyFolder.firstSteps.enumerated().map { .init(title: "\($0.offset + 1). \($0.element)", detail: "") })],
            number: pages.count + 2, date: date)))
        guard var pdf = PDFPage.data(pages: views.map { AnyView($0.environment(\.colorScheme, .light)) }, size: FinanceReportPage.size) else { return }
        if usePassword, !password.isEmpty, let doc = PDFDocument(data: pdf),
           let locked = doc.dataRepresentation(options: [PDFDocumentWriteOption.userPasswordOption: password,
                                                         PDFDocumentWriteOption.ownerPasswordOption: password]) {
            pdf = locked
        }
        password = ""
        updated = AnalysisRange.iso(Date(), .current)
        data.lastVersion = Dictionary(all.map { ($0.id, $0.title) }, uniquingKeysWith: { a, _ in a })
        model.presentExportFile(data: pdf, format: .pdf, filename: String(localized: "Notfallmappe") + ".pdf")
    }

    // MARK: - Data

    private func add(_ title: String, to r: EmergencyRegister) {
        let t = title.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        data.custom.append(EmergencyCustomEntry(register: r, title: t))
        newTitle = ""
    }

    private func remove(_ id: String) {
        data.custom.removeAll { $0.id == id }
        data.entries[id] = nil
    }

    private func load() async {
        let result = try? await model.vaultOffMain { vault in
            (try vault.getSetting(key: EmergencyData.key), try vault.getSetting(key: EmergencyFolder.notesKey),
             try vault.listStandingOrders(accountIds: []))
        }
        guard let (json, oldNotes, o) = result ?? nil else { return }
        var d = EmergencyData.decode(json)
        // the earlier single notes field becomes the note of register 1
        if json == nil, let oldNotes, !oldNotes.isEmpty { d.notes[EmergencyRegister.persons.rawValue] = oldNotes }
        orders = o
        data = d
        loaded = true
    }

    /// Writes the folder shortly after the last change (typing does not write on every key).
    private func store(_ d: EmergencyData) {
        saveTask?.cancel()
        let json = d.json
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            _ = try? await model.vaultOffMain { try $0.setSetting(key: EmergencyData.key, value: json) }
        }
    }
}

private struct StateDot: View {
    let state: EmergencyRegisterState

    var body: some View {
        ZStack {
            Circle().strokeBorder(state == .empty ? Theme.tertiary : (state == .done ? Theme.inflow : Theme.warning), lineWidth: 1.5)
            if state == .done { Circle().fill(Theme.inflow) }
            if state == .partial { Circle().trim(from: 0.25, to: 0.75).fill(Theme.warning).rotationEffect(.degrees(0)) }
        }
        .frame(width: 9, height: 9)
    }
}
