# GitHub Pages für Chef Diary

Diese Anleitung richtet die kostenlose Support- und Datenschutz-Website ein.

## URLs nach dem Setup

| Zweck | URL |
|---|---|
| Support (App Store Connect) | `https://DEIN-USERNAME.github.io/chef-diary/` |
| Datenschutz (Paywall + App Store) | `https://DEIN-USERNAME.github.io/chef-diary/privacy.html` |

Ersetze `DEIN-USERNAME` durch deinen GitHub-Benutzernamen.

---

## Schritt 1: GitHub-Repository anlegen

1. Öffne [github.com/new](https://github.com/new)
2. **Repository name:** `chef-diary` (klein, mit Bindestrich – wichtig für die URL)
3. **Public** wählen (Pages ist für Public-Repos kostenlos)
4. **NICHT** „Add a README“ ankreuzen (Projekt existiert schon lokal)
5. Auf **Create repository** klicken

---

## Schritt 2: Projekt mit GitHub verbinden & hochladen

Im Terminal (Pfad anpassen falls nötig):

```bash
cd "/Users/fabio/Desktop/WICHTIGES/Privat:Freizeit/Projekte/Vibecoding/Chef Diary/Chef Diary"

# Remote setzen – DEIN-USERNAME ersetzen!
git remote add origin https://github.com/DEIN-USERNAME/chef-diary.git

git add docs/ Chef\ Diary/Services/SubscriptionProducts.swift GITHUB_PAGES.md
git commit -m "Add GitHub Pages site for support and privacy policy"

git push -u origin main
```

Falls `git remote add` fehlschlägt (Remote existiert schon):

```bash
git remote set-url origin https://github.com/DEIN-USERNAME/chef-diary.git
git push -u origin main
```

---

## Schritt 3: GitHub Pages aktivieren

1. Auf GitHub: Repository **chef-diary** öffnen
2. **Settings** → links **Pages**
3. Unter **Build and deployment**:
   - **Source:** Deploy from a branch
   - **Branch:** `main`
   - **Folder:** `/docs`
4. **Save** klicken
5. Nach 1–3 Minuten steht oben die grüne URL, z. B.  
   `https://dein-username.github.io/chef-diary/`

---

## Schritt 4: URL in der App eintragen

In `Chef Diary/Services/SubscriptionProducts.swift` die Zeile anpassen:

```swift
private static let pagesBase = "https://DEIN-USERNAME.github.io/chef-diary"
```

Neu bauen und testen: Paywall → „Datenschutz“ sollte die Seite öffnen.

---

## Schritt 5: App Store Connect

Diese URLs eintragen:

- **Support-URL:** `https://DEIN-USERNAME.github.io/chef-diary/`
- **Privacy Policy URL:** `https://DEIN-USERNAME.github.io/chef-diary/privacy.html`

---

## Inhalt anpassen

| Datei | Inhalt |
|---|---|
| `docs/index.html` | Support, FAQ, Kontakt |
| `docs/privacy.html` | Datenschutzerklärung (DE + EN) |
| `docs/assets/style.css` | Layout |

Nach Änderungen:

```bash
git add docs/
git commit -m "Update support pages"
git push
```

GitHub Pages aktualisiert sich automatisch (meist innerhalb einer Minute).

---

## Prüfen

- [ ] `https://DEIN-USERNAME.github.io/chef-diary/` lädt im Browser
- [ ] `https://DEIN-USERNAME.github.io/chef-diary/privacy.html` lädt
- [ ] Links in der App (Paywall) funktionieren auf dem iPhone
- [ ] URLs in App Store Connect eingetragen

---

## Optional: Eigene Domain

Später kannst du unter **Pages → Custom domain** z. B. `chefdiary.sparetimeprojects.de` verbinden.
Dann auch `pagesBase` in der App anpassen.
