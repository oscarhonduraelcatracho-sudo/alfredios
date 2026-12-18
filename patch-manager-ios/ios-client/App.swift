import SwiftUI

@main
struct PatchClientApp: App {
    var body: some Scene { WindowGroup { ClientView() } }
}

struct ClientView: View {
    @AppStorage("patch.customer.key") private var savedKey = ""
    @AppStorage("patch.api.url") private var apiURL = "https://alfredios-production.up.railway.app"
    @State private var keyInput = ""
    @State private var patches: [PatchRecord] = []
    @State private var busyID: String?
    @State private var message: String?
    @State private var isLoading = false
    @State private var downloadedIDs: Set<String> = []

    private var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var body: some View {
        NavigationStack {
            Group {
                if savedKey.isEmpty {
                    accessForm
                } else {
                    catalog
                }
            }
            .navigationTitle("NEX Patches")
            .toolbar {
                if !savedKey.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Salir") { savedKey = ""; patches = [] }
                    }
                }
            }
            .task { if !savedKey.isEmpty { await loadCatalog() } }
            .alert("NEX Patches", isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button("OK", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
        .tint(.red)
    }

    private var accessForm: some View {
        Form {
            Section("Servidor") {
                TextField("URL del servidor API", text: $apiURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
            }
            Section("Acceso") {
                SecureField("Introduce tu KEY", text: $keyInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                Button {
                    Task { await validateKey() }
                } label: {
                    if isLoading { ProgressView() }
                    else { Label("Verificar KEY", systemImage: "key.fill") }
                }
                .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
            }
            Section {
                Text("Los paquetes se guardan en el almacenamiento privado de NEX Patches. No se modifican archivos de otras aplicaciones.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var catalog: some View {
        List {
            Section("Paquetes disponibles") {
                if patches.isEmpty && !isLoading {
                    VStack(spacing: 8) {
                        Image(systemName: "shippingbox")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary)
                        Text("Sin paquetes")
                            .font(.headline)
                        Text("Todavía no hay paquetes publicados.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
                ForEach(patches) { patch in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(patch.name).font(.headline)
                            Text("v\(patch.version) · \(patch.category)")
                                .font(.caption).foregroundStyle(.secondary)
                            if downloadedIDs.contains(patch.id) {
                                Label("Guardado en este dispositivo", systemImage: "checkmark.circle.fill")
                                    .font(.caption2).foregroundStyle(.green)
                            }
                        }
                        Spacer()
                        if downloadedIDs.contains(patch.id) {
                            Button(role: .destructive) { remove(patch) } label: {
                                Image(systemName: "trash")
                            }
                        } else {
                            Button {
                                Task { await download(patch) }
                            } label: {
                                if busyID == patch.id { ProgressView() }
                                else { Image(systemName: "icloud.and.arrow.down") }
                            }
                            .disabled(busyID != nil)
                        }
                    }
                }
            }
            Section {
                Button("Actualizar catálogo") { Task { await loadCatalog() } }
            }
        }
        .overlay {
            if isLoading { ProgressView() }
        }
    }

    @MainActor private func validateKey() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let key = keyInput.trimmingCharacters(in: .whitespacesAndNewlines)
            let result = try await PatchAPI.shared.validateKey(key)
            guard result.valid else { throw PatchAPIError.server("KEY inválida o vencida.") }
            savedKey = key
            await loadCatalog()
        } catch { message = error.localizedDescription }
    }

    @MainActor private func loadCatalog() async {
        guard !savedKey.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            patches = try await PatchAPI.shared.catalog(key: savedKey)
        } catch {
            message = error.localizedDescription
            if error.localizedDescription.contains("403") || error.localizedDescription.contains("401") {
                savedKey = ""
            }
        }
    }

    @MainActor private func download(_ patch: PatchRecord) async {
        busyID = patch.id
        defer { busyID = nil }
        do {
            let url = try await PatchAPI.shared.downloadURL(id: patch.id, key: savedKey)
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) == true,
                  !data.isEmpty else {
                throw PatchAPIError.server("No se pudo descargar el archivo.")
            }
            let name = URL(fileURLWithPath: patch.original_filename).lastPathComponent
            let destination = documents.appendingPathComponent("\(patch.id)-\(name.isEmpty ? "package.bin" : name)")
            try data.write(to: destination, options: .atomic)
            downloadedIDs.insert(patch.id)
            message = "Paquete guardado en Archivos, dentro de NEX Patches."
        } catch { message = error.localizedDescription }
    }

    private func remove(_ patch: PatchRecord) {
        do {
            let name = URL(fileURLWithPath: patch.original_filename).lastPathComponent
            let destination = documents.appendingPathComponent("\(patch.id)-\(name)")
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            downloadedIDs.remove(patch.id)
        } catch { message = error.localizedDescription }
    }
}
