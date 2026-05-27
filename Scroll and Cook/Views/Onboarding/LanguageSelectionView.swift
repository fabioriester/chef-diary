//
//  LanguageSelectionView.swift
//  Scroll and Cook
//

import SwiftUI

struct LanguageSelectionView: View {
    @EnvironmentObject private var language: LanguageManager

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Image(systemName: "globe")
                        .font(.system(size: 52))
                        .foregroundStyle(.indigo)

                    Text(language.localized("language.chooseTitle"))
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)

                    Text(language.localized("language.chooseSubtitle"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)

                VStack(spacing: 10) {
                    ForEach(AppLanguage.allCases) { option in
                        Button {
                            language.select(option)
                        } label: {
                            HStack {
                                Text(option.nativeName)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled(true)
    }
}

#Preview {
    LanguageSelectionView()
        .environmentObject(LanguageManager())
}
