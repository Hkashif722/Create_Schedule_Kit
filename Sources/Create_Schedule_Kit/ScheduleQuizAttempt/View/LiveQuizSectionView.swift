//
//  LiveQuizSectionView.swift
//  Create_Schedule_Kit
//
//  Learner entry point: the "Live Quiz" block the host drops inline on a schedule card. Only
//  slots the manager created show up; Start / Resume / View result open full-screen on top.
//  Draws nothing until there's at least one row.
//

import SwiftUI
import SwiftfulRouting
import SwiftUIUtilities

struct LiveQuizSectionView<Content: View>: View {

    @StateObject private var viewModel: LearnerScheduleQuizViewModel
    @Environment(\.scenePhase) private var scenePhase
    private let content: (LearnerScheduleQuizViewModel) -> Content

    init(
        router: AnyRouter,
        scheduleID: Int,
        @ViewBuilder content: @escaping (LearnerScheduleQuizViewModel) -> Content
    ) {
        self.content = content
        _viewModel = StateObject(
            wrappedValue: LearnerScheduleQuizViewModel(router: router, scheduleID: scheduleID)
        )
    }

    var body: some View {
        // container stays even when empty, so onAppear still fires
        VStack(alignment: .leading, spacing: 0) {
            content(viewModel)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { viewModel.onAppear() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { viewModel.onBecameActive() }
        }
    }
}

// MARK: - Kit Rows
extension LiveQuizSectionView where Content == LiveQuizRowsView {

    init(router: AnyRouter, scheduleID: Int) {
        self.init(router: router, scheduleID: scheduleID) { viewModel in
            LiveQuizRowsView(slots: viewModel.slots, checkingKind: viewModel.checkingKind, onTap: viewModel.didTapSlot)
        }
    }
}

@available(iOS 17.0, *)
#Preview {
    @Previewable @Environment(\.router) var router
    LiveQuizSectionView(router: router, scheduleID: 4811)
        .padding()
}
