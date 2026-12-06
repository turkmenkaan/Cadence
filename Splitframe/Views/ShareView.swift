import Photos
import SwiftUI

struct ShareView: View {
    let activity: Activity
    let graphic: RenderedGraphic
    @State private var saveState: SaveState = .idle

    enum SaveState: Equatable {
        case idle, saving, saved, failed(String)
    }

    var body: some View {
        VStack(spacing: 18) {
            Image(uiImage: graphic.image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 400)
                .clipShape(.rect(cornerRadius: 14))
                .shadow(color: .black.opacity(0.5), radius: 20, y: 18)
                .accessibilityLabel("Your graphic for \(activity.name)")
                .padding(.horizontal, 32)
                .padding(.top, 8)

            Spacer(minLength: 0)

            VStack(spacing: 10) {
                ShareLink(
                    item: Image(uiImage: graphic.image),
                    preview: SharePreview(activity.name, image: Image(uiImage: graphic.image))
                ) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(PrimaryButtonStyle())

                Button(action: save) {
                    Label(saveTitle, systemImage: saveState == .saved ? "checkmark" : "arrow.down.to.line")
                }
                .buttonStyle(SurfaceButtonStyle())
                .disabled(saveState == .saving || saveState == .saved)

                if case .failed(let message) = saveState {
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.heart)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .background(Theme.ground)
        .navigationTitle("Share")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var saveTitle: String {
        switch saveState {
        case .saving: "Saving…"
        case .saved: "Saved to Photos"
        default: "Save to Photos"
        }
    }

    private func save() {
        saveState = .saving
        let image = graphic.image
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    saveState = .failed("Splitframe can't save to Photos. Allow it in Settings › Privacy › Photos.")
                }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { success, error in
                Task { @MainActor in
                    saveState = success ? .saved : .failed(error?.localizedDescription ?? "Couldn't save the graphic.")
                }
            }
        }
    }
}
