import SwiftUI
import TodoCalendarCore

struct TaskComposerView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @EnvironmentObject private var taskStore: TaskStore
    var onAddTask: (TodoTask) -> Void = { _ in }
    @StateObject private var locationSearch = LocationSearchService()
    @StateObject private var speech = SpeechTaskInputController()

    @State private var title = ""
    @State private var notes = ""
    @State private var urgency: TaskUrgency = .normal
    @State private var startsAt = Date().addingTimeInterval(60 * 60)
    @State private var endsAt = Date().addingTimeInterval(90 * 60)
    @State private var usesTimeRange = false
    @State private var locationQuery = ""
    @State private var selectedLocation: TaskLocation?
    @State private var lastAutoAddedTranscript = ""
    @State private var isResolvingManualLocation = false
    @State private var manualLocationMessage: String?
    @State private var lastAddedMessage: String?
    @State private var showsMobileDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Label("快速录入", systemImage: "sparkles")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(AppTheme.ink)
                Spacer()
                if speech.isRecording {
                    Text("录音中")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.red, in: Capsule())
                }
            }

            if usesCompactLayout {
                mobileComposer
            } else {
                desktopComposer
            }
        }
        .padding(usesCompactLayout ? 12 : 16)
        .panelSurface(cornerRadius: 12)
        .onChange(of: locationQuery) { _, _ in
            selectedLocation = nil
            manualLocationMessage = nil
            locationSearch.clear()
        }
        .onChange(of: speech.transcript) { _, transcript in
            applySpeechTranscript(transcript, autoAdd: false)
        }
        .onChange(of: speech.finalizedTranscript) { _, transcript in
            Task { await applyFinalSpeechTranscript(transcript) }
        }
    }

    private var desktopComposer: some View {
        VStack(alignment: .leading, spacing: 13) {
            titleInputRow

            if !speech.transcript.isEmpty {
                Label(speech.transcript, systemImage: "quote.bubble")
                    .font(.caption)
                    .foregroundStyle(AppTheme.muted)
                    .lineLimit(2)
            }

            if let lastAddedMessage {
                Label(lastAddedMessage, systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.teal)
                    .lineLimit(2)
            }

            if speech.isRecording {
                Label("说完停顿 2 秒会自动保存", systemImage: "waveform")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.muted)
            }

            if let errorMessage = speech.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.red)
            }

            schedulingControls

            locationControls

            if let selectedLocation {
                Label(
                    "已选择：\(selectedLocation.name)",
                    systemImage: "location.fill"
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            } else if let manualLocationMessage {
                Text(manualLocationMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !locationSearch.results.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("选择地点")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.muted)

                    ForEach(locationSearch.results, id: \.self) { result in
                        Button {
                            selectedLocation = result
                            locationQuery = result.name
                            manualLocationMessage = "已选择：\(result.name)"
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "mappin.and.ellipse")
                                    .foregroundStyle(AppTheme.blue)
                                    .frame(width: 18)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.name)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.ink)
                                    if !result.address.isEmpty {
                                        Text(result.address)
                                            .font(.caption2)
                                            .foregroundStyle(AppTheme.muted)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer()
                            }
                            .padding(8)
                            .background(AppTheme.subtleFill, in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if locationSearch.isSearching {
                ProgressView()
            }

            TextField("备注", text: $notes, axis: .vertical)
                .textFieldStyle(.plain)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.56), in: RoundedRectangle(cornerRadius: 9))
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(AppTheme.panelStroke, lineWidth: 1)
                )
                .lineLimit(2...4)

            Button {
                addTask()
            } label: {
                Label("添加事项", systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(AppTheme.teal)
            .controlSize(.large)
            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private var mobileComposer: some View {
        VStack(alignment: .leading, spacing: 10) {
            titleField

            HStack(spacing: 8) {
                speechButton
                undoButton
                Button {
                    addTask()
                } label: {
                    Label("添加", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.teal)
                .controlSize(.large)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            mobileStatusMessages

            Button {
                withAnimation(.easeOut(duration: 0.18)) {
                    showsMobileDetails.toggle()
                }
            } label: {
                HStack {
                    Label("时间、地点、备注", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.bold))
                    Spacer()
                    Image(systemName: showsMobileDetails ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(AppTheme.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(AppTheme.subtleFill, in: RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)

            if showsMobileDetails {
                VStack(alignment: .leading, spacing: 12) {
                    schedulingControls
                    locationControls
                    locationResultMessages
                    locationCandidateList
                    if locationSearch.isSearching {
                        ProgressView()
                    }
                    notesField
                }
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private var mobileStatusMessages: some View {
        if !speech.transcript.isEmpty {
            Label(speech.transcript, systemImage: "quote.bubble")
                .font(.caption)
                .foregroundStyle(AppTheme.muted)
                .lineLimit(2)
        }

        if let lastAddedMessage {
            Label(lastAddedMessage, systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.teal)
                .lineLimit(2)
        }

        if speech.isRecording {
            Label("停顿 2 秒自动保存", systemImage: "waveform")
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.muted)
        }

        if let errorMessage = speech.errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.medium))
                .foregroundStyle(.red)
        }
    }

    @ViewBuilder
    private var titleInputRow: some View {
        if usesCompactLayout {
            VStack(alignment: .leading, spacing: 10) {
                titleField
                HStack(spacing: 10) {
                    speechButton
                    undoButton
                }
            }
        } else {
            HStack(spacing: 10) {
                titleField
                speechButton
                undoButton
            }
        }
    }

    private var titleField: some View {
        TextField("事项，例如：明天 9 点带合同去公司", text: $title)
            .font(.system(size: 16, weight: .medium, design: .rounded))
            .textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(AppTheme.panelStroke, lineWidth: 1)
            )
    }

    private var speechButton: some View {
        Button {
            Task { await toggleSpeech() }
        } label: {
            Label(speech.isRecording ? "停止录音" : "语音", systemImage: speech.isRecording ? "mic.fill" : "mic")
                .symbolRenderingMode(.hierarchical)
                .frame(maxWidth: usesCompactLayout ? .infinity : nil)
        }
        .buttonStyle(.borderedProminent)
        .tint(speech.isRecording ? .red : AppTheme.blue)
        .controlSize(.large)
        .help("语音输入")
    }

    private var undoButton: some View {
        Button {
            _ = taskStore.undoLastChange()
        } label: {
            Label("撤销", systemImage: "arrow.uturn.backward")
                .frame(maxWidth: usesCompactLayout ? .infinity : nil)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .help("撤销")
    }

    @ViewBuilder
    private var schedulingControls: some View {
        if usesCompactLayout {
            VStack(alignment: .leading, spacing: 12) {
                urgencyPicker
                dateControls
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                urgencyPicker
                    .frame(maxWidth: 320)
                dateControls
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var urgencyPicker: some View {
        Picker("紧急度", selection: $urgency) {
            ForEach(TaskUrgency.allCases) { item in
                Label(item.title, systemImage: "flag.fill")
                    .tag(item)
            }
        }
        .pickerStyle(.segmented)
    }

    private var dateControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            DatePicker("开始", selection: $startsAt)
                .datePickerStyle(.compact)
            Toggle("时间段", isOn: $usesTimeRange)
                .toggleStyle(.switch)
                .controlSize(.small)
            if usesTimeRange {
                DatePicker("结束", selection: $endsAt)
                    .datePickerStyle(.compact)
            }
        }
    }

    @ViewBuilder
    private var locationControls: some View {
        if usesCompactLayout {
            VStack(alignment: .leading, spacing: 9) {
                locationField
                resolveLocationButton
            }
        } else {
            HStack(spacing: 12) {
                locationField
                resolveLocationButton
            }
        }
    }

    private var locationField: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("地点")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.muted)
            TextField("地点", text: $locationQuery)
                .textFieldStyle(.plain)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.70), in: RoundedRectangle(cornerRadius: 9))
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(AppTheme.panelStroke, lineWidth: 1)
                )
        }
    }

    private var resolveLocationButton: some View {
        Button {
            Task { await resolveManualLocation() }
        } label: {
            Label("获取位置", systemImage: "antenna.radiowaves.left.and.right")
                .frame(maxWidth: usesCompactLayout ? .infinity : nil)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .disabled(locationQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isResolvingManualLocation)
        .help("手动查找地图中最接近的地点")
    }

    @ViewBuilder
    private var locationResultMessages: some View {
        if let selectedLocation {
            Label(
                "已选择：\(selectedLocation.name)",
                systemImage: "location.fill"
            )
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        } else if let manualLocationMessage {
            Text(manualLocationMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var locationCandidateList: some View {
        if !locationSearch.results.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("选择地点")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.muted)

                ForEach(locationSearch.results, id: \.self) { result in
                    Button {
                        selectedLocation = result
                        locationQuery = result.name
                        manualLocationMessage = "已选择：\(result.name)"
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "mappin.and.ellipse")
                                .foregroundStyle(AppTheme.blue)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.ink)
                                if !result.address.isEmpty {
                                    Text(result.address)
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.muted)
                                        .lineLimit(2)
                                }
                            }
                            Spacer()
                        }
                        .padding(8)
                        .background(AppTheme.subtleFill, in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var notesField: some View {
        TextField("备注", text: $notes, axis: .vertical)
            .textFieldStyle(.plain)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.56), in: RoundedRectangle(cornerRadius: 9))
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(AppTheme.panelStroke, lineWidth: 1)
            )
            .lineLimit(2...4)
    }

    private var usesCompactLayout: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private func toggleSpeech() async {
        if speech.isRecording {
            speech.stop(finalize: true)
        } else {
            await speech.start()
        }
    }

    private func applySpeechTranscript(_ transcript: String, autoAdd: Bool) {
        let parsed = TaskSpeechParser.parse(transcript)
        switch parsed.action {
        case .undo:
            _ = taskStore.undoLastChange()
        case .create:
            guard !parsed.title.isEmpty else { return }
            title = parsed.title
            urgency = parsed.urgency
            startsAt = parsed.startsAt
            applyParsedEndDate(parsed.endsAt)
            if let locationHint = parsed.locationHint, locationQuery != locationHint {
                locationQuery = locationHint
                lastAddedMessage = nil
            }

            if autoAdd {
                addTask()
            }
        }
    }

    private func applyFinalSpeechTranscript(_ transcript: String) async {
        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != lastAutoAddedTranscript else { return }
        lastAutoAddedTranscript = trimmed

        let parsed = TaskSpeechParser.parse(trimmed)
        switch parsed.action {
        case .undo:
            _ = taskStore.undoLastChange()
        case .create:
            guard !parsed.title.isEmpty else { return }
            title = parsed.title
            urgency = parsed.urgency
            startsAt = parsed.startsAt
            applyParsedEndDate(parsed.endsAt)

            if let locationHint = parsed.locationHint, !locationHint.isEmpty {
                locationQuery = locationHint
                selectedLocation = nil
            } else {
                selectedLocation = nil
            }

            addTask(locationOverride: parsed.locationHint)
        }
    }

    private func resolveManualLocation() async {
        let query = locationQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        isResolvingManualLocation = true
        defer { isResolvingManualLocation = false }

        let candidates = await locationSearch.candidateLocations(for: query)
        if candidates.isEmpty {
            selectedLocation = nil
            manualLocationMessage = "没有找到接近的地图地点，先保存文字地点"
        } else {
            selectedLocation = nil
            manualLocationMessage = "请选择一个地点"
        }
    }

    private func addTask() {
        addTask(locationOverride: nil)
    }

    private func addTask(locationOverride: String?) {
        applyTypedTextParsingIfNeeded()

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let trimmedOverride = locationOverride?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLocationQuery = locationQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let location: TaskLocation?
        if let selectedLocation, trimmedOverride == nil {
            location = selectedLocation
        } else if let trimmedOverride, !trimmedOverride.isEmpty {
            location = TaskLocation(name: trimmedOverride)
        } else if !trimmedLocationQuery.isEmpty {
            location = TaskLocation(name: trimmedLocationQuery)
        } else {
            location = nil
        }

        let task = TodoTask(
            title: trimmedTitle,
            notes: notes,
            urgency: urgency,
            startsAt: startsAt,
            endsAt: normalizedEndDate(),
            hasExplicitTime: true,
            location: location
        )
        taskStore.add(task)
        onAddTask(task)

        if let location, !location.isEmpty {
            lastAddedMessage = "已添加：\(trimmedTitle)，地点：\(location.name.isEmpty ? location.address : location.name)"
        } else {
            lastAddedMessage = "已添加：\(trimmedTitle)"
        }

        title = ""
        notes = ""
        urgency = .normal
        startsAt = Date().addingTimeInterval(60 * 60)
        endsAt = Date().addingTimeInterval(90 * 60)
        usesTimeRange = false
        locationQuery = ""
        selectedLocation = nil
        manualLocationMessage = nil
    }

    private func applyTypedTextParsingIfNeeded() {
        let rawTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawTitle.isEmpty else { return }

        let parsed = TaskSpeechParser.parse(rawTitle)
        guard parsed.action == .create else { return }

        if parsed.hasExplicitDate || parsed.locationHint != nil || parsed.endsAt != nil {
            title = parsed.title
            urgency = parsed.urgency
            startsAt = parsed.startsAt
            applyParsedEndDate(parsed.endsAt)
            if let locationHint = parsed.locationHint, !locationHint.isEmpty, locationQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                locationQuery = locationHint
            }
        }
    }

    private func applyParsedEndDate(_ endDate: Date?) {
        if let endDate {
            endsAt = endDate
            usesTimeRange = true
        } else {
            usesTimeRange = false
            endsAt = startsAt.addingTimeInterval(30 * 60)
        }
    }

    private func normalizedEndDate() -> Date? {
        guard usesTimeRange else { return nil }
        if endsAt > startsAt {
            return endsAt
        }
        return startsAt.addingTimeInterval(30 * 60)
    }
}
