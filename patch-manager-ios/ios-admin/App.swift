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
    @State private var showNewKey = false
    @State private var newKeyLabel = ""
    @State private var newKeyDays = 30
    @State private var createdKey: String?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if token.isEmpty {
                    loginForm
                } else {
                    adminContent
                }
            }
            .navigationTitle("NEX Patches Admin")
            .toolbar {
                if !token.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { Task { await reload() } } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .disabled(isLoading)
                    }
                }
            }
            .task { if !token.isEmpty { await reload() } }
            .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
                Task { await importFile(result) }
            }
            .sheet(isPresented: $showNewKey) { newKeySheet }
            .alert("Administración", isPresented: Binding(
                get: { error != nil },
                set: { if !$0 { error = nil } }
            )) {
                Button("OK", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
            .alert("KEY creada", isPresented: Binding(
                get: { createdKey != nil },
                set: { if !$0 { createdKey = nil } }
            )) {
                Button("Copiar", role: .none) {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = createdKey
                    #endif
                    createdKey = nil
                }
                Button("Cerrar", role: .cancel) { createdKey = nil }
            } message: { Text(createdKey ?? "") }
        }
        .tint(.red)
    }

    private var loginForm: some View {
        Form {
            Section("Servidor") {
                TextField("URL del backend", text: $apiURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            Section("Administrador") {
                SecureField("PATCH_ADMIN_TOKEN", text: $token)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Conectar") { Task { await reload() } }
                    .disabled(token.isEmpty || isLoading)
            }
            Section {
                Text("El token administrativo solo se guarda en este dispositivo. No lo compartas ni lo incluyas en la app cliente.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var adminContent: some View {
        VStack {
            Picker("Sección", selection: $selectedTab) {
                Text("Patches").tag(0)
                Text("KEY").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            if isLoading { ProgressView().padding() }
            if selectedTab == 0 {
                patchList
            } else {
                keyList
            }
        }
    }

    private var patchList: some View {
        List {
            Section {
                Button { showFilePicker = true } label: {
                    Label("Publicar paquete desde Archivos", systemImage: "plus.circle.fill")
                }
            }
            Section("Catálogo") {
                ForEach(patches) { patch in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(patch.name).font(.headline)
                            Spacer()
                            Toggle("Visible", isOn: Binding(
                                get: { patch.enabled ?? true },
                                set: { value in Task { await setEnabled(patch, value) } }
                            ))
                            .labelsHidden()
                        }
                        Text("v\(patch.version) · \(patch.category) · \(patch.size_bytes) bytes")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var keyList: some View {
        List {
            Section {
                Button { showNewKey = true } label: {
                    Label("Crear KEY", systemImage: "key.fill")
                }
            }
            Section("Claves de acceso") {
                ForEach(keys) { key in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(key.label?.isEmpty == false ? key.label! : (key.key_preview ?? "KEY"))
                            Text(key.expires_at ?? "Sin fecha")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(key.revoked ? "Revocada" : "Activa")
                                .font(.caption2).foregroundStyle(key.revoked ? .red : .green)
                        }
                        Spacer()
                        Button(key.revoked ? "Activar" : "Revocar") {
                            Task { await revoke(key, value: !key.revoked) }
                        }
                        .font(.caption)
                    }
                }
            }
        }
    }

    private var newKeySheet: some View {
        NavigationStack {
            Form {
                TextField("Etiqueta (opcional)", text: $newKeyLabel)
                Stepper("Duración: \(newKeyDays) días", value: $newKeyDays, in: 1...3650)
            }
            .navigationTitle("Nueva KEY")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { showNewKey = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Crear") { Task { await createKey() } }
                }
            }
        }
        .presentationDetents([.medium])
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
            let record = try await PatchAPI.shared.createKey(label: newKeyLabel, days: newKeyDays, token: token)
            createdKey = record.key ?? "KEY creada. Revisa el panel."
            showNewKey = false
            newKeyLabel = ""
            await reload()
        } catch let caughtError { self.error = caughtError.localizedDescription }
    }

    @MainActor private func importFile(_ result: Result<[URL], Error>) async {
        do {
            guard let url = try result.get().first else { return }
            let allowed = url.startAccessingSecurityScopedResource()
            defer { if allowed { url.stopAccessingSecurityScopedResource() } }
            try await PatchAPI.shared.upload(
                name: url.deletingPathExtension().lastPathComponent,
                description: "",
                category: "Free Fire",
                route: "packages/\(url.lastPathComponent)",
                fileURL: url,
                token: token
            )
            await reload()
        } catch let caughtError { self.error = caughtError.localizedDescription }
    }
}
