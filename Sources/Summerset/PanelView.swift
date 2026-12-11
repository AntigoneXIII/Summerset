import ServiceManagement
import SwiftUI

struct PanelView: View {
    @ObservedObject var engine: Engine
    @ObservedObject var settings: Preferences
    var onQuit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            now
            Divider()
            if settings.mode == .schedule {
                DayStrip(settings: settings)
                schedule
                Divider()
            }
            footer
        }
        .padding(16)
        .frame(width: 320)
    }

    // MARK: Now

    private var now: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(headline).font(.headline)
                Spacer()
                Toggle("", isOn: $settings.enabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .help("Turn Summerset on or off")
            }
            Picker("", selection: $settings.mode) {
                Text("Schedule").tag(Mode.schedule)
                Text("Always on").tag(Mode.always)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: settings.mode) { _ in engine.followSchedule() }

            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            LabeledSlider(label: "Red", value: Binding(
                get: { engine.level.warmth },
                set: { engine.setManual(warmth: $0) }
            ), swatch: ColorMath.tint(for: Level(warmth: engine.level.warmth, dim: 0)))

            LabeledSlider(label: "Dim", value: Binding(
                get: { engine.level.dim },
                set: { engine.setManual(warmth: engine.level.warmth, dim: $0) }
            ), range: 0...0.8)

            if (engine.manual != nil && settings.mode == .schedule) || engine.pausedUntil != nil {
                Button(engine.pausedUntil != nil ? "Resume now" : "Go back to the schedule") {
                    engine.pausedUntil != nil ? engine.resume() : engine.followSchedule()
                }
                .buttonStyle(.link)
            }
        }
    }

    private var headline: String {
        if !settings.enabled { return "Off" }
        if engine.pausedUntil != nil { return "Paused" }
        if settings.mode == .always { return "Always on" }
        return engine.phase.rawValue
    }

    private var detail: String {
        let next = engine.nextChange
        let at = next.at.formatted(date: .omitted, time: .shortened)
        if !settings.enabled { return "The screen keeps its normal colours." }
        if let until = engine.pausedUntil {
            return "Normal colours until \(until.formatted(date: .omitted, time: .shortened))."
        }
        if settings.mode == .always {
            return "The screen stays at this level all day and night."
        }
        if let until = engine.manualUntil {
            return "Held where you set it until \(until.formatted(date: .omitted, time: .shortened)), then the schedule takes over."
        }
        return "\(next.phase.rawValue) starts at \(at)."
    }

    // MARK: Schedule

    private var schedule: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Schedule").font(.subheadline.weight(.semibold))

            TimeRow(label: "Day starts", minutes: $settings.morning)

            TimeRow(label: "Evening starts", minutes: $settings.evening)
            LabeledSlider(label: "Red", value: $settings.eveningWarmth, indent: true,
                          swatch: ColorMath.tint(for: Level(warmth: settings.eveningWarmth, dim: 0)))

            TimeRow(label: "Night starts", minutes: $settings.night)
            LabeledSlider(label: "Red", value: $settings.nightWarmth, indent: true,
                          swatch: ColorMath.tint(for: Level(warmth: settings.nightWarmth, dim: 0)))
            LabeledSlider(label: "Dim", value: $settings.nightDim, range: 0...0.8, indent: true)

            HStack {
                Text("Fade over")
                Spacer()
                Picker("", selection: $settings.fadeMinutes) {
                    ForEach([0, 10, 20, 40, 60, 90], id: \.self) { m in
                        Text(m == 0 ? "No fade" : "\(m) min").tag(m)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Menu("Pause") {
                Button("For 1 hour") { engine.pause(for: 3600) }
                Button("For 3 hours") { engine.pause(for: 3 * 3600) }
                Button("Until tomorrow morning") {
                    let morning = Schedule.nextDate(atMinute: settings.morning, after: Date())
                    engine.pause(for: morning.timeIntervalSinceNow)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Spacer()
            Toggle("Open at login", isOn: launchAtLogin)
                .toggleStyle(.checkbox)
            Spacer()
            Button("Quit", action: onQuit)
        }
        .controlSize(.small)
    }

    private var launchAtLogin: Binding<Bool> {
        Binding(
            get: { SMAppService.mainApp.status == .enabled },
            set: { on in
                do {
                    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {
                    NSLog("Summerset: login item change failed: \(error)")
                }
            }
        )
    }
}

// MARK: - Pieces

struct LabeledSlider: View {
    let label: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var indent = false
    var swatch: Tint?

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .frame(width: indent ? 52 : 36, alignment: indent ? .trailing : .leading)
                .foregroundStyle(indent ? .secondary : .primary)
            Slider(value: $value, in: range)
            Text("\(Int((value * 100).rounded()))%")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
            if let s = swatch {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(red: s.red, green: s.green, blue: s.blue))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.secondary.opacity(0.4)))
                    .frame(width: 14, height: 14)
            } else {
                Color.clear.frame(width: 14, height: 14)
            }
        }
        .font(.callout)
    }
}

struct TimeRow: View {
    let label: String
    @Binding var minutes: Int

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            DatePicker("", selection: Binding(
                get: { Calendar.current.date(byAdding: .minute, value: minutes, to: Calendar.current.startOfDay(for: Date()))! },
                set: {
                    let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                    minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                }
            ), displayedComponents: .hourAndMinute)
            .labelsHidden()
            .datePickerStyle(.field)
            .fixedSize()
        }
        .font(.callout)
    }
}

/// The schedule drawn across 24 hours, with a mark at the current time.
struct DayStrip: View {
    @ObservedObject var settings: Preferences

    var body: some View {
        let schedule = Schedule(settings)
        VStack(spacing: 4) {
            Canvas { ctx, size in
                let steps = 144
                let w = size.width / CGFloat(steps)
                for i in 0..<steps {
                    let minute = Double(i) * 1440 / Double(steps)
                    let t = ColorMath.tint(for: schedule.level(atMinute: minute).level)
                    ctx.fill(Path(CGRect(x: CGFloat(i) * w, y: 0, width: w + 0.5, height: size.height)),
                             with: .color(Color(red: t.red, green: t.green, blue: t.blue)))
                }
                let x = size.width * CGFloat(Schedule.minuteOfDay(Date()) / 1440)
                ctx.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: size.height)), with: .color(.primary))
            }
            .frame(height: 18)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary.opacity(0.3)))

            HStack {
                ForEach([0, 6, 12, 18], id: \.self) { h in
                    Text(String(format: "%02d:00", h))
                    if h != 18 { Spacer() }
                }
                Spacer()
                Text("24:00")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}
