# GitHub Pages für Scroll and Cook

Diese Anleitung richtet die kostenlose Support- und Datenschutz-Website ein.

## URLs nach dem Setup

| Zweck | URL |
|---|---|
| Support (App Store Connect) | `https://fabioriester.github.io/scroll-and-cook/` |
| Datenschutz (Paywall + App Store) | `https://fabioriester.github.io/scroll-and-cook/privacy.html` |

---

## Schritt 1: GitHub-Repository umbenennen oder neu anlegen

**Option A – Repo umbenennen (empfohlen):**

1. [github.com/fabioriester/chef-diary/settings](https://github.com/fabioriester/chef-diary/settings)
2. **Repository name** → `scroll-and-cook` → Rename
3. GitHub Pages bleibt aktiv (Ordner `/docs`)

**Option B – Neues Repo** mit Name `scroll-and-cook` anlegen und Code pushen.

---

## Schritt 2: Code pushen

```bash
cd "/Users/fabio/Desktop/WICHTIGES/Privat:Freizeit/Projekte/Vibecoding/Chef Diary/Chef Diary"

git add -A
git commit -m "Rename app to Scroll and Cook"
git push
```

Falls Remote nach Repo-Umbenennung angepasst werden muss:

```bash
git remote set-url origin https://github.com/fabioriester/scroll-and-cook.git
git push
```

---

## Schritt 3: GitHub Pages prüfen

Settings → Pages → Branch **`main`**, Ordner **`/docs`**

Test:
- [https://fabioriester.github.io/scroll-and-cook/](https://fabioriester.github.io/scroll-and-cook/)
- [https://fabioriester.github.io/scroll-and-cook/privacy.html](https://fabioriester.github.io/scroll-and-cook/privacy.html)

---

## App Store Connect

| Feld | Wert |
|---|---|
| **App-Name** | Scroll and Cook |
| **Bundle ID** | `com.sparetimeprojects.scrollandcook` |
| **SKU** | `scrollandcook` |
| **Support-URL** | `https://fabioriester.github.io/scroll-and-cook/` |
| **Privacy URL** | `https://fabioriester.github.io/scroll-and-cook/privacy.html` |
| **Abo-Produkt-ID** | `com.sparetimeprojects.scrollandcook.premium.yearly` |

---

## Optional: Eigene Domain

Unter **Pages → Custom domain** z. B. `scrollandcook.sparetimeprojects.de` verbinden.
