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
    @State private var selectedTab = 0

    private var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private let red = Color(red: 1, green: 0.19, blue: 0.23)
    private let muted = Color(red: 0.62, green: 0.62, blue: 0.66)

    var body: some View {
        ZStack {
            Color(red: 0.025, green: 0.025, blue: 0.035).ignoresSafeArea()
            RadialGradient(colors: [red.opacity(0.16), .clear], center: .top, startRadius: 10, endRadius: 430)
                .ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    header
                    serverCard
                    if savedKey.isEmpty {
                        accessCard
                    } else {
                        if selectedTab == 0 { homeSection }
                        if selectedTab == 1 || selectedTab == 2 { packageSection }
                        if selectedTab == 3 { settingsSection }
                    }
                    Text("ALFRED IOS  •  GESTIÓN SEGURA DE PAQUETES")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(1.8).foregroundStyle(muted.opacity(0.65))
                        .padding(.top, 8).padding(.bottom, 18)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !savedKey.isEmpty { bottomBar }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .task { if !savedKey.isEmpty { await loadCatalog() } }
        .alert("NEX Patches", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }

    private var header: some View {
        VStack(spacing: 5) {
            HStack {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                    .frame(width: 42, height: 42).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
                    .opacity(0)
                Spacer()
                VStack(spacing: 1) {
                    HStack(spacing: 0) {
                        Text("ALFRED").foregroundStyle(.white)
                        Text(" IOS").foregroundStyle(red)
                    }
                    .font(.system(size: 39, weight: .black, design: .rounded)).italic()
                    Text("I O S  M A N A G E R").font(.system(size: 10, weight: .bold)).tracking(5).foregroundStyle(.white.opacity(0.78))
                }
                Spacer()
                Button { selectedTab = 3 } label: {
                    Image(systemName: "gearshape").font(.system(size: 18, weight: .medium)).foregroundStyle(red)
                        .frame(width: 42, height: 42).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(red.opacity(0.45), lineWidth: 1))
                }
            }
            Text("GESTIÓN Y DESCARGA DE PAQUETES").font(.system(size: 11, weight: .medium)).tracking(1.3).foregroundStyle(muted)
        }
        .padding(.bottom, 4)
    }

    private var serverCard: some View {
        HStack(spacing: 14) {
            iconTile("server.rack")
            VStack(alignment: .leading, spacing: 4) {
                Text("Servidor").font(.system(size: 18, weight: .bold))
                Text("Conexión con ALFRED IOS").font(.system(size: 13)).foregroundStyle(muted)
            }
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(.green).frame(width: 7, height: 7)
                Text("En línea").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.green)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.green.opacity(0.10), in: Capsule())
            .overlay(Capsule().stroke(Color.green.opacity(0.22), lineWidth: 1))
        }
        .nexCard()
    }

    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 13) {
                iconTile("key.fill")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Acceso").font(.system(size: 20, weight: .bold))
                    Text("Ingresa tu KEY para validar el acceso").font(.system(size: 13)).foregroundStyle(muted)
                }
            }
            HStack(spacing: 10) {
                Image(systemName: "key").foregroundStyle(red)
                SecureField("Ingresa tu KEY", text: $keyInput)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
            }
            .padding(.horizontal, 15).frame(height: 54)
            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.13), lineWidth: 1))
            Button { Task { await validateKey() } } label: {
                HStack(spacing: 10) {
                    if isLoading { ProgressView().tint(.white) }
                    else { Text("Verificar KEY"); Image(systemName: "arrow.right") }
                }
                .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(LinearGradient(colors: [red, Color(red: 0.55, green: 0.04, blue: 0.09)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(.white.opacity(0.16), lineWidth: 1))
            }
            .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
        }
        .nexCard()
    }

    private var homeSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("Inicio", subtitle: "Elige tu versión de Free Fire", symbol: "house.fill")
            gameCard(title: "Free Fire", subtitle: "Archivos y actualizaciones", symbol: "flame.fill", count: patches.filter { $0.category == "Free Fire" }.count, tab: 1)
            gameCard(title: "Free Fire MAX", subtitle: "Paquetes de la versión MAX", symbol: "bolt.fill", count: patches.filter { $0.category == "Free Fire Max" }.count, tab: 2)
            VStack(alignment: .leading, spacing: 8) {
                Label("Descargas en este dispositivo", systemImage: "arrow.down.to.line").font(.system(size: 14, weight: .bold))
                Text("\(downloadedIDs.count) archivos guardados localmente").font(.system(size: 12)).foregroundStyle(muted)
            }.nexCard()
        }
    }

    private func gameCard(title: String, subtitle: String, symbol: String, count: Int, tab: Int) -> some View {
        Button { selectedTab = tab } label: {
            HStack(spacing: 14) {
                iconTile(symbol)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(muted)
                    Text("\(count) paquetes disponibles").font(.system(size: 10, weight: .semibold)).foregroundStyle(red)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(red)
            }.nexCard()
        }.buttonStyle(.plain)
    }

    private var filteredPatches: [PatchRecord] {
        let category = selectedTab == 1 ? "Free Fire" : "Free Fire Max"
        return patches.filter { $0.category == category }
    }

    private var packageSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle(selectedTab == 1 ? "Free Fire" : "Free Fire MAX", subtitle: "Descarga los archivos publicados para este juego", symbol: "square.stack.3d.up")
            if isLoading && patches.isEmpty { ProgressView().tint(red).frame(maxWidth: .infinity).padding(28) }
            if filteredPatches.isEmpty && !isLoading {
                VStack(spacing: 8) {
                    Image(systemName: "shippingbox").font(.system(size: 28)).foregroundStyle(red)
                    Text("Sin paquetes publicados").font(.system(size: 15, weight: .semibold))
                    Text("Vuelve a actualizar el catálogo más tarde.").font(.system(size: 12)).foregroundStyle(muted)
                }.frame(maxWidth: .infinity).nexCard()
            }
            ForEach(filteredPatches) { patch in
                HStack(spacing: 13) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13).fill(red.opacity(0.13)).frame(width: 48, height: 52)
                        Image(systemName: "doc.zipper").font(.system(size: 23, weight: .medium)).foregroundStyle(red)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(patch.name).font(.system(size: 14, weight: .bold)).lineLimit(2)
                        Text("\(patch.category)  •  \(ByteCountFormatter.string(fromByteCount: patch.size_bytes, countStyle: .file))")
                            .font(.system(size: 11)).foregroundStyle(muted)
                        if downloadedIDs.contains(patch.id) {
                            Label("Guardado en este dispositivo", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 10, weight: .medium)).foregroundStyle(.green)
                        }
                    }
                    Spacer(minLength: 4)
                    if downloadedIDs.contains(patch.id) {
                        Button(role: .destructive) { remove(patch) } label: {
                            Image(systemName: "trash").font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(red).frame(width: 38, height: 38).background(red.opacity(0.10), in: Circle())
                        }
                    } else {
                        Button { Task { await download(patch) } } label: {
                            if busyID == patch.id { ProgressView().tint(.white) }
                            else { Image(systemName: "arrow.down").font(.system(size: 15, weight: .bold)) }
                        }
                        .foregroundStyle(.white).frame(width: 38, height: 38)
                        .background(red, in: Circle()).disabled(busyID != nil)
                    }
                }
                .nexCard(padding: 13)
            }
            Button { Task { await loadCatalog() } } label: {
                Label("Actualizar catálogo", systemImage: "arrow.clockwise")
                    .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(LinearGradient(colors: [red, Color(red: 0.55, green: 0.04, blue: 0.09)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private var downloadsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Descargas", subtitle: "Archivos guardados en este dispositivo", symbol: "arrow.down.to.line")
            if downloadedIDs.isEmpty {
                Text("Todavía no has descargado paquetes.").font(.system(size: 14)).foregroundStyle(muted).frame(maxWidth: .infinity, alignment: .leading).nexCard()
            } else {
                ForEach(patches.filter { downloadedIDs.contains($0.id) }) { patch in
                    HStack {
                        Image(systemName: "doc.zipper").foregroundStyle(red)
                        Text(patch.name).font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }.nexCard(padding: 14)
                }
            }
        }
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Ajustes", subtitle: "Configuración de tu aplicación", symbol: "gearshape")
            VStack(alignment: .leading, spacing: 8) {
                Text("Servidor API").font(.system(size: 13, weight: .semibold))
                TextField("URL del servidor", text: $apiURL).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    .font(.system(size: 13)).padding(13).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                Text("Los paquetes se guardan en el almacenamiento privado de NEX Patches.").font(.system(size: 11)).foregroundStyle(muted)
            }.nexCard()
            Button(role: .destructive) { savedKey = ""; patches = []; downloadedIDs = []; selectedTab = 0 } label: {
                Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(red).frame(maxWidth: .infinity).padding(15)
                    .background(red.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            tabButton("house.fill", title: "Inicio", index: 0)
            tabButton("flame.fill", title: "Free Fire", index: 1)
            tabButton("bolt.fill", title: "FF MAX", index: 2)
            tabButton("gearshape", title: "Ajustes", index: 3)
        }
        .padding(7).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 23))
        .overlay(RoundedRectangle(cornerRadius: 23).stroke(.white.opacity(0.10), lineWidth: 1))
        .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 6)
        .background(Color.black.opacity(0.88))
    }

    private func tabButton(_ symbol: String, title: String, index: Int) -> some View {
        Button { selectedTab = index } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(selectedTab == index ? red : muted)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(selectedTab == index ? red.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func iconTile(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 21, weight: .semibold)).foregroundStyle(red)
            .frame(width: 48, height: 48).background(red.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(red.opacity(0.18), lineWidth: 1))
    }

    private func sectionTitle(_ title: String, subtitle: String, symbol: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol).font(.system(size: 21, weight: .semibold)).foregroundStyle(red).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 19, weight: .bold))
                Text(subtitle).font(.system(size: 12)).foregroundStyle(muted)
            }
            Spacer()
        }.padding(.vertical, 2)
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
        do { patches = try await PatchAPI.shared.catalog(key: savedKey) }
        catch {
            message = error.localizedDescription
            if error.localizedDescription.contains("403") || error.localizedDescription.contains("401") { savedKey = "" }
        }
    }

    @MainActor private func download(_ patch: PatchRecord) async {
        busyID = patch.id
        defer { busyID = nil }
        do {
            let url = try await PatchAPI.shared.downloadURL(id: patch.id, key: savedKey)
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) == true, !data.isEmpty else {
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
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            downloadedIDs.remove(patch.id)
        } catch { message = error.localizedDescription }
    }
}

private extension View {
    func nexCard(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .background(LinearGradient(colors: [Color(red: 0.095, green: 0.085, blue: 0.095), Color(red: 0.055, green: 0.055, blue: 0.065)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.09), lineWidth: 1))
    }
}
