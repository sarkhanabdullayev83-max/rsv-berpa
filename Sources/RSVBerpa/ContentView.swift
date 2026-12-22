import RSVCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if model.jobs.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 14) {
                        ForEach(model.jobs) { JobCard(job: $0) }
                    }
                    .padding(18)
                }
            }
            Divider()
            footer
        }
        .toolbar {
            Button { model.scan() } label: { Label("Kartı yoxla", systemImage: "arrow.clockwise") }
                .help("Taxılı kartlarda yarımçıq çəkiliş axtar")
            Button { model.chooseRSV() } label: { Label("Fayl seç", systemImage: "plus") }
                .help("RSV faylını əl ilə seç")
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.add(urls)
            return true
        }
        .alert("Fayl əlavə olunmadı", isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } }
        )) { Button("Aydındır") {} } message: { Text(model.message ?? "") }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Yarımçıq çəkiliş tapılmadı", systemImage: "sdcard")
        } description: {
            Text("Sony kartını Mac-a taxın, proqram .RSV fayllarını özü tapacaq.\nVə ya faylı bu pəncərəyə sürüşdürün.")
        } actions: {
            Button("Fayl seç…") { model.chooseRSV() }.buttonStyle(.borderedProminent)
        }
        .frame(maxHeight: .infinity)
    }

    private var footer: some View {
        HStack {
            Image(systemName: "folder")
            Text("Nəticə: \(model.outputFolder.path(percentEncoded: false))")
                .lineLimit(1).truncationMode(.middle)
            Button("Dəyiş…") { model.chooseOutputFolder() }.disabled(model.isBusy)
            Spacer()
            Label("Karta heç nə yazılmır", systemImage: "lock").foregroundStyle(.secondary)
        }
        .font(.callout)
        .padding(.horizontal, 18).padding(.vertical, 10)
    }
}

struct JobCard: View {
    @EnvironmentObject private var model: AppModel
    let job: Job

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(job.rsv.name).font(.title3.bold())
                Text(formatBytes(job.rsv.size)).foregroundStyle(.secondary)
                Spacer()
                action
            }
            details
        }
        .padding(16)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private var action: some View {
        switch job.state {
        case .ready:
            Button("Bərpa et") { model.start(job) }
                .buttonStyle(.borderedProminent).disabled(model.isBusy)
        case .recovering:
            Button("Dayandır") { model.cancel() }
        case .checking:
            Button("Yoxlamanı ötür") { model.cancel() }
        case .failed:
            Button("Yenidən cəhd et") { model.start(job) }.disabled(model.isBusy || job.reference == nil)
        case .searchingReference, .needsReference, .done:
            EmptyView()
        }
    }

    @ViewBuilder private var details: some View {
        switch job.state {
        case .searchingReference:
            HStack { ProgressView().controlSize(.small); Text("Uyğun sağlam video axtarılır…") }
        case .needsReference:
            Text("Kartda eyni ayarlarla çəkilmiş sağlam MP4 tapılmadı. Kameranı həmin ayarlara qoyub başqa kartla 1 dəqiqəlik video çəkin və onu seçin.")
                .fixedSize(horizontal: false, vertical: true)
            Button("Nümunə seç…") { model.chooseReference(for: job) }
        case .ready:
            referenceLine
        case let .recovering(progress):
            // Scanning takes about as long as saving, so each fills half of the bar.
            let total = progress.fraction / 2 + (progress.phase == .saving ? 0.5 : 0)
            progressRow(progress.phase == .scanning ? "Kadrlar axtarılır" : "Video yazılır", total)
        case let .checking(fraction):
            progressRow("Video hazırdır, bütün kadrlar yoxlanılır", fraction)
        case let .done(report, full, url):
            ResultView(report: report, full: full, url: url)
        case let .failed(reason):
            Label(reason, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
            referenceLine
        }
    }

    @ViewBuilder private var referenceLine: some View {
        if let reference = job.reference {
            HStack {
                Label("Nümunə: \(reference.url.lastPathComponent)",
                      systemImage: reference.isConfirmed ? "checkmark.circle" : "exclamationmark.triangle")
                Button("Dəyiş…") { model.chooseReference(for: job) }.buttonStyle(.link)
            }
            if !reference.isConfirmed {
                Text("Bu videonun ayarları fərqli görünür, nəticə alınmaya bilər.").foregroundStyle(.orange)
            }
        }
    }

    private func progressRow(_ title: String, _ value: Double) -> some View {
        ProgressView(value: value) {
            HStack {
                Text(title)
                Spacer()
                Text(value, format: .percent.precision(.fractionLength(0))).monospacedDigit()
            }
        }
    }
}

struct ResultView: View {
    let report: QuickReport
    let full: FullCheckResult?
    let url: URL

    var body: some View {
        let verdict = self.verdict
        Label(verdict.text, systemImage: verdict.icon).foregroundStyle(verdict.color).font(.headline)
        Text(summary).foregroundStyle(.secondary)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(Array(report.thumbnails.enumerated()), id: \.offset) { _, image in
                Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        Text("Səsin dodaqla uyğunluğuna özünüz baxın. Yoxlamadan əvvəl kartı formatlamayın.").font(.callout)
        HStack {
            Button("Videonu aç") { NSWorkspace.shared.open(url) }.buttonStyle(.borderedProminent)
            Button("Finder-də göstər") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
    }

    private var verdict: (text: String, icon: String, color: Color) {
        if case let .damaged(position) = full {
            return ("\(clock(position)) yaxınlığında zədə var, oradan sonrası yoxlanmadı",
                    "exclamationmark.triangle.fill", .orange)
        }
        if !report.looksHealthy {
            return ("Video yarandı, amma bəzi hissələri açılmır", "exclamationmark.triangle.fill", .orange)
        }
        switch full {
        case .cleanExceptEnd:
            return ("Bərpa olundu, yalnız ən son anda zədə var", "checkmark.circle.fill", .green)
        case nil:
            return ("Bərpa olundu, tam yoxlama ötürüldü", "checkmark.circle", .green)
        default:
            return ("Bərpa olundu, bütün kadrlar açılır", "checkmark.circle.fill", .green)
        }
    }

    private var summary: String {
        [clock(report.duration), "\(report.width)×\(report.height)",
         "\(Int(report.framesPerSecond.rounded())) kadr/san", report.hasAudio ? "səs var" : "səs yoxdur",
         url.lastPathComponent].joined(separator: " · ")
    }

    private func clock(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond))
    }
}
