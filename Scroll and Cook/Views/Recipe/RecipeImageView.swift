//
//  RecipeImageView.swift
//  Scroll and Cook
//
//  Universelle Bildansicht für Rezepte & Kochbücher. Akzeptiert sowohl eine
//  Remote-URL als auch einen relativen Pfad im Documents-Ordner. Wenn kein
//  Bild gesetzt ist (oder das Laden scheitert), wird ein deterministisches,
//  warm-getöntes Default-Cover gezeichnet – nie wieder ein leerer Kasten
//  mit grauem Symbol.
//
//  Wichtig: die View setzt selbst `.clipped()`, damit `scaledToFill` nicht
//  über ihren Frame hinaus zeichnen kann (sonst „explodieren" Karten in
//  einem LazyVGrid).
//

import SwiftUI

struct RecipeImageView: View {
    let path: String?
    var placeholderTitle: String = ""
    var placeholderSymbol: String = "fork.knife"

    init(
        path: String?,
        placeholderTitle: String = "",
        placeholderSymbol: String = "fork.knife"
    ) {
        self.path = path
        self.placeholderTitle = placeholderTitle
        self.placeholderSymbol = placeholderSymbol
    }

    /// Convenience-Init für den vorherigen Aufrufstil `RecipeImageView(path: "...")`.
    init(path: String) {
        self.init(path: Optional(path), placeholderTitle: "", placeholderSymbol: "fork.knife")
    }

    var body: some View {
        GeometryReader { geo in
            content
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
    }

    @ViewBuilder
    private var content: some View {
        if let url = remoteURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .empty:
                    ZStack {
                        placeholder
                        ProgressView()
                            .tint(.white)
                    }
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                case .failure:
                    placeholder
                @unknown default:
                    placeholder
                }
            }
        } else if let localImage {
            Image(uiImage: localImage)
                .resizable()
                .scaledToFill()
        } else {
            placeholder
        }
    }

    private var remoteURL: URL? {
        guard let path,
              let url = URL(string: path),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }
        return url
    }

    private var localImage: UIImage? {
        guard let path, !path.isEmpty else { return nil }
        return ImageStorage.loadImage(at: path)
    }

    private var placeholder: some View {
        PlaceholderImage.Cover(
            title: placeholderTitle,
            symbol: placeholderSymbol
        )
    }
}
