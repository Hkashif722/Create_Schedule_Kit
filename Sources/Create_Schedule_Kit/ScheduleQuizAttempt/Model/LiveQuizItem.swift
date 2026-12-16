//
//  LiveQuizItem.swift
//  Create_Schedule_Kit
//

import Foundation

public struct LiveQuizItem: Identifiable, Equatable, Sendable {

    public enum Status: Equatable, Sendable {
        case locked
        case ready
        case inProgress
        case submitted
    }

    public let id: Int
    public let title: String
    public let subtitle: String
    public let status: Status
    public let scoreText: String?
    public let isChecking: Bool
}

// MARK: - Mapping
extension LiveQuizItem {

    init(slot: LearnerQuizSlot, isChecking: Bool = false) {
        id = slot.id
        title = slot.kind.learnerTitle
        subtitle = slot.subtitle
        scoreText = slot.scoreText
        self.isChecking = isChecking
        switch slot.card.status {
        case .ineligible: status = .locked
        case .notStarted: status = .ready
        case .inProgress: status = .inProgress
        case .submitted:  status = .submitted
        }
    }
}

// MARK: - Row Text
extension LearnerQuizSlot {

    var subtitle: String {
        switch card.status {
        case .ineligible(let reason):
            return reason
        case .notStarted:
            return "Start quiz"
        case .inProgress(let remaining):
            guard let remaining else { return "Resume quiz" }
            // window/timer ran out with the attempt still open. opening it just submits
            if remaining <= 0 { return "Time's up · Submit quiz" }
            return "Resume quiz · \(ScheduleQuizAttemptDataModel.Countdown.clockText(remaining)) left"
        case .submitted:
            return "View result"
        }
    }

    var scoreText: String? {
        guard case .submitted(let score?) = card.status else { return nil }
        return "\(score.percentage.marksText)%"
    }
}
