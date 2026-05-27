//
//  RootTabView.swift
//  Scroll and Cook
//

import SwiftUI
import SwiftData

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var inbox: InboxWatcher
    @EnvironmentObject private var subscription: SubscriptionManager
    @EnvironmentObject private var language: LanguageManager
    @Query(sort: \Cookbook.updatedAt, order: .reverse) private var cookbooks: [Cookbook]

    @AppStorage(OnboardingFlags.hasSeenOnboarding) private var hasSeenOnboarding = false
    @State private var showOnboarding = false
    @State private var showSettings = false
    @State private var showPaywall = false

    var body: some View {
        Group {
            if !language.hasSelectedLanguage {
                LanguageSelectionView()
            } else if subscription.isLoading {
                ZStack {
                    Color(.systemGroupedBackground).ignoresSafeArea()
                    ProgressView(language.localized("common.checkingSubscription"))
                }
            } else {
                mainContent
            }
        }
        .onAppear {
            CookbookDefaults.ensureDefault(in: modelContext, locale: language.locale)
            syncPresentationState()
            if language.hasSelectedLanguage && !hasSeenOnboarding {
                showOnboarding = true
            }
        }
        .onChange(of: language.selectedLanguageCode) { _, _ in
            syncPresentationState()
        }
        .onChange(of: hasSeenOnboarding) { _, _ in syncPresentationState() }
        .onChange(of: subscription.hasAccess) { _, _ in syncPresentationState() }
        #if DEBUG
        .onChange(of: subscription.debugSkipPaywall) { _, _ in syncPresentationState() }
        #endif
        .onChange(of: subscription.isLoading) { _, _ in syncPresentationState() }
    }

    private func syncPresentationState() {
        if hasSeenOnboarding {
            showOnboarding = false
        }

        showPaywall = language.hasSelectedLanguage
            && hasSeenOnboarding
            && !subscription.isUnlocked
            && !subscription.isLoading
    }

    private var mainContent: some View {
        ZStack(alignment: .topTrailing) {
            TabView {
                CookbookListView(showSettings: $showSettings)
                    .tabItem {
                        Label(language.localized("tab.cookbooks"), systemImage: "book.closed")
                    }

                ImportView(showSettings: $showSettings)
                    .tabItem {
                        Label(language.localized("tab.add"), systemImage: "plus.circle")
                    }
            }

            FloatingInboxIndicator()
                .environmentObject(inbox)
                .padding(.top, 4)
                .padding(.trailing, 12)
                .allowsHitTesting(inbox.isProcessing || inbox.errorMessage != nil)
        }
        .sheet(item: $inbox.pendingPreview) { preview in
            NavigationStack {
                RecipeEditView(
                    mode: .importing(
                        preview.dto,
                        sourceURL: preview.sourceURL,
                        sourceType: preview.sourceType,
                        suggestedCookbook: cookbooks.first ?? CookbookDefaults.ensureDefault(in: modelContext, locale: language.locale),
                        preFetchedCoverImageData: preview.coverImageData
                    )
                )
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .interactiveDismissDisabled(false)
        }
        .onChange(of: inbox.pendingPreview?.id) { oldID, newID in
            if oldID != nil && newID == nil {
                inbox.acknowledgePreview()
            }
        }
        .sheet(isPresented: $showOnboarding) {
            OnboardingView()
                .environmentObject(language)
                .interactiveDismissDisabled(true)
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                SettingsView()
            }
            .environmentObject(subscription)
            .environmentObject(language)
        }
        .fullScreenCover(isPresented: $showPaywall) {
            PaywallView()
                .environmentObject(subscription)
                .environmentObject(language)
        }
    }
}

// MARK: - Floating Indicator

private struct FloatingInboxIndicator: View {
    @EnvironmentObject private var inbox: InboxWatcher
    @EnvironmentObject private var language: LanguageManager

    @State private var dragOffset: CGSize = .zero
    @State private var committedOffset: CGSize = .zero
    @State private var isExpanded: Bool = false

    var body: some View {
        Group {
            if inbox.isProcessing {
                loadingPill
            } else if inbox.errorMessage != nil {
                errorPill
            } else {
                EmptyView()
            }
        }
        .offset(
            x: committedOffset.width + dragOffset.width,
            y: committedOffset.height + dragOffset.height
        )
        .gesture(dragGesture)
        .animation(.snappy(duration: 0.25), value: inbox.isProcessing)
        .animation(.snappy(duration: 0.25), value: inbox.errorMessage)
        .animation(.snappy(duration: 0.25), value: isExpanded)
        .transition(.scale.combined(with: .opacity))
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                dragOffset = value.translation
            }
            .onEnded { value in
                committedOffset.width += value.translation.width
                committedOffset.height += value.translation.height
                dragOffset = .zero
            }
    }

    private var loadingPill: some View {
        Button {
            isExpanded.toggle()
        } label: {
            HStack(spacing: isExpanded ? 10 : 0) {
                CircularSpinner()
                    .frame(width: 22, height: 22)

                if isExpanded {
                    Text(inbox.statusMessage.isEmpty ? language.localized("import.extracting") : inbox.statusMessage)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.black)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    Button {
                        inbox.cancelCurrent()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.black.opacity(0.55))
                            .padding(6)
                            .background(Circle().fill(.black.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, isExpanded ? 12 : 9)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 3)
            )
            .overlay(Capsule().stroke(Color.black.opacity(0.07), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .onAppear { isExpanded = true }
        .onChange(of: inbox.statusMessage) { _, _ in isExpanded = true }
    }

    private var errorPill: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
                Text(language.localized("import.failed"))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.black)
                Spacer(minLength: 8)
                Button {
                    inbox.dismissError()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.black.opacity(0.55))
                        .padding(6)
                        .background(Circle().fill(.black.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            if let message = inbox.errorMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.black.opacity(0.7))
                    .lineLimit(4)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: 300, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.white)
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.black.opacity(0.07), lineWidth: 0.5)
        )
    }
}

private struct CircularSpinner: View {
    @State private var rotation: Double = 0

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.75)
            .stroke(Color.black, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            .rotationEffect(.degrees(rotation))
            .onAppear {
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) {
                    rotation = 360
                }
            }
    }
}

#Preview {
    RootTabView()
        .environmentObject(InboxWatcher())
        .environmentObject(SubscriptionManager())
        .environmentObject(LanguageManager())
        .modelContainer(PreviewData.container)
}
