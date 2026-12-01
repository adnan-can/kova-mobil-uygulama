// Kova iOS v5.0 — Ultra Premium Edition
// Programı Geliştiren: ADNAN YILMAZ
// Özellikler:
// - Aurora cam (glassmorphism) tasarımı, 4 seçilebilir vurgu rengi, Koyu/Açık/Sistem tema
// - Standart iOS sağa sürükleyerek geri gitme (NavigationStack push + sekmeler arası kenar kaydırma)
// - Tüm ekranlarda aşağı çekerek yenileme (.refreshable)
// - 1 dokunuşluk Hızlı Şablonlar (Galeri MP4, Hızlı M4A, 320k MP3, 4K Ultra)
// - Canlı istatistik paneli, son indirilenler şeridi, otomatik platform algılama, akıllı pano
// - Detay sayfası & yerleşik AVKit oynatıcı, otomatik Fotoğraflar (Galeri) kaydı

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
            RootTabView()
                .preferredColorScheme(resolvedScheme)
        }
    }
}

// MARK: - Vurgu Renkleri & Premium Tema

enum AccentTheme: String, CaseIterable, Identifiable {
    case ocean = "ocean"
    case aurora = "aurora"
    case emerald = "emerald"
    case sunset = "sunset"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ocean: return "Okyanus"
        case .aurora: return "Aurora"
        case .emerald: return "Zümrüt"
        case .sunset: return "Gün Batımı"
        }
    }

    var primary: Color {
        switch self {
        case .ocean: return Color(red: 0.18, green: 0.50, blue: 1.0)
        case .aurora: return Color(red: 0.54, green: 0.32, blue: 1.0)
        case .emerald: return Color(red: 0.08, green: 0.74, blue: 0.52)
        case .sunset: return Color(red: 0.98, green: 0.42, blue: 0.24)
        }
    }

    var secondary: Color {
        switch self {
        case .ocean: return Color(red: 0.04, green: 0.76, blue: 0.90)
        case .aurora: return Color(red: 0.92, green: 0.28, blue: 0.68)
        case .emerald: return Color(red: 0.06, green: 0.68, blue: 0.84)
        case .sunset: return Color(red: 0.96, green: 0.22, blue: 0.52)
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [primary, secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

enum KovaStyle {
    static func bg(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.03, green: 0.04, blue: 0.08) : Color(red: 0.94, green: 0.96, blue: 0.99)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.08, green: 0.10, blue: 0.16).opacity(0.92) : Color.white.opacity(0.95)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.13, green: 0.16, blue: 0.24) : Color(red: 0.92, green: 0.94, blue: 0.98)
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)
    }
}

enum Haptics {
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

// MARK: - Aurora Cam Arka Plan & Kart Modifier

struct AuroraBackground: View {
    let accent: AccentTheme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            KovaStyle.bg(scheme).ignoresSafeArea()

            Circle()
                .fill(accent.primary.opacity(scheme == .dark ? 0.26 : 0.14))
                .frame(width: 320, height: 320)
                .blur(radius: 90)
                .offset(x: -110, y: -260)

            Circle()
                .fill(accent.secondary.opacity(scheme == .dark ? 0.20 : 0.11))
                .frame(width: 280, height: 280)
                .blur(radius: 95)
                .offset(x: 130, y: -120)
        }
        .ignoresSafeArea()
    }
}

struct GlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = 22

    func body(content: Content) -> some View {
        content
            .background(KovaStyle.card(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                scheme == .dark ? Color.white.opacity(0.18) : Color.white,
                                KovaStyle.border(scheme)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.28 : 0.06), radius: 14, y: 6)
    }
}

extension View {
    func glassCard(radius: CGFloat = 22) -> some View {
        modifier(GlassCardModifier(radius: radius))
    }

    /// Ekranın sol kenarından sağa sürükleyince önceki sekmeye / ana ekrana dönme hareketi
    func edgeSwipeBack(action: @escaping () -> Void) -> some View {
        simultaneousGesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .global)
                .onEnded { value in
                    if value.startLocation.x < 48
                        && value.translation.width > 75
                        && abs(value.translation.height) < 70 {
                        Haptics.light()
                        action()
                    }
                }
        )
    }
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
    FormatOption(id: "mp4", label: "MP4", tag: "Galeri", icon: "photo.tv", desc: "iPhone Fotoğraflar ile %100 uyumlu H.264/AAC video."),
    FormatOption(id: "mkv", label: "MKV", tag: "En İyi", icon: "sparkles.tv", desc: "Dönüştürmesiz en yüksek görüntü ve ses kalitesi."),
    FormatOption(id: "webm", label: "WEBM", tag: "Web", icon: "globe", desc: "Düşük boyutlu modern web video biçimi.")
]

let AUDIO_FORMATS: [FormatOption] = [
    FormatOption(id: "m4a", label: "M4A", tag: "Hızlı", icon: "bolt.fill", desc: "iPhone için en hızlı ve kayıpsız ses biçimi."),
    FormatOption(id: "mp3", label: "MP3", tag: "Klasik", icon: "music.note", desc: "Her cihazda sorunsuz açılan evrensel müzik biçimi."),
    FormatOption(id: "opus", label: "OPUS", tag: "Küçük", icon: "waveform", desc: "Çok küçük boyutta yüksek ses kalitesi."),
    FormatOption(id: "flac", label: "FLAC", tag: "Kayıpsız", icon: "hifispeaker.fill", desc: "Arşiv kalitesinde kayıpsız ses dosyası."),
    FormatOption(id: "wav", label: "WAV", tag: "Stüdyo", icon: "dial.high.fill", desc: "Sıkıştırmasız ham stüdyo sesi.")
]

struct QuickPreset: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let group: MediaGroup
    let kind: String
    let res: Int
    let bitrate: Int
}

let QUICK_PRESETS: [QuickPreset] = [
    QuickPreset(id: "galeri", title: "Galeri MP4", subtitle: "1080p • Hızlı", icon: "photo.fill.on.rectangle.fill", color: .blue, group: .video, kind: "mp4", res: 1080, bitrate: 320),
    QuickPreset(id: "hizli_m4a", title: "Hızlı Müzik", subtitle: "M4A • Kayıpsız", icon: "bolt.circle.fill", color: .cyan, group: .audio, kind: "m4a", res: 1080, bitrate: 320),
    QuickPreset(id: "mp3_320", title: "320k MP3", subtitle: "Kapak + Etiket", icon: "music.quarternote.3", color: .purple, group: .audio, kind: "mp3", res: 1080, bitrate: 320),
    QuickPreset(id: "ultra_4k", title: "4K Ultra", subtitle: "2160p • MP4", icon: "sparkles", color: .orange, group: .video, kind: "mp4", res: 2160, bitrate: 320)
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
            return DetectedPlatform(name: "Web Medya", icon: "link", color: .indigo)
        }
        return nil
    }
}

struct KovaJob: Identifiable, Codable, Hashable {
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

struct LocalMediaItem: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL
    let ext: String
    let sizeBytes: Int64
    let modifiedAt: Date

    var isVideo: Bool { ["mp4", "mov", "m4v", "mkv", "webm"].contains(ext.lowercased()) }
    var formattedSize: String { ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file) }
    var formattedDate: String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "tr_TR")
        df.dateStyle = .medium
        df.timeStyle = .short
        return df.string(from: modifiedAt)
    }
}

// MARK: - Paylaşım Sayfası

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
    @AppStorage("kova_theme_mode") var themeMode: String = "dark"
    @AppStorage("kova_accent_theme") var accentRaw: String = AccentTheme.ocean.rawValue

    @Published var selectedTab: Int = 0
    @Published var previousTab: Int = 0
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

    private var inFlightDownloads: Set<String> = []

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 90
        cfg.timeoutIntervalForResource = 600
        return URLSession(configuration: cfg)
    }()

    var accent: AccentTheme {
        AccentTheme(rawValue: accentRaw) ?? .ocean
    }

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

    var activeJobCount: Int {
        jobs.filter { ["queued", "downloading", "converting", "ready"].contains($0.status) }.count
    }

    var videoCount: Int { localLibrary.filter { $0.isVideo }.count }
    var audioCount: Int { localLibrary.filter { !$0.isVideo }.count }

    func switchTab(to target: Int) {
        if target != selectedTab {
            previousTab = selectedTab
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                selectedTab = target
            }
        }
    }

    func goBackTab() {
        let dest = (previousTab != selectedTab) ? previousTab : 0
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            selectedTab = dest
        }
    }

    func applyPreset(_ preset: QuickPreset) {
        Haptics.light()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
            group = preset.group
            kind = preset.kind
            resolution = preset.res
            bitrate = preset.bitrate
        }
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
                if !silent { showBanner("Sunucu hazır (v\(serverVersion)).", isError: false) }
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
            switchTab(to: 1)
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

struct RootTabView: View {
    @StateObject private var vm = KovaViewModel()
    private let timer = Timer.publish(every: 2.0, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $vm.selectedTab) {
            HomeStudioTab(vm: vm)
                .tabItem { Label("Stüdyo", systemImage: "sparkles.rectangle.stack.fill") }
                .tag(0)

            DownloadsQueueTab(vm: vm)
                .tabItem { Label("İndirmeler", systemImage: "arrow.down.circle.fill") }
                .badge(vm.activeJobCount)
                .tag(1)

            MediaLibraryTab(vm: vm)
                .tabItem { Label("Kütüphane", systemImage: "play.square.stack.fill") }
                .tag(2)

            SettingsHubTab(vm: vm)
                .tabItem { Label("Ayarlar", systemImage: "slider.horizontal.3") }
                .tag(3)
        }
        .tint(vm.accent.primary)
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
    }
}

// MARK: - Ortak Bileşenler

struct StatusBadgeButton: View {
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
                    .shadow(color: (vm.isConnected ? Color.green : Color.orange).opacity(0.8), radius: 4)
                Text(vm.connectionText)
                    .font(.caption.weight(.bold))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(KovaStyle.surface(scheme))
            .overlay(Capsule().stroke(KovaStyle.border(scheme)))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct StatMiniCard: View {
    let icon: String
    let value: String
    let label: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
            Text(value)
                .font(.headline.weight(.heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .glassCard(radius: 16)
    }
}

// MARK: - Sekme 1: Ultra Premium Stüdyo (Ana Ekran)

struct HomeStudioTab: View {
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
            ZStack {
                AuroraBackground(accent: vm.accent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        // HERO BAŞLIK & CANLI İSTATİSTİK PANELİ
                        VStack(spacing: 12) {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                                        .fill(vm.accent.gradient)
                                        .frame(width: 50, height: 50)
                                        .shadow(color: vm.accent.primary.opacity(0.45), radius: 12, y: 5)
                                    Image(systemName: "arrow.down.to.line.compact")
                                        .font(.system(size: 22, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text("Kova Stüdyo")
                                            .font(.title3.weight(.heavy))
                                        Text("v5.0")
                                            .font(.system(size: 10, weight: .black))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(vm.accent.primary.opacity(0.2))
                                            .foregroundStyle(vm.accent.primary)
                                            .clipShape(Capsule())
                                    }
                                    Text("Programı Yazan: ADNAN YILMAZ")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }

                            HStack(spacing: 10) {
                                StatMiniCard(icon: "film.stack.fill", value: "\(vm.videoCount)", label: "Video", tint: vm.accent.primary)
                                StatMiniCard(icon: "music.note.list", value: "\(vm.audioCount)", label: "Müzik", tint: vm.accent.secondary)
                                StatMiniCard(icon: "internaldrive.fill", value: vm.totalLibrarySize, label: "Kütüphane", tint: .green)
                            }
                        }

                        if vm.normalizedServerURL.isEmpty {
                            Button { vm.switchTab(to: 3) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                                    Text("Başlamak için Ayarlar'dan sunucu adresini gir")
                                        .font(.footnote.weight(.bold))
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                                }
                                .padding(14)
                                .background(Color.orange.opacity(0.15))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orange.opacity(0.38)))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                        }

                        // AKILLI PANO ÇUBUĞU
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
                                        Circle().fill(vm.accent.secondary.opacity(0.2)).frame(width: 38, height: 38)
                                        Image(systemName: "doc.on.clipboard.fill").foregroundStyle(vm.accent.secondary)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Panoda bağlantı hazır — Yapıştırmak için dokun")
                                            .font(.caption.weight(.bold))
                                        Text(clip).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .glassCard(radius: 16)
                            }
                            .buttonStyle(.plain)
                        }

                        // HIZLI ŞABLONLAR (1 DOKUNUŞLA AYAR)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Hızlı Şablonlar")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(QUICK_PRESETS) { preset in
                                        let selected = (vm.kind == preset.kind && vm.group == preset.group && (preset.group == .audio || vm.resolution == preset.res))
                                        Button {
                                            vm.applyPreset(preset)
                                        } label: {
                                            HStack(spacing: 9) {
                                                ZStack {
                                                    RoundedRectangle(cornerRadius: 10)
                                                        .fill(preset.color.opacity(0.2))
                                                        .frame(width: 34, height: 34)
                                                    Image(systemName: preset.icon)
                                                        .font(.system(size: 15, weight: .bold))
                                                        .foregroundStyle(preset.color)
                                                }
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text(preset.title).font(.caption.weight(.bold))
                                                    Text(preset.subtitle).font(.system(size: 10)).foregroundStyle(.secondary)
                                                }
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 9)
                                            .background(selected ? vm.accent.primary.opacity(0.20) : KovaStyle.card(scheme))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 15)
                                                    .stroke(selected ? vm.accent.primary : KovaStyle.border(scheme), lineWidth: selected ? 1.6 : 1)
                                            )
                                            .clipShape(RoundedRectangle(cornerRadius: 15))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        // SPOTLIGHT BAĞLANTI KARTI
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label("Bağlantı Yapıştır", systemImage: "link.badge.plus")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if let plat = DetectedPlatform.detect(from: vm.mediaURL) {
                                    Label(plat.name, systemImage: plat.icon)
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 3)
                                        .background(plat.color.opacity(0.18))
                                        .foregroundStyle(plat.color)
                                        .clipShape(Capsule())
                                }
                            }

                            HStack(spacing: 8) {
                                HStack(spacing: 8) {
                                    TextField("YouTube, Instagram, TikTok, X...", text: $vm.mediaURL)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .keyboardType(.URL)
                                    if !vm.mediaURL.isEmpty {
                                        Button {
                                            vm.mediaURL = ""
                                            vm.preview = nil
                                        } label: {
                                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .padding(.horizontal, 14)
                                .frame(height: 52)
                                .background(KovaStyle.surface(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

                                Button {
                                    Haptics.light()
                                    if let s = UIPasteboard.general.string {
                                        vm.mediaURL = s.trimmingCharacters(in: .whitespacesAndNewlines)
                                        vm.detectedClipboardURL = nil
                                    }
                                } label: {
                                    Image(systemName: "doc.on.clipboard")
                                        .font(.system(size: 18, weight: .bold))
                                        .frame(width: 52, height: 52)
                                        .background(KovaStyle.surface(scheme))
                                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                }
                            }

                            HStack(spacing: 10) {
                                Button { Task { await vm.inspectMedia() } } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "eye.fill")
                                        Text(vm.isInspecting ? "Bakılıyor..." : "Önizle")
                                    }
                                    .font(.subheadline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 52)
                                    .background(KovaStyle.surface(scheme))
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                }
                                .disabled(vm.isInspecting)

                                Button { Task { await vm.startDownload() } } label: {
                                    HStack(spacing: 8) {
                                        if vm.isBusy {
                                            ProgressView().tint(.white)
                                        } else {
                                            Image(systemName: "arrow.down.circle.fill").font(.system(size: 20))
                                        }
                                        Text(vm.isBusy ? "Başlıyor..." : "Hemen İndir")
                                    }
                                    .font(.subheadline.weight(.heavy))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 52)
                                    .background(vm.accent.gradient)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .shadow(color: vm.accent.primary.opacity(0.4), radius: 14, y: 6)
                                }
                                .disabled(vm.isBusy)
                            }

                            if !vm.bannerMessage.isEmpty {
                                HStack(spacing: 8) {
                                    Image(systemName: vm.bannerIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                    Text(vm.bannerMessage).font(.footnote.weight(.semibold))
                                }
                                .foregroundStyle(vm.bannerIsError ? Color.red : Color.green)
                                .padding(11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background((vm.bannerIsError ? Color.red : Color.green).opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        .padding(16)
                        .glassCard(radius: 24)

                        // ÖNİZLEME & OYNATMA LİSTESİ
                        if let p = vm.preview {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(p.isPlaylist == true ? "Oynatma Listesi (\(p.count ?? 0))" : (p.license ?? "Önizleme"))
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(vm.accent.secondary.opacity(0.18))
                                        .foregroundStyle(vm.accent.secondary)
                                        .clipShape(Capsule())
                                    Spacer()
                                    Button("Kapat") { withAnimation { vm.preview = nil } }
                                        .font(.caption.bold()).foregroundStyle(.secondary)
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
                                                            .foregroundStyle(isSel ? vm.accent.primary : .secondary)
                                                        Text("\(entry.index). \(entry.title)").font(.caption).lineLimit(1)
                                                        Spacer()
                                                    }
                                                    .padding(9)
                                                    .background(KovaStyle.surface(scheme))
                                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                    .frame(maxHeight: 180)
                                }
                            }
                            .padding(16)
                            .glassCard(radius: 22)
                        }

                        // BİÇİM & KALİTE STÜDYOSU
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 0) {
                                ForEach(MediaGroup.allCases, id: \.self) { g in
                                    Button {
                                        Haptics.light()
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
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
                                        .frame(height: 42)
                                        .foregroundStyle(vm.group == g ? .white : .secondary)
                                        .background {
                                            if vm.group == g {
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .fill(vm.accent.gradient)
                                                    .matchedGeometryEffect(id: "HOME_SEG", in: segNS)
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(4)
                            .background(KovaStyle.surface(scheme))
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                                ForEach(currentFormats) { fmt in
                                    let active = vm.kind == fmt.id
                                    Button {
                                        Haptics.light()
                                        withAnimation(.easeInOut(duration: 0.16)) { vm.kind = fmt.id }
                                    } label: {
                                        VStack(spacing: 4) {
                                            Image(systemName: fmt.icon)
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundStyle(active ? vm.accent.primary : .secondary)
                                            Text(fmt.label).font(.subheadline.weight(.heavy))
                                            Text(fmt.tag)
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(active ? vm.accent.secondary : .secondary)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 70)
                                        .background(active ? vm.accent.primary.opacity(0.18) : KovaStyle.surface(scheme))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 15)
                                                .stroke(active ? vm.accent.primary : Color.clear, lineWidth: 1.8)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 15))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            Text(activeFormatDesc).font(.caption).foregroundStyle(.secondary)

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
                                                .background(active ? vm.accent.primary : KovaStyle.surface(scheme))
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
                                                .background(active ? vm.accent.primary : KovaStyle.surface(scheme))
                                                .foregroundStyle(active ? .white : .primary)
                                                .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            Divider().overlay(KovaStyle.border(scheme))

                            Toggle(isOn: $vm.autoSaveGallery) {
                                HStack(spacing: 10) {
                                    Image(systemName: "photo.on.rectangle.angled").foregroundStyle(vm.accent.secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Otomatik Fotoğraflara Kaydet").font(.subheadline.weight(.semibold))
                                        Text("MP4 videolar doğrudan Galeriye eklenir").font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .tint(vm.accent.primary)

                            Button {
                                Haptics.light()
                                withAnimation(.spring(response: 0.3)) { vm.showAdvanced.toggle() }
                            } label: {
                                HStack {
                                    Label("Gelişmiş Seçenekler (Altyazı, Kapak)", systemImage: "slider.horizontal.3")
                                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                    Spacer()
                                    Image(systemName: vm.showAdvanced ? "chevron.up" : "chevron.down")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)

                            if vm.showAdvanced {
                                VStack(spacing: 10) {
                                    if vm.group == .video {
                                        HStack(spacing: 8) {
                                            Button { Haptics.light(); vm.subTr.toggle() } label: {
                                                Text("Türkçe Altyazı").font(.caption.bold())
                                                    .frame(maxWidth: .infinity).frame(height: 36)
                                                    .background(vm.subTr ? vm.accent.primary : KovaStyle.surface(scheme))
                                                    .foregroundStyle(vm.subTr ? .white : .primary)
                                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                            }.buttonStyle(.plain)
                                            Button { Haptics.light(); vm.subEn.toggle() } label: {
                                                Text("İngilizce Altyazı").font(.caption.bold())
                                                    .frame(maxWidth: .infinity).frame(height: 36)
                                                    .background(vm.subEn ? vm.accent.primary : KovaStyle.surface(scheme))
                                                    .foregroundStyle(vm.subEn ? .white : .primary)
                                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                            }.buttonStyle(.plain)
                                        }
                                    }
                                    if vm.kind != "wav" && vm.kind != "webm" && vm.kind != "mp4" {
                                        Toggle("Kapak resmi göm", isOn: $vm.embedCover).font(.footnote).tint(vm.accent.primary)
                                    }
                                    if vm.group == .audio && vm.embedCover && vm.kind != "wav" {
                                        Toggle("Kare kapak kırp (1:1)", isOn: $vm.squareCover).font(.footnote).tint(vm.accent.primary)
                                    }
                                    if vm.group == .audio {
                                        Toggle("Sanatçı ve şarkıyı ayır", isOn: $vm.splitArtistTitle).font(.footnote).tint(vm.accent.primary)
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .glassCard(radius: 24)

                        // SON İNDİRİLENLER HIZLI ŞERİDİ (ANA EKRANI DOLU DOLU YAPAR)
                        if !vm.localLibrary.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Son İndirilenler")
                                        .font(.subheadline.weight(.bold))
                                    Spacer()
                                    Button("Tümünü Gör") { vm.switchTab(to: 2) }
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(vm.accent.primary)
                                }
                                .padding(.horizontal, 4)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(vm.localLibrary.prefix(6)) { item in
                                            NavigationLink(destination: MediaDetailView(item: item, vm: vm)) {
                                                VStack(alignment: .leading, spacing: 8) {
                                                    ZStack {
                                                        RoundedRectangle(cornerRadius: 12)
                                                            .fill(item.isVideo ? vm.accent.primary.opacity(0.22) : vm.accent.secondary.opacity(0.22))
                                                            .frame(width: 126, height: 68)
                                                        Image(systemName: item.isVideo ? "play.circle.fill" : "music.note")
                                                            .font(.system(size: 26))
                                                            .foregroundStyle(item.isVideo ? vm.accent.primary : vm.accent.secondary)
                                                    }
                                                    Text(item.name)
                                                        .font(.caption.weight(.bold))
                                                        .lineLimit(1)
                                                        .frame(width: 126, alignment: .leading)
                                                    Text("\(item.ext.uppercased()) • \(item.formattedSize)")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(.secondary)
                                                }
                                                .padding(10)
                                                .glassCard(radius: 16)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }

                        // DESTEKLENEN PLATFORMLAR ŞERİDİ
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Desteklenen Popüler Platformlar")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach([
                                        ("YouTube", "play.rectangle.fill", Color.red),
                                        ("Instagram", "camera.fill", Color.pink),
                                        ("TikTok", "music.note.tv.fill", Color.cyan),
                                        ("X", "bubble.left.fill", Color.blue),
                                        ("SoundCloud", "cloud.fill", Color.orange),
                                        ("1000+ Site", "globe", Color.purple)
                                    ], id: \.0) { p in
                                        Label(p.0, systemImage: p.1)
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 7)
                                            .background(p.2.opacity(0.14))
                                            .foregroundStyle(p.2)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .refreshable { await vm.refreshAll() }
            }
            .navigationTitle("Kova")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { StatusBadgeButton(vm: vm) }
            }
        }
    }
}

// MARK: - Sekme 2: İndirmeler (Sağa Sürükleyerek Geri + Aşağı Çekerek Yenile)

struct DownloadsQueueTab: View {
    @ObservedObject var vm: KovaViewModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground(accent: vm.accent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            StatMiniCard(icon: "arrow.down.circle.fill", value: "\(vm.activeJobCount)", label: "Aktif", tint: vm.accent.primary)
                            StatMiniCard(icon: "checkmark.seal.fill", value: "\(vm.jobs.filter { $0.status == "downloaded" || vm.savedToPhotosIds.contains($0.id) }.count)", label: "Tamamlanan", tint: .green)
                        }

                        if vm.jobs.isEmpty {
                            VStack(spacing: 12) {
                                Image(systemName: "tray.and.arrow.down.fill")
                                    .font(.system(size: 42))
                                    .foregroundStyle(vm.accent.primary.opacity(0.7))
                                Text("Kuyruk Boş").font(.headline.bold())
                                Text("Stüdyo sekmesinden indirme başlattığında canlı hız ve ilerleme burada görünür.")
                                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                                Button {
                                    vm.switchTab(to: 0)
                                } label: {
                                    Text("İndirme Başlat")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 18)
                                        .frame(height: 36)
                                        .background(vm.accent.gradient)
                                        .foregroundStyle(.white)
                                        .clipShape(Capsule())
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 48)
                            .padding(.horizontal, 20)
                            .glassCard(radius: 22)
                        } else {
                            ForEach(vm.jobs) { job in
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(alignment: .top) {
                                        Text(job.title).font(.subheadline.bold()).lineLimit(2)
                                        Spacer()
                                        Text(job.kind.uppercased())
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 8).padding(.vertical, 4)
                                            .background(vm.accent.secondary.opacity(0.18))
                                            .foregroundStyle(vm.accent.secondary)
                                            .clipShape(RoundedRectangle(cornerRadius: 7))
                                    }

                                    if let err = job.error, !err.isEmpty {
                                        Text("Hata: \(err)").font(.caption).foregroundStyle(.red)
                                    } else if vm.savedToPhotosIds.contains(job.id) {
                                        Label(
                                            job.kind == "mp4" ? "Fotoğraflar (Galeri) ve Kütüphaneye kaydedildi" : "Kütüphaneye kaydedildi",
                                            systemImage: "checkmark.circle.fill"
                                        )
                                        .font(.caption.weight(.semibold)).foregroundStyle(.green)
                                    } else if job.status == "ready" && !(job.deleted_from_pc ?? false) {
                                        Text("iPhone'a aktarıma hazır").font(.caption.weight(.semibold)).foregroundStyle(vm.accent.secondary)
                                    } else if job.status == "downloaded" {
                                        Text("İndirildi • Sunucudan temizlendi").font(.caption).foregroundStyle(.green)
                                    } else {
                                        VStack(alignment: .leading, spacing: 6) {
                                            ProgressView(value: job.progress, total: 100).tint(vm.accent.secondary)
                                            Text(job.status == "converting" ? "iPhone için hazırlanıyor (FFmpeg)..." : "İndiriliyor • %\(Int(job.progress)) \(job.speed ?? "")")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }

                                    HStack(spacing: 8) {
                                        if job.status == "ready" && !(job.deleted_from_pc ?? false) {
                                            Button { Task { await vm.downloadAndSave(job: job) } } label: {
                                                Label(job.kind == "mp4" ? "Galeriye Kaydet" : "Kaydet", systemImage: "square.and.arrow.down.fill")
                                                    .font(.caption.bold())
                                                    .frame(maxWidth: .infinity).frame(height: 38)
                                                    .background(Color.green).foregroundStyle(.black)
                                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                                            }
                                        }
                                        if let savedURL = vm.savedLocalFiles[job.id] {
                                            Button { vm.shareFileURL = savedURL } label: {
                                                Label("Paylaş", systemImage: "square.and.arrow.up")
                                                    .font(.caption.bold())
                                                    .padding(.horizontal, 14).frame(height: 38)
                                                    .background(vm.accent.primary.opacity(0.22))
                                                    .foregroundStyle(vm.accent.primary)
                                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                                            }
                                        }
                                        Button { Task { await vm.deleteJob(job) } } label: {
                                            Image(systemName: "trash")
                                                .font(.caption.bold())
                                                .frame(width: 38, height: 38)
                                                .background(KovaStyle.surface(scheme))
                                                .foregroundStyle(.secondary)
                                                .clipShape(RoundedRectangle(cornerRadius: 11))
                                        }
                                    }
                                }
                                .padding(15)
                                .glassCard(radius: 19)
                            }
                        }
                    }
                    .padding(16)
                }
                .refreshable { await vm.refreshAll() }
            }
            .edgeSwipeBack { vm.goBackTab() }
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

// MARK: - Sekme 3: Kütüphane + Standart iOS Push Detay & Oynatıcı (Sağa Sürükle Geri Git!)

struct MediaLibraryTab: View {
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
            ZStack {
                AuroraBackground(accent: vm.accent)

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
                                        .padding(.horizontal, 14).frame(height: 34)
                                        .background(filter == f.0 ? vm.accent.primary : KovaStyle.card(scheme))
                                        .foregroundStyle(filter == f.0 ? .white : .primary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                            Text(vm.totalLibrarySize).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        }

                        if filteredItems.isEmpty {
                            VStack(spacing: 12) {
                                Image(systemName: "play.square.stack.fill")
                                    .font(.system(size: 42))
                                    .foregroundStyle(vm.accent.secondary.opacity(0.7))
                                Text("Kütüphane Boş").font(.headline.bold())
                                Text("İndirdiğin tüm müzik ve videolar burada toplanır; internetsiz oynatabilir, paylaşabilir veya Galeriye kaydedebilirsin.")
                                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 52)
                            .padding(.horizontal, 20)
                            .glassCard(radius: 22)
                        } else {
                            ForEach(filteredItems) { item in
                                NavigationLink(destination: MediaDetailView(item: item, vm: vm)) {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 13)
                                                .fill((item.isVideo ? vm.accent.primary : vm.accent.secondary).opacity(0.20))
                                                .frame(width: 50, height: 50)
                                            Image(systemName: item.isVideo ? "play.fill" : "music.note")
                                                .font(.system(size: 18, weight: .bold))
                                                .foregroundStyle(item.isVideo ? vm.accent.primary : vm.accent.secondary)
                                        }
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.name).font(.subheadline.bold()).lineLimit(1)
                                            Text("\(item.ext.uppercased()) • \(item.formattedSize)")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption.bold())
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(12)
                                    .glassCard(radius: 17)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                }
                .refreshable { vm.refreshLocalLibrary() }
            }
            .edgeSwipeBack { vm.goBackTab() }
            .searchable(text: $searchText, prompt: "Şarkı veya video ara")
            .navigationTitle("Kütüphane")
        }
    }
}

// MARK: - Medya Detay & Yerleşik Oynatıcı (Standart iOS Sağa Sürükle Geri Git!)

struct MediaDetailView: View {
    let item: LocalMediaItem
    @ObservedObject var vm: KovaViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            AuroraBackground(accent: vm.accent)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color.black)
                            .frame(height: item.isVideo ? 260 : 180)
                        if let player {
                            VideoPlayer(player: player)
                                .frame(height: item.isVideo ? 260 : 180)
                                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }
                    }
                    .shadow(color: Color.black.opacity(0.35), radius: 16, y: 8)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.name)
                            .font(.headline.weight(.bold))
                        HStack(spacing: 12) {
                            Label(item.ext.uppercased(), systemImage: item.isVideo ? "film" : "music.note")
                            Label(item.formattedSize, systemImage: "internaldrive")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        Text("Kaydedilme: \(item.formattedDate)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .glassCard(radius: 20)

                    VStack(spacing: 10) {
                        if item.isVideo {
                            Button {
                                Task { await vm.saveLocalVideoToPhotos(item) }
                            } label: {
                                Label("Fotoğraflar (Galeri) Uygulamasına Kaydet", systemImage: "photo.badge.plus")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity).frame(height: 50)
                                    .background(vm.accent.gradient)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 15))
                            }
                        }

                        Button {
                            vm.shareFileURL = item.url
                        } label: {
                            Label("Paylaş / AirDrop / WhatsApp", systemImage: "square.and.arrow.up")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity).frame(height: 50)
                                .glassCard(radius: 15)
                        }
                        .buttonStyle(.plain)

                        Button(role: .destructive) {
                            player?.pause()
                            vm.deleteLocalItem(item)
                            dismiss()
                        } label: {
                            Label("Cihazdan Sil", systemImage: "trash.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity).frame(height: 48)
                                .background(Color.red.opacity(0.16))
                                .foregroundStyle(.red)
                                .clipShape(RoundedRectangle(cornerRadius: 15))
                        }
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle(item.isVideo ? "Video" : "Müzik")
        .navigationBarTitleDisplayMode(.inline)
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

// MARK: - Sekme 4: Ayarlar (Push Alt Sayfalar + Sağa Sürükle Geri Git!)

struct SettingsHubTab: View {
    @ObservedObject var vm: KovaViewModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground(accent: vm.accent)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        // SUNUCU BAĞLANTISI
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Sunucu Bağlantısı", systemImage: "network")
                                .font(.headline.bold())
                            Text("Bilgisayarındaki Cloudflare HTTPS adresini (https://...trycloudflare.com) ve PIN'ini gir.")
                                .font(.caption).foregroundStyle(.secondary)

                            TextField("https://....trycloudflare.com", text: $vm.serverURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .padding(13)
                                .background(KovaStyle.surface(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            SecureField("Erişim PIN'i", text: $vm.pin)
                                .padding(13)
                                .background(KovaStyle.surface(scheme))
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            Button {
                                Haptics.medium()
                                Task { await vm.testConnection() }
                            } label: {
                                Text("Bağlantıyı Test Et ve Kaydet")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity).frame(height: 48)
                                    .background(vm.accent.gradient)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }

                            if !vm.bannerMessage.isEmpty {
                                Text(vm.bannerMessage)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(vm.bannerIsError ? .red : .green)
                            }
                        }
                        .padding(16)
                        .glassCard(radius: 22)

                        // GÖRÜNÜM & VURGU RENGİ STÜDYOSU
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Görünüm & Vurgu Rengi", systemImage: "paintbrush.fill")
                                .font(.headline.bold())

                            HStack(spacing: 8) {
                                ForEach([("dark", "Koyu"), ("light", "Açık"), ("system", "Sistem")], id: \.0) { t in
                                    Button {
                                        Haptics.light()
                                        vm.themeMode = t.0
                                    } label: {
                                        Text(t.1)
                                            .font(.caption.weight(.bold))
                                            .frame(maxWidth: .infinity).frame(height: 38)
                                            .background(vm.themeMode == t.0 ? vm.accent.primary : KovaStyle.surface(scheme))
                                            .foregroundStyle(vm.themeMode == t.0 ? .white : .primary)
                                            .clipShape(RoundedRectangle(cornerRadius: 11))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            HStack(spacing: 10) {
                                ForEach(AccentTheme.allCases) { theme in
                                    let active = vm.accent == theme
                                    Button {
                                        Haptics.light()
                                        withAnimation(.spring(response: 0.3)) { vm.accentRaw = theme.rawValue }
                                    } label: {
                                        VStack(spacing: 5) {
                                            Circle()
                                                .fill(theme.gradient)
                                                .frame(width: 30, height: 30)
                                                .overlay(Circle().stroke(Color.white, lineWidth: active ? 2.5 : 0))
                                            Text(theme.title).font(.system(size: 10, weight: .bold))
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(active ? theme.primary.opacity(0.18) : KovaStyle.surface(scheme))
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(16)
                        .glassCard(radius: 22)

                        // HAKKINDA DETAY SAYFASI (SAĞA SÜRÜKLE GERİ GİT)
                        NavigationLink(destination: AboutDetailView(vm: vm)) {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(vm.accent.gradient)
                                        .frame(width: 44, height: 44)
                                    Image(systemName: "person.crop.circle.badge.checkmark")
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("ADNAN YILMAZ")
                                        .font(.subheadline.weight(.heavy))
                                    Text("Kova iOS v5.0 Ultra Premium • Hakkında")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                            }
                            .padding(15)
                            .glassCard(radius: 20)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                }
                .refreshable { await vm.refreshAll() }
            }
            .edgeSwipeBack { vm.goBackTab() }
            .navigationTitle("Ayarlar")
        }
    }
}

struct AboutDetailView: View {
    @ObservedObject var vm: KovaViewModel

    var body: some View {
        ZStack {
            AuroraBackground(accent: vm.accent)
            ScrollView {
                VStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(vm.accent.gradient)
                            .frame(width: 82, height: 82)
                            .shadow(color: vm.accent.primary.opacity(0.45), radius: 16, y: 6)
                        Image(systemName: "arrow.down.to.line.compact")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.top, 16)

                    Text("Kova iOS v5.0")
                        .font(.title2.weight(.heavy))
                    Text("Programı Geliştiren: ADNAN YILMAZ")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(vm.accent.secondary)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Kova, tamamen reklamsız, kişisel ve yüksek hızlı bir medya indirici ve çevrimdışı oynatıcıdır. Tüm dönüştürmeler kendi bilgisayarında yapılır ve iPhone'a aktarıldıktan sonra otomatik temizlenir.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Divider()
                        LabeledContent("Sürüm", value: "5.0 Ultra Premium")
                        LabeledContent("Sunucu", value: vm.isConnected ? "Bağlı (v\(vm.serverVersion))" : "Bağlı Değil")
                        LabeledContent("Kütüphane", value: "\(vm.localLibrary.count) dosya (\(vm.totalLibrarySize))")
                    }
                    .padding(16)
                    .glassCard(radius: 20)
                }
                .padding(16)
            }
        }
        .navigationTitle("Hakkında")
        .navigationBarTitleDisplayMode(.inline)
    }
}