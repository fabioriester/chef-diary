//
//  OnboardingView.swift
//  Scroll and Cook
//

import SwiftUI

struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var language: LanguageManager
    @AppStorage(OnboardingFlags.hasSeenOnboarding) private var hasSeenOnboarding = false

    @State private var selection: Int = 0

    private let mandatoryPages: Set<Int> = [1]

    private var pages: [OnboardingPage] {
        [
            .init(
                symbol: "book.closed.fill",
                tint: .indigo,
                title: language.localized("onboarding.welcome.title"),
                lead: language.localized("onboarding.welcome.lead"),
                bullets: [
                    .init(icon: "sparkles", text: language.localized("onboarding.welcome.b1")),
                    .init(icon: "lock.fill", text: language.localized("onboarding.welcome.b2")),
                    .init(icon: "square.and.arrow.up", text: language.localized("onboarding.welcome.b3"))
                ],
                callout: nil
            ),
            .init(
                symbol: "creditcard.fill",
                tint: .orange,
                title: language.localized("onboarding.costs.title"),
                lead: language.localized("onboarding.costs.lead"),
                bullets: [
                    .init(icon: "gift.fill", text: language.localized("onboarding.costs.b1")),
                    .init(icon: "brain.head.profile", text: language.localized("onboarding.costs.b2")),
                    .init(icon: "play.rectangle", text: language.localized("onboarding.costs.b3")),
                    .init(icon: "person.crop.circle.badge.exclamationmark", text: language.localized("onboarding.costs.b4"))
                ],
                callout: language.localized("onboarding.costs.callout")
            ),
            .init(
                symbol: "plus.circle.fill",
                tint: .blue,
                title: language.localized("onboarding.import.title"),
                lead: language.localized("onboarding.import.lead"),
                bullets: [
                    .init(icon: "doc.text", text: language.localized("onboarding.import.b1")),
                    .init(icon: "photo.on.rectangle.angled", text: language.localized("onboarding.import.b2")),
                    .init(icon: "doc.richtext", text: language.localized("onboarding.import.b3")),
                    .init(icon: "camera.fill", text: language.localized("onboarding.import.b4")),
                    .init(icon: "mic.fill", text: language.localized("onboarding.import.b5"))
                ],
                callout: nil
            ),
            .init(
                symbol: "square.and.arrow.down.on.square.fill",
                tint: .pink,
                title: language.localized("onboarding.share.title"),
                lead: language.localized("onboarding.share.lead"),
                bullets: [
                    .init(icon: "square.and.arrow.up", text: language.localized("onboarding.share.b1")),
                    .init(icon: "bolt.fill", text: language.localized("onboarding.share.b2")),
                    .init(icon: "circle.dotted", text: language.localized("onboarding.share.b3"))
                ],
                callout: nil
            ),
            .init(
                symbol: "books.vertical.fill",
                tint: .green,
                title: language.localized("onboarding.books.title"),
                lead: language.localized("onboarding.books.lead"),
                bullets: [
                    .init(icon: "book.closed", text: language.localized("onboarding.books.b1")),
                    .init(icon: "magnifyingglass", text: language.localized("onboarding.books.b2")),
                    .init(icon: "mic.circle", text: language.localized("onboarding.books.b3")),
                    .init(icon: "crop", text: language.localized("onboarding.books.b4"))
                ],
                callout: nil
            ),
            .init(
                symbol: "checkmark.seal.fill",
                tint: .accentColor,
                title: language.localized("onboarding.ready.title"),
                lead: language.localized("onboarding.ready.lead"),
                bullets: [
                    .init(icon: "gift.fill", text: language.localized("onboarding.ready.b1")),
                    .init(icon: "key.fill", text: language.localized("onboarding.ready.b2")),
                    .init(icon: "play.rectangle", text: language.localized("onboarding.ready.b3")),
                    .init(icon: "questionmark.circle", text: language.localized("onboarding.ready.b4"))
                ],
                callout: nil
            )
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabView(selection: $selection) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { idx, page in
                        OnboardingPageView(page: page)
                            .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))

                bottomBar
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !mandatoryPages.contains(selection) && selection < pages.count - 1 {
                        Button(language.localized("common.skip")) { finish() }
                            .tint(.secondary)
                    }
                }
            }
            .navigationTitle(language.localized("common.tour"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                if selection > 0 {
                    Button {
                        withAnimation { selection -= 1 }
                    } label: {
                        Label(language.localized("common.back"), systemImage: "chevron.left")
                            .font(.callout.weight(.medium))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Color(.tertiarySystemBackground)))
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    if selection < pages.count - 1 {
                        withAnimation { selection += 1 }
                    } else {
                        finish()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(selection == pages.count - 1
                             ? language.localized("common.getStarted")
                             : language.localized("common.continue"))
                        if selection < pages.count - 1 {
                            Image(systemName: "chevron.right")
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                        }
                    }
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.accentColor))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .padding(.top, 8)
        }
        .background(.thinMaterial)
    }

    private func finish() {
        hasSeenOnboarding = true
        dismiss()
    }
}

struct OnboardingPage {
    struct Bullet: Identifiable {
        let id = UUID()
        let icon: String
        let text: String
    }

    let symbol: String
    let tint: Color
    let title: String
    let lead: String
    let bullets: [Bullet]
    let callout: String?
}

private struct OnboardingPageView: View {
    @EnvironmentObject private var language: LanguageManager
    let page: OnboardingPage

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ZStack {
                    Circle()
                        .fill(page.tint.opacity(0.18))
                        .frame(width: 130, height: 130)
                    Image(systemName: page.symbol)
                        .font(.system(size: 60, weight: .semibold))
                        .foregroundStyle(page.tint)
                        .symbolEffect(.bounce, options: .nonRepeating)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 10) {
                    Text(page.title)
                        .font(.title2.weight(.bold))
                    Text(page.lead)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(page.bullets) { bullet in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: bullet.icon)
                                .frame(width: 28, height: 28)
                                .foregroundStyle(page.tint)
                                .padding(8)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(page.tint.opacity(0.12))
                                )
                            Text(bullet.text)
                                .font(.callout)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }

                if let callout = page.callout {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(language.localized("common.responsibility"), systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                        Text(callout)
                            .font(.footnote)
                            .foregroundStyle(.primary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.orange.opacity(0.12))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.orange.opacity(0.4), lineWidth: 0.5)
                    )
                }

                Spacer(minLength: 60)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
    }
}

enum OnboardingFlags {
    static let hasSeenOnboarding = "scrollandcook.onboarding.completed.v1"
}

#Preview {
    OnboardingView()
        .environmentObject(LanguageManager())
}
