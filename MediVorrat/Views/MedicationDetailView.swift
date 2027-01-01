import SwiftUI

struct MedicationDetailView: View {
    @Environment(Store.self) private var store
    let id: UUID

    var body: some View {
        if let m = store.medications.first(where: { $0.id == id }) {
            MedicationForm(med: m)
        } else {
            ContentUnavailableView("Entfernt", systemImage: "trash")
        }
    }
}

private struct MedicationForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Medication
    @State private var countText = ""
    @State private var packText: String
    @State private var healthMeds: [HealthMedication] = []
    @State private var confirmDelete = false
    @State private var showScan = false
    private enum Field { case count, name, strength, packSize }
    @FocusState private var focused: Field?

    init(med: Medication) {
        _draft = State(initialValue: med)
        _packText = State(initialValue: med.packSize.map(String.init) ?? "")
    }

    /// Eingabe als Text, damit „Übernehmen“ sofort reagiert (value:-Felder übernehmen erst beim Verlassen)
    private var countValue: Double? {
        Double(countText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    private var stored: Medication? { store.medications.first { $0.id == draft.id } }

    var body: some View {
        let f = store.forecast(draft)
        Form {
            Section {
                if let c = f.current, let days = f.daysLeft, let until = f.until {
                    LabeledContent("Aktuell") { Text("\(c.halfSteps.pieces) Stück").monospacedDigit() }
                    LabeledContent("Reicht") { Text("\(days) Tage, bis \(until.shortDay)") }
                    if let o = f.orderBy {
                        LabeledContent("Rezept anfordern bis") { Text(o.shortDay) }
                    }
                    HStack { Text("Status"); Spacer(); StatusTag(status: f.status) }
                }
                if draft.stock == nil {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Wie viele hast du noch?")
                            .font(.headline)
                        Text("Dann rechnet MediVorrat aus, wie lange dein Vorrat reicht.")
                            .font(.subheadline)
                            .foregroundStyle(Color.subtleText)
                    }
                    .accessibilityElement(children: .combine)
                }
                HStack {
                    TextField("Vorhandener Bestand", text: $countText)
                        .keyboardType(.decimalPad)
                        .focused($focused, equals: .count)
                    Button("Übernehmen") { applyCount() }
                        .buttonStyle(.borderless)
                        .fontWeight(.semibold)
                        .disabled(countValue == nil)
                }
                Button { showScan = true } label: {
                    Label("Packung scannen", systemImage: "barcode.viewfinder")
                }
                if let p = draft.packSize {
                    Button { receivedPack() } label: {
                        Label("Packung erhalten (+\(p))", systemImage: "shippingbox")
                    }
                    .disabled(f.status == .missing)
                }
            } header: {
                Text("Bestand")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Zähle alles, was du noch hast, auch angebrochene Packungen. Die Zahl ersetzt den bisherigen Bestand.")
                    if store.settings.healthConnected && draft.healthName != nil {
                        Text("Abgezogen wird, was du in Apple Health als „genommen“ protokollierst.")
                    } else if draft.isWeekly {
                        Text("Abgezogen wird am Einnahmetag die Menge aus dem Einnahmeplan.")
                    } else {
                        Text("Abgezogen wird pro Tag die Menge aus dem Einnahmeplan.")
                    }
                }
            }

            let packs = store.packs(for: draft.id)
            if !packs.isEmpty {
                Section {
                    ForEach(packs) { pack in
                        LabeledContent(pack.label) {
                            Text("\(pack.size) Stück")
                        }
                        .swipeActions {
                            Button("Entfernen", role: .destructive) { store.removePack(key: pack.key) }
                        }
                    }
                } header: {
                    Text("Bekannte Packungen")
                } footer: {
                    Text("Diese Packungen erkennt der Scan automatisch. Zum Entfernen nach links wischen.")
                }
            }

            prescriptionSection(f)

            Section("Angaben") {
                TextField("Name", text: $draft.name)
                    .focused($focused, equals: .name)
                    .submitLabel(.done)
                TextField("Stärke, z. B. 80 mg", text: $draft.strength)
                    .focused($focused, equals: .strength)
                    .submitLabel(.done)
                Picker("Einnahme", selection: weeklyBinding) {
                    Text("Täglich").tag(false)
                    Text("Wöchentlich").tag(true)
                }
                .pickerStyle(.segmented)
                if let wd = draft.weeklyDay {
                    Picker("Wochentag", selection: Binding(
                        get: { wd },
                        set: { day in changePlan { $0.weeklyDay = day } }
                    )) {
                        ForEach(Calc.orderedWeekdays, id: \.self) { day in
                            Text(Calc.weekdayName(day, short: false)).tag(day)
                        }
                    }
                }
                IntakeEditor(intake: $draft.intake, isWeekly: draft.isWeekly)
                LabeledContent("Stück pro Packung") {
                    TextField("z. B. 100", text: $packText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .focused($focused, equals: .packSize)
                }
                Toggle("Pausiert", isOn: $draft.isPaused)
            }

            if store.settings.healthConnected {
                Section {
                    Picker("Verknüpft mit", selection: Binding(
                        get: { draft.healthName },
                        set: { name in changePlan { $0.healthName = name } }
                    )) {
                        Text("Nicht verknüpft").tag(String?.none)
                        ForEach(pickerOptions, id: \.self) { name in
                            Text(label(for: name)).tag(String?.some(name))
                        }
                    }
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("Nicht verknüpfte Medikamente rechnen nach Einnahmeplan.")
                }
            }

            Section {
                Button("Medikament entfernen", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle(draft.name)
        .pageForm()
        .tint(Color.accent)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            if focused != nil {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    if focused == .count {
                        Button("Übernehmen") { applyCount() }
                            .fontWeight(.semibold)
                            .disabled(countValue == nil)
                    } else {
                        Button("Fertig") { focused = nil }
                            .fontWeight(.semibold)
                    }
                }
            }
        }
        .confirmationDialog("\(draft.name) entfernen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Entfernen", role: .destructive) {
                store.delete(draft.id)
                dismiss()
            }
        }
        .sheet(isPresented: $showScan) { PackScanView(medicationID: draft.id) }
        .task { await loadHealthMeds() }
        .onChange(of: draft) { _, new in store.update(new) }
        .onChange(of: stored) { _, new in
            if let new, new != draft { draft = new }
        }
        .onChange(of: packText) { _, text in
            let value = Int(text.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? $0 : nil }
            if draft.packSize != value { draft.packSize = value }
        }
        .onChange(of: draft.packSize) { _, value in
            // Änderung von außen (z. B. Scan) ins Feld übernehmen, solange nicht getippt wird
            if focused != .packSize { packText = value.map(String.init) ?? "" }
        }
    }

    private func prescriptionSection(_ f: Forecast) -> some View {
        Section {
            if let d = draft.orderedOn {
                LabeledContent("Angefragt am") { Text(d.shortDay) }
                Button("Anfrage zurücksetzen") { draft.orderedOn = nil }
            } else {
                Button("Als angefragt markieren") { draft.orderedOn = .now }
                    .disabled(f.status == .paused)
            }
            Toggle("Eigener Vorlauf", isOn: Binding(
                get: { draft.leadDays != nil },
                set: { on in draft.leadDays = on ? store.settings.leadDays : nil }
            ))
            if let lead = draft.leadDays {
                Stepper("Vorlauf: \(lead) Tage", value: Binding(
                    get: { lead },
                    set: { draft.leadDays = $0 }
                ), in: 3...90)
            }
        } header: {
            Text("Rezept")
        } footer: {
            if draft.leadDays == nil {
                Text("Es gilt der Vorlauf aus den Einstellungen (\(store.settings.leadDays) Tage). Dauert die Beschaffung länger, zum Beispiel aus dem Ausland, schalte einen eigenen Vorlauf ein.")
            } else {
                Text("Gilt nur für dieses Medikament. So viele Tage vor dem Ende des Vorrats erinnert dich MediVorrat an das Rezept.")
            }
        }
    }

    private var pickerOptions: [String] {
        var names = healthMeds.filter { !$0.isArchived }.map(\.name)
        if let current = draft.healthName, !names.contains(current) { names.append(current) }
        return names
    }

    private func label(for name: String) -> String {
        if let nick = healthMeds.first(where: { $0.name == name })?.nickname, !nick.isEmpty { return nick }
        return name
    }

    private func loadHealthMeds() async {
        guard store.settings.healthConnected, HealthSync.shared.isAvailable else { return }
        healthMeds = (try? await HealthSync.shared.medications()) ?? []
    }

    private func applyCount() {
        guard let c = countValue else { return }
        draft.stock = max(0, c)
        draft.stockDate = .now
        draft.consumedSinceStock = 0
        countText = ""
        focused = nil
    }

    private func receivedPack() {
        guard let p = draft.packSize, let current = store.forecast(draft).current else { return }
        draft.stock = current.halfSteps + Double(p)
        draft.stockDate = .now
        draft.consumedSinceStock = 0
        draft.orderedOn = nil
        store.noteHappyMoment()
    }

    /// Täglich ↔ wöchentlich bzw. ohne Wochentag-Angabe: aktueller Wochentag als Vorgabe
    private var weeklyBinding: Binding<Bool> {
        Binding(
            get: { draft.weeklyDay != nil },
            set: { on in
                guard on != (draft.weeklyDay != nil) else { return }
                changePlan {
                    $0.weeklyDay = on ? Calendar.current.component(.weekday, from: .now) : nil
                    $0.dayTimes = nil
                }
            }
        )
    }

    /// Wechsel zwischen „nach Plan“ und „aus Health“, zwischen täglich und wöchentlich oder des Wochentags.
    /// Der aktuelle Stand wird nach dem alten Plan festgeschrieben, damit nichts doppelt oder gar nicht
    /// abgezogen wird – und zwar in EINER Änderung von draft. (Vorher: Umstellen und Festschreiben in zwei
    /// Schritten über onChange; draft und Store haben sich dabei gegenseitig hin- und hergesetzt → Hänger/Absturz.)
    private func changePlan(_ change: (inout Medication) -> Void) {
        let before = draft
        var new = draft
        change(&new)
        guard new != before else { return }
        if new.stock != nil, let current = store.forecast(before).current {
            new.stock = current.halfSteps
            new.stockDate = .now
            new.consumedSinceStock = 0
        }
        draft = new
    }
}

/// Menge eingeben: entweder als Tagesmenge oder je Tageszeit (z. B. ½ morgens und ½ abends).
/// Liefert mehrere Zeilen – im Formular wie im Scan-Dialog.
struct IntakeEditor: View {
    @Binding var intake: Intake
    var isWeekly = false

    var body: some View {
        if !isWeekly {
            Toggle("Nach Tageszeit", isOn: Binding(
                get: { intake.usesTimes },
                set: { intake.setUsesTimes($0) }
            ))
        }
        if intake.usesTimes && !isWeekly {
            ForEach(DayTime.allCases) { time in
                Stepper(value: Binding(
                    get: { intake.amount(time) },
                    set: { intake.set(time, $0) }
                ), in: 0...20, step: 0.5) {
                    LabeledContent(time.label) {
                        Text(verbatim: intake.amount(time).pieces).monospacedDigit()
                    }
                }
            }
            LabeledContent("Zusammen pro Tag") {
                Text("\(intake.dose.pieces) Stück").monospacedDigit()
            }
        } else {
            DoseChips(dose: $intake.dose)
            Stepper(value: $intake.dose, in: 0...20, step: 0.5) {
                LabeledContent(isWeekly ? LocalizedStringKey("Stück pro Woche") : LocalizedStringKey("Stück pro Tag")) {
                    Text(verbatim: intake.dose.pieces).monospacedDigit()
                }
            }
        }
    }
}

/// Schnellauswahl für die Menge – macht sichtbar, dass auch halbe Tabletten gehen.
/// Andere Mengen weiter über den Stepper darunter.
struct DoseChips: View {
    @Binding var dose: Double
    private let options: [Double] = [0.5, 1, 1.5, 2]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { value in
                let isOn = dose == value
                Button { dose = value } label: {
                    Text(verbatim: value.pieces)
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isOn ? Color.accent.opacity(0.18) : Color.pillBg, in: .rect(cornerRadius: 10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(isOn ? Color.accent : Color.pillBorder, lineWidth: isOn ? 2 : 1)
                        }
                        .foregroundStyle(.primary)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(value.formatted()) Stück"))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}
