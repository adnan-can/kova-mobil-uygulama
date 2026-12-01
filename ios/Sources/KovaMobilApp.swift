// Kova iOS v4.0 — Apple HIG Tasarımlı Yerel iPhone Uygulaması
// Programı Yazan: ADNAN YILMAZ
// Özellikler:
// - Tüm ekranlarda aşağı çekerek yenileme (Pull-to-Refresh / .refreshable)
// - Otomatik platform algılama (YouTube, Instagram, TikTok, X, SoundCloud vb.)
// - Akıcı kayan sekme animasyonu (matchedGeometryEffect) ve dokunsal geri bildirim (Haptics)
// - Koyu / Açık / Sistem tema desteği
// - 8 biçim, çözünürlük, MP3 bit hızı, TR/EN altyazı, oynatma listesi çoklu seçim
// - Otomatik iPhone Fotoğraflar (Galeri) kaydı + Aranabilir Kütüphane & Yerleşik Oynatıcı

import AVKit
import Combine
import Photos
import SwiftUI
import UIKit

@main
struct KovaMobilApp: App {
    @AppStorage("kova_theme_mode") private var themeMode: String = "dark"

    private var resolvedScheme: ColorScheme? {
        switch themeMode {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .preferredColorScheme(resolvedScheme)
        }
    }
}

// MARK: - Tasarım Sistemi & Haptics

enum KovaPalette {
    static let accent = Color(red: 0.16, green: 0.48, blue: 1.0)
    static let cyan = Color(red: 0.06, green: 0.72, blue: 0.88)
    static let heroGradient = LinearGradient(
        colors: [Color(red: 0.15, green: 0.42, blue: 0.98), Color(red: 0.03, green: 0.66, blue: 0.86)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func bg(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.04, green: 0.06, blue: 0.09) : Color(red: 0.95, green: 0.96, blue: 0.98)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.09, green: 0.12, blue: 0.18) : Color.white
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.14, green: 0.18, blue: 0.25) : Color(red: 0.93, green: 0.95, blue: 0.98)
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)
    }
}

enum Haptics {
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

// MARK: - Modeller

enum MediaGroup: String, CaseIterable {
    case video = "Video"
    case audio = "Ses"

    var icon: String { self == .video ? "film.fill" : "music.note" }
}

struct FormatOption: Identifiable {
    let id: String
    let label: String
    let tag: String
    let icon: String
    let desc: String
}

let VIDEO_FORMATS: [FormatOption] = [
    FormatOption(id: "mp4", label: "MP4", tag: "Galeri", icon: "photo.tv", desc: "iPhone Fotoğraflar (Galeri) ile %100 uyumlu H.264 video."),
    FormatOption(id: "mkv", label: "MKV", tag: "En İyi", icon: "sparkles.tv", desc: "Dönüştürmesiz en yüksek görüntü ve ses kalitesi."),
    FormatOption(id: "webm", label: "WEBM", tag: "Web", icon: "globe", desc: "Düşük dosya boyutlu modern web video biçimi.")
]

let AUDIO_FORMATS: [FormatOption] = [
    FormatOption(id: "m4a", label: "M4A", tag: "Hızlı", icon: "bolt.fill", desc: "iPhone için en hızlı ve kayıpsız dönüşüm (önerilen)."),
    FormatOption(id: "mp3", label: "MP3", tag: "Klasik", icon: "music.note", desc: "Her müzik çalarda sorunsuz açılan evrensel ses biçimi."),
    FormatOption(id: "opus", label: "OPUS", tag: "Küçük", icon: "waveform", desc: "Çok düşük boyutta yüksek ses kalitesi."),
    FormatOption(id: "flac", label: "FLAC", tag: "Kayıpsız", icon: "hifispeaker.fill", desc: "Arşiv kalitesinde kayıpsız ses dosyası."),
    FormatOption(id: "wav", label: "WAV", tag: "Stüdyo", icon: "dial.high.fill", desc: "Sıkıştırmasız ham stüdyo ve kurgu sesi.")
]

struct DetectedPlatform {
    let name: String
    let icon: String
    let color: Color

    static func detect(from url: String) -> DetectedPlatform? {
        let lower = url.lowercased()
        if lower.contains("youtube.com") || lower.contains("youtu.be") {
            return DetectedPlatform(name: "YouTube", icon: "play.rectangle.fill", color: .red)
        }
        if lower.contains("instagram.com") {
            return DetectedPlatform(name: "Instagram", icon: "camera.fill", color: .pink)
        }
        if lower.contains("tiktok.com") {
            return DetectedPlatform(name: "TikTok", icon: "music.note.tv.fill", color: .cyan)
        }
        if lower.contains("x.com") || lower.contains("twitter.com") {
            return DetectedPlatform(name: "X", icon: "bubble.left.fill", color: .blue)
        }
        if lower.contains("soundcloud.com") {
            return DetectedPlatform(name: "SoundCloud", icon: "cloud.fill", color: .orange)
        }
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return DetectedPlatform(name: "Web Bağlantısı", icon: "link", color: KovaPalette.accent)
        }
        return nil
    }
}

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

struct JobsResponse: Codable { let jobs: [KovaJob] }

struct PlaylistEntry: Identifiable, Codable {
    let index: Int
    let id: String
    let title: String
    let uploader: String?
    let duration: Double?
    let url: String
}

struct InspectResponse: Codable {
    let isPlaylist: Bool?
    let title: String?
    let uploader: String?
    let duration: Double?
    let count: Int?
    let entries: [PlaylistEntry]?
    let license: String?
    let isCreativeCommons: Bool?
    let url: String?
}

struct HealthResponse: Codable {
    let ok: Bool
    let version: String?
    let author: String?
}

struct ErrorResponse: Codable { let error: String? }

struct LocalMediaItem: Identifiable, Equatable {
    let id: String
    let name: String
    let url: URL
    let ext: String
    let sizeBytes: Int64
    let modifiedAt: Date

    var isVideo: Bool { ["mp4", "mov", "m4v", "mkv", "webm"].contains(ext.lowercased()) }
    var formattedSize: String { ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file) }
}

// MARK: - Paylaşım & Oynatıcı

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct MediaPlayerSheet: View {
    let item: LocalMediaItem
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let player {
                    VideoPlayer(player: player)
                        .ignoresSafeArea(edges: .bottom)
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kapat") {
                        player?.pause()
                        dismiss()
                    }
                }
            }
            .onAppear {
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                try? AVAudioSession.sharedInstance().setActive(true)
                let p = AVPlayer(url: item.url)
                player = p
                p.play()
            }
            .onDisappear { player?.pause() }
        }
    }
}

// MARK: - ViewModel

@MainActor
final class KovaViewModel: ObservableObject {
    @AppStorage("kova_server_url") var serverURL: String = ""
    @AppStorage("kova_pin") var pin: String = "123456"
    @AppStorage("kova_theme_mode") var themeMode: String = "dark"

    @Published var selectedTab: Int = 0
    @Published var group: MediaGroup = .video
    @Published var kind: String = "mp4"
    @Published var bitrate: Int = 320
    @Published var resolution: Int = 1080
    @Published var embedCover: Bool = true
    @Published var squareCover: Bool = true
    @Published var splitArtistTitle: Bool = false
    @Published var subTr: Bool = false
    @Published var subEn: Bool = false
    @Published var autoSaveGallery: Bool = true
    @Published var showAdvanced: Bool = false

    @Published var mediaURL: String = ""
    @Published var detectedClipboardURL: String?
    @Published var preview: InspectResponse?
    @Published var selectedPlaylistIds: Set<String> = []
    @Published var jobs: [KovaJob] = []
    @Published var localLibrary: [LocalMediaItem] = []

    @Published var isConnected: Bool = false
    @Published var connectionText: String = "Sunucu Yok"
    @Published var serverVersion: String = ""
    @Published var bannerMessage: String = ""
    @Published var bannerIsError: Bool = false
    @Published var isBusy: Bool = false
    @Published var isInspecting: Bool = false
    @Published var savedToPhotosIds: Set<String> = []
    @Published var savedLocalFiles: [String: URL] = [:]
    @Published var shareFileURL: URL?
    @Published var playingItem: LocalMediaItem?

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

    var totalLibrarySize: String {
        let total = localLibrary.reduce(Int64(0)) { $0 + $1.sizeBytes }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    private func makeRequest(path: String, method: String = "GET", jsonBody: [String: Any]? = nil) throws -> URLRequest {
        let base = normalizedServerURL
        guard !base.isEmpty, let url = URL(string: "\(base)\(path)") else {
            throw NSError(domain: "Kova", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Önce Ayarlar sekmesinden sunucu adresini gir."
            ])
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        let cleanPin = pin.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanPin.isEmpty { req.setValue(cleanPin, forHTTPHeaderField: "X-Kova-Pin") }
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
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            bannerMessage = text
            bannerIsError = isError
        }
        if isError { Haptics.error() } else { Haptics.success() }
    }

    func checkClipboard() {
        guard UIPasteboard.general.hasURLs || UIPasteboard.general.hasStrings else { return }
        if let str = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
           (str.hasPrefix("http://") || str.hasPrefix("https://")),
           str != mediaURL {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                detectedClipboardURL = str
            }
        } else {
            detectedClipboardURL = nil
        }
    }

    func refreshAll() async {
        Haptics.light()
        checkClipboard()
        refreshLocalLibrary()
        await testConnection(silent: true)
        await refreshJobs()
    }

    func refreshLocalLibrary() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: docs,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        localLibrary = urls.compactMap { u in
            let ext = u.pathExtension.lowercased()
            guard ["mp4", "mov", "m4v", "mkv", "webm", "mp3", "m4a", "opus", "flac", "wav"].contains(ext) else { return nil }
            let vals = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return LocalMediaItem(
                id: u.lastPathComponent,
                name: u.deletingPathExtension().lastPathComponent,
                url: u,
                ext: ext,
                sizeBytes: Int64(vals?.fileSize ?? 0),
                modifiedAt: vals?.contentModificationDate ?? Date()
            )
        }.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    func deleteLocalItem(_ item: LocalMediaItem) {
        try? FileManager.default.removeItem(at: item.url)
        Haptics.light()
        withAnimation { refreshLocalLibrary() }
    }

    func saveLocalVideoToPhotos(_ item: LocalMediaItem) async {
        do {
            let auth = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard auth == .authorized || auth == .limited else {
                showBanner("Fotoğraflar izni kapalı. iPhone Ayarlar > Kova > Fotoğraflar'ı aç.", isError: true)
                return
            }
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: item.url)
            }
            showBanner("Video Fotoğraflar (Galeri) uygulamasına kaydedildi!", isError: false)
        } catch {
            showBanner("Galeriye kaydedilemedi: \(error.localizedDescription)", isError: true)
        }
    }

    func testConnection(silent: Bool = false) async {
        guard !normalizedServerURL.isEmpty else {
            isConnected = false
            connectionText = "Sunucu Yok"
            return
        }
        if !silent { connectionText = "Bağlanıyor..." }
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
                serverVersion = health?.version ?? "2.1"
                if !silent { showBanner("Sunucu bağlı ve hazır (v\(serverVersion)).", isError: false) }
            } else {
                isConnected = false
                connectionText = http.statusCode == 401 ? "PIN Hatalı" : "Hata"
                if !silent { showBanner(parseServerError(data, statusCode: http.statusCode), isError: true) }
            }
        } catch {
            isConnected = false
            connectionText = "Bağlantı Yok"
            if !silent { showBanner("Sunucuya ulaşılamadı: \(error.localizedDescription)", isError: true) }
        }
    }

    func inspectMedia() async {
        let target = mediaURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else {
            showBanner("Önce bir bağlantı yapıştır.", isError: true)
            return
        }
        Haptics.light()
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
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                preview = info
                if let entries = info.entries {
                    selectedPlaylistIds = Set(entries.map { $0.id })
                } else {
                    selectedPlaylistIds.removeAll()
                }
            }
            Haptics.success()
        } catch {
            showBanner(error.localizedDescription, isError: true)
        }
    }

    func startDownload() async {
        let subs = (subTr ? ["tr"] : []) + (subEn ? ["en"] : [])
        var baseBody: [String: Any] = [
            "kind": kind,
            "bitrate": bitrate,
            "res": resolution,
            "embedCover": embedCover,
            "squareCover": squareCover,
            "splitArtistTitle": splitArtistTitle,
            "subtitles": subs
        ]

        if let p = preview, p.isPlaylist == true, let entries = p.entries {
            let chosen = entries.filter { selectedPlaylistIds.contains($0.id) }
            guard !chosen.isEmpty else {
                showBanner("Oynatma listesinden en az 1 öğe seç.", isError: true)
                return
            }
            baseBody["items"] = chosen.map { ["url": $0.url, "title": $0.title, "uploader": $0.uploader ?? ""] }
        } else {
            let target = (preview?.url ?? mediaURL).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !target.isEmpty else {
                showBanner("Önce bir bağlantı yapıştır.", isError: true)
                return
            }
            baseBody["url"] = target
            baseBody["title"] = preview?.title ?? ""
            baseBody["uploader"] = preview?.uploader ?? ""
        }

        Haptics.medium()
        isBusy = true
        bannerMessage = ""
        defer { isBusy = false }

        do {
            let req = try makeRequest(path: "/api/jobs", method: "POST", jsonBody: baseBody)
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return }
            if !(200...299).contains(http.statusCode) {
                showBanner(parseServerError(data, statusCode: http.statusCode), isError: true)
                return
            }
            mediaURL = ""
            detectedClipboardURL = nil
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
        } catch {}
    }

    func downloadAndSave(job: KovaJob) async {
        defer { inFlightDownloads.remove(job.id) }
        do {
            let req = try makeRequest(path: "/api/download/\(job.id)")
            let (tempURL, resp) = try await session.download(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                showBanner("Dosya sunucudan alınamadı.", isError: true)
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
            refreshLocalLibrary()

            if ["mp4", "mov", "m4v"].contains(ext.lowercased()) {
                let auth = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                if auth == .authorized || auth == .limited {
                    try await PHPhotoLibrary.shared().performChanges {
                        PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: localFile)
                    }
                    savedToPhotosIds.insert(job.id)
                    showBanner("Video Fotoğraflar (Galeri) ve Kütüphaneye kaydedildi!", isError: false)
                    return
                } else {
                    showBanner("Fotoğraflar izni kapalı; Kütüphaneye kaydedildi.", isError: true)
                    return
                }
            }

            savedToPhotosIds.insert(job.id)
            showBanner("Müzik Kütüphaneye ve Dosyalar > Kova'ya kaydedildi!", isError: false)
        } catch {
            showBanner("Aktarım hatası: \(error.localizedDescription)", isError: true)
        }
    }

    func deleteJob(_ job: KovaJob) async {
        Haptics.light()
        do {
            let req = try makeRequest(path: "/api/jobs/\(job.id)", method: "DELETE")
            _ = try await session.data(for: req)
        } catch {}
        withAnimation { jobs.removeAll { $0.id == job.id } }
    }

    func clearFinishedJobs() async {
        let finished = jobs.filter { !["queued", "downloading", "converting"].contains($0.status) }
        for j in finished { await deleteJob(j) }
    }
}

// MARK: - Ana Sekme Yapısı

struct MainTabView: View {
    @StateObject private var vm = KovaViewModel()
    private let timer = Timer.publish(every: 2.0, on: .main, in: .common).autoconnect()

    var activeBadgeCount: Int {
        vm.jobs.filter { ["queued", "downloading", "converting", "ready"].contains($0.status) }.count
    }

    var body: some View {
        TabView(selection: $vm.selectedTab) {
            DownloadTab(vm: vm)
                .tabItem { Label("İndir", systemImage: "arrow.down.circle.fill") }
                .tag(0)

            DownloadsTab(vm: vm)
                .tabItem { Label("İndirmeler", systemImage: "tray.and.arrow.down.fill") }
                .badge(activeBadgeCount)
                .tag(1)

            LibraryTab(vm: vm)
                .tabItem { Label("Kütüphane", systemImage: "play.square.stack.fill") }
                .tag(2)

            SettingsTab(vm: vm)
                .tabItem { Label("Ayarlar", systemImage: "gearshape.fill") }
                .tag(3)
        }
        .tint(KovaPalette.accent)
        .task { await vm.refreshAll() }
        .onReceive(timer) { _ in Task { await vm.refreshJobs() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            vm.checkClipboard()
            vm.refreshLocalLibrary()
        }
        .sheet(isPresented: Binding(
            get: { vm.shareFileURL != nil },
            set: { if !$0 { vm.shareFileURL = nil } }
        )) {
            if let url = vm.shareFileURL { ShareSheet(items: [url]) }
        }
        .sheet(item: $vm.playingItem) { item in
            MediaPlayerSheet(item: item)
        }
    }
}

// MARK: - Ortak Durum Kapsülü

struct ConnectionStatusPill: View {
    @ObservedObject var vm: KovaViewModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button {
            Haptics.light()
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
            .padding(.vertical, 5)
            .background(KovaPalette.surface(scheme))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sekme 1: İndir

struct DownloadTab: View {
    @ObservedObject var vm: KovaViewModel
    @Environment(\.colorScheme) private var scheme
    @Namespace private var segNS

    private var currentFormats: [FormatOption] {
        vm.group == .video ? VIDEO_FORMATS : AUDIO_FORMATS
    }

    private var activeFormatDesc: String {
        currentFormats.first(where: { $0.id == vm.kind })?.desc ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Sunucu uyarısı
                    if vm.normalizedServerURL.isEmpty {
                        Button { vm.selectedTab = 3 } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "server.rack")
                                    .foregroundStyle(.orange)
                                Text("Başlamak için Ayarlar'dan sunucu adresini gir")
                                    .font(.footnote.weight(.semibold))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(14)
                            .background(Color.orange.opacity(0.14))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orange.opacity(0.35)))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }

                    // Akıllı pano kartı
                    if let clip = vm.detectedClipboardURL {
                        Button {
                            Haptics.light()
                            withAnimation(.spring(response: 0.3)) {
                                vm.mediaURL = clip
                                vm.detectedClipboardURL = nil
                            }
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle().fill(KovaPalette.cyan.opacity(0.2)).frame(width: 36, height: 36)
                                    Image(systemName: "doc.on.clipboard.fill").foregroundStyle(KovaPalette.cyan)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Panoda link hazır — Yapıştırmak için dokun")
                                        .font(.caption.weight(.bold))
                                    Text(clip)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(12)
                            .background(KovaPalette.cyan.opacity(0.12))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(KovaPalette.cyan.opacity(0.35)))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }

                    // Bağlantı giriş kartı
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Medya Bağlantısı")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if let plat = DetectedPlatform.detect(from: vm.mediaURL) {
                                Label(plat.name, systemImage: plat.icon)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(plat.color.opacity(0.16))
                                    .foregroundStyle(plat.color)
                                    .clipShape(Capsule())
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }

                        HStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "link")
                                    .foregroundStyle(.secondary)
                                TextField("YouTube, Instagram, TikTok...", text: $vm.mediaURL)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .keyboardType(.URL)
                                if !vm.mediaURL.isEmpty {
                                    Button {
                                        vm.mediaURL = ""
                                        vm.preview = nil
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(.horizontal, 13)
                            .frame(height: 50)
                            .background(KovaPalette.surface(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                            Button {
                                Haptics.light()
                                if let s = UIPasteboard.general.string {
                                    vm.mediaURL = s.trimmingCharacters(in: .whitespacesAndNewlines)
                                    vm.detectedClipboardURL = nil
                                }
                            } label: {
                                Image(systemName: "doc.on.clipboard")
                                    .font(.system(size: 18, weight: .semibold))
                                    .frame(width: 50, height: 50)
                                    .background(KovaPalette.surface(scheme))
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                Task { await vm.inspectMedia() }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "eye.fill")
                                    Text(vm.isInspecting ? "Bakılıyor..." : "Önizle")
                                }
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(KovaPalette.surface(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                            }
                            .disabled(vm.isInspecting)

                            Button {
                                Task { await vm.startDownload() }
                            } label: {
                                HStack(spacing: 8) {
                                    if vm.isBusy {
                                        ProgressView().tint(.white)
                                    } else {
                                        Image(systemName: "arrow.down.circle.fill")
                                            .font(.system(size: 19))
                                    }
                                    Text(vm.isBusy ? "Başlıyor..." : "Hemen İndir")
                                }
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(KovaPalette.heroGradient)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                .shadow(color: KovaPalette.accent.opacity(0.32), radius: 12, y: 5)
                            }
                            .disabled(vm.isBusy)
                        }

                        if !vm.bannerMessage.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: vm.bannerIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                Text(vm.bannerMessage).font(.footnote.weight(.medium))
                            }
                            .foregroundStyle(vm.bannerIsError ? Color.red : Color.green)
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background((vm.bannerIsError ? Color.red : Color.green).opacity(0.13))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .padding(16)
                    .background(KovaPalette.card(scheme))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(KovaPalette.border(scheme)))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    // Önizleme & Oynatma listesi
                    if let p = vm.preview {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(p.isPlaylist == true ? "Oynatma Listesi (\(p.count ?? 0))" : (p.license ?? "Önizleme"))
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background((p.isCreativeCommons == true ? Color.green : KovaPalette.cyan).opacity(0.18))
                                    .foregroundStyle(p.isCreativeCommons == true ? .green : KovaPalette.cyan)
                                    .clipShape(Capsule())
                                Spacer()
                                Button("Kapat") { withAnimation { vm.preview = nil } }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            Text(p.title ?? "Medya").font(.subheadline.bold())
                            if let up = p.uploader, !up.isEmpty {
                                Text(up).font(.caption).foregroundStyle(.secondary)
                            }
                            if p.isPlaylist == true, let entries = p.entries {
                                HStack {
                                    Text("\(vm.selectedPlaylistIds.count) / \(entries.count) seçili")
                                        .font(.caption).foregroundStyle(.secondary)
                                    Spacer()
                                    Button("Tümü") { vm.selectedPlaylistIds = Set(entries.map { $0.id }) }.font(.caption.bold())
                                    Button("Temizle") { vm.selectedPlaylistIds.removeAll() }.font(.caption.bold()).foregroundStyle(.secondary)
                                }
                                ScrollView {
                                    VStack(spacing: 6) {
                                        ForEach(entries) { entry in
                                            let isSel = vm.selectedPlaylistIds.contains(entry.id)
                                            Button {
                                                Haptics.light()
                                                if isSel { vm.selectedPlaylistIds.remove(entry.id) }
                                                else { vm.selectedPlaylistIds.insert(entry.id) }
                                            } label: {
                                                HStack(spacing: 10) {
                                                    Image(systemName: isSel ? "checkmark.circle.fill" : "circle")
                                                        .foregroundStyle(isSel ? KovaPalette.accent : .secondary)
                                                    Text("\(entry.index). \(entry.title)").font(.caption).lineLimit(1)
                                                    Spacer()
                                                }
                                                .padding(9)
                                                .background(KovaPalette.surface(scheme))
                                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .frame(maxHeight: 185)
                            }
                        }
                        .padding(16)
                        .background(KovaPalette.card(scheme))
                        .overlay(RoundedRectangle(cornerRadius: 22).stroke(KovaPalette.cyan.opacity(0.35)))
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                    }

                    // Biçim & Kalite Kartı
                    VStack(alignment: .leading, spacing: 14) {
                        // Kayan animasyonlu Video / Ses seçici
                        HStack(spacing: 0) {
                            ForEach(MediaGroup.allCases, id: \.self) { g in
                                Button {
                                    Haptics.light()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                        vm.group = g
                                        vm.kind = (g == .video ? "mp4" : "m4a")
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: g.icon)
                                        Text(g.rawValue)
                                    }
                                    .font(.subheadline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 40)
                                    .foregroundStyle(vm.group == g ? .white : .secondary)
                                    .background {
                                        if vm.group == g {
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .fill(KovaPalette.heroGradient)
                                                .matchedGeometryEffect(id: "SEG_PILL", in: segNS)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                        .background(KovaPalette.surface(scheme))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                            ForEach(currentFormats) { fmt in
                                let active = vm.kind == fmt.id
                                Button {
                                    Haptics.light()
                                    withAnimation(.easeInOut(duration: 0.16)) { vm.kind = fmt.id }
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: fmt.icon)
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundStyle(active ? KovaPalette.accent : .secondary)
                                        Text(fmt.label)
                                            .font(.subheadline.weight(.heavy))
                                        Text(fmt.tag)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(active ? KovaPalette.cyan : .secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 68)
                                    .background(active ? KovaPalette.accent.opacity(0.16) : KovaPalette.surface(scheme))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                                            .stroke(active ? KovaPalette.accent : Color.clear, lineWidth: 1.8)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text(activeFormatDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if vm.group == .video {
                            HStack(spacing: 6) {
                                ForEach([(2160, "4K"), (1440, "2K"), (1080, "1080p"), (720, "720p"), (480, "480p")], id: \.0) { item in
                                    let active = vm.resolution == item.0
                                    Button {
                                        Haptics.light()
                                        vm.resolution = item.0
                                    } label: {
                                        Text(item.1)
                                            .font(.caption.weight(.bold))
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 36)
                                            .background(active ? KovaPalette.accent : KovaPalette.surface(scheme))
                                            .foregroundStyle(active ? .white : .primary)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else if vm.kind == "mp3" {
                            HStack(spacing: 6) {
                                ForEach([320, 256, 192, 128], id: \.self) { b in
                                    let active = vm.bitrate == b
                                    Button {
                                        Haptics.light()
                                        vm.bitrate = b
                                    } label: {
                                        Text("\(b)k")
                                            .font(.caption.weight(.bold))
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 36)
                                            .background(active ? KovaPalette.accent : KovaPalette.surface(scheme))
                                            .foregroundStyle(active ? .white : .primary)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Divider().overlay(KovaPalette.border(scheme))

                        Toggle(isOn: $vm.autoSaveGallery) {
                            HStack(spacing: 10) {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .foregroundStyle(KovaPalette.cyan)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Otomatik Fotoğraflara Kaydet")
                                        .font(.subheadline.weight(.semibold))
                                    Text("MP4 videolar doğrudan Galeriye eklenir")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .tint(KovaPalette.accent)

                        Button {
                            Haptics.light()
                            withAnimation(.spring(response: 0.3)) { vm.showAdvanced.toggle() }
                        } label: {
                            HStack {
                                Label("Gelişmiş Seçenekler", systemImage: "slider.horizontal.3")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Image(systemName: vm.showAdvanced ? "chevron.up" : "chevron.down")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)

                        if vm.showAdvanced {
                            VStack(spacing: 10) {
                                if vm.group == .video {
                                    HStack(spacing: 8) {
                                        Button {
                                            Haptics.light()
                                            vm.subTr.toggle()
                                        } label: {
                                            Text("Türkçe Altyazı")
                                                .font(.caption.bold())
                                                .frame(maxWidth: .infinity)
                                                .frame(height: 36)
                                                .background(vm.subTr ? KovaPalette.accent : KovaPalette.surface(scheme))
                                                .foregroundStyle(vm.subTr ? .white : .primary)
                                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                        }
                                        .buttonStyle(.plain)
                                        Button {
                                            Haptics.light()
                                            vm.subEn.toggle()
                                        } label: {
                                            Text("İngilizce Altyazı")
                                                .font(.caption.bold())
                                                .frame(maxWidth: .infinity)
                                                .frame(height: 36)
                                                .background(vm.subEn ? KovaPalette.accent : KovaPalette.surface(scheme))
                                                .foregroundStyle(vm.subEn ? .white : .primary)
                                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                if vm.kind != "wav" && vm.kind != "webm" && vm.kind != "mp4" {
                                    Toggle("Kapak resmi göm", isOn: $vm.embedCover).font(.footnote).tint(KovaPalette.accent)
                                }
                                if vm.group == .audio && vm.embedCover && vm.kind != "wav" {
                                    Toggle("Kare kapak kırp (1:1)", isOn: $vm.squareCover).font(.footnote).tint(KovaPalette.accent)
                                }
                                if vm.group == .audio {
                                    Toggle("Sanatçı ve şarkıyı ayır", isOn: $vm.splitArtistTitle).font(.footnote).tint(KovaPalette.accent)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(KovaPalette.card(scheme))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(KovaPalette.border(scheme)))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    Text("Geliştirici: ADNAN YILMAZ • Kova iOS v4.0")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 8)
                }
                .padding(16)
            }
            .background(KovaPalette.bg(scheme).ignoresSafeArea())
            .refreshable { await vm.refreshAll() }
            .navigationTitle("Kova")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ConnectionStatusPill(vm: vm)
                }
            }
        }
    }
}

// MARK: - Sekme 2: İndirmeler (Aşağı Çekerek Yenilemeli)

struct DownloadsTab: View {
    @ObservedObject var vm: KovaViewModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if vm.jobs.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 40))
                                .foregroundStyle(KovaPalette.accent.opacity(0.65))
                            Text("Henüz indirme yok")
                                .font(.headline)
                            Text("İndir sekmesinden bir link başlattığında canlı ilerleme burada görünür. Yenilemek için aşağı çek.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 56)
                        .padding(.horizontal, 20)
                        .background(KovaPalette.card(scheme))
                        .overlay(RoundedRectangle(cornerRadius: 22).stroke(KovaPalette.border(scheme)))
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                    } else {
                        ForEach(vm.jobs) { job in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .top) {
                                    Text(job.title)
                                        .font(.subheadline.bold())
                                        .lineLimit(2)
                                    Spacer()
                                    Text(job.kind.uppercased())
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(KovaPalette.cyan.opacity(0.18))
                                        .foregroundStyle(KovaPalette.cyan)
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                }

                                if let err = job.error, !err.isEmpty {
                                    Text("Hata: \(err)").font(.caption).foregroundStyle(.red)
                                } else if vm.savedToPhotosIds.contains(job.id) {
                                    Label(
                                        job.kind == "mp4" ? "Fotoğraflar (Galeri) ve Kütüphaneye kaydedildi" : "Kütüphaneye kaydedildi",
                                        systemImage: "checkmark.circle.fill"
                                    )
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.green)
                                } else if job.status == "ready" && !(job.deleted_from_pc ?? false) {
                                    Text("iPhone'a aktarıma hazır").font(.caption.weight(.semibold)).foregroundStyle(KovaPalette.cyan)
                                } else if job.status == "downloaded" {
                                    Text("İndirildi • Sunucudan temizlendi").font(.caption).foregroundStyle(.green)
                                } else {
                                    VStack(alignment: .leading, spacing: 5) {
                                        ProgressView(value: job.progress, total: 100).tint(KovaPalette.cyan)
                                        Text(job.status == "converting" ? "iPhone için hazırlanıyor (FFmpeg)..." : "İndiriliyor • %\(Int(job.progress)) \(job.speed ?? "")")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }

                                HStack(spacing: 8) {
                                    if job.status == "ready" && !(job.deleted_from_pc ?? false) {
                                        Button {
                                            Task { await vm.downloadAndSave(job: job) }
                                        } label: {
                                            Label(job.kind == "mp4" ? "Galeriye Kaydet" : "Kaydet", systemImage: "square.and.arrow.down.fill")
                                                .font(.caption.bold())
                                                .frame(maxWidth: .infinity)
                                                .frame(height: 38)
                                                .background(Color.green)
                                                .foregroundStyle(.black)
                                                .clipShape(RoundedRectangle(cornerRadius: 11))
                                        }
                                    }
                                    if let savedURL = vm.savedLocalFiles[job.id] {
                                        Button { vm.shareFileURL = savedURL } label: {
                                            Label("Paylaş", systemImage: "square.and.arrow.up")
                                                .font(.caption.bold())
                                                .padding(.horizontal, 14)
                                                .frame(height: 38)
                                                .background(KovaPalette.accent.opacity(0.22))
                                                .foregroundStyle(KovaPalette.accent)
                                                .clipShape(RoundedRectangle(cornerRadius: 11))
                                        }
                                    }
                                    Button {
                                        Task { await vm.deleteJob(job) }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption.bold())
                                            .frame(width: 38, height: 38)
                                            .background(KovaPalette.surface(scheme))
                                            .foregroundStyle(.secondary)
                                            .clipShape(RoundedRectangle(cornerRadius: 11))
                                    }
                                }
                            }
                            .padding(15)
                            .background(KovaPalette.card(scheme))
                            .overlay(RoundedRectangle(cornerRadius: 18).stroke(KovaPalette.border(scheme)))
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                        }
                    }
                }
                .padding(16)
            }
            .background(KovaPalette.bg(scheme).ignoresSafeArea())
            .refreshable { await vm.refreshAll() }
            .navigationTitle("İndirmeler")
            .toolbar {
                if !vm.jobs.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Temizle") { Task { await vm.clearFinishedJobs() } }
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
    }
}

// MARK: - Sekme 3: Kütüphane (Aranabilir + Filtreli + Oynatıcılı)

struct LibraryTab: View {
    @ObservedObject var vm: KovaViewModel
    @Environment(\.colorScheme) private var scheme
    @State private var searchText: String = ""
    @State private var filter: String = "all"

    private var filteredItems: [LocalMediaItem] {
        vm.localLibrary.filter { item in
            let matchesType = (filter == "all") || (filter == "video" && item.isVideo) || (filter == "audio" && !item.isVideo)
            let matchesQuery = searchText.isEmpty || item.name.localizedCaseInsensitiveContains(searchText)
            return matchesType && matchesQuery
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        ForEach([("all", "Tümü"), ("video", "Videolar"), ("audio", "Müzikler")], id: \.0) { f in
                            Button {
                                Haptics.light()
                                filter = f.0
                            } label: {
                                Text(f.1)
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 14)
                                    .frame(height: 34)
                                    .background(filter == f.0 ? KovaPalette.accent : KovaPalette.card(scheme))
                                    .foregroundStyle(filter == f.0 ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        Text(vm.totalLibrarySize)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    if filteredItems.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 40))
                                .foregroundStyle(KovaPalette.cyan.opacity(0.65))
                            Text("Kütüphane boş")
                                .font(.headline)
                            Text("İndirdiğin tüm video ve müzikler burada toplanır; internetsiz oynatabilirsin.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 54)
                        .padding(.horizontal, 20)
                        .background(KovaPalette.card(scheme))
                        .overlay(RoundedRectangle(cornerRadius: 22).stroke(KovaPalette.border(scheme)))
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                    } else {
                        ForEach(filteredItems) { item in
                            HStack(spacing: 12) {
                                Button {
                                    Haptics.light()
                                    vm.playingItem = item
                                } label: {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 13)
                                            .fill((item.isVideo ? KovaPalette.accent : KovaPalette.cyan).opacity(0.18))
                                            .frame(width: 48, height: 48)
                                        Image(systemName: item.isVideo ? "play.fill" : "music.note")
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundStyle(item.isVideo ? KovaPalette.accent : KovaPalette.cyan)
                                    }
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.name).font(.subheadline.bold()).lineLimit(1)
                                    Text("\(item.ext.uppercased()) • \(item.formattedSize)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                .onTapGesture {
                                    Haptics.light()
                                    vm.playingItem = item
                                }

                                Spacer()

                                if item.isVideo {
                                    Button {
                                        Task { await vm.saveLocalVideoToPhotos(item) }
                                    } label: {
                                        Image(systemName: "photo.badge.plus")
                                            .frame(width: 34, height: 34)
                                            .background(KovaPalette.surface(scheme))
                                            .foregroundStyle(.green)
                                            .clipShape(RoundedRectangle(cornerRadius: 9))
                                    }
                                }

                                Button { vm.shareFileURL = item.url } label: {
                                    Image(systemName: "square.and.arrow.up")
                                        .frame(width: 34, height: 34)
                                        .background(KovaPalette.surface(scheme))
                                        .clipShape(RoundedRectangle(cornerRadius: 9))
                                }

                                Button { vm.deleteLocalItem(item) } label: {
                                    Image(systemName: "trash")
                                        .frame(width: 34, height: 34)
                                        .background(KovaPalette.surface(scheme))
                                        .foregroundStyle(.red.opacity(0.85))
                                        .clipShape(RoundedRectangle(cornerRadius: 9))
                                }
                            }
                            .padding(12)
                            .background(KovaPalette.card(scheme))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(KovaPalette.border(scheme)))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                    }
                }
                .padding(16)
            }
            .background(KovaPalette.bg(scheme).ignoresSafeArea())
            .refreshable { vm.refreshLocalLibrary() }
            .searchable(text: $searchText, prompt: "Şarkı veya video ara")
            .navigationTitle("Kütüphane")
        }
    }
}

// MARK: - Sekme 4: Ayarlar

struct SettingsTab: View {
    @ObservedObject var vm: KovaViewModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Sunucu kartı
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Sunucu Bağlantısı", systemImage: "network")
                            .font(.headline)
                        Text("Bilgisayarındaki Cloudflare HTTPS adresini (https://...trycloudflare.com) ve PIN'ini gir.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        TextField("https://....trycloudflare.com", text: $vm.serverURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(13)
                            .background(KovaPalette.surface(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                        SecureField("Erişim PIN'i", text: $vm.pin)
                            .padding(13)
                            .background(KovaPalette.surface(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                        Button {
                            Haptics.medium()
                            Task { await vm.testConnection() }
                        } label: {
                            Text("Bağlantıyı Test Et ve Kaydet")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(KovaPalette.heroGradient)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                        }

                        if !vm.bannerMessage.isEmpty {
                            Text(vm.bannerMessage)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(vm.bannerIsError ? .red : .green)
                        }
                    }
                    .padding(16)
                    .background(KovaPalette.card(scheme))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(KovaPalette.border(scheme)))
                    .clipShape(RoundedRectangle(cornerRadius: 22))

                    // Tema seçimi
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Görünüm", systemImage: "paintbrush.fill")
                            .font(.headline)
                        HStack(spacing: 8) {
                            ForEach([("dark", "Koyu"), ("light", "Açık"), ("system", "Sistem")], id: \.0) { t in
                                Button {
                                    Haptics.light()
                                    vm.themeMode = t.0
                                } label: {
                                    Text(t.1)
                                        .font(.caption.weight(.bold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 38)
                                        .background(vm.themeMode == t.0 ? KovaPalette.accent : KovaPalette.surface(scheme))
                                        .foregroundStyle(vm.themeMode == t.0 ? .white : .primary)
                                        .clipShape(RoundedRectangle(cornerRadius: 11))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                    .background(KovaPalette.card(scheme))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(KovaPalette.border(scheme)))
                    .clipShape(RoundedRectangle(cornerRadius: 22))

                    // Hakkında
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Hakkında", systemImage: "info.circle.fill")
                            .font(.headline)
                        Text("Programı Geliştirici: ADNAN YILMAZ")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(KovaPalette.cyan)
                        Text("Kova iOS v4.0 • Reklamsız kişisel medya indirici ve çevrimdışı oynatıcı.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(KovaPalette.card(scheme))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(KovaPalette.border(scheme)))
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                }
                .padding(16)
            }
            .background(KovaPalette.bg(scheme).ignoresSafeArea())
            .refreshable { await vm.refreshAll() }
            .navigationTitle("Ayarlar")
        }
    }
}