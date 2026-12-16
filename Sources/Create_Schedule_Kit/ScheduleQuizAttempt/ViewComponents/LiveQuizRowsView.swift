//
//  LiveQuizRowsView.swift
//  Create_Schedule_Kit
//

import SwiftUI

struct LiveQuizRowsView: View {

    let slots: [LearnerQuizSlot]
    let checkingKind: ScheduleQuizDataModel.QuizKind?
    let onTap: (LearnerQuizSlot) -> Void

    var body: some View {
        if !slots.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Live Quiz")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(slots) { slot in
                    LiveQuizRowView(slot: slot, isChecking: checkingKind == slot.kind) {
                        onTap(slot)
                    }
                }
            }
            .padding(.top, 12)
        }
    }
}

#Preview {
    LiveQuizRowsView(
        slots: [.init(kind: .pre, card: .init(
            quizId: 1, quizTypeId: 1, title: "Pre check", instructions: nil, totalQuestions: 5, totalMarks: 10,
            passPercentage: 60, durationMinutes: 15, isEligible: true, ineligibleReason: nil, state: .notStarted,
            attemptId: nil, attemptsRemaining: 1, remainingSeconds: nil, score: nil
        ))],
        checkingKind: nil,
        onTap: { _ in }
    )
    .padding()
}
