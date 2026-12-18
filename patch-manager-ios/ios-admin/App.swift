import SwiftUI
import UIKit
import UniformTypeIdentifiers

@main
struct PatchAdminApp: App {
    var body: some Scene { WindowGroup { AdminView() } }
}

struct AdminView: View {
    @AppStorage("patch.api.url") private var apiURL = "https://alfredios-production.up.railway.app"
    @AppStorage("patch.admin.token") private var token = ""
    @State private var patches: [PatchRecord] = []
    @State private var keys: [AccessKeyRecord] = []
    @State private var selectedTab = 0
    @State private var isLoading = false
    @State private var showFilePicker = false
    @State private var showUploadDetails = false
    @State private var selectedUploadURL: URL?
    @State private var uploadName = ""
    @State private var uploadDescription = ""
    @State private var uploadCategory = "Free Fire"
    @State private var uploadRoute = "FreeFire/"
    @State private var replacingPatchID: String?
    @State private var showNewKey = false
    @State private var newKeyLabel = ""
    @State private var keyDurationUnit = "Días"
    @State private var newKeyDays = 30
    @State private var newKeyHours = 1
    @State private var createdKey: String?
    @State private var error: String?

    private let red = Color(red: 1, green: 0.19, blue: 0.23)
    private let muted = Color(red: 0.62, green: 0.62, blue: 0.66)

    var body: some View {
        ZStack {
            Color(red: 0.025, green: 0.025, blue: 0.035).ignoresSafeArea()
            RadialGradient(colors: [red.opacity(0.15), .clear], center: .top, startRadius: 10, endRadius: 440).ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    header
                    if token.isEmpty { loginForm }
                    else {
                        statusCard
                        tabSelector
                        if selectedTab == 0 { patchList }
                        else { keyList }
                    }
                    Text("ALFRED IOS ADMIN  •  PANEL DE CONTROL")
                        .font(.system(size: 10, weight: .semibold, design: .rounded)).tracking(1.6)
                        .foregroundStyle(muted.opacity(0.65)).padding(.top, 8).padding(.bottom, 18)
                }
                .padding(.horizontal, 20).padding(.top, 54).padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .task { if !token.isEmpty { await reload() } }
        .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.data, .archive, .zip], allowsMultipleSelection: false) { result in
            Task { await selectFile(result) }
        }
        .sheet(isPresented: $showUploadDetails) { uploadDetailsSheet }
        .sheet(isPresented: $showNewKey) { newKeySheet }
        .alert("Administración", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
        .alert("KEY creada", isPresented: Binding(get: { createdKey != nil }, set: { if !$0 { createdKey = nil } })) {
            Button("Copiar") {
                UIPasteboard.general.string = createdKey
                createdKey = nil
            }
            Button("Cerrar", role: .cancel) { createdKey = nil }
        } message: { Text(createdKey ?? "") }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 0) {
                    Text("ALFRED").foregroundStyle(.white)
                    Text(" IOS").foregroundStyle(red)
                    Text("  ADMIN").font(.system(size: 15, weight: .black)).foregroundStyle(muted)
                }.font(.system(size: 34, weight: .black, design: .rounded)).italic()
                Text("CENTRO DE CONTROL").font(.system(size: 10, weight: .bold)).tracking(2.4).foregroundStyle(muted)
            }
            Spacer()
            if !token.isEmpty {
                Button { Task { await reload() } } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 17, weight: .semibold)).foregroundStyle(red)
                        .frame(width: 44, height: 44).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(red.opacity(0.35), lineWidth: 1))
                }.disabled(isLoading)
                Button { token = ""; patches = []; keys = [] } label: {
                    Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 16, weight: .semibold)).foregroundStyle(muted)
                        .frame(width: 44, height: 44).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }.padding(.bottom, 4)
    }

    private var statusCard: some View {
        HStack(spacing: 13) {
            iconTile("server.rack")
            VStack(alignment: .leading, spacing: 4) {
                Text("Panel administrativo").font(.system(size: 17, weight: .bold))
                Text("Control de paquetes y accesos").font(.system(size: 12)).foregroundStyle(muted)
            }
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(.green).frame(width: 7, height: 7)
                Text("Conectado").font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
            }.padding(.horizontal, 10).padding(.vertical, 8).background(Color.green.opacity(0.10), in: Capsule())
        }.adminCard()
    }

    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 13) {
                iconTile("lock.shield.fill")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Acceso administrador").font(.system(size: 20, weight: .bold))
                    Text("Ingresa tu token para continuar").font(.system(size: 13)).foregroundStyle(muted)
                }
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("SERVIDOR API").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(muted)
                TextField("URL del backend", text: $apiURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(14).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.12), lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("TOKEN DE ADMINISTRACIÓN").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(muted)
                SecureField("Introduce tu token", text: $token).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(14).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.12), lineWidth: 1))
            }
            Button { Task { await reload() } } label: {
                HStack {
                    if isLoading { ProgressView().tint(.white) }
                    else { Text("Conectar al panel"); Image(systemName: "arrow.right") }
                }
                .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 53)
                .background(LinearGradient(colors: [red, Color(red: 0.55, green: 0.04, blue: 0.09)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 15))
            }.disabled(token.isEmpty || isLoading)
            Text("El token administrativo se guarda únicamente en este dispositivo. No lo compartas.")
                .font(.system(size: 11)).foregroundStyle(muted)
        }.adminCard()
    }

    private var tabSelector: some View {
        HStack(spacing: 8) {
            adminTab("square.stack.3d.up", "Patches", index: 0)
            adminTab("key.fill", "KEY de acceso", index: 1)
        }.padding(6).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 17))
    }

    private func adminTab(_ symbol: String, _ title: String, index: Int) -> some View {
        Button { selectedTab = index } label: {
            Label(title, systemImage: symbol).font(.system(size: 13, weight: .bold))
                .foregroundStyle(selectedTab == index ? .white : muted)
                .frame(maxWidth: .infinity).frame(height: 43)
                .background(selectedTab == index ? red.opacity(0.85) : .clear, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var patchList: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading("Catálogo", subtitle: "Publica y administra tus paquetes", symbol: "square.stack.3d.up")
            Button { showFilePicker = true } label: {
                Label("Publicar paquete desde Archivos", systemImage: "plus.circle.fill")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(LinearGradient(colors: [red, Color(red: 0.55, green: 0.04, blue: 0.09)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 15))
            }
            if isLoading { ProgressView().tint(red).frame(maxWidth: .infinity).padding() }
            if patches.isEmpty && !isLoading {
                Text("No hay paquetes publicados todavía.").font(.system(size: 13)).foregroundStyle(muted).frame(maxWidth: .infinity, alignment: .leading).adminCard()
            }
            ForEach(patches) { patch in
                HStack(spacing: 12) {
                    iconTile("doc.zipper")
                    VStack(alignment: .leading, spacing: 5) {
                        Text(patch.name).font(.system(size: 14, weight: .bold)).lineLimit(2)
                        Text("v\(patch.version)  •  \(patch.category)").font(.system(size: 11)).foregroundStyle(muted)
                        Text("Ruta: \(patch.route)").font(.system(size: 10)).foregroundStyle(muted).lineLimit(2)
                        Text("\(ByteCountFormatter.string(fromByteCount: patch.size_bytes, countStyle: .file))")
                            .font(.system(size: 10)).foregroundStyle(muted)
                    }
                    Spacer(minLength: 4)
                    VStack(spacing: 8) {
                        Toggle("Visible", isOn: Binding(get: { patch.enabled ?? true }, set: { value in Task { await setEnabled(patch, value) } }))
                            .labelsHidden().tint(red).scaleEffect(0.88)
                        Menu {
                            Button { replacingPatchID = patch.id; showFilePicker = true } label: { Label("Subir actualización", systemImage: "arrow.up.doc") }
                            Button(role: .destructive) { Task { await deletePatch(patch) } } label: { Label("Eliminar", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle.fill").font(.system(size: 21)).foregroundStyle(muted) }
                    }
                }.adminCard(padding: 13)
            }
        }
    }

    private var keyList: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading("KEY de acceso", subtitle: "Crea y controla las claves de tus usuarios", symbol: "key.fill")
            Button { showNewKey = true } label: {
                Label("Crear nueva KEY", systemImage: "plus.circle.fill")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(LinearGradient(colors: [red, Color(red: 0.55, green: 0.04, blue: 0.09)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 15))
            }
            if keys.isEmpty && !isLoading {
                Text("No hay claves registradas.").font(.system(size: 13)).foregroundStyle(muted).frame(maxWidth: .infinity, alignment: .leading).adminCard()
            }
            ForEach(keys) { key in
                VStack(alignment: .leading, spacing: 11) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(key.label?.isEmpty == false ? key.label! : (key.key_preview ?? "KEY"))
                                .font(.system(size: 14, weight: .bold))
                            Text(key.expires_at ?? "Sin fecha de vencimiento").font(.system(size: 11)).foregroundStyle(muted)
                        }
                        Spacer()
                        Text(key.revoked ? "REVOCADA" : "ACTIVA")
                            .font(.system(size: 9, weight: .heavy)).tracking(0.8)
                            .foregroundStyle(key.revoked ? red : .green)
                            .padding(.horizontal, 9).padding(.vertical, 6)
                            .background((key.revoked ? red : Color.green).opacity(0.12), in: Capsule())
                    }
                    HStack(spacing: 8) {
                        Button(key.revoked ? "Reanudar" : "Pausar") { Task { await revoke(key, value: !key.revoked) } }
                            .font(.system(size: 11, weight: .bold)).foregroundStyle(key.revoked ? .green : red)
                            .padding(.horizontal, 11).padding(.vertical, 9).background((key.revoked ? Color.green : red).opacity(0.12), in: Capsule())
                        Button("Resetear") { Task { await reset(key) } }
                            .font(.system(size: 11, weight: .bold)).foregroundStyle(.white).padding(.horizontal, 11).padding(.vertical, 9).background(.white.opacity(0.08), in: Capsule())
                        Button(role: .destructive) { Task { await deleteKey(key) } } label: { Image(systemName: "trash").font(.system(size: 12, weight: .bold)).foregroundStyle(red).padding(10).background(red.opacity(0.12), in: Circle()) }
                    }
                }.adminCard(padding: 14)
            }
        }
    }

    private var newKeySheet: some View {
        NavigationStack {
            Form {
                TextField("Etiqueta (opcional)", text: $newKeyLabel)
                Picker("Unidad", selection: $keyDurationUnit) { Text("Días").tag("Días"); Text("Horas").tag("Horas") }
                    .pickerStyle(.segmented)
                if keyDurationUnit == "Días" {
                    Picker("Duración", selection: $newKeyDays) { ForEach([1,7,15,30], id: \.self) { Text("\($0) días").tag($0) } }
                } else {
                    Stepper("Duración: \(newKeyHours) horas", value: $newKeyHours, in: 1...87600)
                }
            }
            .navigationTitle("Nueva KEY")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { showNewKey = false } }
                ToolbarItem(placement: .confirmationAction) { Button("Crear") { Task { await createKey() } } }
            }
        }.presentationDetents([.medium])
    }

    private func iconTile(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(red)
            .frame(width: 47, height: 47).background(red.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(red.opacity(0.18), lineWidth: 1))
    }

    private func sectionHeading(_ title: String, subtitle: String, symbol: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol).font(.system(size: 21, weight: .semibold)).foregroundStyle(red).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 19, weight: .bold))
                Text(subtitle).font(.system(size: 12)).foregroundStyle(muted)
            }
            Spacer()
        }
    }

    @MainActor private func reload() async {
        guard !token.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            async let p = PatchAPI.shared.adminCatalog(token: token)
            async let k = PatchAPI.shared.adminKeys(token: token)
            patches = try await p
            keys = try await k
        } catch let caughtError { self.error = caughtError.localizedDescription }
    }

    @MainActor private func setEnabled(_ patch: PatchRecord, _ value: Bool) async {
        do {
            try await PatchAPI.shared.setEnabled(id: patch.id, enabled: value, token: token)
            await reload()
        } catch let caughtError { self.error = caughtError.localizedDescription }
    }

    @MainActor private func revoke(_ key: AccessKeyRecord, value: Bool) async {
        do {
            try await PatchAPI.shared.setKeyRevoked(id: key.id, revoked: value, token: token)
            await reload()
        } catch let caughtError { self.error = caughtError.localizedDescription }
    }

    @MainActor private func createKey() async {
        do {
            let record = try await PatchAPI.shared.createKey(label: newKeyLabel, days: keyDurationUnit == "Días" ? newKeyDays : nil, hours: keyDurationUnit == "Horas" ? newKeyHours : nil, token: token)
            createdKey = record.key ?? "KEY creada. Revisa el panel."
            showNewKey = false
            newKeyLabel = ""
            await reload()
        } catch let caughtError { self.error = caughtError.localizedDescription }
    }

    @MainActor private var uploadDetailsSheet: some View {
        NavigationStack {
            Form {
                Section("Archivo seleccionado") { Text(selectedUploadURL?.lastPathComponent ?? "Ningún archivo") }
                Section("Información del paquete") {
                    TextField("Nombre", text: $uploadName)
                    TextField("Descripción", text: $uploadDescription, axis: .vertical)
                    Picker("Juego", selection: $uploadCategory) {
                        Text("Free Fire").tag("Free Fire")
                        Text("Free Fire Max").tag("Free Fire Max")
                    }
                    TextField("Ruta de destino", text: $uploadRoute).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text("Ejemplo: FreeFire/archivo.dat. Usa una ruta relativa, sin / al inicio.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Publicar paquete")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { showUploadDetails = false; selectedUploadURL = nil } }
                ToolbarItem(placement: .confirmationAction) { Button("Subir") { Task { await performUpload() } }.disabled(selectedUploadURL == nil || uploadName.trimmingCharacters(in: .whitespaces).isEmpty || uploadRoute.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
        }.presentationDetents([.medium, .large])
    }

    @MainActor private func selectFile(_ result: Result<[URL], Error>) async {
        do {
            guard let url = try result.get().first else { return }
            selectedUploadURL = url
            if replacingPatchID == nil {
                uploadName = url.deletingPathExtension().lastPathComponent
                uploadRoute = "FreeFire/\(url.lastPathComponent)"
                showUploadDetails = true
            } else {
                let hasAccess = url.startAccessingSecurityScopedResource()
                defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
                try await PatchAPI.shared.replacePatchFile(id: replacingPatchID!, fileURL: url, token: token)
                replacingPatchID = nil
                await reload()
                error = "Archivo actualizado correctamente."
            }
        } catch let caughtError { replacingPatchID = nil; self.error = caughtError.localizedDescription }
    }

    @MainActor private func performUpload() async {
        guard let url = selectedUploadURL else { return }
        isLoading = true
        defer { isLoading = false }
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        do {
            try await PatchAPI.shared.upload(name: uploadName, description: uploadDescription, category: uploadCategory, route: uploadRoute, fileURL: url, token: token)
            showUploadDetails = false
            selectedUploadURL = nil
            uploadDescription = ""
            await reload()
            error = "Paquete publicado correctamente."
        } catch let caughtError { self.error = caughtError.localizedDescription }
    }

    @MainActor private func deletePatch(_ patch: PatchRecord) async {
        do { try await PatchAPI.shared.delete(id: patch.id, token: token); await reload() }
        catch let caughtError { self.error = caughtError.localizedDescription }
    }

    @MainActor private func reset(_ key: AccessKeyRecord) async {
        do {
            let refreshed = try await PatchAPI.shared.resetKey(id: key.id, token: token)
            createdKey = refreshed.key ?? "KEY renovada."
            await reload()
        } catch let caughtError { self.error = caughtError.localizedDescription }
    }

    @MainActor private func deleteKey(_ key: AccessKeyRecord) async {
        do { try await PatchAPI.shared.deleteKey(id: key.id, token: token); await reload() }
        catch let caughtError { self.error = caughtError.localizedDescription }
    }
}

private extension View {
    func adminCard(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .background(LinearGradient(colors: [Color(red: 0.095, green: 0.085, blue: 0.095), Color(red: 0.055, green: 0.055, blue: 0.065)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.09), lineWidth: 1))
    }
}
