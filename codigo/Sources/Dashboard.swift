import SwiftUI
import Charts

struct ProgressDashboard: View {
    @EnvironmentObject var model: FocoModel
    @ViewState private var period: FocusPeriod = .week
    @ViewState private var anchor = Date()
    @ViewState private var from = Calendar.current.date(byAdding: .day, value: -6, to: Date())!
    @ViewState private var to = Date()
    @ViewState private var openCalendar: CalendarField?
    @ViewState private var selectedDate: Date?

    private enum CalendarField {
        case anchor, start, end
    }
    @ViewState private var visibleRecords = 20
    @ViewState private var selectedGoalID: String?
    @ViewState private var ratingRecord: FocusRecord?
    var metrics: FocusMetrics {
        FocusMetrics(state: model.state.filtered(forGoal: selectedGoalID), now: model.now, period: period, anchor: anchor, customStart: from, customEnd: to)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Mi progreso").font(.system(size: 26, weight: .medium, design: .rounded)).tracking(-1)
                Text("Tiempo de foco, tareas y avance en un mismo lugar.").font(.system(size: 14)).foregroundStyle(Color.focoSecondary)
            }
            VStack(alignment: .leading, spacing: 16) {
                Picker("Ver progreso por", selection: $period) { ForEach(FocusPeriod.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                Picker("Objetivo", selection: $selectedGoalID) {
                    Text("Todo mi foco").tag(nil as String?)
                    ForEach(model.goals) { goal in Text("\(goal.title)\(goal.closedAt != nil ? " · cerrado" : "")").tag(Optional(goal.id)) }
                }.pickerStyle(.menu).help("Todo mi foco incluye todos los objetivos y los bloques sin objetivo.")
                if period == .custom {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { rangeFields }
                        VStack(alignment: .leading, spacing: 10) { rangeFields }
                    }
                } else {
                    periodNavigation
                }
                Text(periodSummary)
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.foco)
            }.padding(18).panel()
            if let goal = model.goals.first(where: { $0.id == selectedGoalID }) {
                VStack(alignment: .leading, spacing: 14) {
                    Label(goal.title, systemImage: "target").font(.system(size: 18, weight: .medium, design: .rounded))
                    GoalTimeSummary(goal: goal, seconds: model.goalSeconds(goal.id))
                    Text("Acumulado de toda la vida del objetivo. En las fechas elegidas: \(durationLabel(metrics.total)).")
                        .font(.system(size: 12)).foregroundStyle(Color.focoSecondary)
                    if let note = goal.resultNote { DisclosureGroup("Nota del resultado") { Text(note).font(.system(size: 12)).padding(.top, 8) }.font(.system(size: 12)) }
                }.padding(22).panel()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 16)], spacing: 16) {
                metric("Tiempo en sesiones", value: durationLabel(metrics.total), detail: "Pausas excluidas", icon: "clock")
                metric("Promedio por día", value: durationLabel(metrics.dailyAverage), detail: "Incluye días sin actividad", icon: "calendar")
                metric("Promedio por sesión", value: durationLabel(metrics.sessionAverage), detail: "\(metrics.sessions.count) bloques terminados", icon: "circle.dotted.circle")
                metric("Días con sesiones", value: "\(metrics.activeDays) de \(metrics.dayCount)", detail: "Dentro de las fechas elegidas", icon: "sun.max")
            }
            if let quality = metrics.qualitySummary {
                HStack(alignment: .firstTextBaseline) {
                    Label("Calidad promedio", systemImage: "star")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text("\(quality.average.formatted(.number.precision(.fractionLength(1))))/10")
                        .monospacedDigit()
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 4)
                .accessibilityElement(children: .combine)
                Text("\(quality.count) \(quality.count == 1 ? "sesión valorada" : "sesiones valoradas") en este filtro")
                    .font(.system(size: 12)).foregroundStyle(Color.focoSecondary)
                    .padding(.horizontal, 18)
            }
            chartPanel
            TaskProgressPanel(interval: metrics.bounds, goalID: selectedGoalID).environmentObject(model)
            AchievementsView().environmentObject(model)
            DisclosureGroup("Comparar con el período anterior") { comparisonPanel.padding(.top, 12) }
                .font(.system(size: 13, weight: .medium))
            DisclosureGroup("Meta diaria") { goalPanel.padding(.top, 12) }
                .font(.system(size: 13, weight: .medium))
            if let deleted = model.deletedRecord {
                HStack {
                    Text("Sesión de \(durationLabel(deleted.seconds)) eliminada.")
                    Spacer()
                    Button("Deshacer") { model.undoDelete() }.buttonStyle(FocoSecondaryStyle())
                    Button { model.dismissUndo() } label: { Image(systemName: "xmark") }
                        .buttonStyle(.borderless).help("Cerrar aviso").accessibilityLabel("Cerrar aviso de sesión eliminada")
                }.font(.system(size: 12)).padding(16).panel()
            }
            if !metrics.sessions.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Sesiones del período").font(.system(size: 16, weight: .semibold))
                    ForEach(Array(metrics.sessions.prefix(visibleRecords))) { record in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(Date(timeIntervalSince1970: record.startedAt).formatted(date: .abbreviated, time: .shortened)).font(.system(size: 12, weight: .medium))
                                Text(model.taskName(record.taskID) + " · " + model.goalName(record.goalID) + " · " + (record.completed ? "Temporizador completado" : "Sesión terminada manualmente")).font(.system(size: 12)).foregroundStyle(Color.focoSecondary)
                                if let rating = record.qualityRating {
                                    Text("Calidad: \(rating)/10").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.foco)
                                }
                                if let difficulty = record.difficulty {
                                    Text("Dificultad: \(difficulty.label)").font(.system(size: 12)).foregroundStyle(Color.focoSecondary)
                                }
                            }
                            Spacer()
                            Text(durationLabel(record.seconds)).font(.system(size: 14, weight: .medium, design: .rounded)).monospacedDigit()
                            Menu {
                                Button(record.qualityRating == nil && record.difficulty == nil ? "Valorar sesión…" : "Editar valoración…") { ratingRecord = record }
                                Picker("Objetivo del bloque", selection: Binding(get: { record.goalID }, set: { model.assignRecordGoal(record, id: $0) })) {
                                    Text("Sin objetivo").tag(nil as String?)
                                    ForEach(model.goals) { Text($0.title).tag(Optional($0.id)) }
                                }
                                if model.goals.isEmpty { Button("Crear un objetivo") { model.section = .goals } }
                            } label: { Image(systemName: "ellipsis").frame(width: 22, height: 24) }
                                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 22)
                                .help("Editar la valoración o el objetivo del bloque")
                                .accessibilityLabel("Opciones del bloque del \(Date(timeIntervalSince1970: record.startedAt).formatted(date: .abbreviated, time: .shortened))")
                            Button { model.deleteRecord(record) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).help("Borrar esta sesión").accessibilityLabel("Borrar sesión de \(Date(timeIntervalSince1970: record.startedAt).formatted(date: .abbreviated, time: .shortened))")
                        }
                        Divider().opacity(0.4)
                    }
                    if metrics.sessions.count > visibleRecords { Button("Mostrar más sesiones") { visibleRecords += 20 }.buttonStyle(FocoSecondaryStyle()) }
                }.padding(22).panel()
            }
            DisclosureGroup("Acerca de estos datos") {
                Text("Son tiempos registrados, no una medición de tu atención. Las pausas se excluyen. Las sesiones se agrupan por su fecha de inicio; el gráfico reparte el tiempo al cruzar medianoche. Los promedios diarios incluyen días sin actividad y hoy es parcial. Podés borrar un bloque y deshacer durante 8 segundos.")
                    .font(.system(size: 12)).foregroundStyle(Color.focoSecondary).padding(.top, 10)
            }.font(.system(size: 12))
        }
        .sheet(item: $ratingRecord) { record in
            SessionReviewSheet(record: record, isPrompt: false).environmentObject(model)
        }
        .onChange(of: metrics.bounds) { _, _ in selectedDate = nil; visibleRecords = 20 }
        .onChange(of: selectedGoalID) { _, _ in selectedDate = nil; visibleRecords = 20 }
        .onChange(of: model.state.revision) { _, _ in
            if let selectedGoalID, !model.goals.contains(where: { $0.id == selectedGoalID }) { self.selectedGoalID = nil }
        }
    }
    private var periodSummary: String {
        let start = metrics.bounds.start
        let end = Calendar.current.date(byAdding: .day, value: -1, to: metrics.bounds.end)!
        let first = start.formatted(date: .abbreviated, time: .omitted)
        guard start != end else { return first }
        return "\(first) – \(end.formatted(date: .abbreviated, time: .omitted))"
    }

    private var periodNavigation: some View {
        HStack(spacing: 8) {
            Button { anchor = metrics.previousAnchor } label: {
                Image(systemName: "chevron.left")
            }.help("Período anterior").accessibilityLabel("Período anterior")
            Button {
                if let next = metrics.nextAnchor { anchor = next }
            } label: {
                Image(systemName: "chevron.right")
            }.disabled(metrics.nextAnchor == nil).help("Período siguiente").accessibilityLabel("Período siguiente")
            Button("Ir a hoy") { anchor = model.now }.disabled(metrics.nextAnchor == nil)
            calendarButton("Ir a fecha", field: .anchor, date: $anchor, showDate: false)
        }.buttonStyle(FocoSecondaryStyle())
    }

    @ViewBuilder private var rangeFields: some View {
        calendarButton("Desde", field: .start, date: Binding(get: { from }, set: { date in
            from = date
            if Calendar.current.startOfDay(for: to) < Calendar.current.startOfDay(for: date) { to = date }
        }))
        calendarButton("Hasta", field: .end, date: Binding(get: { to }, set: { date in
            to = date
            if Calendar.current.startOfDay(for: from) > Calendar.current.startOfDay(for: date) { from = date }
        }))
        Button("Hasta hoy") { to = model.now }.buttonStyle(FocoSecondaryStyle())
    }

    private func calendarButton(_ title: String, field: CalendarField, date: Binding<Date>, showDate: Bool = true) -> some View {
        let value = date.wrappedValue.formatted(date: .abbreviated, time: .omitted)
        return Button { openCalendar = field } label: {
            Label(showDate ? "\(title) \(value)" : title, systemImage: "calendar")
                .fixedSize()
        }
        .buttonStyle(FocoSecondaryStyle())
        .popover(isPresented: Binding(get: { openCalendar == field }, set: { presented in
            if !presented && openCalendar == field { openCalendar = nil }
        })) {
            VStack(alignment: .leading, spacing: 12) {
                DatePicker(title, selection: date, in: ...model.now, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                Button("Listo") { openCalendar = nil }
                    .keyboardShortcut(.defaultAction)
            }.padding(16).frame(width: 290)
        }
    }
    func metric(_ title: String, value: String, detail: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.focoSecondary)
            Text(value).font(.system(size: 29, weight: .light, design: .rounded)).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
            Text(detail).font(.system(size: 12)).foregroundStyle(Color.focoSecondary).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, minHeight: 110, maxHeight: 110, alignment: .topLeading).padding(18).panel()
    }
    var chartPanel: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack {
                Text(metrics.chartUnit == .hour ? "Tu día, hora a hora" : metrics.chartUnit == .month ? "Tiempo por mes" : "Tiempo por día").font(.system(size: 16, weight: .semibold))
                Spacer()
                Text("minutos").font(.system(size: 11)).foregroundStyle(Color.focoSecondary)
            }
            if metrics.total == 0 && period != .week {
                VStack(spacing: 9) {
                    Image(systemName: "chart.bar.xaxis").font(.system(size: 28, weight: .light)).foregroundStyle(Color.foco)
                    Text("Todavía no hay tiempo registrado en estas fechas.").font(.system(size: 13)).multilineTextAlignment(.center)
                    Text("Probá otro período o empezá una sesión.").font(.system(size: 11)).foregroundStyle(Color.focoSecondary)
                }.frame(maxWidth: .infinity, minHeight: 180)
            } else {
                Chart(metrics.points) { point in
                    BarMark(x: .value("Fecha", point.date, unit: metrics.chartUnit), y: .value("Minutos", point.seconds / 60), width: .ratio(0.42))
                        .foregroundStyle(Color.foco.gradient).cornerRadius(4)
                        .accessibilityLabel(point.date.formatted(date: .abbreviated, time: metrics.chartUnit == .hour ? .shortened : .omitted))
                        .accessibilityValue(durationLabel(point.seconds))
                }
                .chartXScale(domain: metrics.bounds.start...metrics.chartEnd)
                .chartXAxis {
                    if period == .week {
                        AxisMarks(values: metrics.points.map(\.date)) { value in
                            AxisGridLine()
                            AxisTick()
                            AxisValueLabel(centered: true) {
                                if let date = value.as(Date.self) {
                                    VStack(spacing: 2) {
                                        Text(date, format: .dateTime.weekday(.abbreviated))
                                        Text(date, format: .dateTime.day())
                                    }.font(.system(size: 10))
                                }
                            }
                        }
                    } else { AxisMarks() }
                }
                .chartXSelection(value: $selectedDate)
                .chartYScale(domain: 0...max(1, (metrics.points.map { $0.seconds / 60 }.max() ?? 1) * 1.15))
                .frame(height: 220)
                if let selectedDate, let point = metrics.points.first(where: { Calendar.current.isDate($0.date, equalTo: selectedDate, toGranularity: metrics.chartUnit) }) {
                    Text("\(point.date.formatted(date: .abbreviated, time: metrics.chartUnit == .hour ? .shortened : .omitted)): \(durationLabel(point.seconds))").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.foco)
                } else { Text("Tocá o arrastrá sobre el gráfico para ver el detalle.").font(.system(size: 11)).foregroundStyle(Color.focoSecondary) }
            }
        }.padding(22).panel()
    }
    var comparisonPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("¿Cómo viene tu constancia?", systemImage: "chart.line.uptrend.xyaxis").font(.system(size: 15, weight: .semibold))
            if let c = metrics.comparison {
                Text("\(durationLabel(c.current)) en \(c.days) días completos").font(.system(size: 20, weight: .medium, design: .rounded))
                Text("Frente a \(durationLabel(c.previous)) en los \(c.days) días inmediatamente anteriores.").font(.system(size: 12)).foregroundStyle(Color.focoSecondary)
                if c.previous > 0 {
                    let change = (c.current - c.previous) / c.previous * 100
                    Text("\(change >= 0 ? "+" : "")\(Int(change.rounded()))% de tiempo en sesiones").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.foco)
                } else { Text("Sin base anterior suficiente para calcular un porcentaje.").font(.system(size: 11)).foregroundStyle(Color.focoSecondary) }
                Text("Hoy se excluye de la comparación para no enfrentar un día parcial con uno completo. Más tiempo no implica por sí solo mayor calidad de concentración.").font(.system(size: 11)).foregroundStyle(Color.focoSecondary).fixedSize(horizontal: false, vertical: true)
            } else { Text("La comparación aparece cuando el filtro incluye al menos un día completo.").font(.system(size: 12)).foregroundStyle(Color.focoSecondary) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(22).panel()
    }
    var goalPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tu meta de hoy").font(.system(size: 15, weight: .semibold))
            Toggle("Usar una meta diaria", isOn: $model.goalEnabled)
            if model.goalEnabled {
                Stepper("\(model.goalMinutes) minutos", value: $model.goalMinutes, in: 5...720, step: 5)
                ProgressView(value: min(1, model.totalToday / Double(model.goalMinutes * 60))).tint(Color.foco)
                Text("\(durationLabel(model.totalToday)) de \(model.goalMinutes) min hoy. Vos elegís la meta; no hace falta subirla todos los días.").font(.system(size: 11)).foregroundStyle(Color.focoSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(22).panel()
    }
}

struct SessionReviewSheet: View {
    @EnvironmentObject private var model: FocoModel
    @Environment(\.dismiss) private var dismiss
    let record: FocusRecord
    let isPrompt: Bool
    @ViewState private var rating: Int?
    @ViewState private var difficulty: FocusDifficulty?
    @ViewState private var errorText: String?

    init(record: FocusRecord, isPrompt: Bool) {
        self.record = record
        self.isPrompt = isPrompt
        _rating = ViewState(initialValue: record.qualityRating)
        _difficulty = ViewState(initialValue: record.difficulty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("¿Cómo fue tu sesión?")
                .font(.system(size: 23, weight: .medium, design: .rounded))
            Text("\(durationLabel(record.seconds)) de foco. Registrá tu concentración y la dificultad del tema.")
                .font(.system(size: 13))
                .foregroundStyle(Color.focoSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker("Calidad", selection: $rating) {
                Text("Elegí del 1 al 10").tag(nil as Int?)
                ForEach(1...10, id: \.self) { value in Text("\(value)").tag(Optional(value)) }
            }
            Text("1 = muy disperso · 10 = muy concentrado")
                .font(.system(size: 12)).foregroundStyle(Color.focoSecondary)

            Picker("Dificultad del tema", selection: $difficulty) {
                Text("Sin indicar").tag(nil as FocusDifficulty?)
                ForEach(FocusDifficulty.allCases, id: \.self) { level in
                    Text(level.label).tag(Optional(level))
                }
            }
            .pickerStyle(.menu)
            if let errorText {
                Text(errorText).font(.system(size: 12)).foregroundStyle(.red)
            }

            HStack {
                Button(isPrompt ? "Omitir" : "Cancelar") {
                    if isPrompt { save(rating: nil, difficulty: nil) } else { dismiss() }
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Guardar") {
                    save(rating: rating, difficulty: difficulty)
                }
                .buttonStyle(FocoPrimaryStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(isPrompt && rating == nil && difficulty == nil)
            }
        }
        .padding(24)
        .frame(width: 350)
        .interactiveDismissDisabled(isPrompt)
    }

    private func save(rating: Int?, difficulty: FocusDifficulty?) {
        do {
            try model.setRecordReview(record, rating: rating, difficulty: difficulty)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
