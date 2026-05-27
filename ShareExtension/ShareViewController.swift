//
//  ShareViewController.swift
//  ShareExtension
//
//  „Headless" Share-Extension: greift die Anhänge ab, legt sie in die
//  App-Group-Inbox und öffnet sofort die Haupt-App per URL-Scheme. KEINE
//  sichtbare Zwischenseite – die View ist komplett transparent, der Nutzer
//  sieht nur kurz das Share-Sheet zugehen und ist direkt in der App.
//

import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {

    private var hasStarted = false

    override func loadView() {
        super.loadView()
        // Komplett transparent – kein Card, kein Dimming, kein leerer
        // weißer Bildschirm. Sieht aus, als würde die Extension gar nicht
        // erst aufgehen.
        view = UIView()
        view.backgroundColor = .clear
        view.isOpaque = false
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // So früh wie möglich starten – noch bevor die Extension-Animation
        // fertig ist.
        guard !hasStarted else { return }
        hasStarted = true
        Task { await processAttachments() }
    }

    // MARK: - Pipeline

    @MainActor
    private func processAttachments() async {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []

        // Pro Share-Aktion genau EIN Inbox-Item – Safari & Co. liefern oft
        // URL + PlainText + Vorschaubild als separate Provider; ohne Break
        // würden daraus 2–3 JSON-Dateien und damit doppelte API-Läufe.
        for item in items {
            for provider in item.attachments ?? [] {
                if await handleMovie(provider) { await finish(handled: true); return }
                if await handleURL(provider)   { await finish(handled: true); return }
                if await handleImage(provider) { await finish(handled: true); return }
                if await handleText(provider)  { await finish(handled: true); return }
            }
        }

        if let item = items.first,
           let text = item.attributedContentText?.string,
           !text.isEmpty {
            captureTextOrURL(text)
            await finish(handled: true)
            return
        }

        await finish(handled: false)
    }

    /// Drei-Stufen-Strategie zum Öffnen der Haupt-App:
    ///   1. `extensionContext?.open(_:completionHandler:)` – offizielle API
    ///   2. Walk durch die Responder-Chain bis `UIApplication`, dort
    ///      `openURL:` per Selector
    ///   3. Falls auch das fehlschlägt: nur `completeRequest()` – die Items
    ///      sind sicher in der App-Group-Inbox und werden beim manuellen
    ///      Öffnen geholt.
    @MainActor
    private func finish(handled: Bool) async {
        guard handled, let url = URL(string: "scrollandcook://import") else {
            extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            return
        }

        // 1) Offizieller Weg
        let officialOK = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            extensionContext?.open(url) { success in
                cont.resume(returning: success)
            }
        }
        if officialOK {
            extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            return
        }

        // 2) Responder-Chain
        NSLog("[ScrollAndCook ShareExt] extensionContext.open returnte false – versuche Responder-Chain.")
        if openViaResponderChain(url: url) {
            extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            return
        }

        // 3) Aufgeben
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    /// Letzter Ausweg: durch die Responder-Chain bis zur (versteckten)
    /// UIApplication laufen und die MODERNE 3-Arg-API
    /// `openURL:options:completionHandler:` per Method-IMP-Lookup aufrufen.
    ///
    /// Hintergrund: ab iOS 18 verweigert das System den alten `openURL:` mit
    /// einem `BUG IN CLIENT OF UIKIT` und gibt zwangsweise `false` zurück.
    /// Die neue Signatur hat 3 Parameter, was `perform()` nicht abdeckt –
    /// deshalb der Umweg über `method(for:)` + `@convention(c)` Cast.
    @MainActor
    private func openViaResponderChain(url: URL) -> Bool {
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        typealias OpenURLMethod = @convention(c) (
            NSObject,
            Selector,
            URL,
            NSDictionary,
            @escaping (Bool) -> Void
        ) -> Void

        var responder: UIResponder? = self
        while responder != nil {
            if let application = responder as? UIApplication,
               application.responds(to: selector) {
                let imp = application.method(for: selector)
                let method = unsafeBitCast(imp, to: OpenURLMethod.self)
                method(application, selector, url, [:], { success in
                    NSLog("[ScrollAndCook ShareExt] Responder-Chain open: %@",
                          success ? "OK" : "FAILED")
                })
                return true
            }
            responder = responder?.next
        }
        return false
    }

    // MARK: - Handlers

    private func handleURL(_ provider: NSItemProvider) async -> Bool {
        let type = UTType.url.identifier
        guard provider.hasItemConformingToTypeIdentifier(type) else { return false }
        do {
            let loaded = try await provider.loadItem(forTypeIdentifier: type, options: nil)
            let urlString: String? = {
                if let url = loaded as? URL { return url.absoluteString }
                if let str = loaded as? String, URL(string: str) != nil { return str }
                return nil
            }()
            guard let urlString else { return false }
            try PendingImportInbox.append(
                PendingImportItem(kind: .url, url: urlString)
            )
            return true
        } catch {
            NSLog("ShareExtension: URL load failed – %@", error.localizedDescription)
            return false
        }
    }

    private func handleText(_ provider: NSItemProvider) async -> Bool {
        let type = UTType.plainText.identifier
        guard provider.hasItemConformingToTypeIdentifier(type) else { return false }
        do {
            let loaded = try await provider.loadItem(forTypeIdentifier: type, options: nil)
            let text: String? = {
                if let s = loaded as? String { return s }
                if let s = loaded as? NSString { return s as String }
                return nil
            }()
            guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return false
            }
            captureTextOrURL(raw)
            return true
        } catch {
            NSLog("ShareExtension: Text load failed – %@", error.localizedDescription)
            return false
        }
    }

    private func handleImage(_ provider: NSItemProvider) async -> Bool {
        let type = UTType.image.identifier
        guard provider.hasItemConformingToTypeIdentifier(type) else { return false }
        do {
            let loaded = try await provider.loadItem(forTypeIdentifier: type, options: nil)
            var savedFilename: String?
            var originalName: String?

            if let url = loaded as? URL {
                originalName = url.lastPathComponent
                savedFilename = try PendingImportInbox.saveMediaFromURL(url)
            } else if let image = loaded as? UIImage,
                      let data = image.jpegData(compressionQuality: 0.9) {
                savedFilename = try PendingImportInbox.saveMediaFromData(
                    data,
                    suggestedExtension: "jpg"
                )
            } else if let data = loaded as? Data {
                savedFilename = try PendingImportInbox.saveMediaFromData(
                    data,
                    suggestedExtension: "jpg"
                )
            }

            guard let filename = savedFilename else { return false }
            try PendingImportInbox.append(
                PendingImportItem(
                    kind: .image,
                    mediaFilename: filename,
                    originalFilename: originalName
                )
            )
            return true
        } catch {
            NSLog("ShareExtension: Image load failed – %@", error.localizedDescription)
            return false
        }
    }

    private func handleMovie(_ provider: NSItemProvider) async -> Bool {
        let type = UTType.movie.identifier
        guard provider.hasItemConformingToTypeIdentifier(type) else { return false }
        do {
            let loaded = try await provider.loadItem(forTypeIdentifier: type, options: nil)
            guard let url = loaded as? URL else { return false }
            let filename = try PendingImportInbox.saveMediaFromURL(url)
            try PendingImportInbox.append(
                PendingImportItem(
                    kind: .video,
                    mediaFilename: filename,
                    originalFilename: url.lastPathComponent
                )
            )
            return true
        } catch {
            NSLog("ShareExtension: Movie load failed – %@", error.localizedDescription)
            return false
        }
    }

    // MARK: - Helpers

    /// Wenn der Text selbst eine URL ist → als URL speichern.
    /// Wenn nicht, mit NSDataDetector versuchen, eine URL aus dem Text
    /// zu extrahieren (Pinterest schickt z. B. oft „Caption … https://pin.it/…").
    /// Sonst als reiner Text speichern.
    private func captureTextOrURL(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           scheme.hasPrefix("http") {
            try? PendingImportInbox.append(
                PendingImportItem(kind: .url, url: trimmed)
            )
            return
        }

        if let extracted = Self.firstHTTPURL(in: trimmed) {
            try? PendingImportInbox.append(
                PendingImportItem(
                    kind: .url,
                    url: extracted.absoluteString,
                    text: trimmed
                )
            )
            return
        }

        try? PendingImportInbox.append(
            PendingImportItem(kind: .text, text: trimmed)
        )
    }

    private static func firstHTTPURL(in text: String) -> URL? {
        let detector = try? NSDataDetector(
            types: NSTextCheckingResult.CheckingType.link.rawValue
        )
        guard let detector else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        let matches = detector.matches(in: text, options: [], range: range)
        for match in matches {
            if let url = match.url, url.scheme?.lowercased().hasPrefix("http") == true {
                return url
            }
        }
        return nil
    }
}
