import SwiftUI

/// Photos already kept with a note (adding them was taken out of Fallow): see them small,
/// remove one, open one. Shown only for notes that have photos.
struct NotePhotosSection: View {
    @Binding var photos: [String]?
    @State private var showing: String?

    private var ids: [String] { photos ?? [] }

    var body: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(ids, id: \.self) { id in
                        NotePhoto(id: id)
                            .frame(width: 84, height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .onTapGesture { showing = id }
                            .accessibilityAddTraits(.isButton)
                            .overlay(alignment: .topTrailing) {
                                Button {
                                    withAnimation {
                                        let left = ids.filter { $0 != id }
                                        photos = left.isEmpty ? nil : left
                                    }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .black.opacity(0.55))
                                        .font(.title3)
                                        .padding(3)
                                        // The circle stays small; the finger gets 44 points.
                                        .frame(width: 44, height: 44, alignment: .topTrailing)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("Remove photo"))
                            }
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("Photos")
        }
        .fullScreenCover(item: Binding(get: { showing.map(PhotoID.init) }, set: { showing = $0?.id })) { photo in
            PhotoViewer(id: photo.id)
        }
    }
}

private struct PhotoID: Identifiable {
    let id: String
}

/// One photo from the vault, filled to its frame. A soft placeholder while it opens,
/// or when the photo is not on this iPhone (a note brought from a .fallow file).
struct NotePhoto: View {
    @Environment(Vault.self) private var vault
    let id: String
    var fit: ContentMode = .fill
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Theme.card
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fit)
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(Theme.sage)
            }
        }
        .task(id: id) {
            image = vault.photo(id).flatMap(UIImage.init(data:))
        }
        .accessibilityLabel(Text("Photo"))
    }
}

/// A photo full screen.
struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let id: String

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            NotePhoto(id: id, fit: .fit)
                .background(Color.black)
                .ignoresSafeArea()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(.black.opacity(0.4), in: Circle())
            }
            .padding()
            .accessibilityLabel(Text("Close"))
        }
    }
}
