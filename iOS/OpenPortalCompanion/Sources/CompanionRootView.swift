import Photos
import SwiftUI
import UniformTypeIdentifiers

struct CompanionRootView: View {
    @ObservedObject var model: CompanionModel
    @State private var importer = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                if model.needsPIN {
                    pinBar
                }
                PhotoGrid(model: model)
            }
            .navigationTitle("OpenPortal")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Files") { importer = true }
                }
            }
            .fileImporter(isPresented: $importer, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let url = urls.first {
                    let accessed = url.startAccessingSecurityScopedResource()
                    model.sendFile(url: url)
                    if accessed { url.stopAccessingSecurityScopedResource() }
                }
            }
            .onAppear { model.start() }
            .onDisappear { model.stop() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.status)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Picker("Mac", selection: $model.selectedMacID) {
                Text("Choose a Mac").tag(Optional<String>.none)
                ForEach(model.macs) { mac in
                    Text(mac.name).tag(Optional(mac.id))
                }
            }
            Text("Press and drag a photo to the left or right edge — the side your Mac sits on — to fling it through the Portal. Or tap a photo to send.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }

    private var pinBar: some View {
        HStack {
            TextField("4-digit PIN", text: $model.pin)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
            Button("Pair") { model.submitPIN() }
            Button("Wait for Mac") { model.approveWait() }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }
}

struct PhotoGrid: View {
    @ObservedObject var model: CompanionModel
    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 4)]

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(model.assets, id: \.localIdentifier) { asset in
                        PhotoCell(asset: asset)
                            .frame(height: 96)
                            .gesture(dragOrTap(asset: asset, width: proxy.size.width))
                    }
                }
                .padding(4)
            }
        }
    }

    private func dragOrTap(asset: PHAsset, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onEnded { value in
                let x = value.location.x
                let flung = abs(value.translation.width) > 40 || x < 28 || x > width - 28
                if flung || value.translation == .zero {
                    UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                    model.sendAsset(asset)
                }
            }
    }
}

struct PhotoCell: View {
    let asset: PHAsset
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black.opacity(0.08)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
        }
        .clipped()
        .onAppear(perform: load)
    }

    private func load() {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: CGSize(width: 192, height: 192),
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            self.image = image
        }
    }
}
