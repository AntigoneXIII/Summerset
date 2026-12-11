import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

enum PanelPage { case main, shortcuts }

struct PanelView: View {
    @ObservedObject var engine: Engine
    @ObservedObject var settings: Preferences
    @ObservedObject var hotkeys: Hotkeys = .shared
    @State var page: PanelPage = .main
    var onQuit: () -> Void = {}

    var body: some View {
        Group {
            switch page {
            case .main: main
            case .shortcuts: ShortcutsPage(hotkeys: hotkeys, onBack: { page = .main })
            }
        }
        .frame(width: 330)
    }

    // MARK: Main page

    private var main: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                header
                ModeSwitch(mode: $settings.mode)
                    .onChange(of: settings.mode) { _ in engine.followSchedule() }
                nowCard
                shortcutHint
                if settings.mode == .schedule {
                    scheduleSection
                }
            }
            .padding(16)

            Divider()
            footer
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Brand.orange)
                Brand.markImage.resizable().frame(width: 17, height: 17).foregroundStyle(Color(white: 0.94))
            }
            .frame(width: 28, height: 28)
            Text("Summerset").font(.system(size: 15, weight: .semibold))
            Spacer()
            Toggle("", isOn: $settings.enabled)
                .toggleStyle(.switch)
                .tint(Brand.orange)
                .controlSize(.small)
                .labelsHidden()
                .help(settings.enabled ? "Turn Summerset off" : "Turn Summerset on")
        }
    }

    private var nowCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(headline).font(.system(size: 17, weight: .semibold))
                    Spacer()
                    if engine.pausedUntil != nil {
                        Button("Resume") { engine.resume() }.buttonStyle(.link)
                    } else if engine.manual != nil && settings.mode == .schedule && settings.enabled {
                        Button("Back to schedule") { engine.followSchedule() }.buttonStyle(.link)
                    }
                }
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            GradientSlider(title: "Red", value: Binding(
                get: { engine.level.warmth },
                set: { engine.setManual(warmth: $0) }
            ), track: Brand.warmthGradient)

            GradientSlider(title: "Dim", value: Binding(
                get: { engine.level.dim },
                set: { engine.setManual(warmth: engine.level.warmth, dim: $0) }
            ), range: 0...0.8, track: Brand.dimGradient)
        }
        .padding(14)
        .background(Card())
        .opacity(settings.enabled ? 1 : 0.6)
    }

    @ViewBuilder private var shortcutHint: some View {
        let up = hotkeys.shortcuts[.moreRed]?.display
        let down = hotkeys.shortcuts[.lessRed]?.display
        Button { page = .shortcuts } label: {
            HStack(spacing: 6) {
                Image(systemName: "keyboard")
                if let up, let down {
                    Text("Press \(Text(up).fontWeight(.medium)) or \(Text(down).fontWeight(.medium)) in any app to change red")
                } else {
                    Text("Set up keyboard shortcuts")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Change keyboard shortcuts")
        .padding(.top, -4)
    }

    private var headline: String {
        if !settings.enabled { return "Off" }
        if engine.pausedUntil != nil { return "Paused" }
        if settings.mode == .always { return "Always on" }
        return engine.phase.rawValue
    }

    private var detail: String {
        let time: (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }
        if !settings.enabled { return "Your screen has its normal colours. Move a slider to turn Summerset back on." }
        if let until = engine.pausedUntil { return "Normal colours until \(time(until))." }
        if settings.mode == .always { return "Your screen stays at this level all day and night." }
        if let until = engine.manualUntil { return "You set this level. The schedule takes over again at \(time(until))." }
        let next = engine.nextChange
        return "\(next.phase.rawValue) starts at \(time(next.at))."
    }

    // MARK: Schedule

    @State private var expanded: Phase?

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Schedule").font(.system(size: 13, weight: .semibold))
            DayStrip(settings: settings)

            SunSettings(settings: settings, locator: .shared)
                .background(Card())

            VStack(spacing: 0) {
                PhaseRow(phase: .day, minutes: $settings.morning, summary: "Normal colours",
                         sunMinutes: sunInUse ? settings.effectiveMorning : nil,
                         tint: .neutral, expanded: $expanded) { EmptyView() }
                Divider().padding(.leading, 34)
                PhaseRow(phase: .evening, minutes: $settings.evening,
                         summary: "Red \(pct(settings.eveningWarmth))",
                         sunMinutes: sunInUse ? settings.effectiveEvening : nil,
                         tint: ColorMath.tint(for: Level(warmth: settings.eveningWarmth, dim: 0)),
                         expanded: $expanded) {
                    GradientSlider(title: "Red", value: $settings.eveningWarmth, track: Brand.warmthGradient)
                }
                Divider().padding(.leading, 34)
                PhaseRow(phase: .night, minutes: $settings.night,
                         summary: "Red \(pct(settings.nightWarmth))" + (settings.nightDim > 0.005 ? ", dimmed \(pct(settings.nightDim))" : ""),
                         tint: ColorMath.tint(for: Level(warmth: settings.nightWarmth, dim: 0)),
                         expanded: $expanded) {
                    GradientSlider(title: "Red", value: $settings.nightWarmth, track: Brand.warmthGradient)
                    GradientSlider(title: "Dim", value: $settings.nightDim, range: 0...0.8, track: Brand.dimGradient)
                }
                Divider()
                HStack {
                    Text("Fade between them").font(.callout)
                    Spacer()
                    Picker("", selection: $settings.fadeMinutes) {
                        ForEach([0, 10, 20, 40, 60, 90], id: \.self) { m in
                            Text(m == 0 ? "No fade" : "Over \(m) min").tag(m)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .background(Card())
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 14) {
            if engine.pausedUntil != nil {
                Button { engine.resume() } label: { Label("Resume", systemImage: "play.fill") }
                    .buttonStyle(.borderless)
            } else {
                Menu {
                    Button("For 1 hour") { engine.pause(for: 3600) }
                    Button("For 3 hours") { engine.pause(for: 3 * 3600) }
                    Button("Until tomorrow morning") {
                        engine.pause(for: Schedule.nextDate(atMinute: settings.effectiveMorning, after: Date()).timeIntervalSinceNow)
                    }
                } label: {
                    Label("Pause", systemImage: "pause.fill")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(!settings.enabled)
            }

            Button { page = .shortcuts } label: { Label("Shortcuts", systemImage: "keyboard") }
                .buttonStyle(.borderless)

            Spacer()

            Menu {
                Toggle("Open at login", isOn: launchAtLogin)
                Divider()
                Button("Quit Summerset", action: onQuit)
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Settings")
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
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

    private var sunInUse: Bool { settings.sun.map { if case .times = $0 { return true } else { return false } } ?? false }

    private func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
}

// MARK: - Shortcuts page

struct ShortcutsPage: View {
    @ObservedObject var hotkeys: Hotkeys
    var onBack: () -> Void

    @State private var recording: HotkeyAction?
    @State private var monitor: Any?
    @State private var rejected = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button(action: onBack) {
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)
                Spacer()
            }
            .font(.callout)

            VStack(alignment: .leading, spacing: 3) {
                Text("Keyboard shortcuts").font(.system(size: 17, weight: .semibold))
                Text("These work in every app, even when this panel is closed. Each press changes red by 10%.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                ForEach(Array(HotkeyAction.allCases.enumerated()), id: \.element) { index, action in
                    if index > 0 { Divider() }
                    HStack {
                        Text(action.title).font(.callout)
                        Spacer()
                        keyButton(for: action)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }
            .background(Card())

            Text(recording == nil
                 ? "To change a shortcut, click it and press the new keys."
                 : (rejected ? "Include ⌃, ⌥ or ⌘ in the shortcut, or use an F-key."
                             : "Press the new keys. Press Delete to remove the shortcut, or Esc to cancel."))
                .font(.caption)
                .foregroundStyle(rejected ? Brand.orange : .secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("Restore defaults") { stopRecording(); hotkeys.restoreDefaults() }
                    .controlSize(.small)
            }
        }
        .padding(16)
        .onDisappear { stopRecording() }
    }

    private func keyButton(for action: HotkeyAction) -> some View {
        let isRecording = recording == action
        return Button {
            isRecording ? stopRecording() : startRecording(action)
        } label: {
            Text(isRecording ? "Press keys" : (hotkeys.shortcuts[action]?.display ?? "None"))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(hotkeys.shortcuts[action] == nil && !isRecording ? .secondary : .primary)
                .frame(minWidth: 84)
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isRecording ? Brand.orange.opacity(0.14) : Color.primary.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(isRecording ? Brand.orange : .clear, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func startRecording(_ action: HotkeyAction) {
        stopRecording()
        recording = action
        rejected = false
        hotkeys.suspend(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let plain = event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording()
            } else if plain && (event.keyCode == UInt16(kVK_Delete) || event.keyCode == UInt16(kVK_ForwardDelete)) {
                hotkeys.set(nil, for: action)
                stopRecording()
            } else if let shortcut = Shortcut(event: event) {
                hotkeys.set(shortcut, for: action)
                stopRecording()
            } else {
                rejected = true
                NSSound.beep()
            }
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
        rejected = false
        hotkeys.suspend(false)
    }
}

// MARK: - Pieces

/// The grouped background used for each block of controls.
struct Card: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.primary.opacity(0.045))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5))
    }
}

/// Schedule or Always on.
struct ModeSwitch: View {
    @Binding var mode: Mode

    var body: some View {
        HStack(spacing: 2) {
            segment(.schedule, "Schedule", "clock")
            segment(.always, "Always on", "sun.max")
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
    }

    private func segment(_ value: Mode, _ title: String, _ icon: String) -> some View {
        let selected = mode == value
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { mode = value }
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(selected ? .primary : .secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Color(nsColor: .controlBackgroundColor) : .clear)
                    .shadow(color: .black.opacity(selected ? 0.15 : 0), radius: 1, y: 0.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A slider whose track shows the colours it produces.
struct GradientSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    let track: LinearGradient

    private let knob: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.callout)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                let span = range.upperBound - range.lowerBound
                let fraction = min(max((value - range.lowerBound) / span, 0), 1)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(track)
                        .frame(height: 8)
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
                        .frame(width: knob, height: knob)
                        .offset(x: (geo.size.width - knob) * fraction)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    let f = min(max((g.location.x - knob / 2) / (geo.size.width - knob), 0), 1)
                    value = range.lowerBound + f * span
                })
            }
            .frame(height: knob + 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            let step = 0.05
            switch direction {
            case .increment: value = min(value + step, range.upperBound)
            case .decrement: value = max(value - step, range.lowerBound)
            @unknown default: break
            }
        }
    }
}

/// One line of the schedule: colour, name, start time. Click it to show its sliders.
struct PhaseRow<Controls: View>: View {
    let phase: Phase
    @Binding var minutes: Int
    let summary: String
    /// When set, this start time comes from the sun and is shown instead of the editable time.
    var sunMinutes: Int? = nil
    let tint: Tint
    @Binding var expanded: Phase?
    @ViewBuilder var controls: Controls

    private var isOpen: Bool { expanded == phase }
    private var canOpen: Bool { phase != .day }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Brand.color(tint))
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.5))
                        .frame(width: 12, height: 12)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(phase.rawValue).font(.callout.weight(.medium))
                        Text(summary).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
                .onTapGesture { toggle() }

                if let sunMinutes {
                    HStack(spacing: 4) {
                        Image(systemName: phase == .day ? "sunrise.fill" : "sunset.fill")
                            .foregroundStyle(Brand.orange)
                        Text(Schedule.timeString(sunMinutes)).monospacedDigit()
                    }
                    .font(.callout)
                    .help(phase == .day ? "Day starts at sunrise" : "Evening starts at sunset")
                } else {
                    TimeField(minutes: $minutes)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: 12)
                    .opacity(canOpen ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture { toggle() }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if isOpen {
                VStack(spacing: 10) { controls }
                    .padding(.horizontal, 12)
                    .padding(.leading, 22)
                    .padding(.bottom, 12)
            }
        }
        .help(canOpen ? "Click to change how red \(phase.rawValue.lowercased()) is" : "")
    }

    private func toggle() {
        guard canOpen else { return }
        withAnimation(.easeOut(duration: 0.18)) { expanded = isOpen ? nil : phase }
    }
}

struct TimeField: View {
    @Binding var minutes: Int

    var body: some View {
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
                             with: .color(Brand.color(t)))
                }
                let x = size.width * CGFloat(Schedule.minuteOfDay(Date()) / 1440)
                ctx.fill(Path(roundedRect: CGRect(x: x - 2, y: 0, width: 4, height: size.height), cornerRadius: 2),
                         with: .color(.white))
                ctx.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: size.height)), with: .color(.black.opacity(0.75)))
            }
            .frame(height: 14)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))

            HStack {
                ForEach(["00:00", "06:00", "12:00", "18:00", "24:00"], id: \.self) { label in
                    Text(label)
                    if label != "24:00" { Spacer() }
                }
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.tertiary)
        }
        .help("Your schedule across the day. The line marks the time now.")
    }
}

// MARK: - Sunrise and sunset

struct SunSettings: View {
    @ObservedObject var settings: Preferences
    @ObservedObject var locator: Locator
    @State private var typing = false
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Follow sunrise and sunset").font(.callout.weight(.medium))
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle("", isOn: $settings.followSun)
                    .toggleStyle(.switch)
                    .tint(Brand.orange)
                    .controlSize(.small)
                    .labelsHidden()
            }
            if settings.followSun {
                placeControls
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .onChange(of: settings.followSun) { on in
            if on && settings.place == nil { locator.locate() }
        }
    }

    private var subtitle: String {
        guard settings.followSun else { return "Day and evening start at the times you set." }
        guard let place = settings.place else { return "Summerset needs to know roughly where you are." }
        let where_ = place.name.isEmpty ? "" : " in \(place.name)"
        switch settings.sun {
        case let .times(rise, set)?:
            return "Today\(where_): sunrise \(Schedule.timeString(rise)), sunset \(Schedule.timeString(set))."
        case .alwaysUp?:
            return "The sun doesn't set today\(where_), so your set times are used."
        default:
            return "The sun doesn't rise today\(where_), so your set times are used."
        }
    }

    @ViewBuilder private var placeControls: some View {
        if typing {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    TextField("City or town", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { locator.searchCity(query) }
                    Button("Search") { locator.searchCity(query) }
                        .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Cancel") { typing = false; query = ""; locator.clearResults() }
                        .buttonStyle(.borderless)
                }
                .controlSize(.small)
                if locator.searching {
                    ProgressView().controlSize(.small)
                }
                ForEach(locator.results, id: \.name) { place in
                    Button {
                        locator.choose(place)
                        typing = false
                        query = ""
                    } label: {
                        HStack {
                            Image(systemName: "mappin.and.ellipse").foregroundStyle(.secondary)
                            Text(place.name)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .font(.callout)
                    .padding(.vertical, 2)
                }
                statusMessage
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 14) {
                    Button {
                        locator.locate()
                    } label: {
                        Label(locator.status == .locating ? "Finding your location" : (settings.place == nil ? "Use my location" : "Update my location"),
                              systemImage: "location.fill")
                    }
                    .disabled(locator.status == .locating)
                    Button("Type a city instead") { typing = true }
                }
                .buttonStyle(.borderless)
                .font(.callout)
                statusMessage
            }
        }
    }

    @ViewBuilder private var statusMessage: some View {
        switch locator.status {
        case .denied:
            VStack(alignment: .leading, spacing: 4) {
                Text("Location access is off for Summerset. Turn it on in System Settings, or type a city.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open Location Services settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        case let .failed(message):
            Text(message)
                .font(.caption)
                .foregroundStyle(Brand.orange)
                .fixedSize(horizontal: false, vertical: true)
        default:
            EmptyView()
        }
    }
}
