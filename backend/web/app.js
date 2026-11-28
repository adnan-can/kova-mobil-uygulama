/* Kova Mobil v1.2.0 — Geliştirici: ADNAN YILMAZ */

const FORMATS = {
  audio: [
    { id: "mp3", label: "MP3", desc: "Her cihazda ve müzik çalarda sorunsuz açılan evrensel ses biçimi." },
    { id: "m4a", label: "M4A", desc: "iPhone ve Apple cihazları için doğal, yüksek verimli ses biçimi." },
    { id: "opus", label: "OPUS", desc: "Düşük dosya boyutunda yüksek ses kalitesi, çoğu zaman dönüştürmesiz iner." },
    { id: "flac", label: "FLAC", desc: "Sıkıştırılmış ama kayıpsız arşiv kalitesinde ses dosyası." },
    { id: "wav", label: "WAV", desc: "Sıkıştırmasız ham ses; kurgu ve stüdyo yazılımları için uygundur." },
  ],
  video: [
    { id: "mp4", label: "MP4", desc: "iPhone Fotoğraflar ve tüm oynatıcılarda rahat açılan H.264 uyumlu video." },
    { id: "mkv", label: "MKV", desc: "Dönüştürmesiz en yüksek görüntü ve ses kalitesini koruyan kapsayıcı." },
    { id: "webm", label: "WEBM", desc: "Web ve tarayıcılar için modern, yüksek sıkıştırmalı video biçimi." },
  ],
};

const COVER_UNSUPPORTED = new Set(["wav", "webm"]);
const HISTORY_KEY = "kova_mobil_history_v1";
const IS_DEMO = new URLSearchParams(window.location.search).get("demo") === "1";

const state = {
  group: "audio",
  kind: "mp3",
  bitrate: 320,
  res: 1080,
  subtitles: [],
  embedCover: true,
  squareCover: true,
  splitArtistTitle: false,
  maxConcurrent: 2,
  deleteAfterDownload: true,
  isLocal: true,
  preview: null,
  selectedPlaylistIds: new Set(),
  serverJobs: [],
  history: loadHistory(),
};

const $ = (id) => document.getElementById(id);

function loadHistory() {
  try {
    const raw = localStorage.getItem(HISTORY_KEY);
    const parsed = raw ? JSON.parse(raw) : [];
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function saveHistory() {
  try {
    localStorage.setItem(HISTORY_KEY, JSON.stringify(state.history.slice(0, 60)));
  } catch {
    /* ignore */
  }
}

function formatDuration(sec) {
  const s = Math.max(0, Math.floor(Number(sec) || 0));
  if (!s) return "";
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const rem = s % 60;
  return h > 0
    ? `${h}:${String(m).padStart(2, "0")}:${String(rem).padStart(2, "0")}`
    : `${m}:${String(rem).padStart(2, "0")}`;
}

function formatBytes(bytes) {
  const b = Number(bytes) || 0;
  if (b <= 0) return "";
  if (b < 1024 * 1024) return `${(b / 1024).toFixed(0)} KB`;
  if (b < 1024 * 1024 * 1024) return `${(b / (1024 * 1024)).toFixed(1)} MB`;
  return `${(b / (1024 * 1024 * 1024)).toFixed(2)} GB`;
}

function showMessage(text, isInfo = false) {
  const el = $("formMessage");
  if (!text) {
    el.classList.add("hidden");
    return;
  }
  el.textContent = text;
  el.classList.toggle("info", isInfo);
  el.classList.remove("hidden");
}

function showRemoteMsg(text) {
  const el = $("remoteMsg");
  if (!text) {
    el.classList.add("hidden");
    return;
  }
  el.textContent = text;
  el.classList.remove("hidden");
  setTimeout(() => el.classList.add("hidden"), 2500);
}

async function copyInput(id, label) {
  const val = $(id).value;
  if (!val || val === "Başlatılmadı" || val === "—") return;
  try {
    await navigator.clipboard.writeText(val);
    showRemoteMsg(`${label} kopyalandı.`);
  } catch {
    $(id).select();
    showRemoteMsg("Metin seçildi, kopyalayabilirsiniz.");
  }
}

function renderFormats() {
  const list = FORMATS[state.group];
  const grid = $("formatGrid");
  grid.innerHTML = "";
  for (const f of list) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = `format-btn${state.kind === f.id ? " active" : ""}`;
    btn.textContent = f.label;
    btn.addEventListener("click", () => {
      state.kind = f.id;
      renderFormats();
      syncOptionVisibility();
    });
    grid.appendChild(btn);
  }
  const active = list.find((f) => f.id === state.kind) || list[0];
  state.kind = active.id;
  $("formatDesc").textContent = active.desc;
  syncOptionVisibility();
}

function syncOptionVisibility() {
  const isAudio = state.group === "audio";
  $("bitrateRow").classList.toggle("hidden", !(isAudio && state.kind === "mp3"));
  $("resolutionRow").classList.toggle("hidden", isAudio);
  $("subtitleRow").classList.toggle("hidden", isAudio);
  $("splitArtistRow").classList.toggle("hidden", !isAudio);
  $("squareCoverRow").classList.toggle("hidden", !isAudio);

  const coverUnsupported = COVER_UNSUPPORTED.has(state.kind);
  $("embedCoverRow").classList.toggle("disabled", coverUnsupported);
  $("embedCoverHint").textContent = coverUnsupported
    ? `${state.kind.toUpperCase()} biçimi kapak resmi gömmeyi desteklemez`
    : "Şarkı/video dosyasına kapak görselini ekler";
  if (coverUnsupported) $("squareCoverRow").classList.add("disabled");
  else $("squareCoverRow").classList.toggle("disabled", !state.embedCover);
}

function switchTab(tabName) {
  document.querySelectorAll(".tab-panel").forEach((p) => p.classList.remove("active"));
  document.querySelectorAll(".tab-btn").forEach((b) => b.classList.remove("active"));
  const panel = $(`tab-${tabName}`);
  if (panel) panel.classList.add("active");
  const btn = document.querySelector(`.tab-btn[data-tab="${tabName}"]`);
  if (btn) btn.classList.add("active");
}

function renderPreview(info) {
  state.preview = info;
  const card = $("previewCard");
  if (!info) {
    card.classList.add("hidden");
    return;
  }
  card.classList.remove("hidden");
  $("previewTitle").textContent = info.title || "Medya";
  $("previewUploader").textContent = info.uploader || "";

  const licenseEl = $("licenseBadge");
  licenseEl.textContent = info.license || "Standart Lisans";
  licenseEl.classList.toggle("cc", Boolean(info.isCreativeCommons));

  const durEl = $("durationBadge");
  if (!info.isPlaylist && info.duration) {
    durEl.textContent = formatDuration(info.duration);
    durEl.classList.remove("hidden");
  } else if (info.isPlaylist) {
    durEl.textContent = `${info.count || (info.entries || []).length} öğe`;
    durEl.classList.remove("hidden");
  } else {
    durEl.classList.add("hidden");
  }

  const thumb = $("previewThumb");
  if (info.thumbnail) {
    thumb.src = info.thumbnail;
    thumb.classList.remove("hidden");
  } else {
    thumb.classList.add("hidden");
  }

  const playlistBox = $("playlistBox");
  if (info.isPlaylist && Array.isArray(info.entries)) {
    playlistBox.classList.remove("hidden");
    state.selectedPlaylistIds = new Set(info.entries.map((e) => e.id));
    renderPlaylistItems();
  } else {
    playlistBox.classList.add("hidden");
    state.selectedPlaylistIds.clear();
  }
}

function renderPlaylistItems() {
  const entries = (state.preview && state.preview.entries) || [];
  $("playlistCount").textContent = `${state.selectedPlaylistIds.size} / ${entries.length} seçili`;
  const list = $("playlistList");
  list.innerHTML = "";
  for (const item of entries) {
    const row = document.createElement("label");
    row.className = "playlist-item";
    const cb = document.createElement("input");
    cb.type = "checkbox";
    cb.checked = state.selectedPlaylistIds.has(item.id);
    cb.addEventListener("change", () => {
      if (cb.checked) state.selectedPlaylistIds.add(item.id);
      else state.selectedPlaylistIds.delete(item.id);
      $("playlistCount").textContent = `${state.selectedPlaylistIds.size} / ${entries.length} seçili`;
    });
    const title = document.createElement("span");
    title.textContent = `${item.index}. ${item.title}`;
    row.appendChild(cb);
    row.appendChild(title);
    list.appendChild(row);
  }
}

function statusLabel(job) {
  switch (job.status) {
    case "queued":
      return "Sırada bekliyor";
    case "downloading":
      return `İndiriliyor • %${Math.round(job.progress || 0)}${job.speed ? ` • ${job.speed}` : ""}`;
    case "converting":
      return "Dönüştürülüyor (FFmpeg)...";
    case "ready":
      return `iPhone'a aktarıma hazır${job.file_size ? ` • ${formatBytes(job.file_size)}` : ""}`;
    case "downloaded":
      return job.deleted_from_pc ? "iPhone'a indirildi • PC'den otomatik silindi" : "iPhone'a indirildi";
    case "cancelled":
      return "İptal edildi";
    case "error":
      return `Hata: ${job.error || "Bilinmeyen hata"}`;
    default:
      return job.status;
  }
}

async function shareToGallery(job, btn) {
  if (IS_DEMO) {
    job.status = "downloaded";
    job.deleted_from_pc = true;
    renderJobs();
    return;
  }
  const origText = btn.textContent;
  btn.disabled = true;
  btn.textContent = "Hazırlanıyor...";
  try {
    const resp = await fetch(`/api/download/${encodeURIComponent(job.id)}`);
    if (!resp.ok) throw new Error("Dosya alınamadı.");
    const blob = await resp.blob();
    const mime = blob.type || (job.kind === "mp4" ? "video/mp4" : "audio/mpeg");
    const file = new File([blob], job.file_name || `kova.${job.kind}`, { type: mime });
    if (navigator.canShare && navigator.canShare({ files: [file] })) {
      await navigator.share({ files: [file], title: job.title || "Kova Mobil" });
    } else {
      const a = document.createElement("a");
      a.href = URL.createObjectURL(blob);
      a.download = file.name;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(a.href), 5000);
    }
    await pollJobs();
  } catch (err) {
    if (err && err.name !== "AbortError") {
      window.location.href = `/api/download/${encodeURIComponent(job.id)}`;
    }
  } finally {
    btn.disabled = false;
    btn.textContent = origText;
  }
}

function renderJobs() {
  const list = $("jobsList");
  const empty = $("emptyJobs");
  const serverIds = new Set(state.serverJobs.map((j) => j.id));
  const merged = [...state.serverJobs, ...state.history.filter((h) => !serverIds.has(h.id))];

  const activeCount = state.serverJobs.filter((j) =>
    ["queued", "downloading", "converting", "ready"].includes(j.status)
  ).length;
  const badge = $("activeCountBadge");
  if (activeCount > 0) {
    badge.textContent = String(activeCount);
    badge.classList.remove("hidden");
  } else {
    badge.classList.add("hidden");
  }

  if (merged.length === 0) {
    list.innerHTML = "";
    empty.classList.remove("hidden");
    return;
  }

  empty.classList.add("hidden");
  list.innerHTML = "";

  for (const job of merged) {
    const card = document.createElement("div");
    card.className = "job-card";

    const top = document.createElement("div");
    top.className = "job-top";
    const title = document.createElement("p");
    title.className = "job-title";
    title.textContent = job.title || job.file_name || job.url;
    const kind = document.createElement("span");
    kind.className = "job-kind";
    kind.textContent = job.kind || "medya";
    top.appendChild(title);
    top.appendChild(kind);
    card.appendChild(top);

    const meta = document.createElement("div");
    meta.className = "job-meta";
    const st = document.createElement("span");
    st.textContent = statusLabel(job);
    meta.appendChild(st);
    card.appendChild(meta);

    if (["queued", "downloading", "converting"].includes(job.status)) {
      const track = document.createElement("div");
      track.className = "progress-track";
      const fill = document.createElement("div");
      fill.className = "progress-fill";
      fill.style.width = `${Math.max(4, Math.min(100, Number(job.progress) || 0))}%`;
      track.appendChild(fill);
      card.appendChild(track);
    }

    const actions = document.createElement("div");
    actions.className = "job-actions";

    if (job.status === "ready" && !job.deleted_from_pc) {
      const shareBtn = document.createElement("button");
      shareBtn.type = "button";
      shareBtn.className = "btn-save-ios";
      shareBtn.textContent = job.kind === "mp4" ? "Galeriye Kaydet" : "Paylaş / Kaydet";
      shareBtn.addEventListener("click", () => shareToGallery(job, shareBtn));
      actions.appendChild(shareBtn);

      const link = document.createElement("a");
      link.className = "btn-mini";
      link.style.display = "inline-flex";
      link.style.alignItems = "center";
      link.style.textDecoration = "none";
      link.style.height = "38px";
      link.href = IS_DEMO ? "#demo-saved" : `/api/download/${encodeURIComponent(job.id)}`;
      link.download = job.file_name || "";
      link.textContent = "Dosyalar";
      actions.appendChild(link);
    }

    if (["queued", "downloading", "converting"].includes(job.status)) {
      const cancelBtn = document.createElement("button");
      cancelBtn.type = "button";
      cancelBtn.className = "btn-mini";
      cancelBtn.textContent = "İptal";
      cancelBtn.addEventListener("click", () => cancelJob(job.id));
      actions.appendChild(cancelBtn);
    } else if (serverIds.has(job.id)) {
      const delBtn = document.createElement("button");
      delBtn.type = "button";
      delBtn.className = "btn-mini";
      delBtn.textContent = "Kaldır";
      delBtn.addEventListener("click", () => deleteJob(job.id));
      actions.appendChild(delBtn);
    }

    if (actions.children.length > 0) card.appendChild(actions);
    list.appendChild(card);
  }
}

async function apiJson(path, options = {}) {
  const resp = await fetch(path, {
    headers: { "Content-Type": "application/json" },
    ...options,
  });
  const data = await resp.json().catch(() => ({}));
  if (resp.status === 401 && data.authRequired) {
    $("pinOverlay").classList.remove("hidden");
    throw new Error(data.error || "Erişim PIN'i gerekli.");
  }
  if (!resp.ok) {
    throw new Error(data.error || `Sunucu hatası (${resp.status})`);
  }
  return data;
}

function renderEngines(engines) {
  const box = $("enginesList");
  if (!engines) return;
  const rows = [
    { name: "yt-dlp", info: engines.ytdlp, required: true },
    { name: "FFmpeg", info: engines.ffmpeg, required: true },
    { name: "cloudflared (Uzak Erişim)", info: engines.cloudflared, required: false },
    { name: "Deno", info: engines.deno, required: false },
  ];
  box.innerHTML = "";
  for (const r of rows) {
    const row = document.createElement("div");
    row.className = "engine-row";
    const left = document.createElement("span");
    left.textContent = r.name;
    const right = document.createElement("span");
    if (r.info && r.info.installed) {
      right.className = "engine-ok";
      right.textContent = "Hazır";
    } else {
      right.className = r.required ? "engine-miss" : "muted-text";
      right.textContent = r.required ? "Eksik" : "Opsiyonel";
    }
    row.appendChild(left);
    row.appendChild(right);
    box.appendChild(row);
  }
}

function renderRemote(info) {
  if (!info) return;
  state.isLocal = Boolean(info.isLocal);
  $("lanUrlInput").value = info.lanUrl || "—";
  $("localPowerCard").classList.toggle("hidden", !state.isLocal);
  $("pinManageBox").classList.toggle("hidden", !state.isLocal);
  if (state.isLocal && info.remotePin) {
    $("pinManageInput").value = info.remotePin;
  }

  if (info.tailscaleUrl) {
    $("tailscaleBox").classList.remove("hidden");
    $("tailscaleUrlInput").value = info.tailscaleUrl;
  } else {
    $("tailscaleBox").classList.add("hidden");
  }

  const t = info.tunnel || {};
  const badge = $("tunnelBadge");
  if (t.status === "running" && t.url) {
    badge.textContent = "Aktif (HTTPS)";
    badge.className = "chip-badge cc";
    $("tunnelUrlInput").value = t.url;
  } else if (t.status === "starting") {
    badge.textContent = "Başlatılıyor...";
    badge.className = "chip-badge";
    $("tunnelUrlInput").value = "HTTPS bağlantısı alınıyor...";
  } else if (t.status === "error") {
    badge.textContent = "Hata";
    badge.className = "chip-muted";
    $("tunnelUrlInput").value = t.error || "cloudflared kurulu değil";
  } else {
    badge.textContent = "Kapalı";
    badge.className = "chip-muted";
    $("tunnelUrlInput").value = "Başlatılmadı";
  }
}

async function fetchRemote() {
  if (IS_DEMO) {
    renderRemote({
      isLocal: true,
      lanUrl: "http://192.168.1.25:8765",
      tailscaleUrl: "http://100.84.12.5:8765",
      remotePin: "482910",
      tunnel: { installed: true, status: "running", url: "https://kova-ornek.trycloudflare.com", error: "" },
    });
    return;
  }
  try {
    const info = await apiJson("/api/remote");
    renderRemote(info);
  } catch {
    /* ignore */
  }
}

async function fetchHealth() {
  const pill = $("connectionPill");
  const txt = $("connectionText");
  if (IS_DEMO) {
    pill.className = "status-pill online";
    txt.textContent = "Hazır (Demo)";
    renderEngines({
      ytdlp: { installed: true },
      ffmpeg: { installed: true },
      cloudflared: { installed: true },
      deno: { installed: true },
    });
    return;
  }
  try {
    const data = await apiJson("/api/health");
    pill.className = "status-pill online";
    txt.textContent = data.isLocal ? "Yerel Bağlı" : "Uzaktan Bağlı";
    $("versionMeta").textContent = `Sürüm ${data.version} • ${data.platform} • ${data.lanIp}`;
    renderEngines(data.engines);
  } catch {
    pill.className = "status-pill offline";
    txt.textContent = "Bağlantı yok";
  }
}

async function fetchSettings() {
  if (IS_DEMO) return;
  try {
    const s = await apiJson("/api/settings");
    state.kind = s.defaultKind || "mp3";
    state.group = FORMATS.video.some((f) => f.id === state.kind) ? "video" : "audio";
    state.bitrate = s.defaultBitrate || 320;
    state.res = s.defaultRes || 1080;
    state.maxConcurrent = s.maxConcurrent || 2;
    state.embedCover = s.embedCover !== false;
    state.squareCover = s.squareCover !== false;
    state.splitArtistTitle = Boolean(s.splitArtistTitle);
    state.deleteAfterDownload = s.deleteAfterDownload !== false;
    state.subtitles = Array.isArray(s.subtitles) ? s.subtitles : [];
    syncUIFromState();
  } catch {
    /* ignore */
  }
}

async function saveRemoteSettings(patch) {
  if (IS_DEMO) return;
  try {
    await apiJson("/api/settings", { method: "POST", body: JSON.stringify(patch) });
  } catch {
    /* ignore */
  }
}

function syncUIFromState() {
  document.querySelectorAll(".seg-btn").forEach((b) => {
    b.classList.toggle("active", b.dataset.group === state.group);
  });
  document.querySelectorAll("#bitratePills .pill").forEach((b) => {
    b.classList.toggle("active", Number(b.dataset.bitrate) === state.bitrate);
  });
  document.querySelectorAll("#resPills .pill").forEach((b) => {
    b.classList.toggle("active", Number(b.dataset.res) === state.res);
  });
  document.querySelectorAll("#concurrentPills .pill").forEach((b) => {
    b.classList.toggle("active", Number(b.dataset.concurrent) === state.maxConcurrent);
  });
  $("subTrBtn").classList.toggle("active", state.subtitles.includes("tr"));
  $("subEnBtn").classList.toggle("active", state.subtitles.includes("en"));
  $("embedCoverToggle").checked = state.embedCover;
  $("squareCoverToggle").checked = state.squareCover;
  $("splitArtistToggle").checked = state.splitArtistTitle;
  $("deleteAfterToggle").checked = state.deleteAfterDownload;
  renderFormats();
}

async function pollJobs() {
  if (IS_DEMO) return;
  try {
    const data = await apiJson("/api/jobs");
    state.serverJobs = data.jobs || [];
    for (const j of state.serverJobs) {
      if (j.status === "downloaded") {
        const idx = state.history.findIndex((h) => h.id === j.id);
        if (idx >= 0) state.history[idx] = j;
        else state.history.unshift(j);
      }
    }
    saveHistory();
    renderJobs();
  } catch {
    /* ignore */
  }
}

async function handleInspect() {
  const url = $("urlInput").value.trim();
  if (!url) {
    showMessage("Lütfen önce bir bağlantı yapıştırın.");
    return;
  }
  showMessage("");
  const btn = $("inspectBtn");
  btn.disabled = true;
  btn.textContent = "Bakılıyor...";
  try {
    if (IS_DEMO) {
      renderPreview({
        isPlaylist: false,
        title: "Big Buck Bunny — 4K 60fps (Creative Commons)",
        uploader: "Blender Foundation",
        duration: 634,
        url,
        license: "Creative Commons",
        isCreativeCommons: true,
      });
    } else {
      const info = await apiJson("/api/inspect", { method: "POST", body: JSON.stringify({ url }) });
      renderPreview(info);
    }
  } catch (err) {
    showMessage(err.message);
  } finally {
    btn.disabled = false;
    btn.textContent = "Önizle";
  }
}

async function enqueueDownload(usePreview) {
  const url = $("urlInput").value.trim();
  const baseOptions = {
    kind: state.kind,
    bitrate: state.bitrate,
    res: state.res,
    embedCover: state.embedCover,
    squareCover: state.squareCover,
    splitArtistTitle: state.splitArtistTitle,
    subtitles: state.subtitles,
  };

  let payload;
  if (usePreview && state.preview && state.preview.isPlaylist) {
    const chosen = (state.preview.entries || []).filter((e) => state.selectedPlaylistIds.has(e.id));
    if (chosen.length === 0) {
      showMessage("Oynatma listesinden en az bir öğe seçin.");
      return;
    }
    payload = { ...baseOptions, items: chosen };
  } else {
    const targetUrl = (usePreview && state.preview && state.preview.url) || url;
    if (!targetUrl) {
      showMessage("Lütfen bir bağlantı yapıştırın.");
      return;
    }
    payload = {
      ...baseOptions,
      url: targetUrl,
      title: (usePreview && state.preview && state.preview.title) || "",
      uploader: (usePreview && state.preview && state.preview.uploader) || "",
      thumbnail: (usePreview && state.preview && state.preview.thumbnail) || "",
    };
  }

  showMessage("");
  try {
    if (IS_DEMO) {
      state.serverJobs.unshift({
        id: `demo-${Date.now()}`,
        url: payload.url || "https://example.com",
        title: payload.title || "Örnek Medya — Kova Mobil",
        kind: payload.kind,
        status: "ready",
        progress: 100,
        file_name: `ornek.${payload.kind}`,
        file_size: 4820000,
        deleted_from_pc: false,
      });
      renderJobs();
      switchTab("downloads");
      return;
    }
    await apiJson("/api/jobs", { method: "POST", body: JSON.stringify(payload) });
    showMessage("İndirme sıraya eklendi.", true);
    await pollJobs();
    switchTab("downloads");
  } catch (err) {
    showMessage(err.message);
  }
}

async function cancelJob(id) {
  if (IS_DEMO) {
    state.serverJobs = state.serverJobs.filter((j) => j.id !== id);
    renderJobs();
    return;
  }
  await apiJson(`/api/jobs/${encodeURIComponent(id)}/cancel`, { method: "POST" }).catch(() => {});
  await pollJobs();
}

async function deleteJob(id) {
  if (IS_DEMO) {
    state.serverJobs = state.serverJobs.filter((j) => j.id !== id);
    renderJobs();
    return;
  }
  await fetch(`/api/jobs/${encodeURIComponent(id)}`, { method: "DELETE" }).catch(() => {});
  await pollJobs();
}

async function initAuthAndLoad() {
  if (IS_DEMO) {
    fetchHealth();
    fetchRemote();
    return;
  }
  try {
    const auth = await fetch("/api/auth/status").then((r) => r.json());
    if (!auth.authenticated) {
      $("pinOverlay").classList.remove("hidden");
      return;
    }
    $("pinOverlay").classList.add("hidden");
    await Promise.all([fetchHealth(), fetchSettings(), fetchRemote(), pollJobs()]);
  } catch {
    fetchHealth();
  }
}

function bindEvents() {
  document.querySelectorAll(".tab-btn").forEach((btn) => {
    btn.addEventListener("click", () => {
      switchTab(btn.dataset.tab);
      if (btn.dataset.tab === "settings") fetchRemote();
    });
  });

  $("pinSubmitBtn").addEventListener("click", async () => {
    const pin = $("pinInput").value.trim();
    const errEl = $("pinError");
    errEl.classList.add("hidden");
    try {
      const resp = await fetch("/api/auth/login", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ pin }),
      });
      const data = await resp.json().catch(() => ({}));
      if (!resp.ok) {
        errEl.textContent = data.error || "PIN hatalı.";
        errEl.classList.remove("hidden");
        return;
      }
      $("pinInput").value = "";
      $("pinOverlay").classList.add("hidden");
      await Promise.all([fetchHealth(), fetchSettings(), fetchRemote(), pollJobs()]);
    } catch {
      errEl.textContent = "Sunucuya bağlanılamadı.";
      errEl.classList.remove("hidden");
    }
  });

  $("copyTunnelBtn").addEventListener("click", () => copyInput("tunnelUrlInput", "Uzak HTTPS adresi"));
  $("copyTailscaleBtn").addEventListener("click", () => copyInput("tailscaleUrlInput", "Tailscale adresi"));
  $("copyLanBtn").addEventListener("click", () => copyInput("lanUrlInput", "Wi-Fi adresi"));

  $("startTunnelBtn").addEventListener("click", async () => {
    if (IS_DEMO) {
      showRemoteMsg("Demo modunda tünel zaten aktif.");
      return;
    }
    await apiJson("/api/tunnel/start", { method: "POST" }).catch(() => {});
    fetchRemote();
    setTimeout(fetchRemote, 2500);
    setTimeout(fetchRemote, 5000);
  });

  $("stopTunnelBtn").addEventListener("click", async () => {
    if (IS_DEMO) return;
    await apiJson("/api/tunnel/stop", { method: "POST" }).catch(() => {});
    fetchRemote();
  });

  $("savePinBtn").addEventListener("click", async () => {
    const newPin = $("pinManageInput").value.trim();
    if (newPin.length < 4) {
      showRemoteMsg("PIN en az 4 karakter olmalıdır.");
      return;
    }
    if (!IS_DEMO) {
      await saveRemoteSettings({ remotePin: newPin });
    }
    showRemoteMsg("Yeni erişim PIN'i kaydedildi.");
  });

  $("shutdownBtn").addEventListener("click", async () => {
    if (IS_DEMO) {
      showRemoteMsg("Demo modunda kapatma devre dışı.");
      return;
    }
    await apiJson("/api/shutdown", { method: "POST" }).catch(() => {});
    $("connectionPill").className = "status-pill offline";
    $("connectionText").textContent = "Kapatıldı";
    showRemoteMsg("Arka plan sunucusu kapatıldı. Bu sekmeyi kapatabilirsiniz.");
  });

  document.querySelectorAll(".seg-btn").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.group = btn.dataset.group;
      state.kind = FORMATS[state.group][0].id;
      document.querySelectorAll(".seg-btn").forEach((b) => b.classList.toggle("active", b === btn));
      renderFormats();
      saveRemoteSettings({ defaultKind: state.kind });
    });
  });

  document.querySelectorAll("#bitratePills .pill").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.bitrate = Number(btn.dataset.bitrate);
      document.querySelectorAll("#bitratePills .pill").forEach((b) => b.classList.toggle("active", b === btn));
      saveRemoteSettings({ defaultBitrate: state.bitrate });
    });
  });

  document.querySelectorAll("#resPills .pill").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.res = Number(btn.dataset.res);
      document.querySelectorAll("#resPills .pill").forEach((b) => b.classList.toggle("active", b === btn));
      saveRemoteSettings({ defaultRes: state.res });
    });
  });

  document.querySelectorAll("#concurrentPills .pill").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.maxConcurrent = Number(btn.dataset.concurrent);
      document.querySelectorAll("#concurrentPills .pill").forEach((b) => b.classList.toggle("active", b === btn));
      saveRemoteSettings({ maxConcurrent: state.maxConcurrent });
    });
  });

  [$("subTrBtn"), $("subEnBtn")].forEach((btn) => {
    btn.addEventListener("click", () => {
      const code = btn.dataset.sub;
      state.subtitles = state.subtitles.includes(code)
        ? state.subtitles.filter((s) => s !== code)
        : [...state.subtitles, code];
      btn.classList.toggle("active", state.subtitles.includes(code));
      saveRemoteSettings({ subtitles: state.subtitles });
    });
  });

  $("embedCoverToggle").addEventListener("change", (e) => {
    state.embedCover = e.target.checked;
    syncOptionVisibility();
    saveRemoteSettings({ embedCover: state.embedCover });
  });
  $("squareCoverToggle").addEventListener("change", (e) => {
    state.squareCover = e.target.checked;
    saveRemoteSettings({ squareCover: state.squareCover });
  });
  $("splitArtistToggle").addEventListener("change", (e) => {
    state.splitArtistTitle = e.target.checked;
    saveRemoteSettings({ splitArtistTitle: state.splitArtistTitle });
  });
  $("deleteAfterToggle").addEventListener("change", (e) => {
    state.deleteAfterDownload = e.target.checked;
    saveRemoteSettings({ deleteAfterDownload: state.deleteAfterDownload });
  });

  $("pasteBtn").addEventListener("click", async () => {
    try {
      const txt = await navigator.clipboard.readText();
      if (txt) {
        $("urlInput").value = txt.trim();
        showMessage("");
      }
    } catch {
      $("urlInput").focus();
      showMessage("iOS güvenlik ayarı gereği kutuya uzun basıp Yapıştır'ı seçin.", true);
    }
  });

  $("inspectBtn").addEventListener("click", handleInspect);
  $("quickDownloadBtn").addEventListener("click", () => enqueueDownload(false));
  $("startPreviewDownloadBtn").addEventListener("click", () => enqueueDownload(true));
  $("selectAllBtn").addEventListener("click", () => {
    if (!state.preview || !state.preview.entries) return;
    state.selectedPlaylistIds = new Set(state.preview.entries.map((e) => e.id));
    renderPlaylistItems();
  });
  $("clearAllBtn").addEventListener("click", () => {
    state.selectedPlaylistIds.clear();
    renderPlaylistItems();
  });
  $("clearHistoryBtn").addEventListener("click", () => {
    state.history = [];
    saveHistory();
    renderJobs();
  });
  $("refreshHealthBtn").addEventListener("click", () => {
    fetchHealth();
    fetchRemote();
  });
}

if ("serviceWorker" in navigator && !IS_DEMO) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("/sw.js").catch(() => {});
  });
}

bindEvents();
syncUIFromState();
if (window.location.hash === "#settings") switchTab("settings");
initAuthAndLoad();
setInterval(() => {
  pollJobs();
  if ($("tab-settings").classList.contains("active")) fetchRemote();
}, 2500);
