import PhotosUI
import SwiftUI
#if os(iOS) && !targetEnvironment(macCatalyst)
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
                    SonyUsbDiscoveryView()
                } label: {
                    Text(verbatim: "Sony USB (prueba)")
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
private final class SonyUsbDiscovery: NSObject, ObservableObject, @preconcurrency ICDeviceBrowserDelegate,
    @preconcurrency ICCameraDeviceDelegate
{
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
    private var sonyReady = false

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
        requestId = UUID()
        let camera = activeCamera
        activeCamera = nil
        busy = false
        sessionOpen = false
        sonyReady = false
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
        guard let camera = activeCamera, sessionOpen, !busy else {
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
        camera.requestSendPTPCommand(command, outData: nil) { [weak self] data, response, error in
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
        guard sessionOpen, !busy, activeCamera != nil else {
            return
        }
        let id = UUID()
        requestId = id
        busy = true
        preview = nil
        let steps: [(UInt16, [UInt32], String)] = [
            (0x9201, [1, 0, 0], "Sony conexión 1"),
            (0x9201, [2, 0, 0], "Sony conexión 2"),
            (0x9202, [300, 1], "Sony información"),
            (0x9201, [3, 0, 0], "Sony conexión 3"),
        ]
        runPreviewStep(sonyReady ? steps.count : 0, steps: steps, id: id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, self.requestId == id, self.busy else {
                return
            }
            self.releaseCamera()
            self.status = "Tiempo de espera agotado. Abre otra vez la conexión USB."
        }
    }

    private func runPreviewStep(_ index: Int, steps: [(UInt16, [UInt32], String)], id: UUID) {
        guard requestId == id, let camera = activeCamera, sessionOpen else {
            return
        }
        let isFrame = index == steps.count
        let step = isFrame ? (UInt16(0x1009), [UInt32(0xFFFFC002)], "Imagen Sony") : steps[index]
        status = "\(step.2)…"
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
        camera.requestSendPTPCommand(command, outData: nil) { [weak self] data, response, error in
            let failure = error?.localizedDescription
            DispatchQueue.main.async {
                guard let self, self.requestId == id else {
                    return
                }
                let bytes = Array(response.prefix(12))
                let code = bytes.count >= 8 ? UInt16(bytes[6]) | (UInt16(bytes[7]) << 8) : 0
                guard failure == nil, bytes.count >= 12, bytes[4] == 3, bytes[5] == 0, code == 0x2001 else {
                    self.busy = false
                    self.status = "\(step.2): \(failure ?? String(format: "PTP 0x%04X", code)); \(data.count) bytes."
                    return
                }
                if !isFrame {
                    if index + 1 == steps.count {
                        self.sonyReady = true
                    }
                    self.runPreviewStep(index + 1, steps: steps, id: id)
                    return
                }
                self.busy = false
                // The camera may prefix its JPEG with vendor-specific metadata.
                if let start = data.range(of: Data([0xFF, 0xD8, 0xFF])),
                   let end = data.range(of: Data([0xFF, 0xD9]), options: .backwards),
                   end.lowerBound > start.lowerBound,
                   let image = UIImage(data: data.subdata(in: start.lowerBound ..< end.upperBound))
                {
                    self.preview = image
                    self.status = "Imagen recibida: \(Int(image.size.width)) × \(Int(image.size.height)); \(data.count) bytes."
                } else {
                    self.status = "Datos recibidos: \(data.count) bytes. No se encontró una imagen JPEG válida."
                }
            }
        }
    }

    func deviceDidBecomeReady(withCompleteContentCatalog device: ICCameraDevice) {}
    func cameraDevice(_ camera: ICCameraDevice, didAdd items: [ICCameraItem]) {}
    func cameraDevice(_ camera: ICCameraDevice, didRemove items: [ICCameraItem]) {}
    func cameraDevice(_ camera: ICCameraDevice, didRenameItems items: [ICCameraItem]) {}
    func cameraDeviceDidChangeCapability(_ camera: ICCameraDevice) {}
    func cameraDeviceDidRemoveAccessRestriction(_ device: ICDevice) {}
    func cameraDeviceDidEnableAccessRestriction(_ device: ICDevice) {}
    func cameraDevice(_ camera: ICCameraDevice, didReceiveThumbnail thumbnail: CGImage?,
                      for item: ICCameraItem, error: (any Error)?) {}
    func cameraDevice(_ camera: ICCameraDevice, didReceiveMetadata metadata: [AnyHashable: Any]?,
                      for item: ICCameraItem, error: (any Error)?) {}
    func cameraDevice(_ camera: ICCameraDevice, didReceivePTPEvent eventData: Data) {}
}

private struct SonyUsbDiscoveryView: View {
    @StateObject private var discovery = SonyUsbDiscovery()

    var body: some View {
        Form {
            Section {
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
                .disabled(discovery.names.count != 1 || discovery.busy || discovery.sessionOpen)
                Button {
                    discovery.testCommunication()
                } label: {
                    Text(verbatim: "Probar comunicación")
                }
                .disabled(!discovery.sessionOpen || discovery.busy)
                Button {
                    discovery.requestPreview()
                } label: {
                    Text(verbatim: "Solicitar imagen Sony")
                }
                .disabled(!discovery.sessionOpen || discovery.busy)
                Text(verbatim: discovery.status)
                if let preview = discovery.preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                }
            } footer: {
                Text(verbatim: "Prueba de imagen USB. Conecta la Sony en modo PC remoto y vídeo. Solicita un fotograma de previsualización; no dispara ni graba.")
            }
        }
        .navigationTitle(Text(verbatim: "Sony USB"))
        .onDisappear {
            discovery.stop()
        }
    }
}
#endif
