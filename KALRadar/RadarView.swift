import SwiftUI


extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

enum Theme {
    // Low-saturation pastel palette for improved readability in bright and dark environments.
    static let bg = Color(hex: 0x182B52)
    static let navy = bg
    static let tile = Color(hex: 0x294676)
    static let panel = Color(hex: 0x3158B8)
    static let line = Color(hex: 0x5476C4)
    static let mint = Color(hex: 0x91D9E8)
    static let mintSoft = Color(hex: 0x416BC4)
    static let text = Color(hex: 0xF4F7FF)
    static let muted = Color(hex: 0xC1D1F2)
    static let orange = Color(hex: 0xFFD49A)
    static let orangeSoft = Color(hex: 0x624C36)
    static let selectedBlue = mintSoft
    static let schedulePanel = Color(hex: 0x29313C)
    static let scheduleText = Color(hex: 0xB5BBC4)
}

extension View {
    func eyebrow() -> some View {
        font(.system(size: 10, weight: .bold)).tracking(2).foregroundStyle(Theme.mint)
    }
    func titleStyle(_ size: CGFloat = 26) -> some View {
        font(.system(size: size, weight: .bold)).tracking(-size * 0.04).foregroundStyle(Theme.text)
    }
    func card() -> some View {
        background(Theme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line))
    }
}

private struct FlipGlyph: View {
    let value: String
    var size: CGFloat = 28
    var delay: Double = 0
    var cycle: Int = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: String
    @State private var incoming: String
    @State private var topAngle = 0.0
    @State private var bottomAngle = 90.0

    init(_ value: String, size: CGFloat = 28, delay: Double = 0, cycle: Int = 0) {
        self.value = value; self.size = size; self.delay = delay; self.cycle = cycle
        _shown = State(initialValue: value)
        _incoming = State(initialValue: value)
    }
    private var w: CGFloat { size * 0.8 }
    private var h: CGFloat { size * 1.3 }
    var body: some View {
        ZStack {
            half(incoming, top: true)
            half(shown, top: false)
            half(shown, top: true, angle: topAngle)
            half(incoming, top: false, angle: bottomAngle)
            Rectangle().fill(.black.opacity(0.35)).frame(width: w, height: 1)
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .task(id: "\(value)|\(cycle)") { await flip() }
        .accessibilityHidden(true)
    }
    private func half(_ digit: String, top: Bool, angle: Double = 0) -> some View {
        Text(digit).font(.system(size: size, weight: .bold, design: .monospaced))
            .foregroundStyle(.white).frame(width: w, height: h)
            .frame(height: h / 2, alignment: top ? .top : .bottom).clipped()
            .background(Theme.tile)
            .rotation3DEffect(.degrees(angle), axis: (1, 0, 0),
                              anchor: top ? .bottom : .top, perspective: 0.5)
            .frame(width: w, height: h, alignment: top ? .top : .bottom)
    }
    @MainActor private func flip() async {
        var transaction = Transaction(); transaction.disablesAnimations = true
        withTransaction(transaction) {
            shown = incoming; topAngle = 0; bottomAngle = 90
        }
        guard shown != value || cycle > 0 else { return }
        if reduceMotion {
            withTransaction(transaction) { shown = value; incoming = value }
            return
        }
        do {
            try await Task.sleep(for: .seconds(delay))
            try Task.checkCancellation()
            incoming = value
            withAnimation(.easeIn(duration: 0.28)) { topAngle = -90 }
            try await Task.sleep(for: .milliseconds(280))
            withAnimation(.easeOut(duration: 0.28)) { bottomAngle = 0 }
            try await Task.sleep(for: .milliseconds(280))
            withTransaction(transaction) { shown = value; topAngle = 0; bottomAngle = 90 }
        } catch { /* A new value or disappearing view cancels the previous flip. */ }
    }
}

private struct FlipText: View {
    let text: String
    var size: CGFloat = 18
    var periodic = false
    var trigger = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var cycle = 0
    private var shouldRepeat: Bool { periodic && !reduceMotion && scenePhase == .active }
    var body: some View {
        let chars = Array(text)
        HStack(spacing: 2) {
            ForEach(chars.indices, id: \.self) { i in
                FlipGlyph(String(chars[i]), size: size, delay: Double(i) * 0.07, cycle: chars[i].isNumber ? cycle + trigger : 0)
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel(text)
            .task(id: shouldRepeat) {
                guard shouldRepeat else { return }
                do {
                    while !Task.isCancelled {
                        try await Task.sleep(for: .seconds(5))
                        try Task.checkCancellation()
                        cycle &+= 1
                    }
                } catch { }
            }
    }
}

/// Runs a gentle left-to-right re-flip of the time digits on visible rows, like a board settling.
@MainActor private final class BoardFlipSequence: ObservableObject {
    @Published private(set) var pulses: [Int: Int] = [:]
    private var visible = Set<Int>()
    func appear(_ slot: Int) { visible.insert(slot) }
    func disappear(_ slot: Int) { visible.remove(slot) }
    func run(slots: Int) async {
        do {
            try await Task.sleep(for: .seconds(6))
            while !Task.isCancelled {
                for slot in 0..<slots where visible.contains(slot) {
                    try Task.checkCancellation()
                    pulses[slot, default: 0] &+= 1
                    try await Task.sleep(for: .seconds(0.45))
                }
                try await Task.sleep(for: .seconds(8))
            }
        } catch { }
    }
}

enum BoardText {
    /// Fixed-width tile text: uppercase, padded or cut to `width` characters so every row lines up.
    static func slot(_ text: String, width: Int) -> String {
        let upper = text.uppercased()
        return upper.count >= width ? String(upper.prefix(width)) : upper + String(repeating: " ", count: width - upper.count)
    }
    static func dateLabel(_ date: String, offset: Int) -> String {
        guard let midnight = Timetable.utcMidnight(date) else { return date }
        let f = DateFormatter(); f.locale = Locale(identifier: "ko_KR"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "M월 d일 (E)"
        let day = f.string(from: midnight)
        return offset == 0 ? "\(day) · 오늘" : offset == 1 ? "\(day) · 내일" : day
    }
}

struct RadarView: View {
    @EnvironmentObject private var store: BoardStore
    @StateObject private var flips = BoardFlipSequence()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var pickingAirport = false
    @State private var showingInfo = false
    @FocusState private var searchFocused: Bool
    private let destinationWidth = 14

    var body: some View {
        VStack(spacing: 10) {
            header
            Picker("방향", selection: $store.direction) {
                ForEach(Timetable.Direction.allCases) { Text("\($0.korean) · \($0.title)").tag($0) }
            }.pickerStyle(.segmented)
            dateBar
            searchField
            board.frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 10).padding(.top, 6)
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .task {
            while !Task.isCancelled { store.tick(); try? await Task.sleep(for: .seconds(30)) }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { store.tick() } }
        .sheet(isPresented: $pickingAirport) { AirportPicker().environmentObject(store) }
        .sheet(isPresented: $showingInfo) { InfoView().environmentObject(store) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("FLIGHT BOARD").eyebrow()
                Button { pickingAirport = true } label: {
                    HStack(spacing: 6) {
                        Text(store.airport).font(.system(size: 24, weight: .bold, design: .monospaced))
                        Text(store.timetable.koreanCity(store.airport)).font(.system(size: 17, weight: .semibold))
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.mint)
                    }
                }.buttonStyle(.plain).accessibilityLabel("공항 \(store.timetable.koreanCity(store.airport)), 변경")
            }
            Spacer()
            Button { showingInfo = true } label: { Image(systemName: "info.circle").font(.title3).frame(width: 44, height: 44) }
                .accessibilityLabel("자료 출처와 안내")
        }
    }

    private var dateBar: some View {
        HStack {
            Button { store.step(-1) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 32) }
                .disabled(!store.canGoBack).accessibilityLabel("이전 날짜")
            Spacer()
            VStack(spacing: 1) {
                Text(BoardText.dateLabel(store.date, offset: store.dayOffset)).font(.subheadline.weight(.semibold))
                Text("오프라인 시간표 · 실시간 아님 · 현지 시각").font(.system(size: 10)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Button { store.step(1) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 32) }
                .disabled(!store.canGoForward).accessibilityLabel("다음 날짜")
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted).accessibilityHidden(true)
            TextField("", text: $store.search, prompt: Text("편명·도시·항공사 검색").foregroundStyle(Theme.muted.opacity(0.7)))
                .textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.search)
                .focused($searchFocused).accessibilityLabel("편명, 도시 또는 항공사 검색")
            if !store.search.isEmpty {
                Button { store.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted) }
                    .accessibilityLabel("검색어 지우기")
            }
        }.font(.subheadline).padding(.horizontal, 10).frame(minHeight: 34)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
    }

    private var board: some View {
        let rows = store.rows
        let animate = !reduceMotion && scenePhase == .active && !pickingAirport && !showingInfo
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("TIME").frame(width: 66, alignment: .leading)
                Text("FLIGHT").frame(width: 72, alignment: .leading)
                Text(store.direction == .departures ? "DESTINATION" : "ORIGIN")
                Spacer(minLength: 0)
            }.eyebrow().padding(.horizontal, 10).padding(.vertical, 8).background(Theme.tile)
            Rectangle().fill(Theme.line).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { slot, row in
                            BoardRow(row: row, timetable: store.timetable, direction: store.direction,
                                     passed: store.hasPassed(row), next: slot == store.nextIndex,
                                     destinationWidth: destinationWidth, pulse: flips.pulses[slot] ?? 0)
                                .id(slot)
                                .onAppear { flips.appear(slot) }.onDisappear { flips.disappear(slot) }
                            Rectangle().fill(Theme.line.opacity(0.5)).frame(height: 0.5)
                        }
                        if rows.isEmpty {
                            VStack(spacing: 6) {
                                Text(store.search.isEmpty ? "이 날짜에 공개된 운항편이 없습니다" : "검색 결과가 없습니다").font(.subheadline.weight(.semibold))
                                Text(store.search.isEmpty ? "다른 날짜나 공항을 선택해 보세요. 수집된 시간표 범위 밖일 수 있습니다." : "편명(KE033)이나 도시 이름으로 찾아보세요.")
                                    .font(.caption).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                            }.padding(24)
                        }
                    }
                }.scrollDismissesKeyboard(.interactively)
                    .onAppear { scrollToNext(proxy) }
                    .onChange(of: "\(store.airport)|\(store.direction.rawValue)|\(store.date)") { _, _ in scrollToNext(proxy) }
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            Text("\(rows.count)편 · \(store.timetable.sources.map { "\(store.timetable.airlineName($0.airline)) \($0.collectedAt.suffix(5))" }.joined(separator: " · ")) 수집")
                .font(.system(size: 10)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(.vertical, 5)
        }.card()
            .task(id: "\(animate)|\(rows.count)") { if animate { await flips.run(slots: rows.count) } }
    }

    private func scrollToNext(_ proxy: ScrollViewProxy) {
        guard let next = store.nextIndex else { proxy.scrollTo(0, anchor: .top); return }
        proxy.scrollTo(max(0, next - 1), anchor: .top)
    }
}

private struct BoardRow: View {
    let row: Timetable.Row
    let timetable: Timetable
    let direction: Timetable.Direction
    let passed: Bool
    let next: Bool
    let destinationWidth: Int
    let pulse: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                FlipText(text: row.time, size: 14, trigger: pulse).frame(width: 66, alignment: .leading)
                FlipText(text: BoardText.slot(row.flightNumber, width: 6), size: 12).frame(width: 72, alignment: .leading)
                FlipText(text: BoardText.slot(timetable.city(row.otherAirport), width: destinationWidth), size: 12)
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                Text(timetable.airlineName(row.airline)).foregroundStyle(Theme.text.opacity(0.85))
                Text("· \(timetable.koreanCity(row.otherAirport))")
                Text(row.otherAirport).monospaced()
                if let aircraft = row.aircraft { Text("· \(aircraft)").monospaced() }
                if row.dayShift > 0 { Text("· 다음날 도착").foregroundStyle(Theme.orange) }
                Spacer()
                Text(remark).foregroundStyle(next ? Theme.orange : Theme.muted)
            }.font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(1).padding(.leading, 74)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(next ? Theme.mintSoft.opacity(0.55) : Theme.panel)
        .opacity(passed ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
    private var remark: String {
        if passed { return direction == .departures ? "출발 시각 지남" : "도착 시각 지남" }
        return next ? "다음 편" : "예정"
    }
    private var spoken: String {
        let place = timetable.koreanCity(row.otherAirport) + (direction == .departures ? "행" : "발")
        return "\(row.time), \(timetable.airlineName(row.airline)) \(row.flightNumber), \(place), \(remark)"
    }
}

struct AirportPicker: View {
    @EnvironmentObject private var store: BoardStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.title) { group in
                    Section(group.title) { ForEach(group.codes, id: \.self) { code in row(code) } }
                }
            }
            .scrollContentBackground(.hidden).background(Theme.bg)
            .searchable(text: $query, prompt: "공항 코드·도시")
            .navigationTitle("공항 선택").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } } }
        }
    }
    private func row(_ code: String) -> some View {
                Button {
                    store.airport = code; dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Text(code).font(.system(.body, design: .monospaced).weight(.bold)).frame(width: 48, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.timetable.koreanCity(code))
                            Text(store.timetable.city(code)).font(.caption).foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        if code == store.airport { Image(systemName: "checkmark").foregroundStyle(Theme.mint) }
                    }
                }.foregroundStyle(Theme.text).listRowBackground(Theme.panel)
    }
    private var groups: [(title: String, codes: [String])] {
        let codes = filtered
        return [("국내 공항", codes.filter { Timetable.koreanAirports.contains($0) }),
                ("해외 공항", codes.filter { !Timetable.koreanAirports.contains($0) })].filter { !$0.codes.isEmpty }
    }
    private var filtered: [String] {
        let codes = store.timetable.airportCodes
        guard let q = query.nonEmpty?.uppercased() else { return codes }
        return codes.filter { $0.contains(q) || store.timetable.city($0).contains(q) || store.timetable.koreanCity($0).contains(q) }
    }
}

struct InfoView: View {
    @EnvironmentObject private var store: BoardStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(SharedRadar.disclaimer)
                }
                Section("수집한 시간표") {
                    ForEach(store.timetable.sources, id: \.airline) { source in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(store.timetable.airlines[source.airline]?.last ?? source.airline) · \(source.collectedAt) 수집").font(.subheadline.weight(.semibold))
                            Text(source.note).font(.caption).foregroundStyle(Theme.muted)
                            if let url = URL(string: source.url) { Link("공식 운항 정보 출처", destination: url).font(.caption) }
                        }
                    }
                    Text("시각은 모두 해당 공항의 현지 시각입니다. 직항·자사 운항편만 포함하며 공동운항(코드셰어) 편명은 빠져 있습니다. 게이트·지연·결항 정보는 없습니다.")
                }
                Section("개인정보") {
                    Text("이 앱은 인터넷에 연결하지 않으며 위치·검색어·사용 기록을 수집하거나 전송하지 않습니다. 선택한 공항만 기기에 저장합니다.")
                    Link("개인정보 처리방침", destination: URL(string: "https://outinletter.github.io/privacy-policy/kalradar.html")!)
                }
                Section { Text("\(SharedRadar.appName) \(SharedRadar.version)").foregroundStyle(Theme.muted) }
            }
            .font(.caption).listRowBackground(Theme.panel)
            .scrollContentBackground(.hidden).background(Theme.bg)
            .navigationTitle("안내").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("완료") { dismiss() } } }
        }
    }
}
