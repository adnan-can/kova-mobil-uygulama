// Kova iOS v2.0 — Modern SwiftUI Uygulaması
// Programı Yazan: ADNAN YILMAZ
// Özellikler: Buton tabanlı modern arayüz, 8 biçim (MP4/MKV/WEBM + MP3/M4A/OPUS/FLAC/WAV),
// canlı ilerleme, otomatik iPhone Fotoğraflar (Galeri) kaydı, Dosyalar/Paylaş desteği,
// X-Kova-Pin ile sorunsuz bağlantı ve canlı sunucu testi.

import Combine
import Photos
import SwiftUI
import UIKit

@main
struct KovaMobilApp: App {
    var body: some Scene {
        WindowGroup {
            MainTabView()
                .preferredColorScheme(.dark)
        }
    }
}

// MARK: - Modeller

enum MediaGroup: String, CaseIterable {
    case video = "Video"
    case audio = "Ses"
}

struct FormatOption: Identifiable {
    let id: String
    let label: String
    let desc: String
}

let VIDEO_FORMATS: [FormatOption] = [
    FormatOption(id: "mp4", label: "MP4", desc: "iPhone Fotoğraflar (Galeri) ile %100 uyumlu H.264 video."),
    FormatOption(id: "mkv", label: "MKV", desc: "Dönüştürmesiz en yüksek görüntü ve ses kalitesi."),
    FormatOption(id: "webm", label: "WEBM", desc: "Modern, düşük boyutlu web video biçimi.")
]

let AUDIO_FORMATS: [FormatOption] = [
    FormatOption(id: "mp3", label: "MP3", desc: "Her müzik çalarda açılan evrensel ses biçimi."),
    FormatOption(id: "m4a", label: "M4A", desc: "iPhone ve Apple cihazları için yüksek verimli ses."),
    FormatOption(id: "opus", label: "OPUS", desc: "Küçük boyutta yüksek kalite, çoğu zaman dönüştürmesiz."),
    FormatOption(id: "flac", label: "FLAC", desc: "Kayıpsız arşiv kalitesinde ses dosyası."),
    FormatOption(id: "wav", label: "WAV", desc: "Sıkıştırmasız ham stüdyo sesi.")
]

struct KovaJob: Identifiable, Codable {
    let id: String
    let title: String
    let kind: String
    let status: String
    let progress: Double
    let speed: String?
    let file_name: String?
    let file_size: Int?
    let error: String?
    let deleted_from_pc: Bool?
}

struct JobsResponse: Codable {
    let jobs: [KovaJob]
}

struct InspectResponse: Codable {
    let title: String?
    let uploader: String?
    let duration: Double?
    let license: String?
    let isCreativeCommons: Bool?
    let url: String?
}

struct HealthResponse: Codable {
    let ok: Bool
    let version: String?
    let author: String?
}

struct ErrorResponse: Codable {
    let error: String?
}

// MARK: - Paylaşım Sayfası (Ses/Dosya için)

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - ViewModel

@MainActor
final class KovaViewModel: ObservableObject {
    @AppStorage("kova_server_url") var serverURL: String = ""
    @AppStorage("kova_pin") var pin: String = "123456"

    @Published var selectedTab: Int = 0
    @Published var group: MediaGroup = .video
    @Published var kind: String = "mp4"
    @Published var bitrate: Int = 320
    @Published var resolution: Int = 1080
    @Published var embedCover: Bool = true
    @Published var squareCover: Bool = true
    @Published var autoSaveGallery: Bool = true

    @Published var mediaURL: String = ""
    @Published var preview: InspectResponse?
    @Published var jobs: [KovaJob] = []
    @Published var isConnected: Bool = false
    @Published var connectionText: String = "Sunucu Ayarla"
    @Published var bannerMessage: String = ""
    @Published var bannerIsError: Bool = false
    @Published var isBusy: Bool = false
    @Published var isInspecting: Bool = false
    @Published var savedToPhotosIds: Set<String> = []
    @Published var savedLocalFiles: [String: URL] = [:]
    @Published var shareFileURL: URL?

    private var inFlightDownloads: Set<String> = []

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 90
        cfg.timeoutIntervalForResource = 600
        return URLSession(configuration: cfg)
    }()

    var normalizedServerURL: String {
        var s = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") {
            s = "https://\(s)"
        }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    private func makeRequest(path: String, method: String = "GET", jsonBody: [String: Any]? = nil) throws -> URLRequest {
        let base = normalizedServerURL
        guard !base.isEmpty, let url = URL(string: "\(base)\(path)") else {
            throw NSError(domain: "Kova", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Önce Ayarlar sekmesinden sunucu adresini (https://...) gir."
            ])
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        let cleanPin = pin.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanPin.isEmpty {
            req.setValue(cleanPin, forHTTPHeaderField: "X-Kova-Pin")
        }
        if let body = jsonBody {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return req
    }

    private func parseServerError(_ data: Data, statusCode: Int) -> String {
        if let err = try? JSONDecoder().decode(ErrorResponse.self, from: data), let msg = err.error, !msg.isEmpty {
            return msg
        }
        if statusCode == 401 { return "Erişim PIN'i hatalı. Ayarlar'dan kontrol et." }
        return "Sunucu hatası (HTTP \(statusCode))."
    }

    func showBanner(_ text: String, isError: Bool = false) {
        bannerMessage = text
        bannerIsError = isError
    }

    func testConnection() async {
        guard !normalizedServerURL.isEmpty else {
            isConnected = false
            connectionText = "Sunucu Yok"
            return
        }
        connectionText = "Bağlanıyor..."
        do {
            let req = try makeRequest(path: "/api/health")
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                isConnected = false
                connectionText = "Bağlantı Yok"
                return
            }
            if http.statusCode == 200 {
                let health = try? JSONDecoder().decode(HealthResponse.self, from: data)
                isConnected = true
                connectionText = "Bağlı"
                showBanner("Sunucu bağlantısı hazır (v\(health?.version ?? "2.0")).", isError: false)
            } else {
                isConnected = false
                connectionText = http.statusCode == 401 ? "PIN Hatalı" : "Hata"
                showBanner(parseServerError(data, statusCode: http.statusCode), isError: true)
            }
        } catch {
            isConnected = false
            connectionText = "Bağlantı Yok"
            showBanner("Sunucuya ulaşılamadı: \(error.localizedDescription)", isError: true)
        }
    }

    func inspectMedia() async {
        let target = mediaURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else {
            showBanner("Önce bir video veya müzik bağlantısı yapıştır.", isError: true)
            return
        }
        isInspecting = true
        bannerMessage = ""
        defer { isInspecting = false }

        do {
            let req = try makeRequest(path: "/api/inspect", method: "POST", jsonBody: ["url": target])
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return }
            if http.statusCode != 200 {
                showBanner(parseServerError(data, statusCode: http.statusCode), isError: true)
                return
            }
            let info = try JSONDecoder().decode(InspectResponse.self, from: data)
            preview = info
        } catch {
            showBanner(error.localizedDescription, isError: true)
        }
    }

    func startDownload() async {
        let target = (preview?.url ?? mediaURL).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else {
            showBanner("Önce bir bağlantı yapıştır.", isError: true)
            return
        }
        isBusy = true
        bannerMessage = ""
        defer { isBusy = false }

        do {
            let body: [String: Any] = [
                "url": target,
                "title": preview?.title ?? "",
                "uploader": preview?.uploader ?? "",
                "kind": kind,
                "bitrate": bitrate,
                "res": resolution,
                "embedCover": embedCover,
                "squareCover": squareCover
            ]
            let req = try makeRequest(path: "/api/jobs", method: "POST", jsonBody: body)
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return }
            if !(200...299).contains(http.statusCode) {
                showBanner(parseServerError(data, statusCode: http.statusCode), isError: true)
                return
            }
            mediaURL = ""
            preview = nil
            showBanner("İndirme başladı! Bitince otomatik kaydedilecek.", isError: false)
            selectedTab = 1
            await refreshJobs()
        } catch {
            showBanner(error.localizedDescription, isError: true)
        }
    }

    func refreshJobs() async {
        guard !normalizedServerURL.isEmpty else { return }
        do {
            let req = try makeRequest(path: "/api/jobs")
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return }
            if http.statusCode == 200 {
                isConnected = true
                connectionText = "Bağlı"
                let decoded = try JSONDecoder().decode(JobsResponse.self, from: data)
                jobs = decoded.jobs

                if autoSaveGallery {
                    for job in decoded.jobs
                    where job.status == "ready"
                        && !(job.deleted_from_pc ?? false)
                        && !savedToPhotosIds.contains(job.id)
                        && !inFlightDownloads.contains(job.id)
                    {
                        inFlightDownloads.insert(job.id)
                        Task { await downloadAndSave(job: job) }
                    }
                }
            } else if http.statusCode == 401 {
                isConnected = false
                connectionText = "PIN Hatalı"
            }
        } catch {
            // Arka plan yenilemesinde sessiz kal
        }
    }

    func downloadAndSave(job: KovaJob) async {
        defer { inFlightDownloads.remove(job.id) }
        do {
            let req = try makeRequest(path: "/api/download/\(job.id)")
            let (tempURL, resp) = try await session.download(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                showBanner("Dosya sunucudan indirilemedi.", isError: true)
                return
            }

            let rawName = (job.file_name?.isEmpty == false ? job.file_name! : "\(job.id).\(job.kind)")
            let safeName = rawName.replacingOccurrences(of: "/", with: "_")
            let ext = (safeName as NSString).pathExtension.isEmpty ? job.kind : (safeName as NSString).pathExtension

            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let localFile = docs.appendingPathComponent(safeName)
            try? FileManager.default.removeItem(at: localFile)
            try FileManager.default.moveItem(at: tempURL, to: localFile)
            savedLocalFiles[job.id] = localFile

            if ["mp4", "mov", "m4v"].contains(ext.lowercased()) {
                let auth = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                if auth == .authorized || auth == .limited {
                    try await PHPhotoLibrary.shared().performChanges {
                        PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: localFile)
                    }
                    savedToPhotosIds.insert(job.id)
                    showBanner("Video otomatik olarak Fotoğraflar (Galeri) uygulamasına kaydedildi!", isError: false)
                    return
                } else {
                    showBanner("Fotoğraflar izni kapalı. iPhone Ayarlar > Kova > Fotoğraflar iznini aç.", isError: true)
                    return
                }
            }

            savedToPhotosIds.insert(job.id)
            showBanner("Dosya iPhone > Dosyalar > Kova klasörüne kaydedildi.", isError: false)
        } catch {
            showBanner("Kaydetme hatası: \(error.localizedDescription)", isError: true)
        }
    }

    func deleteJob(_ job: KovaJob) async {
        do {
            let req = try makeRequest(path: "/api/jobs/\(job.id)", method: "DELETE")
            _ = try await session.data(for: req)
            jobs.removeAll { $0.id == job.id }
        } catch {
            jobs.removeAll { $0.id == job.id }
        }
    }
}

// MARK: - Ana Görünüm

struct MainTabView: View {
    @StateObject private var vm = KovaViewModel()
    private let timer = Timer.publish(every: 2.0, on: .main, in: .common).autoconnect()

    var activeBadgeCount: Int {
        vm.jobs.filter { ["queued", "downloading", "converting", "ready"].contains($0.status) }.count
    }

    var body: some View {
        TabView(selection: $vm.selectedTab) {
            DownloadView(vm: vm)
                .tabItem { Label("İndir", systemImage: "arrow.down.circle.fill") }
                .tag(0)

            DownloadsListView(vm: vm)
                .tabItem { Label("İndirmeler", systemImage: "tray.and.arrow.down.fill") }
                .badge(activeBadgeCount)
                .tag(1)

            SettingsView(vm: vm)
                .tabItem { Label("Ayarlar", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .tint(Color(red: 0.22, green: 0.56, blue: 1.0))
        .task {
            await vm.testConnection()
            await vm.refreshJobs()
        }
        .onReceive(timer) { _ in
            Task { await vm.refreshJobs() }
        }
        .sheet(isPresented: Binding(
            get: { vm.shareFileURL != nil },
            set: { if !$0 { vm.shareFileURL = nil } }
        )) {
            if let url = vm.shareFileURL {
                ShareSheet(items: [url])
            }
        }
    }
}

// MARK: - Üst Başlık Bileşeni

struct KovaHeader: View {
    @ObservedObject var vm: KovaViewModel

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color(red: 0.11, green: 0.31, blue: 0.85), Color(red: 0.02, green: 0.71, blue: 0.83)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 42, height: 42)
                Image(systemName: "arrow.down.to.line.compact")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Kova")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Text("iOS")
                        .font(.caption2.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.cyan.opacity(0.2))
                        .foregroundStyle(.cyan)
                        .clipShape(Capsule())
                }
                Text("Geliştirici: ADNAN YILMAZ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                Task { await vm.testConnection() }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(vm.isConnected ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    Text(vm.connectionText)
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.08))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }
}

// MARK: - Sekme 1: İndir (Tamamen Buton Tabanlı Modern Arayüz)

struct DownloadView: View {
    @ObservedObject var vm: KovaViewModel

    private var currentFormats: [FormatOption] {
        vm.group == .video ? VIDEO_FORMATS : AUDIO_FORMATS
    }

    private var activeFormatDesc: String {
        currentFormats.first(where: { $0.id == vm.kind })?.desc ?? ""
    }

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.07, blue: 0.11).ignoresSafeArea()

            VStack(spacing: 0) {
                KovaHeader(vm: vm)

                ScrollView {
                    VStack(spacing: 14) {
                        if vm.normalizedServerURL.isEmpty {
                            Button {
                                vm.selectedTab = 2
                            } label: {
                                HStack {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.yellow)
                                    Text("Başlamak için Ayarlar'dan sunucu adresini gir →")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                }
                                .padding(12)
                                .background(Color.orange.opacity(0.18))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.orange.opacity(0.4)))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                        }

                        // BAĞLANTI KARTI
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Video veya Müzik Bağlantısı")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            HStack(spacing: 8) {
                                TextField("YouTube, Instagram, TikTok linki...", text: $vm.mediaURL)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .keyboardType(.URL)
                                    .padding(12)
                                    .background(Color.white.opacity(0.07))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))

                                Button {
                                    if let clip = UIPasteboard.general.string {
                                        vm.mediaURL = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                                    }
                                } label: {
                                    Text("Yapıştır")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 14)
                                        .frame(height: 44)
                                        .background(Color.white.opacity(0.12))
                                        .foregroundStyle(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                            }

                            HStack(spacing: 10) {
                                Button {
                                    Task { await vm.inspectMedia() }
                                } label: {
                                    Text(vm.isInspecting ? "Bakılıyor..." : "Önizle")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 46)
                                        .background(Color.white.opacity(0.1))
                                        .foregroundStyle(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 13))
                                }
                                .disabled(vm.isInspecting)

                                Button {
                                    Task { await vm.startDownload() }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "arrow.down.circle.fill")
                                        Text(vm.isBusy ? "Başlıyor..." : "Hemen İndir")
                                    }
                                    .font(.subheadline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .background(LinearGradient(
                                        colors: [Color(red: 0.14, green: 0.39, blue: 0.92), Color(red: 0.01, green: 0.52, blue: 0.78)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ))
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 13))
                                }
                                .disabled(vm.isBusy)
                            }

                            if !vm.bannerMessage.isEmpty {
                                Text(vm.bannerMessage)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(vm.bannerIsError ? Color.red : Color.green)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background((vm.bannerIsError ? Color.red : Color.green).opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        .padding(15)
                        .background(Color(red: 0.08, green: 0.11, blue: 0.17))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08)))
                        .clipShape(RoundedRectangle(cornerRadius: 18))

                        // ÖNİZLEME KARTI
                        if let p = vm.preview {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(p.license ?? "Medya Önizleme")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background((p.isCreativeCommons == true ? Color.green : Color.cyan).opacity(0.18))
                                        .foregroundStyle(p.isCreativeCommons == true ? .green : .cyan)
                                        .clipShape(Capsule())
                                    Spacer()
                                    Button("Kapat") { vm.preview = nil }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(p.title ?? "Medya")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                if let up = p.uploader, !up.isEmpty {
                                    Text(up)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(14)
                            .background(Color(red: 0.08, green: 0.11, blue: 0.17))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.cyan.opacity(0.3)))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }

                        // BİÇİM & KALİTE BUTON KARTI
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Biçim Seç")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Spacer()
                                HStack(spacing: 4) {
                                    ForEach(MediaGroup.allCases, id: \.self) { g in
                                        Button {
                                            vm.group = g
                                            vm.kind = (g == .video ? "mp4" : "mp3")
                                        } label: {
                                            Text(g.rawValue)
                                                .font(.caption.weight(.bold))
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 7)
                                                .background(vm.group == g ? Color.blue : Color.clear)
                                                .foregroundStyle(vm.group == g ? .white : .secondary)
                                                .clipShape(RoundedRectangle(cornerRadius: 9))
                                        }
                                    }
                                }
                                .padding(3)
                                .background(Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                            }

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                ForEach(currentFormats) { fmt in
                                    Button {
                                        vm.kind = fmt.id
                                    } label: {
                                        Text(fmt.label)
                                            .font(.subheadline.weight(.bold))
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 44)
                                            .background(vm.kind == fmt.id ? Color.blue.opacity(0.25) : Color.white.opacity(0.06))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12)
                                                    .stroke(vm.kind == fmt.id ? Color.blue : Color.clear, lineWidth: 1.8)
                                            )
                                            .foregroundStyle(.white)
                                            .clipShape(RoundedRectangle(cornerRadius: 12))
                                    }
                                }
                            }

                            Text(activeFormatDesc)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Divider().overlay(Color.white.opacity(0.08))

                            if vm.group == .video {
                                Text("Çözünürlük")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    ForEach([(2160, "4K"), (1440, "2K"), (1080, "1080p"), (720, "720p"), (480, "480p")], id: \.0) { item in
                                        Button {
                                            vm.resolution = item.0
                                        } label: {
                                            Text(item.1)
                                                .font(.caption.weight(.bold))
                                                .frame(maxWidth: .infinity)
                                                .frame(height: 36)
                                                .background(vm.resolution == item.0 ? Color.blue : Color.white.opacity(0.07))
                                                .foregroundStyle(.white)
                                                .clipShape(Capsule())
                                        }
                                    }
                                }
                            } else if vm.kind == "mp3" {
                                Text("MP3 Ses Kalitesi")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    ForEach([320, 256, 192, 128], id: \.self) { b in
                                        Button {
                                            vm.bitrate = b
                                        } label: {
                                            Text("\(b)k")
                                                .font(.caption.weight(.bold))
                                                .frame(maxWidth: .infinity)
                                                .frame(height: 36)
                                                .background(vm.bitrate == b ? Color.blue : Color.white.opacity(0.07))
                                                .foregroundStyle(.white)
                                                .clipShape(Capsule())
                                        }
                                    }
                                }
                            }

                            Divider().overlay(Color.white.opacity(0.08))

                            Toggle(isOn: $vm.autoSaveGallery) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Otomatik Fotoğraflara Kaydet")
                                        .font(.subheadline.weight(.semibold))
                                    Text("MP4 videolar indiğinde doğrudan Galeriye eklenir")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .tint(.blue)

                            if vm.kind != "wav" && vm.kind != "webm" {
                                Toggle(isOn: $vm.embedCover) {
                                    Text("Kapak resmi göm")
                                        .font(.subheadline.weight(.medium))
                                }
                                .tint(.blue)
                            }

                            if vm.group == .audio && vm.embedCover && vm.kind != "wav" {
                                Toggle(isOn: $vm.squareCover) {
                                    Text("Kare kapak kırp (1:1)")
                                        .font(.subheadline.weight(.medium))
                                }
                                .tint(.blue)
                            }
                        }
                        .padding(15)
                        .background(Color(red: 0.08, green: 0.11, blue: 0.17))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08)))
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    .padding(14)
                }
            }
        }
    }
}

// MARK: - Sekme 2: İndirmeler

struct DownloadsListView: View {
    @ObservedObject var vm: KovaViewModel

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.07, blue: 0.11).ignoresSafeArea()
            VStack(spacing: 0) {
                KovaHeader(vm: vm)

                ScrollView {
                    VStack(spacing: 12) {
                        if !vm.bannerMessage.isEmpty {
                            Text(vm.bannerMessage)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(vm.bannerIsError ? Color.red : Color.green)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background((vm.bannerIsError ? Color.red : Color.green).opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        if vm.jobs.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "arrow.down.doc")
                                    .font(.system(size: 36))
                                    .foregroundStyle(.secondary)
                                Text("Henüz indirme yok")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Text("İndir sekmesinden bir bağlantı yapıştırıp başlatabilirsin.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 48)
                            .background(Color(red: 0.08, green: 0.11, blue: 0.17))
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                        } else {
                            ForEach(vm.jobs) { job in
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(alignment: .top) {
                                        Text(job.title)
                                            .font(.subheadline.bold())
                                            .foregroundStyle(.white)
                                            .lineLimit(2)
                                        Spacer()
                                        Text(job.kind.uppercased())
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color.cyan.opacity(0.18))
                                            .foregroundStyle(.cyan)
                                            .clipShape(RoundedRectangle(cornerRadius: 7))
                                    }

                                    if let err = job.error, !err.isEmpty {
                                        Text("Hata: \(err)")
                                            .font(.caption)
                                            .foregroundStyle(.red)
                                    } else if vm.savedToPhotosIds.contains(job.id) {
                                        Label(
                                            job.kind == "mp4" ? "Fotoğraflar (Galeri) uygulamasına kaydedildi" : "Dosyalar > Kova klasörüne kaydedildi",
                                            systemImage: "checkmark.circle.fill"
                                        )
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.green)
                                    } else if job.status == "ready" && !(job.deleted_from_pc ?? false) {
                                        Text("iPhone'a kaydedilmeye hazır")
                                            .font(.caption)
                                            .foregroundStyle(.cyan)
                                    } else if job.status == "downloaded" {
                                        Text("İndirildi • Sunucudan temizlendi")
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                    } else {
                                        VStack(alignment: .leading, spacing: 4) {
                                            ProgressView(value: job.progress, total: 100)
                                                .tint(.cyan)
                                            Text(job.status == "converting" ? "Dönüştürülüyor (FFmpeg)..." : "İndiriliyor • %\(Int(job.progress)) \(job.speed ?? "")")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }

                                    HStack(spacing: 8) {
                                        if job.status == "ready" && !(job.deleted_from_pc ?? false) {
                                            Button {
                                                Task { await vm.downloadAndSave(job: job) }
                                            } label: {
                                                Text(job.kind == "mp4" ? "Galeriye Kaydet" : "iPhone'a Kaydet")
                                                    .font(.caption.bold())
                                                    .frame(maxWidth: .infinity)
                                                    .frame(height: 36)
                                                    .background(Color.green)
                                                    .foregroundStyle(.black)
                                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                            }
                                        }

                                        if let savedURL = vm.savedLocalFiles[job.id] {
                                            Button {
                                                vm.shareFileURL = savedURL
                                            } label: {
                                                Text("Paylaş")
                                                    .font(.caption.bold())
                                                    .padding(.horizontal, 14)
                                                    .frame(height: 36)
                                                    .background(Color.blue.opacity(0.25))
                                                    .foregroundStyle(.white)
                                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                            }
                                        }

                                        Button {
                                            Task { await vm.deleteJob(job) }
                                        } label: {
                                            Text("Kaldır")
                                                .font(.caption.weight(.semibold))
                                                .padding(.horizontal, 12)
                                                .frame(height: 36)
                                                .background(Color.white.opacity(0.08))
                                                .foregroundStyle(.secondary)
                                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                        }
                                    }
                                }
                                .padding(14)
                                .background(Color(red: 0.08, green: 0.11, blue: 0.17))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08)))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    }
                    .padding(14)
                }
            }
        }
    }
}

// MARK: - Sekme 3: Ayarlar

struct SettingsView: View {
    @ObservedObject var vm: KovaViewModel

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.07, blue: 0.11).ignoresSafeArea()
            VStack(spacing: 0) {
                KovaHeader(vm: vm)

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Sunucu Bağlantısı (Tailscale Gerekmez)")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("Render veya kendi bulut sunucunun HTTPS adresini ve PIN'ini gir.")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            TextField("https://kova-mobil-api.onrender.com", text: $vm.serverURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .padding(12)
                                .background(Color.white.opacity(0.07))
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            SecureField("Erişim PIN'i (ör. 123456)", text: $vm.pin)
                                .padding(12)
                                .background(Color.white.opacity(0.07))
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            Button {
                                Task { await vm.testConnection() }
                            } label: {
                                Text("Bağlantıyı Test Et ve Kaydet")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(Color.blue)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }

                            if !vm.bannerMessage.isEmpty {
                                Text(vm.bannerMessage)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(vm.bannerIsError ? .red : .green)
                            }
                        }
                        .padding(15)
                        .background(Color(red: 0.08, green: 0.11, blue: 0.17))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08)))
                        .clipShape(RoundedRectangle(cornerRadius: 18))

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Hakkında")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("Programı Yazan: ADNAN YILMAZ")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.cyan)
                            Text("Sürüm 2.0 • Reklamsız kişisel medya indirici.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(15)
                        .background(Color(red: 0.08, green: 0.11, blue: 0.17))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08)))
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    .padding(14)
                }
            }
        }
    }
}
