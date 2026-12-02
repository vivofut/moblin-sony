import AVFoundation
import PhotosUI
import SwiftUI
#if os(iOS) && !targetEnvironment(macCatalyst)
#if canImport(CoreImage)
import CoreImage
#endif
import CoreMedia
import CoreVideo
@preconcurrency import ImageCaptureCore
#endif

struct CustomLutView: View {
    @EnvironmentObject var model: Model
    let lut: SettingsColorLut
    @State var name: String

    func loadImage() -> UIImage? {
        if let data = model.imageStorage.tryRead(id: lut.id) {
            UIImage(data: data)
        } else {
            nil
        }
    }

    var body: some View {
        NavigationLink {
            Form {
                Section {
                    NameEditView(name: $name)
                        .onChange(of: name) { name in
                            model.setLutName(lut: lut, name: name)
                        }
                }
                Section {
                    if let image = loadImage() {
                        HCenter {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 1920 / 6, height: 1080 / 6)
                        }
                    }
                }
            }
            .navigationTitle("Custom LUT")
        } label: {
            Text(name)
        }
    }
}

private struct CameraSettingsCubeLutsView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var color: SettingsColor
    @State var showPicker = false

    private func onUrl(url: URL) {
        model.addLutCube(url: url)
    }

    private func deleteLutCube(at offsets: IndexSet) {
        model.removeLutCube(offsets: offsets)
    }

    var body: some View {
        Section {
            List {
                ForEach(color.diskLutsCube) { lut in
                    CustomLutView(lut: lut, name: lut.name)
                        .tag(lut.id)
                        .contextMenuDeleteButton {
                            if let offsets = makeOffsets(color.diskLutsCube, lut.id) {
                                deleteLutCube(at: offsets)
                            }
                        }
                }
                .onDelete(perform: deleteLutCube)
            }
            TextButtonView("Add") {
                showPicker = true
                model.onDocumentPickerUrl = onUrl
            }
            .sheet(isPresented: $showPicker) {
                AlertPickerView(model: model, type: .item)
            }
        } header: {
            Text("My .cube LUTs")
        }
    }
}

private struct CameraSettingsPngLutsView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var color: SettingsColor
    @State var presentingPicker: Bool = false
    @State var selectedImageItem: PhotosPickerItem?

    private func deleteLutPng(at offsets: IndexSet) {
        model.removeLutPng(offsets: offsets)
    }

    var body: some View {
        Section {
            List {
                ForEach(color.diskLutsPng) { lut in
                    CustomLutView(lut: lut, name: lut.name)
                        .tag(lut.id)
                        .contextMenuDeleteButton {
                            if let offsets = makeOffsets(color.diskLutsPng, lut.id) {
                                deleteLutPng(at: offsets)
                            }
                        }
                }
                .onDelete(perform: deleteLutPng)
            }
            Button {
                presentingPicker = true
            } label: {
                HCenter {
                    Text("Add")
                }
            }
            .photosPicker(isPresented: $presentingPicker,
                          selection: $selectedImageItem,
                          matching: .images)
            .onChange(of: selectedImageItem) { imageItem in
                imageItem?.loadTransferable(type: Data.self) { result in
                    switch result {
                    case let .success(data?):
                        DispatchQueue.main.async {
                            model.addLutPng(data: data)
                            selectedImageItem = nil
                        }
                    case .success(nil):
                        logger.info("widget: image is nil")
                    case let .failure(error):
                        logger.info("widget: image error: \(error)")
                    }
                }
            }
        } header: {
            Text("My .png LUTs")
        }
    }
}

struct CameraSettingsLutsView: View {
    @ObservedObject var color: SettingsColor
    @State var selectedImageItem: PhotosPickerItem?

    var body: some View {
        Form {
            Section {
                List {
                    ForEach(color.bundledLuts) { lut in
                        Text(lut.name)
                            .tag(lut.id)
                    }
                }
            } header: {
                Text("Bundled")
            }
            CameraSettingsCubeLutsView(color: color)
            CameraSettingsPngLutsView(color: color)
        }
        .navigationTitle("LUTs")
    }
}

struct CameraSettingsAppleLogLutView: View {
    let model: Model
    @ObservedObject var color: SettingsColor

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $color.lutEnabled) {
                    Text("Enabled")
                }
                .onChange(of: color.lutEnabled) { _ in
                    model.lutEnabledUpdated()
                }
            } footer: {
                Text("If enabled, selected LUT is applied when the Apple Log color space is used.")
            }
            Section {
                Picker("", selection: $color.lut) {
                    ForEach(color.allLuts()) { lut in
                        Text(lut.name)
                            .tag(lut.id)
                    }
                }
                .onChange(of: color.lut) { _ in
                    model.lutUpdated()
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
        .navigationTitle("Apple Log LUT")
    }
}

private struct CameraPreviewSettingsView: View {
    let model: Model
    @ObservedObject var database: Database

    var body: some View {
        Section {
            Toggle("Instant camera preview", isOn: $database.alwaysAttachCameraPreview)
                .onChange(of: database.alwaysAttachCameraPreview) { _ in
                    model.attachCamera()
                }
        } footer: {
            Text("""
            The Camera preview quick button shows and hides the camera preview instantly, without \
            the scene switch transition. Uses slightly more system resources.
            """)
        }
    }
}

private struct PhotoShootSettingsView: View {
    let model: Model
    @ObservedObject var database: Database

    var body: some View {
        Section {
            Toggle("Instant photo shoot", isOn: $database.alwaysAttachPhotoShoot)
                .onChange(of: database.alwaysAttachPhotoShoot) { _ in
                    model.attachCamera()
                }
        } footer: {
            Text("""
            The Photo shoot quick button starts and stops the photo shoot instantly, without \
            the scene switch transition. Uses slightly more system resources.
            """)
        }
    }
}

struct CameraSettingsView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var database: Database
    @ObservedObject var stream: SettingsStream
    @ObservedObject var color: SettingsColor

    private func colorSpaces() -> [SettingsColorSpace] {
        SettingsColorSpace.allCases.filter {
            switch $0 {
            case .hlgBt2020:
                model.supportsHlg
            case .appleLog:
                model.supportsAppleLog
            case .appleLog2:
                model.supportsAppleLog2
            default:
                true
            }
        }
    }

    var body: some View {
        Form {
            #if os(iOS) && !targetEnvironment(macCatalyst)
            Section {
                NavigationLink {
                    SonyUsbDiscoveryView(discovery: model.sonyUsb)
                } label: {
                    Text(verbatim: "Sony USB (prueba)")
                }
                .disabled(model.isLive || model.isRecording)
                NavigationLink {
                    SonyHDMIDiagnosticView()
                } label: {
                    Text(verbatim: "Sony HDMI (diagnóstico V10)")
                }
                .disabled(model.isLive || model.isRecording)
            }
            #endif
            if stream !== fallbackStream {
                ShortcutSectionView {
                    NavigationLink {
                        StreamVideoSettingsView(database: database, stream: stream)
                    } label: {
                        Label("Video", systemImage: "dot.radiowaves.left.and.right")
                    }
                }
            }
            Section {
                if database.showAllSettings {
                    NavigationLink {
                        ZoomSettingsView(zoom: database.zoom)
                    } label: {
                        Text("Zoom")
                    }
                }
                VideoStabilizationSettingsView(model: model, mode: database.videoStabilizationMode)
                if database.showAllSettings {
                    FixedHorizonView(model: model, database: database)
                }
                MirrorFrontCameraOnStreamView(model: model, database: database)
                SelfieStickDoesNotWorkView(database: database, selfieStick: database.selfieStick)
            }
            if database.showAllSettings {
                Section {
                    TapScreenToFocusSettingsView(model: model, database: database)
                } footer: {
                    Text("⚠️ Does not work well when interactive chat is enabled.")
                }
            }
            if database.showAllSettings {
                Section {
                    CameraControlsView(model: model, database: database)
                } footer: {
                    Text(
                        "⚠️ Hijacks volume buttons. You can only change volume in Control Center when enabled."
                    )
                }
            }
            if database.showAllSettings {
                CameraPreviewSettingsView(model: model, database: database)
                PhotoShootSettingsView(model: model, database: database)
                Section {
                    Picker("Color space", selection: $color.space) {
                        ForEach(colorSpaces(), id: \.self) {
                            Text($0.rawValue)
                        }
                    }
                    .onChange(of: color.space) { _ in
                        model.colorSpaceUpdated()
                    }
                    .disabled(model.isLive || model.isRecording)
                    if model.supportsAppleLog || model.supportsAppleLog2 {
                        NavigationLink {
                            CameraSettingsAppleLogLutView(model: model, color: color)
                        } label: {
                            Text("Apple Log LUT")
                        }
                    }
                } footer: {
                    if model.supportsAppleLog || model.supportsAppleLog2 {
                        Text("The Apple Log LUT is only applied when the Apple Log color space is selected.")
                    }
                }
                Section {
                    NavigationLink {
                        CameraSettingsLutsView(color: color)
                    } label: {
                        Text("LUTs")
                    }
                } footer: {
                    Text("LUTs modifies image colors when applied.")
                }
            }
        }
        .navigationTitle("Camera")
    }
}

#if os(iOS) && !targetEnvironment(macCatalyst)
@MainActor
final class SonyUsbDiscovery: NSObject, ObservableObject, @preconcurrency ICDeviceBrowserDelegate,
    @preconcurrency ICCameraDeviceDelegate
{
    static let sourceId = sonyUsbCameraId
    @Published private(set) var mainSceneId: UUID?
    @Published private(set) var mainFrames = 0
    private weak var mainModel: Model?
    private var bufferedRegistered = false
    private lazy var imageContext = CIContext(options: [.cacheIntermediates: false])
    @Published var bufferMilliseconds = 50
    @Published var targetFPS = 25
    // Fixed mode is the proven V8 path. Adaptive mode is opt-in and resets at every start.
    @Published var adaptiveFPS = false
    @Published private(set) var effectiveTargetFPS = 25
    private var windowMisses = 0
    private var cleanWindows = 0
    private var adaptationCooldown = 0

    private func adjustAdaptiveRate(elapsed: Double) {
        guard adaptiveFPS else { return }
        let attempts = liveWindowFrames + windowMisses
        guard attempts > 0 else { return }
        let missRatio = Double(windowMisses) / Double(attempts)
        let received = Double(liveWindowFrames) / elapsed
        if missRatio >= 0.08 || received < Double(effectiveTargetFPS) * 0.85 || windowGapMs > 120 {
            // Back off immediately, including during cooldown; never queue overlapping USB commands.
            let newRate = max(20, effectiveTargetFPS - 1)
            if newRate != effectiveTargetFPS { effectiveTargetFPS = newRate }
            cleanWindows = 0
            adaptationCooldown = 5
            return
        }
        if adaptationCooldown > 0 {
            adaptationCooldown -= 1
            cleanWindows = 0
            return
        }
        if missRatio <= 0.02 && received >= Double(effectiveTargetFPS) * 0.94 && windowGapMs <= 70 {
            cleanWindows += 1
            if cleanWindows >= 8 {
                let newRate = min(30, effectiveTargetFPS + 1)
                if newRate != effectiveTargetFPS { effectiveTargetFPS = newRate }
                cleanWindows = 0
                adaptationCooldown = 3
            }
        } else {
            cleanWindows = 0
        }
    }
    @Published private(set) var temporaryMisses = 0
    @Published private(set) var longestGapMs = 0
    @Published private(set) var averageProcessingMs = 0.0
    private var lastFrameTime: Double?
    private var windowGapMs = 0
    private var windowProcessing = 0.0
    private var lastPreviewTime = 0.0
    private var previewVisible = false
    private var pixelPool: CVPixelBufferPool?
    private var pixelPoolWidth = 0
    private var pixelPoolHeight = 0
    private var cachedFormat: CMVideoFormatDescription?

    func setPreviewVisible(_ visible: Bool) {
        previewVisible = visible
        if !visible { preview = nil }
        lastPreviewTime = 0
    }
    @Published private(set) var autoConnecting = false
    private var autoId = UUID()
    private var previousSource: SettingsCameraId?
    private var bufferLatency: Double { Double(bufferMilliseconds) / 1000 }
    private let browser = ICDeviceBrowser()
    private var cameras: [ICCameraDevice] = []
    private var activeCamera: ICCameraDevice?
    private var requestId = UUID()
    @Published private(set) var names: [String] = []
    @Published private(set) var running = false
    @Published private(set) var busy = false
    @Published private(set) var sessionOpen = false
    @Published private(set) var status = "Sin conexión"
    @Published private(set) var preview: UIImage?
    @Published private(set) var liveRunning = false
    @Published private(set) var liveFPS = 0.0
    @Published private(set) var liveFrames = 0
    private var liveId = UUID()
    private var liveWindowStart = 0.0
    private var liveWindowFrames = 0
    private var liveFailures = 0
    private var liveMinInterval: Double {
        1.0 / Double(max(1, adaptiveFPS ? effectiveTargetFPS : targetFPS))
    }
    private var previewStep = 0
    var canStartLive: Bool {
        sessionOpen && !busy && !liveRunning && previewStep == previewSteps.count - 1
    }
    private let previewSteps: [(UInt16, [UInt32], String)] = [
        (0x9201, [1, 0, 0], "Conexión Sony 1/3"),
        (0x9201, [2, 0, 0], "Conexión Sony 2/3"),
        (0x9202, [300, 1], "Información Sony"),
        (0x9201, [3, 0, 0], "Conexión Sony 3/3"),
        (0x1009, [0xFFFFC002], "Solicitar imagen Sony"),
    ]
    private let diagnosticKey = "SonyUSB.lastDiagnostic.v4"
    @Published private(set) var nextPreviewStep = "Conexión Sony 1/3"
    @Published private(set) var lastDiagnostic = UserDefaults.standard.string(forKey: "SonyUSB.lastDiagnostic.v4") ?? "Sin prueba anterior"

    private func recordDiagnostic(_ message: String) {
        lastDiagnostic = message
        UserDefaults.standard.set(message, forKey: diagnosticKey)
    }

    func connectAutomatically() {
        guard !autoConnecting, !liveRunning, !busy else { return }
        autoConnecting = true
        autoId = UUID()
        let id = autoId
        if !running { start() }
        advanceAutomaticConnection()
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self, self.autoId == id, self.autoConnecting else { return }
            self.cancelAutomaticConnection("Tiempo de conexión agotado. Detén la búsqueda y vuelve a intentar.")
        }
    }

    private func cancelAutomaticConnection(_ message: String) {
        autoId = UUID()
        autoConnecting = false
        status = message
        recordDiagnostic(message)
    }

    private func advanceAutomaticConnection() {
        guard autoConnecting, !busy, !liveRunning else { return }
        if !sessionOpen {
            if cameras.count == 1 { openSession() }
            else if cameras.count > 1 { cancelAutomaticConnection("Conecta solo una cámara Sony.") }
            return
        }
        guard let camera = activeCamera,
              camera.capabilities.contains(ICDeviceCapability.cameraDeviceCanAcceptPTPCommands.rawValue)
        else {
            cancelAutomaticConnection("La cámara no admite comandos PTP.")
            return
        }
        if canStartLive {
            autoConnecting = false
            startLive()
        } else {
            requestPreview()
        }
    }

    private func scheduleAutomaticConnection() {
        guard autoConnecting else { return }
        let id = autoId
        // Preserve the successful V4/V5 command ordering and allow time between commands.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, self.autoId == id else { return }
            self.advanceAutomaticConnection()
        }
    }

    func start() {
        guard !running else {
            return
        }
        cameras = []
        names = []
        status = "Buscando cámaras…"
        browser.delegate = self
        browser.browsedDeviceTypeMask = .camera
        running = true
        browser.start()
    }

    func stop() {
        running = false
        releaseCamera()
        browser.stop()
        browser.delegate = nil
        cameras = []
        names = []
        status = "Búsqueda detenida"
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        guard running, let camera = device as? ICCameraDevice else {
            return
        }
        if !cameras.contains(where: { $0 === camera }) {
            cameras.append(camera)
        }
        updateNames()
        scheduleAutomaticConnection()
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didRemove device: ICDevice, moreGoing: Bool) {
        removeCamera(device)
    }

    private func updateNames() {
        names = cameras.map { $0.name ?? "Cámara USB" }
        if activeCamera == nil {
            status = names.isEmpty ? "Buscando cámaras…" : "Cámara detectada"
        }
    }

    private func removeCamera(_ device: ICDevice) {
        guard running else {
            return
        }
        cameras.removeAll { $0 === device }
        if activeCamera === device {
            releaseCamera(close: false)
        }
        updateNames()
    }

    private func releaseCamera(close: Bool = true) {
        autoConnecting = false
        autoId = UUID()
        unregisterMainBuffer()
        requestId = UUID()
        liveId = UUID()
        liveRunning = false
        liveFPS = 0
        let camera = activeCamera
        activeCamera = nil
        busy = false
        sessionOpen = false
        previewStep = 0
        nextPreviewStep = previewSteps[0].2
        preview = nil
        if let camera {
            if close {
                camera.requestCloseSession()
            }
            camera.delegate = nil
        }
    }

    func openSession() {
        guard running, !busy, activeCamera == nil, cameras.count == 1, let camera = cameras.first else {
            return
        }
        activeCamera = camera
        camera.delegate = self
        busy = true
        status = "Abriendo conexión…"
        camera.requestOpenSession()
    }

    func device(_ device: ICDevice, didOpenSessionWithError error: (any Error)?) {
        guard activeCamera === device else {
            return
        }
        busy = false
        if let error {
            releaseCamera(close: false)
            status = "No se pudo abrir la conexión: \(error.localizedDescription)"
        } else {
            sessionOpen = true
            status = "Conexión abierta. Pulsa Probar comunicación."
            scheduleAutomaticConnection()
        }
    }

    func device(_ device: ICDevice, didCloseSessionWithError error: (any Error)?) {
        guard activeCamera === device else {
            return
        }
        releaseCamera(close: false)
        status = error.map { "Conexión cerrada: \($0.localizedDescription)" } ?? "Conexión cerrada"
    }

    func didRemove(_ device: ICDevice) {
        removeCamera(device)
    }

    func testCommunication() {
        guard let camera = activeCamera, sessionOpen, !busy, !liveRunning else {
            return
        }
        guard camera.capabilities.contains(ICDeviceCapability.cameraDeviceCanAcceptPTPCommands.rawValue) else {
            status = "iOS no anuncia compatibilidad con comandos PTP."
            return
        }
        // Standard PTP GetDeviceInfo: 12-byte command, no parameters or outgoing data.
        let command = Data([12, 0, 0, 0, 1, 0, 1, 16, 0, 0, 0, 0])
        let id = UUID()
        requestId = id
        busy = true
        status = "Consultando información de la cámara…"
        camera.requestSendPTPCommand(command, outData: nil) { @Sendable [weak self] data, response, error in
            let failure = error?.localizedDescription
            DispatchQueue.main.async {
                guard let self, self.requestId == id else {
                    return
                }
                self.busy = false
                if let failure {
                    self.status = "Error PTP: \(failure)"
                } else if response.count >= 12 {
                    let bytes = Array(response.prefix(12))
                    let code = UInt16(bytes[6]) | (UInt16(bytes[7]) << 8)
                    let type = UInt16(bytes[4]) | (UInt16(bytes[5]) << 8)
                    if type == 3, code == 0x2001, !data.isEmpty {
                        self.status = "Comunicación PTP correcta: \(data.count) bytes recibidos."
                    } else {
                        self.status = "Respuesta PTP \(String(format: "0x%04X", code)); \(data.count) bytes."
                    }
                } else {
                    self.status = "Respuesta PTP incompleta: \(response.count) bytes; datos: \(data.count)."
                }
            }
        }
    }

    func requestPreview() {
        guard sessionOpen, !busy, !liveRunning, let camera = activeCamera,
              camera.capabilities.contains(ICDeviceCapability.cameraDeviceCanAcceptPTPCommands.rawValue)
        else {
            return
        }
        let id = UUID()
        requestId = id
        busy = true
        let index = previewStep
        let step = previewSteps[index]
        let isFrame = index == previewSteps.count - 1
        status = "\(step.2)…"
        recordDiagnostic("Enviando \(step.2) (0x\(String(format: "%04X", step.0)))")
        var command = Data()
        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { command.append(contentsOf: $0) }
        }
        appendLE(UInt32(12 + step.1.count * 4))
        appendLE(UInt16(1))
        appendLE(step.0)
        appendLE(UInt32(0))
        for parameter in step.1 {
            appendLE(parameter)
        }
        // Explicitly non-actor-isolated callback: ImageCaptureCore may respond on a worker queue.
        camera.requestSendPTPCommand(command, outData: nil) { @Sendable [weak self] data, response, error in
            let failure = error?.localizedDescription
            DispatchQueue.main.async {
                guard let self, self.requestId == id else {
                    return
                }
                let bytes = Array(response.prefix(12))
                let code = bytes.count >= 8 ? UInt16(bytes[6]) | (UInt16(bytes[7]) << 8) : 0
                let result = "\(step.2): \(failure ?? String(format: "PTP 0x%04X", code)); \(data.count) bytes."
                self.recordDiagnostic(result)
                self.busy = false
                guard failure == nil, bytes.count >= 12, bytes[4] == 3, bytes[5] == 0, code == 0x2001 else {
                    self.status = result
                    if self.autoConnecting { self.cancelAutomaticConnection(result) }
                    return
                }
                if !isFrame {
                    self.previewStep = index + 1
                    self.nextPreviewStep = self.previewSteps[self.previewStep].2
                    self.status = "\(result) Pulsa el siguiente paso."
                    self.scheduleAutomaticConnection()
                    return
                }
                if let image = Self.decodePreview(data) {
                    self.preview = image
                    self.status = "Imagen recibida: \(Int(image.size.width)) × \(Int(image.size.height)); \(data.count) bytes."
                } else {
                    self.status = "Datos recibidos: \(data.count) bytes. No se encontró una imagen JPEG válida."
                }
                self.recordDiagnostic(self.status)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, self.requestId == id, self.busy else {
                return
            }
            self.status = "Sin respuesta a \(step.2). Detén la búsqueda antes de reintentar."
            self.recordDiagnostic(self.status)
            if self.autoConnecting { self.cancelAutomaticConnection(self.status) }
        }
    }

    private static func decodePreview(_ data: Data) -> UIImage? {
        guard data.count <= 16_000_000,
              let start = data.range(of: Data([0xFF, 0xD8, 0xFF])),
              let end = data.range(of: Data([0xFF, 0xD9]), options: .backwards),
              end.lowerBound > start.lowerBound,
              let image = UIImage(data: data.subdata(in: start.lowerBound ..< end.upperBound)),
              image.size.width.isFinite, image.size.height.isFinite,
              image.size.width > 0, image.size.width <= 8192,
              image.size.height > 0, image.size.height <= 8192
        else {
            return nil
        }
        return image
    }

    func startLive() {
        guard canStartLive, let camera = activeCamera,
              camera.capabilities.contains(ICDeviceCapability.cameraDeviceCanAcceptPTPCommands.rawValue)
        else {
            return
        }
        liveId = UUID()
        liveRunning = true
        liveFPS = 0
        liveFrames = 0
        mainFrames = 0
        effectiveTargetFPS = adaptiveFPS ? 25 : targetFPS
        windowMisses = 0
        cleanWindows = 0
        adaptationCooldown = 0
        liveWindowFrames = 0
        liveFailures = 0
        temporaryMisses = 0
        longestGapMs = 0
        averageProcessingMs = 0
        lastFrameTime = nil
        windowGapMs = 0
        windowProcessing = 0
        lastPreviewTime = 0
        liveWindowStart = ProcessInfo.processInfo.systemUptime
        status = "Iniciando vídeo Sony…"
        registerMainBuffer()
        recordDiagnostic("V9: inicio de vídeo Sony USB · \(adaptiveFPS ? "adaptativo" : "fijo") · \(effectiveTargetFPS) FPS.")
        requestLiveFrame(liveId)
    }

    func stopLive() {
        guard liveRunning else { return }
        finishLive("Vídeo detenido. \(liveFrames) fotogramas recibidos.")
    }

    private func finishLive(_ message: String) {
        liveId = UUID()
        liveRunning = false
        liveFPS = 0
        unregisterMainBuffer()
        status = message
        recordDiagnostic(message)
        // If a USB command is still outstanding, keep busy until its callback.
    }

    func prepareScene(model: Model, sceneId: UUID) {
        mainModel = model
        if mainSceneId == nil { mainFrames = 0 }
        mainSceneId = sceneId
        if liveRunning {
            registerMainBuffer()
        } else if !autoConnecting, !busy {
            connectAutomatically()
        }
    }

    func useAsMainCamera(model: Model) {
        guard !model.isLive, !model.isRecording,
              let scene = model.getSelectedScene(), model.media != nil
        else { return }
        if !scene.videoSource.isSonyUSB {
            previousSource = scene.toCameraId()
            model.sceneSetCamera(scene: scene,
                                 settingsCameraId: .external(id: Self.sourceId.uuidString, name: "Sony USB"))
        } else {
            prepareScene(model: model, sceneId: scene.id)
        }
    }

    func restoreSceneCamera() {
        guard let model = mainModel, !model.isLive, !model.isRecording else { return }
        let oldId = mainSceneId
        mainSceneId = nil
        if let scene = model.getSelectedScene(), scene.id == oldId, scene.videoSource.isSonyUSB {
            model.sceneSetCamera(scene: scene, settingsCameraId: previousSource ?? .back(id: bestBackCameraId))
        }
        previousSource = nil
        stop()
        mainModel = nil
        recordDiagnostic("V7: cámara original restaurada.")
    }

    private func registerMainBuffer() {
        guard mainSceneId != nil, liveRunning, !bufferedRegistered, let media = mainModel?.media else {
            return
        }
        media.addBufferedVideo(cameraId: Self.sourceId, name: "Sony USB", latency: bufferLatency)
        bufferedRegistered = true
    }

    private func unregisterMainBuffer() {
        guard bufferedRegistered else { return }
        bufferedRegistered = false
        mainModel?.media?.removeBufferedVideo(cameraId: Self.sourceId)
    }

    private func appendMainFrame(_ image: UIImage) {
        guard bufferedRegistered, let media = mainModel?.media, let cgImage = image.cgImage else {
            return
        }
        autoreleasepool {
            let width = cgImage.width
            let height = cgImage.height
            guard width > 0, height > 0, width <= 8192, height <= 8192 else { return }
            let attributes: [String: Any] = [
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
                kCVPixelBufferMetalCompatibilityKey as String: true,
            ]
            if pixelPool == nil || pixelPoolWidth != width || pixelPoolHeight != height {
                var pool: CVPixelBufferPool?
                let poolAttributes = [kCVPixelBufferPoolMinimumBufferCountKey as String: 4]
                var pixelAttributes = attributes
                pixelAttributes[kCVPixelBufferWidthKey as String] = width
                pixelAttributes[kCVPixelBufferHeightKey as String] = height
                pixelAttributes[kCVPixelBufferPixelFormatTypeKey as String] = kCVPixelFormatType_32BGRA
                guard CVPixelBufferPoolCreate(kCFAllocatorDefault, poolAttributes as CFDictionary,
                                              pixelAttributes as CFDictionary, &pool) == kCVReturnSuccess,
                      let pool
                else { return }
                pixelPool = pool
                pixelPoolWidth = width
                pixelPoolHeight = height
                cachedFormat = nil
            }
            guard let pixelPool else { return }
            var pixelBuffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pixelPool, &pixelBuffer) == kCVReturnSuccess,
                  let pixelBuffer
            else { return }
            imageContext.render(CIImage(cgImage: cgImage), to: pixelBuffer)
            if cachedFormat == nil {
                var format: CMVideoFormatDescription?
                guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault,
                                                                    imageBuffer: pixelBuffer,
                                                                    formatDescriptionOut: &format) == noErr,
                      let format
                else { return }
                cachedFormat = format
            }
            guard let format = cachedFormat else { return }
            var timing = CMSampleTimingInfo(
                duration: .invalid,
                presentationTimeStamp: currentPresentationTimeStamp()
                    + CMTime(seconds: bufferLatency, preferredTimescale: 60000),
                decodeTimeStamp: .invalid
            )
            var sampleBuffer: CMSampleBuffer?
            guard CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault,
                                                           imageBuffer: pixelBuffer,
                                                           formatDescription: format,
                                                           sampleTiming: &timing,
                                                           sampleBufferOut: &sampleBuffer) == noErr,
                  let sampleBuffer
            else { return }
            media.appendBufferedVideoSampleBuffer(cameraId: Self.sourceId, sampleBuffer: sampleBuffer)
            mainFrames += 1
        }
    }

    private func scheduleLiveFrame(_ stream: UUID, after delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.requestLiveFrame(stream)
        }
    }

    private func requestLiveFrame(_ stream: UUID) {
        guard liveRunning, liveId == stream, sessionOpen, !busy, let camera = activeCamera else {
            return
        }
        let id = UUID()
        requestId = id
        busy = true
        let sentAt = ProcessInfo.processInfo.systemUptime
        // PTP GetObject(0xFFFFC002), the exact single-frame command validated in V4.
        let command = Data([16, 0, 0, 0, 1, 0, 9, 16, 0, 0, 0, 0, 2, 192, 255, 255])
        camera.requestSendPTPCommand(command, outData: nil) { @Sendable [weak self] data, response, error in
            let failure = error?.localizedDescription
            DispatchQueue.main.async {
                guard let self, self.requestId == id else { return }
                self.busy = false
                guard self.liveRunning, self.liveId == stream else { return }
                let bytes = Array(response.prefix(12))
                let code = bytes.count >= 8 ? UInt16(bytes[6]) | (UInt16(bytes[7]) << 8) : 0
                let valid = failure == nil && bytes.count >= 12 && bytes[4] == 3 && bytes[5] == 0
                var retryDelay = self.liveMinInterval
                let processingStart = ProcessInfo.processInfo.systemUptime
                if valid, code == 0x2001, let image = Self.decodePreview(data) {
                    if self.previewVisible, processingStart - self.lastPreviewTime >= 0.1 {
                        self.preview = image
                        self.lastPreviewTime = processingStart
                    }
                    if let previous = self.lastFrameTime {
                        self.windowGapMs = max(self.windowGapMs, Int((processingStart - previous) * 1000))
                    }
                    self.lastFrameTime = processingStart
                    self.liveFrames += 1
                    self.appendMainFrame(image)
                    self.liveWindowFrames += 1
                    self.liveFailures = 0
                    self.windowProcessing += (ProcessInfo.processInfo.systemUptime - processingStart) * 1000
                    let message = "Vídeo Sony USB · \(Int(image.size.width)) × \(Int(image.size.height))"
                    if self.status != message { self.status = message }
                } else if valid, (code == 0x200F || code == 0x2019 || code == 0x2001) {
                    // Temporary no-frame / device-busy responses: retry at reduced frequency.
                    self.liveFailures += 1
                    self.temporaryMisses += 1
                    self.windowMisses += 1
                    // A single temporary busy response should not introduce a 150 ms freeze.
                    retryDelay = self.liveFailures <= 2 ? max(self.liveMinInterval, 0.05) : 0.15
                    if self.liveFailures >= 20 {
                        self.finishLive("Sin imagen después de 20 intentos; PTP \(String(format: "0x%04X", code)).")
                        return
                    }
                } else {
                    self.finishLive("Vídeo detenido: \(failure ?? String(format: "PTP 0x%04X", code)).")
                    return
                }
                let now = ProcessInfo.processInfo.systemUptime
                let elapsed = now - self.liveWindowStart
                if elapsed >= 1 {
                    self.liveFPS = Double(self.liveWindowFrames) / elapsed
                    self.longestGapMs = self.windowGapMs
                    self.averageProcessingMs = self.liveWindowFrames > 0
                        ? self.windowProcessing / Double(self.liveWindowFrames) : 0
                    self.adjustAdaptiveRate(elapsed: elapsed)
                    self.liveWindowStart = now
                    self.liveWindowFrames = 0
                    self.windowMisses = 0
                    self.windowGapMs = 0
                    self.windowProcessing = 0
                }
                self.scheduleLiveFrame(stream, after: max(0.01, retryDelay - (now - sentAt)))
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.requestId == id, self.busy else { return }
            if self.liveRunning, self.liveId == stream {
                self.finishLive("Sin respuesta USB. Detén la búsqueda y vuelve a conectar la Sony.")
            } else {
                self.status = "Comando USB pendiente. Detén la búsqueda antes de reintentar."
                self.recordDiagnostic(self.status)
            }
        }
    }

    nonisolated func deviceDidBecomeReady(withCompleteContentCatalog device: ICCameraDevice) {}
    nonisolated func cameraDevice(_ camera: ICCameraDevice, didAdd items: [ICCameraItem]) {}
    nonisolated func cameraDevice(_ camera: ICCameraDevice, didRemove items: [ICCameraItem]) {}
    nonisolated func cameraDevice(_ camera: ICCameraDevice, didRenameItems items: [ICCameraItem]) {}
    nonisolated func cameraDeviceDidChangeCapability(_ camera: ICCameraDevice) {}
    nonisolated func cameraDeviceDidRemoveAccessRestriction(_ device: ICDevice) {}
    nonisolated func cameraDeviceDidEnableAccessRestriction(_ device: ICDevice) {}
    nonisolated func cameraDevice(_ camera: ICCameraDevice, didReceiveThumbnail thumbnail: CGImage?,
                      for item: ICCameraItem, error: (any Error)?) {}
    nonisolated func cameraDevice(_ camera: ICCameraDevice, didReceiveMetadata metadata: [AnyHashable: Any]?,
                      for item: ICCameraItem, error: (any Error)?) {}
    nonisolated func cameraDevice(_ camera: ICCameraDevice, didReceivePTPEvent eventData: Data) {}
}

private struct SonyHDMIDiagnosticView: View {
    @EnvironmentObject private var model: Model
    @State private var devices: [AVCaptureDevice] = []
    @State private var scanned = false
    @State private var message = ""

    private func scan() {
        if #available(iOS 17.0, *) {
            devices = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.external],
                mediaType: .video,
                position: .unspecified
            ).devices
        } else {
            devices = []
        }
        scanned = true
        message = ""
    }

    private func formats(_ device: AVCaptureDevice) -> [String] {
        let entries = device.formats.flatMap { format in
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            return format.videoSupportedFrameRateRanges.map { range in
                "\(dimensions.width) × \(dimensions.height) · \(String(format: "%.2f", range.minFrameRate))–\(String(format: "%.2f", range.maxFrameRate)) FPS"
            }
        }
        return Array(Set(entries)).sorted()
    }

    private func select(_ device: AVCaptureDevice) {
        guard !model.isLive, !model.isRecording, let scene = model.getSelectedScene() else {
            message = "Selecciona una escena y detén la transmisión o grabación."
            return
        }
        model.sonyUsb.stop()
        model.sceneSetCamera(scene: scene,
                             settingsCameraId: .external(id: device.uniqueID, name: device.localizedName))
        message = "Fuente seleccionada. Cierra el menú y comprueba la imagen; el formato anunciado no garantiza el FPS real."
    }

    var body: some View {
        Form {
            Section {
                Text(verbatim: "Conecta Sony por HDMI a la capturadora y esta al USB-C del iPhone. No conectes el cable PC remoto de Sony. Prueba una sola capturadora cada vez.")
                Button("Buscar capturadoras HDMI") {
                    scan()
                }
                if scanned {
                    Text(verbatim: "Dispositivos de vídeo externos detectados: \(devices.count)")
                    if devices.isEmpty {
                        Text(verbatim: "iOS no expone ninguna capturadora a AVFoundation. No hay señal HDMI disponible por esta vía.")
                    }
                }
            } footer: {
                Text(verbatim: "Diagnóstico V10. Usa la interfaz oficial de cámaras externas. La detección no garantiza compatibilidad ni recepción de vídeo.")
            }
            ForEach(devices, id: \.uniqueID) { device in
                Section {
                    Text(verbatim: device.localizedName)
                    ForEach(formats(device), id: \.self) { entry in
                        Text(verbatim: entry)
                    }
                    Button("Probar como cámara de la escena") {
                        select(device)
                    }
                    .disabled(model.isLive || model.isRecording)
                }
            }
            if !message.isEmpty {
                Text(verbatim: message)
            }
        }
        .navigationTitle(Text(verbatim: "Sony HDMI"))
        .onAppear { scan() }
    }
}

private struct SonyUsbDiscoveryView: View {
    @EnvironmentObject private var model: Model
    @ObservedObject var discovery: SonyUsbDiscovery

    var body: some View {
        Form {
            Section {
                Toggle("FPS adaptativos (experimental)", isOn: $discovery.adaptiveFPS)
                    .disabled(discovery.liveRunning || discovery.busy || discovery.autoConnecting)
                Picker("FPS Sony", selection: $discovery.targetFPS) {
                    Text("20").tag(20)
                    Text("25").tag(25)
                    Text("30").tag(30)
                }
                .disabled(discovery.adaptiveFPS || discovery.liveRunning || discovery.busy || discovery.autoConnecting)
                Picker("Búfer Sony", selection: $discovery.bufferMilliseconds) {
                    Text("50 ms").tag(50)
                    Text("150 ms").tag(150)
                }
                .disabled(discovery.liveRunning || discovery.busy || discovery.autoConnecting)
                Button {
                    discovery.useAsMainCamera(model: model)
                } label: {
                    Text(verbatim: "Conectar Sony automáticamente")
                }
                .disabled(discovery.autoConnecting || discovery.busy || model.isLive || model.isRecording)
                Button {
                    if discovery.running {
                        discovery.stop()
                    } else {
                        discovery.start()
                    }
                } label: {
                    Text(verbatim: discovery.running ? "Detener búsqueda" : "Buscar cámaras USB")
                }
                ForEach(Array(discovery.names.enumerated()), id: \.offset) { _, name in
                    Text(verbatim: name)
                }
                Button {
                    discovery.openSession()
                } label: {
                    Text(verbatim: "Abrir conexión USB")
                }
                .disabled(discovery.names.count != 1 || discovery.busy || discovery.sessionOpen || discovery.autoConnecting)
                Button {
                    discovery.testCommunication()
                } label: {
                    Text(verbatim: "Probar comunicación")
                }
                .disabled(!discovery.sessionOpen || discovery.busy || discovery.liveRunning || discovery.autoConnecting)
                Button {
                    discovery.requestPreview()
                } label: {
                    Text(verbatim: discovery.nextPreviewStep)
                }
                .disabled(!discovery.sessionOpen || discovery.busy || discovery.liveRunning || discovery.autoConnecting)
                Button {
                    if discovery.liveRunning {
                        discovery.stopLive()
                    } else {
                        discovery.startLive()
                    }
                } label: {
                    Text(verbatim: discovery.liveRunning ? "Detener vídeo Sony" : "Iniciar vídeo Sony")
                }
                .disabled(discovery.autoConnecting || (!discovery.liveRunning && !discovery.canStartLive))
                Button {
                    if discovery.mainSceneId != nil {
                        discovery.restoreSceneCamera()
                    } else {
                        discovery.useAsMainCamera(model: model)
                    }
                } label: {
                    Text(verbatim: discovery.mainSceneId == nil
                         ? "Usar Sony como cámara principal"
                         : "Volver a cámara de la escena")
                }
                .disabled(model.isLive || model.isRecording || (discovery.mainSceneId == nil && (!discovery.liveRunning || discovery.autoConnecting)))
                if discovery.mainSceneId != nil {
                    Text(verbatim: "Fotogramas enviados a Moblin: \(discovery.mainFrames)")
                        .monospacedDigit()
                }
                if discovery.liveRunning {
                    Text(verbatim: "Objetivo actual: \(discovery.effectiveTargetFPS) FPS · \(discovery.adaptiveFPS ? "adaptativo" : "fijo")")
                        .monospacedDigit()
                }
                Text(verbatim: String(format: "FPS recibidos: %.1f · Fotogramas: %d", discovery.liveFPS, discovery.liveFrames))
                    .monospacedDigit()
                Text(verbatim: "Pausa máxima entre imágenes: \(discovery.longestGapMs) ms")
                    .font(.footnote)
                Text(verbatim: "Respuestas temporales sin imagen: \(discovery.temporaryMisses)")
                    .font(.footnote)
                Text(verbatim: String(format: "Procesamiento medio: %.1f ms", discovery.averageProcessingMs))
                    .font(.footnote)
                Text(verbatim: discovery.status)
                Text(verbatim: "Último diagnóstico: \(discovery.lastDiagnostic)")
                    .font(.footnote)
                if let preview = discovery.preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                }
            } footer: {
                Text(verbatim: "Diagnóstico V9: modo fijo inicial de 25 FPS y 50 ms (configuración V8 probada). Modo adaptativo experimental de 20 a 30 FPS, desactivado por defecto. La vista del menú se actualiza a 10 FPS; la cámara principal no tiene ese límite.")
            }
        }
        .navigationTitle(Text(verbatim: "Sony USB"))
        .onAppear {
            discovery.setPreviewVisible(true)
        }
        .onDisappear {
            discovery.setPreviewVisible(false)
            if discovery.mainSceneId == nil {
                discovery.stop()
            }
        }
    }
}
#endif
