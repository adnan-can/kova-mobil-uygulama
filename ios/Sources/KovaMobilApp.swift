// Kova iOS — Yerel SwiftUI Uygulaması
// Programı Yazan: ADNAN YILMAZ
// Tailscale gerektirmez: Kendi bulut sunucuna (Render/Railway/Fly.io HTTPS) bağlanır,
// 8 biçimde medya indirir ve MP4 videoları doğrudan iPhone Fotoğraflar (Galeri) uygulamasına kaydeder.

import Combine
import Photos
import SwiftUI
import UIKit

@main
struct KovaMobilApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct KovaJob: Identifiable, Codable {
    let id: String
    let title: String
    let kind: String
    let status: String
    let progress: Double
    let file_name: String?
    let error: String?
    let deleted_from_pc: Bool?
}

struct JobsResponse: Codable {
    let jobs: [KovaJob]
}

@MainActor
final class KovaViewModel: ObservableObject {
    @AppStorage("kova_server_url") var serverURL: String = ""
    @AppStorage("kova_pin") var pin: String = "123456"

    @Published var mediaURL: String = ""
    @Published var kind: String = "mp4"
    @Published var bitrate: Int = 320
    @Published var resolution: Int = 1080
    @Published var embedCover: Bool = true
    @Published var squareCover: Bool = true
    @Published var autoSaveGallery: Bool = true
    @Published var jobs: [KovaJob] = []
    @Published var statusMessage: String = ""
    @Published var isBusy: Bool = false

    private var savedIds: Set<String> = []
    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.httpCookieAcceptPolicy = .always
        cfg.httpShouldSetCookies = true
        cfg.timeoutIntervalForRequest = 60
        return URLSession(configuration: cfg)
    }()

    var cleanBase: String {
        serverURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    func loginIfNeeded() async throws {
        guard !cleanBase.isEmpty, !pin.isEmpty, let url = URL(string: "\(cleanBase)/api/auth/login") else {
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["pin": pin])
        let (_, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw NSError(
                domain: "Kova",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Erişim PIN'i hatalı. Ayarlar sekmesinden kontrol edin."]
            )
        }
    }

    func startDownload() async {
        let target = mediaURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanBase.isEmpty else {
            statusMessage = "Önce Ayarlar sekmesinden sunucu adresinizi (https://...) girin."
            return
        }
        guard !target.isEmpty, let url = URL(string: "\(cleanBase)/api/jobs") else {
            statusMessage = "Geçerli bir medya bağlantısı girin."
            return
        }

        isBusy = true
        statusMessage = "Sıraya ekleniyor..."
        defer { isBusy = false }

        do {
            try await loginIfNeeded()
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let body: [String: Any] = [
                "url": target,
                "kind": kind,
                "bitrate": bitrate,
                "res": resolution,
                "embedCover": embedCover,
                "squareCover": squareCover
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (_, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                statusMessage = "Sunucu isteği kabul etmedi. Ayarları kontrol edin."
                return
            }
            mediaURL = ""
            statusMessage = "İndirme başladı, tamamlanınca otomatik kaydedilecek."
            await refreshJobs()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func refreshJobs() async {
        guard !cleanBase.isEmpty, let url = URL(string: "\(cleanBase)/api/jobs") else { return }
        do {
            let (data, resp) = try await session.data(from: url)
            if let http = resp as? HTTPURLResponse, http.statusCode == 401 {
                try await loginIfNeeded()
                return
            }
            let decoded = try JSONDecoder().decode(JobsResponse.self, from: data)
            self.jobs = decoded.jobs
            if autoSaveGallery {
                for job in decoded.jobs
                where job.status == "ready" && !(job.deleted_from_pc ?? false) && !savedIds.contains(job.id) {
                    savedIds.insert(job.id)
                    await downloadAndSave(job: job)
                }
            }
        } catch {
            // Arka plan yenilemesinde sessiz kal
        }
    }

    func downloadAndSave(job: KovaJob) async {
        guard let url = URL(string: "\(cleanBase)/api/download/\(job.id)") else { return }
        do {
            let (tempURL, _) = try await session.download(from: url)
            let fallbackName = "\(job.id).\(job.kind)"
            let rawName = job.file_name?.isEmpty == false ? job.file_name! : fallbackName
            let ext = (rawName as NSString).pathExtension.isEmpty ? job.kind : (rawName as NSString).pathExtension
            let localFile = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(job.id).\(ext)")
            try? FileManager.default.removeItem(at: localFile)
            try FileManager.default.moveItem(at: tempURL, to: localFile)

            if ["mp4", "mov"].contains(ext.lowercased()) {
                let auth = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                if auth == .authorized || auth == .limited {
                    try await PHPhotoLibrary.shared().performChanges {
                        PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: localFile)
                    }
                    try? FileManager.default.removeItem(at: localFile)
                    statusMessage = "Video otomatik olarak Fotoğraflar (Galeri) uygulamasına kaydedildi."
                    return
                }
            }

            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let dest = docs.appendingPathComponent(rawName)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: localFile, to: dest)
            statusMessage = "Dosya iPhone > Dosyalar > Kova klasörüne kaydedildi."
        } catch {
            statusMessage = "Kaydetme hatası: \(error.localizedDescription)"
        }
    }
}

struct ContentView: View {
    @StateObject private var vm = KovaViewModel()
    private let videoFormats = ["mp4", "mkv", "webm"]
    private let audioFormats = ["mp3", "m4a", "opus", "flac", "wav"]
    private let timer = Timer.publish(every: 2.0, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView {
            NavigationStack {
                Form {
                    Section("Medya Bağlantısı") {
                        HStack {
                            TextField("Bağlantıyı yapıştır...", text: $vm.mediaURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Button("Yapıştır") {
                                if let s = UIPasteboard.general.string {
                                    vm.mediaURL = s
                                }
                            }
                            .buttonStyle(.bordered)
                        }

                        Button {
                            Task { await vm.startDownload() }
                        } label: {
                            HStack {
                                Spacer()
                                Text(vm.isBusy ? "Başlatılıyor..." : "İndir ve Galeriye Kaydet")
                                    .bold()
                                Spacer()
                            }
                        }
                        .disabled(vm.isBusy)
                    }

                    Section("Biçim ve Kalite") {
                        Picker("Biçim", selection: $vm.kind) {
                            ForEach(videoFormats + audioFormats, id: \.self) { fmt in
                                Text(fmt.uppercased()).tag(fmt)
                            }
                        }
                        if vm.kind == "mp3" {
                            Picker("MP3 Kalitesi", selection: $vm.bitrate) {
                                ForEach([320, 256, 192, 128], id: \.self) { b in
                                    Text("\(b) kbps").tag(b)
                                }
                            }
                        }
                        if videoFormats.contains(vm.kind) {
                            Picker("Çözünürlük", selection: $vm.resolution) {
                                ForEach([2160, 1440, 1080, 720, 480], id: \.self) { r in
                                    Text("\(r)p").tag(r)
                                }
                            }
                        }
                        Toggle("Kapak resmi göm", isOn: $vm.embedCover)
                        if audioFormats.contains(vm.kind) && vm.embedCover {
                            Toggle("Kare kapak kırp (1:1)", isOn: $vm.squareCover)
                        }
                        Toggle("Bitenleri otomatik Galeriye/Dosyalara kaydet", isOn: $vm.autoSaveGallery)
                    }

                    if !vm.statusMessage.isEmpty {
                        Section("Durum") {
                            Text(vm.statusMessage)
                                .font(.footnote)
                        }
                    }

                    Section("İndirmeler") {
                        if vm.jobs.isEmpty {
                            Text("Henüz indirme yok.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(vm.jobs) { job in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(job.title)
                                            .font(.subheadline)
                                            .bold()
                                            .lineLimit(2)
                                        Spacer()
                                        Text(job.kind.uppercased())
                                            .font(.caption)
                                            .bold()
                                    }
                                    if let err = job.error, !err.isEmpty {
                                        Text(err)
                                            .font(.caption)
                                            .foregroundStyle(.red)
                                    } else if job.status == "ready" && !(job.deleted_from_pc ?? false) {
                                        Button("Galeriye / Dosyalara Kaydet") {
                                            Task { await vm.downloadAndSave(job: job) }
                                        }
                                        .buttonStyle(.borderedProminent)
                                    } else if job.status == "downloaded" {
                                        Text("Kaydedildi • Sunucudan silindi")
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                    } else {
                                        ProgressView(value: job.progress, total: 100)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
                .navigationTitle("Kova")
                .toolbar {
                    ToolbarItem(placement: .bottomBar) {
                        Text("Geliştirici: ADNAN YILMAZ")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .tabItem { Label("İndir", systemImage: "arrow.down.circle.fill") }

            NavigationStack {
                Form {
                    Section("Bulut Sunucu Bağlantısı (Tailscale Gerekmez)") {
                        TextField("https://kova-sunucun.onrender.com", text: $vm.serverURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                        SecureField("Erişim PIN'i", text: $vm.pin)
                    }
                    Section("Hakkında") {
                        LabeledContent("Programı Yazan", value: "ADNAN YILMAZ")
                        LabeledContent("Sürüm", value: "1.2.0")
                    }
                }
                .navigationTitle("Ayarlar")
            }
            .tabItem { Label("Ayarlar", systemImage: "gearshape.fill") }
        }
        .onReceive(timer) { _ in
            Task { await vm.refreshJobs() }
        }
    }
}
