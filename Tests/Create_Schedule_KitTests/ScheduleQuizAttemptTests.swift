//
//  ScheduleQuizAttemptTests.swift
//  Create_Schedule_KitTests
//
//  Learner quiz (`ILTScheduleQuizAttempt`): routes, bodies, DTO decoding against the spec's
//  shapes, card states, the answer sheet's save bookkeeping, the countdown, error mapping and
//  the one-at-a-time save queue.
//

import Foundation
import NetworkService
import AssessmentKit
import Testing
@testable import Create_Schedule_Kit

@Suite struct ScheduleQuizAttemptTests {

    typealias DM = ScheduleQuizAttemptDataModel

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    private func encodeToObject<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    private func question(_ id: Int, sort: Int = 1, multiple: Bool = false, selected: [Int] = []) -> DM.PlayerQuestion {
        DM.PlayerQuestion(
            attemptQuestionId: id, sortOrder: sort, questionText: "Q\(id)",
            optionType: multiple ? .multiple : .single, marks: 1,
            isAnswered: !selected.isEmpty, selectedOptionIds: selected,
            options: [.init(id: id * 10 + 1, optionText: "A"), .init(id: id * 10 + 2, optionText: "B"),
                      .init(id: id * 10 + 3, optionText: "C")]
        )
    }

    // MARK: - Routes

    @Test func routesMatchTheLearnerController() {
        #expect(DM.GetQuizCardsRequest(scheduleID: 482).path == "/api/v1/ILTScheduleQuizAttempt/Schedule/482")
        #expect(DM.GetQuizCardsRequest(scheduleID: 482).method == .get)
        #expect(DM.StartAttemptRequest(quizID: 31).path == "/api/v1/ILTScheduleQuizAttempt/Quiz/31/Start")
        #expect(DM.StartAttemptRequest(quizID: 31).method == .post)
        #expect(DM.SaveAnswerRequest(attemptID: 7).path == "/api/v1/ILTScheduleQuizAttempt/7/Answer")
        #expect(DM.SaveAnswerRequest(attemptID: 7).method == .post)
        #expect(DM.SubmitAttemptRequest(attemptID: 7).path == "/api/v1/ILTScheduleQuizAttempt/7/Submit")
        #expect(DM.SubmitAttemptRequest(attemptID: 7).method == .post)
        #expect(DM.GetResultRequest(attemptID: 7).path == "/api/v1/ILTScheduleQuizAttempt/7/Result")
        #expect(DM.GetResultRequest(attemptID: 7).method == .get)
    }

    @Test func answerBodySendsTheFullTickedSet() throws {
        let body = try encodeToObject(DM.AnswerPayload(attemptQuestionId: 901, optionIds: [3, 5]))
        #expect(body["attemptQuestionId"] as? Int == 901)
        #expect(body["optionIds"] as? [Int] == [3, 5])

        let cleared = try encodeToObject(DM.AnswerPayload(attemptQuestionId: 901, optionIds: []))
        #expect(cleared["optionIds"] as? [Int] == [])
    }

    @Test func submitBodyCarriesTheIdempotencyKey() throws {
        let body = try encodeToObject(DM.SubmitPayload(idempotencyKey: "3f1c"))
        #expect(body.keys.sorted() == ["idempotencyKey"])
        #expect(body["idempotencyKey"] as? String == "3f1c")
    }

    // MARK: - Cards

    private let cardsJSON = """
    {
      "scheduleId": 482,
      "preQuiz": {
        "quizId": 31, "quizTypeId": 1, "quizType": "PreQuiz", "title": "Fire safety — Pre quiz",
        "instructions": null, "totalQuestions": 10, "totalMarks": 14.00, "passPercentage": 60.00,
        "durationMinutes": 15, "isEligible": true, "ineligibleReason": null, "state": "InProgress",
        "attemptId": 77, "attemptsRemaining": 1, "remainingSeconds": 540, "score": null
      },
      "postQuiz": null
    }
    """

    @Test func cardsDecodeAndNullSlotsDisappear() throws {
        let cards = try decode(DM.ScheduleQuizCards.self, cardsJSON)
        let pre = try #require(cards.preQuiz)
        #expect(pre.quizId == 31)
        #expect(pre.totalMarks == 14)
        #expect(pre.passPercentage == 60)
        #expect(pre.state == .inProgress)
        #expect(pre.attemptId == 77)
        #expect(cards.postQuiz == nil)

        let slots = cards.slots
        #expect(slots.map(\.kind) == [.pre])
    }

    @Test func slotsKeepPreBeforePost() throws {
        let json = """
        {"preQuiz": {"quizId": 1, "state": "NotStarted", "isEligible": true},
         "postQuiz": {"quizId": 2, "state": "Submitted", "isEligible": true}}
        """
        let slots = try decode(DM.ScheduleQuizCards.self, json).slots
        #expect(slots.map(\.kind) == [.pre, .post])
        #expect(slots.map(\.card.quizId) == [1, 2])
    }

    @Test func anUnknownStateReadsAsNotStarted() throws {
        let card = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "Archived", "isEligible": true}"#)
        #expect(card.state == .notStarted)
    }

    @Test func onlyANotStartedCardIsLocked() throws {
        let card = try decode(DM.QuizCard.self, """
        {"quizId": 1, "state": "NotStarted", "isEligible": false,
         "ineligibleReason": "Attendance must be marked Completed."}
        """)
        #expect(card.status == .ineligible(reason: "Attendance must be marked Completed."))

        let blank = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "NotStarted", "isEligible": false, "ineligibleReason": "  "}"#)
        #expect(blank.status == .ineligible(reason: "You can't take this quiz right now."))

        // web keeps Resume for an open attempt whatever the flag says
        let open = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "InProgress", "isEligible": false, "remainingSeconds": 30}"#)
        #expect(open.status == .inProgress(remainingSeconds: 30))
    }

    /// Time-window reasons from the server go on the row word for word, and are what the player
    /// shows when Start answers 403 NoAccess.
    @Test func windowReasonsLockTheCardVerbatim() throws {
        let reasons = [
            "The pre quiz opens at 17 Nov 2026, 05:00 PM.",
            "The pre quiz closed at 17 Nov 2026, 05:15 PM. It is open only for the first 15 minutes of the session.",
            "The post quiz opens at 17 Nov 2026, 06:00 PM.",
        ]
        for reason in reasons {
            let card = try decode(DM.QuizCard.self, """
            {"quizId": 1, "state": "NotStarted", "isEligible": false, "ineligibleReason": "  \(reason) "}
            """)
            #expect(card.status == .ineligible(reason: reason))
            #expect(card.windowReason == reason)
        }

        let blank = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "NotStarted", "isEligible": false, "ineligibleReason": " "}"#)
        #expect(blank.windowReason == nil)
        let eligible = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "NotStarted", "isEligible": true, "ineligibleReason": "x"}"#)
        #expect(eligible.windowReason == nil)
        // taken quiz is flagged ineligible too, but that's a result, not a window
        let taken = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "Submitted", "isEligible": false, "ineligibleReason": "You have already taken this quiz."}"#)
        #expect(taken.windowReason == nil)
    }

    /// Live UAT SC9927: a 30-min pre quiz started at 20:06 got 837 s, capped at `availableUntil`.
    @Test func windowCloseIsDecodedButNeverParsed() throws {
        let pre = try decode(DM.QuizCard.self, """
        {"quizId": 1, "state": "NotStarted", "isEligible": true, "durationMinutes": 30,
         "availableFrom": "2026-11-17T20:05:00", "availableUntil": "2026-11-17T20:20:00"}
        """)
        #expect(pre.availableUntil == "2026-11-17T20:20:00")
        let post = try decode(DM.QuizCard.self, #"{"quizId": 2, "state": "NotStarted", "isEligible": true, "availableUntil": null}"#)
        #expect(post.availableUntil == nil)
    }

    /// Row loaded 10:05, tapped 10:20: the fresh card decides, not the stale one.
    @Test func startTapFollowsTheFreshCard() throws {
        let closed = try decode(DM.QuizCard.self, """
        {"quizId": 1, "state": "NotStarted", "isEligible": false,
         "ineligibleReason": "The pre quiz closed at 17 Nov 2026 10:15 AM. It was available only for the first 15 minutes of the session."}
        """)
        #expect(DM.StartRecheck(fresh: closed)
                == .closed(reason: "The pre quiz closed at 17 Nov 2026 10:15 AM. It was available only for the first 15 minutes of the session."))

        let open = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "NotStarted", "isEligible": true}"#)
        #expect(DM.StartRecheck(fresh: open) == .confirm)

        let startedElsewhere = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "InProgress", "isEligible": true, "remainingSeconds": 120}"#)
        #expect(DM.StartRecheck(fresh: startedElsewhere) == .resume)

        let doneElsewhere = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "Submitted", "isEligible": false, "attemptId": 9}"#)
        #expect(DM.StartRecheck(fresh: doneElsewhere) == .result)

        #expect(DM.StartRecheck(fresh: nil) == .gone)
    }

    /// Attempt left open past the window comes back with 0 seconds: submit-only.
    @Test func anAttemptPastTheWindowHasNoTimeLeft() throws {
        let card = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "InProgress", "isEligible": false, "attemptId": 5, "remainingSeconds": 0}"#)
        #expect(card.status == .inProgress(remainingSeconds: 0))

        let start = try decode(DM.StartResponse.self, """
        {"attemptId": 5, "remainingSeconds": 0, "isResumed": true,
         "questions": [{"attemptQuestionId": 1, "sortOrder": 1, "questionText": "Q", "optionType": "SingleSelection",
                        "options": [{"id": 1, "optionText": "a"}]}]}
        """)
        #expect(start.remainingSeconds == 0)
        var countdown = DM.Countdown()
        countdown.reset(remainingSeconds: start.remainingSeconds ?? -1)
        #expect(countdown.secondsLeft() == 0)
    }

    /// Live UAT `GET ILTScheduleQuizAttempt/Schedule/4811`: a taken quiz comes back ineligible.
    @Test func aTakenQuizStillOffersItsResult() throws {
        let cards = try decode(DM.ScheduleQuizCards.self, """
        {"scheduleId":4811,"preQuiz":{"quizId":108,"quizTypeId":1,"quizType":"PreQuiz",
         "title":"9080_vilt testing course — pre check","instructions":"Answer every question before the session starts.",
         "totalQuestions":7,"totalMarks":44.00,"passPercentage":40.00,"durationMinutes":5,"isEligible":false,
         "ineligibleReason":"You have already taken this quiz.","state":"Submitted","attemptId":83,"attemptsRemaining":0,
         "remainingSeconds":null,"score":{"totalMarks":44.00,"obtainedMarks":0.00,"percentage":0.00,"isPassed":false,
         "correctCount":0,"wrongCount":0,"unansweredCount":7}},"postQuiz":null}
        """)
        #expect(cards.slots.map(\.kind) == [.pre])
        let card = try #require(cards.preQuiz)
        guard case .submitted(let score?) = card.status else {
            Issue.record("expected a submitted card with a score, got \(card.status)")
            return
        }
        #expect(score.unansweredCount == 7)
        #expect(card.attemptId == 83)
    }

    @Test func cardStatusFollowsTheAttemptState() throws {
        let inProgress = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "InProgress", "isEligible": true, "remainingSeconds": 90}"#)
        #expect(inProgress.status == .inProgress(remainingSeconds: 90))

        let hidden = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "Submitted", "isEligible": true, "score": null}"#)
        #expect(hidden.status == .submitted(score: nil))

        let scored = try decode(DM.QuizCard.self, """
        {"quizId": 1, "state": "Submitted", "isEligible": true,
         "score": {"totalMarks": 10, "obtainedMarks": 6, "percentage": 60, "isPassed": true,
                   "correctCount": 3, "wrongCount": 2, "unansweredCount": 0}}
        """)
        guard case .submitted(let score?) = scored.status else {
            Issue.record("expected a submitted card with a score")
            return
        }
        #expect(score.obtainedMarks == 6)
        #expect(score.isPassed == true)
    }

    @Test func untimedAndNoPassMarkRenderAsDashes() throws {
        let card = try decode(DM.QuizCard.self, #"{"quizId": 1, "state": "NotStarted", "isEligible": true}"#)
        #expect(card.passText == "—")
        #expect(card.durationText == "Untimed")
    }

    // MARK: - Start

    private let startJSON = """
    {
      "attemptId": 77, "quizId": 31, "quizTypeId": 1, "quizType": "PreQuiz", "title": "Pre",
      "instructions": null, "totalQuestions": 3, "totalMarks": 3, "durationMinutes": 10,
      "remainingSeconds": 412, "isResumed": true, "resumeAttemptQuestionId": 902,
      "questions": [
        {"attemptQuestionId": 903, "sortOrder": 3, "questionText": "Third", "optionType": "MultipleSelection",
         "marks": 1.00, "isAnswered": false, "selectedOptionIds": [], "options": [{"id": 1, "optionText": "a", "optionMediaFile": null}]},
        {"attemptQuestionId": 901, "sortOrder": 1, "questionText": "First", "optionType": "SingleSelection",
         "marks": 2.00, "isAnswered": true, "selectedOptionIds": [11], "options": [{"id": 11, "optionText": "x"}, {"id": 12, "optionText": "y"}]},
        {"attemptQuestionId": 902, "sortOrder": 2, "questionText": "Second", "optionType": "SingleSelection",
         "marks": 1.00, "isAnswered": false, "selectedOptionIds": [], "options": [{"id": 21, "optionText": "p"}]}
      ]
    }
    """

    @Test func startSortsQuestionsAndResumesAtTheServerPointer() throws {
        let start = try decode(DM.StartResponse.self, startJSON)
        #expect(start.questions.map(\.attemptQuestionId) == [901, 902, 903])
        #expect(start.startIndex == 1)
        #expect(start.remainingSeconds == 412)
        #expect(start.questions[2].isMultiple)
        #expect(start.questions[0].marks == 2)
    }

    @Test func anUnknownResumePointerOpensAtTheTop() throws {
        let json = startJSON.replacingOccurrences(of: "\"resumeAttemptQuestionId\": 902", with: "\"resumeAttemptQuestionId\": 5")
        #expect(try decode(DM.StartResponse.self, json).startIndex == 0)
    }

    @Test func resumedTicksArePreSelected() throws {
        let start = try decode(DM.StartResponse.self, startJSON)
        let sheet = DM.AnswerSheet(questions: start.questions)
        #expect(sheet.selected(901) == [11])
        #expect(sheet.answeredCount(in: start.questions) == 1)
        // Pre-ticked from the server, so nothing to save until it changes.
        #expect(!sheet.needsSave(901))
    }

    // MARK: - Answer sheet

    @Test func singleSelectionReplacesAndKeepsOnRetap() {
        let q = question(1)
        var sheet = DM.AnswerSheet(questions: [q])
        sheet.toggle(optionID: 11, in: q)
        sheet.toggle(optionID: 12, in: q)
        #expect(sheet.selected(1) == [12])
        sheet.toggle(optionID: 12, in: q)
        #expect(sheet.selected(1) == [12])
    }

    @Test func multipleSelectionToggles() {
        let q = question(2, multiple: true)
        var sheet = DM.AnswerSheet(questions: [q])
        sheet.toggle(optionID: 21, in: q)
        sheet.toggle(optionID: 23, in: q)
        #expect(sheet.selected(2) == [21, 23])
        sheet.toggle(optionID: 21, in: q)
        #expect(sheet.selected(2) == [23])
    }

    @Test func aChangedQuestionNeedsOneSaveUntilAcknowledged() {
        let q = question(1)
        var sheet = DM.AnswerSheet(questions: [q])
        #expect(!sheet.needsSave(1))

        sheet.toggle(optionID: 11, in: q)
        #expect(sheet.needsSave(1))

        let sent = sheet.beginSave(1)
        #expect(sent == [11])
        // In flight: a second Next must not queue the same set again.
        #expect(!sheet.needsSave(1))

        sheet.finishSave(1, optionIDs: sent, succeeded: true)
        #expect(!sheet.needsSave(1))
    }

    @Test func aFailedSaveLeavesTheQuestionDirty() {
        let q = question(1)
        var sheet = DM.AnswerSheet(questions: [q])
        sheet.toggle(optionID: 12, in: q)
        let sent = sheet.beginSave(1)
        sheet.finishSave(1, optionIDs: sent, succeeded: false)
        #expect(sheet.needsSave(1))
    }

    @Test func untickingAnAnsweredQuestionSavesAnEmptySet() {
        let q = question(3, multiple: true, selected: [31])
        var sheet = DM.AnswerSheet(questions: [q])
        sheet.toggle(optionID: 31, in: q)
        #expect(sheet.needsSave(3))
        #expect(sheet.beginSave(3) == [])
        #expect(!sheet.isAnswered(3))
    }

    @Test func editingWhileASaveIsInFlightQueuesTheNewSet() {
        let q = question(2, multiple: true)
        var sheet = DM.AnswerSheet(questions: [q])
        sheet.toggle(optionID: 21, in: q)
        let first = sheet.beginSave(2)
        sheet.toggle(optionID: 22, in: q)
        #expect(sheet.needsSave(2))
        let second = sheet.beginSave(2)
        #expect(second == [21, 22])
        // The older reply lands after the newer send: it must not clear the newer one's flag.
        sheet.finishSave(2, optionIDs: first, succeeded: true)
        #expect(!sheet.needsSave(2))
        sheet.finishSave(2, optionIDs: second, succeeded: true)
        #expect(!sheet.needsSave(2))
    }

    // MARK: - AssessmentKit mapping

    @Test func optionRowKeepsItsIdentityAndServerID() {
        let option = DM.PlayerOption(id: 42, optionText: "Paris")
        let row = SharedAssessmentOptionModel(from: option, questionID: 7, isSelected: true)
        #expect(row.id == option.stableID)
        #expect(row.selectedOptionId == 42)
        #expect(row.questionID == 7)
        #expect(row.isSelected)
        #expect(row.optionText == "Paris")
        // re-mapped on every tap, so the row id must not change
        #expect(SharedAssessmentOptionModel(from: option, questionID: 7, isSelected: false).id == row.id)
    }

    @Test func paletteColoursAnsweredVisitedAndUntouched() {
        let questions = [question(1, selected: [11]), question(2), question(3)]
        let sheet = DM.AnswerSheet(questions: questions)
        let segments = DM.segments(for: questions, sheet: sheet, visitedIDs: [1, 2])
        #expect(segments.map(\.id) == [1, 2, 3])
        #expect(segments.map(\.sequenceNo) == [1, 2, 3])
        #expect(segments[0].colorState == .attempted)
        #expect(segments[1].colorState == .visited)
        #expect(segments[2].colorState == .notAttempted)
    }

    @Test func questionHeaderIsNumbered() {
        let text = DM.numberedQuestionText("Capital of France?", number: 3)
        #expect(String(text.characters) == "Q3. Capital of France?")
    }

    // MARK: - Question types (web's mediaKind + option pictures)

    @Test func questionMediaFollowsTheWebBuckets() {
        #expect(DM.QuestionMedia(contentType: "Image") == .image)
        #expect(DM.QuestionMedia(contentType: "ImageText") == .image)
        #expect(DM.QuestionMedia(contentType: "SubjectiveImage") == .image)
        #expect(DM.QuestionMedia(contentType: "textaudio") == .audio)
        #expect(DM.QuestionMedia(contentType: "TextVideo") == .video)
        #expect(DM.QuestionMedia(contentType: "Objective") == nil)
        #expect(DM.QuestionMedia(contentType: nil) == nil)
        #expect(DM.QuestionMedia(contentType: "ObjectiveImageOption") == nil)
        #expect(DM.QuestionMedia.image.assessmentContentType == .imageText)
        #expect(DM.QuestionMedia.audio.assessmentContentType == .textAudio)
        #expect(DM.QuestionMedia.video.assessmentContentType == .textVideo)
    }

    @Test func playerQuestionDecodesItsMediaAndOptionPictures() throws {
        let q = try decode(DM.PlayerQuestion.self, """
        {"attemptQuestionId": 5, "questionText": "Spot the logo", "optionType": "SingleSelection",
         "contentType": "TextVideo", "contentPath": "/enth/question/clip.mp4",
         "options": [{"id": 1, "optionText": "", "optionMediaFile": "/enth/opt/a.png"},
                     {"id": 2, "optionText": "B", "optionMediaFile": "/enth/opt/b.png"}]}
        """)
        #expect(q.contentType == "TextVideo")
        #expect(q.contentPath == "/enth/question/clip.mp4")
        #expect(q.media == .video)
        #expect(q.options[0].optionMediaFile == "/enth/opt/a.png")
        #expect(q.hasImageOptions)
        #expect(q.answerContentType == .image)
    }

    @Test func aMediaTypeWithoutAPathShowsNoBox() throws {
        let q = try decode(DM.PlayerQuestion.self, """
        {"attemptQuestionId": 5, "optionType": "SingleSelection", "contentType": "Image", "contentPath": "  ",
         "options": [{"id": 1, "optionText": "A"}]}
        """)
        #expect(q.media == nil)
        #expect(q.mediaURL == nil)
    }

    @Test func onlyAllPictureOptionsBecomeImageCards() {
        func q(_ files: [String?]) -> DM.PlayerQuestion {
            DM.PlayerQuestion(
                attemptQuestionId: 1, sortOrder: 1, questionText: "Q", optionType: .single, marks: 1,
                options: files.enumerated().map { .init(id: $0.offset, optionText: "o\($0.offset)", optionMediaFile: $0.element) }
            )
        }
        #expect(q(["/a.png", "/b.png"]).answerContentType == .image)
        // mixed stays a list, the image card has no text and draws a blank tile
        #expect(q(["/a.png", nil]).answerContentType == .objective)
        #expect(q(["/a.png", ""]).answerContentType == .objective)
        #expect(q([nil, nil]).answerContentType == .objective)
        #expect(q([]).answerContentType == .objective)
    }

    @Test func multiplePictureQuestionKeepsCheckboxSemantics() {
        let q = DM.PlayerQuestion(
            attemptQuestionId: 1, sortOrder: 1, questionText: "Q", optionType: .multiple, marks: 1,
            options: [.init(id: 1, optionText: "", optionMediaFile: "/a.png"), .init(id: 2, optionText: "", optionMediaFile: "/b.png")]
        )
        var sheet = DM.AnswerSheet(questions: [q])
        sheet.toggle(optionID: 1, in: q)
        sheet.toggle(optionID: 2, in: q)
        #expect(sheet.selected(1) == [1, 2])
    }

    @Test func resultDecodesMediaAndPicturesAndPictureAnswersStillCount() throws {
        let q = try decode(DM.ResultQuestion.self, """
        {"attemptQuestionId": 9, "questionText": "Which one?", "contentType": "Image", "contentPath": "/enth/q.png",
         "isAnswered": true, "isCorrect": false,
         "options": [{"id": 1, "optionText": "", "isCorrect": false, "isSelected": true, "optionMediaFile": "/enth/a.png"},
                     {"id": 2, "optionText": " ", "isCorrect": true, "isSelected": false, "optionMediaFile": "/enth/b.png"},
                     {"id": 3, "optionText": "Neither", "isCorrect": false, "isSelected": false}]}
        """)
        #expect(q.media == .image)
        #expect(q.options[0].optionMediaFile == "/enth/a.png")
        // ticked a picture with no text: answered, not "Not answered"
        #expect(q.selectedText == "")
        #expect(q.correctText == "")
        #expect(q.options.filter(\.isSelected).count == 1)
    }

    // MARK: - Countdown

    @Test func countdownRunsFromTheServerValue() {
        let now = Date(timeIntervalSince1970: 1_000)
        var countdown = DM.Countdown()
        #expect(!countdown.isTimed)
        #expect(countdown.secondsLeft(now: now) == nil)

        countdown.reset(remainingSeconds: 90, now: now)
        #expect(countdown.secondsLeft(now: now) == 90)
        #expect(countdown.secondsLeft(now: now.addingTimeInterval(30.4)) == 60)
        #expect(countdown.secondsLeft(now: now.addingTimeInterval(500)) == 0)

        // A later Answer reply resets it, whatever the local clock thought.
        countdown.reset(remainingSeconds: 75, now: now.addingTimeInterval(20))
        #expect(countdown.secondsLeft(now: now.addingTimeInterval(20)) == 75)
    }

    @Test func clockTextPadsMinutesAndShowsHours() {
        #expect(DM.Countdown.clockText(0) == "00:00")
        #expect(DM.Countdown.clockText(245) == "04:05")
        #expect(DM.Countdown.clockText(3_723) == "1:02:03")
        #expect(DM.Countdown.clockText(-5) == "00:00")
    }

    @Test func optionIDsMapToStableUUIDs() {
        let option = DM.PlayerOption(id: 1806, optionText: "p")
        #expect(option.stableID == DM.PlayerOption(id: 1806, optionText: "changed").stableID)
        #expect(option.stableID != DM.PlayerOption(id: 1807, optionText: "p").stableID)
        #expect(option.stableID.uuidString == "00000000-0000-0000-0000-000000001806")
    }

    // MARK: - Errors

    private func apiError(_ status: Int, _ code: String?) -> AssessmentAPIError {
        AssessmentAPIError(statusCode: status, code: code, description: nil)
    }

    @Test func startFailuresFollowTheSpecTable() {
        #expect(DM.StartFailure(apiError(404, "NotFound")) == .notFound)
        #expect(DM.StartFailure(apiError(409, "AttemptExist")) == .alreadyTaken)
        #expect(DM.StartFailure(apiError(403, "NoAccess")) == .noAccess)
        #expect(DM.StartFailure(apiError(409, "InvalidRequest")) == .noQuestions)
        #expect(DM.StartFailure(apiError(409, "AssessmentInProgress")) == .openElsewhere)
        #expect(DM.StartFailure(apiError(400, "InternalServerError")) == .other)
    }

    @Test func startFailuresSurviveTheNetworkLayer() throws {
        // NetworkService hands 409 back as serverError carrying only `message`.
        let wrapped = try #require(AssessmentAPIError(APIError.serverError(statusCode: 409, message: "AttemptExist")))
        #expect(DM.StartFailure(wrapped) == .alreadyTaken)

        // outside the window: 403 NoAccess, description gone, so the player reads the card instead
        let window = try #require(AssessmentAPIError(APIError.serverError(statusCode: 403, message: "NoAccess")))
        #expect(DM.StartFailure(window) == .noAccess)
        #expect(window.description == nil)
    }

    @Test func answerFailuresDecideWhetherToSubmit() {
        #expect(DM.AnswerFailure(apiError(409, "InvalidRequest")) == .closed)
        #expect(DM.AnswerFailure(apiError(404, "NotFound")) == .attemptGone)
        #expect(DM.AnswerFailure(AssessmentAPIError(statusCode: 400, code: "InvalidData",
                                                    description: "Options don't belong to the question."))
                == .rejected("Options don't belong to the question."))
        #expect(DM.AnswerFailure(apiError(500, nil)) == .other)
    }

    @Test func submitAndResultFailures() {
        #expect(DM.SubmitFailure(apiError(409, "InvalidRequest")) == .alreadySubmitted)
        #expect(DM.SubmitFailure(apiError(404, "NotFound")) == .notFound)
        #expect(DM.ResultFailure(apiError(409, "NotCompleted")) == .notCompleted)
        #expect(DM.ResultFailure(apiError(404, "NotFound")) == .notFound)
    }

    // MARK: - Result

    @Test func visibleResultDecodesWithReview() throws {
        let json = """
        {
          "attemptId": 77, "quizId": 31, "quizTypeId": 1, "quizType": "PreQuiz", "title": "Pre",
          "submittedOn": "29-10-2026", "timeTakenSeconds": 245, "passPercentage": 60, "resultVisible": true,
          "score": {"totalMarks": 10, "obtainedMarks": 4, "percentage": 40, "isPassed": false,
                    "correctCount": 2, "wrongCount": 2, "unansweredCount": 1},
          "questions": [
            {"attemptQuestionId": 2, "sortOrder": 2, "questionText": "B?", "optionType": "SingleSelection",
             "marksAllotted": 2, "marksObtained": 0, "isAnswered": true, "isCorrect": false,
             "options": [{"id": 1, "optionText": "No", "optionMediaFile": null, "isCorrect": false, "isSelected": true},
                         {"id": 2, "optionText": "Yes", "optionMediaFile": null, "isCorrect": true, "isSelected": false}]},
            {"attemptQuestionId": 1, "sortOrder": 1, "questionText": "A?", "optionType": "SingleSelection",
             "marksAllotted": 2, "marksObtained": 2, "isAnswered": true, "isCorrect": true,
             "options": [{"id": 3, "optionText": "Right", "isCorrect": true, "isSelected": true}]}
          ]
        }
        """
        let result = try decode(DM.AttemptResult.self, json)
        #expect(result.outcome == .failed)
        #expect(result.questions.map(\.attemptQuestionId) == [1, 2])
        #expect(result.questions[1].selectedText == "No")
        #expect(result.questions[1].correctText == "Yes")
        #expect(result.score?.unansweredCount == 1)
    }

    @Test func hiddenResultIsConfirmationOnly() throws {
        let json = #"{"attemptId": 77, "resultVisible": false, "score": null, "questions": null}"#
        let result = try decode(DM.AttemptResult.self, json)
        #expect(result.outcome == .hidden)
        #expect(result.questions.isEmpty)
    }

    @Test func noPassMarkMeansNoBadge() throws {
        let json = """
        {"resultVisible": true, "passPercentage": null,
         "score": {"totalMarks": 5, "obtainedMarks": 5, "percentage": 100, "isPassed": null,
                   "correctCount": 5, "wrongCount": 0, "unansweredCount": 0}}
        """
        #expect(try decode(DM.AttemptResult.self, json).outcome == .neutral)
    }

    @Test func passedOutcome() throws {
        let json = """
        {"resultVisible": true,
         "score": {"totalMarks": 10, "obtainedMarks": 6, "percentage": 60, "isPassed": true,
                   "correctCount": 3, "wrongCount": 2, "unansweredCount": 0}}
        """
        #expect(try decode(DM.AttemptResult.self, json).outcome == .passed)
    }

    // MARK: - Host rows

    @Test func hostItemsCarryTheRowTextAndStatus() {
        func item(_ state: DM.AttemptState, eligible: Bool = true, reason: String? = nil,
                  remaining: Int? = nil, score: DM.Score? = nil) -> LiveQuizItem {
            LiveQuizItem(slot: .init(kind: .pre, card: .init(
                quizId: 1, quizTypeId: 1, title: "Pre check", instructions: nil, totalQuestions: 2, totalMarks: 2,
                passPercentage: 50, durationMinutes: 10, isEligible: eligible, ineligibleReason: reason,
                state: state, attemptId: 9, attemptsRemaining: 1, remainingSeconds: remaining, score: score
            )))
        }

        let locked = item(.notStarted, eligible: false, reason: "The pre quiz opens at 2026-12-15 02:30 PM.")
        #expect(locked.title == "Pre Quiz")
        #expect(locked.status == .locked)
        #expect(locked.subtitle == "The pre quiz opens at 2026-12-15 02:30 PM.")
        #expect(locked.scoreText == nil)

        #expect(item(.notStarted).status == .ready)
        #expect(item(.notStarted).subtitle == "Start quiz")

        #expect(item(.inProgress, remaining: 576).status == .inProgress)
        #expect(item(.inProgress, remaining: 576).subtitle == "Resume quiz · 09:36 left")
        #expect(item(.inProgress, remaining: 0).subtitle == "Time's up · Submit quiz")

        let score = DM.Score(totalMarks: 2, obtainedMarks: 2, percentage: 100, isPassed: true,
                             correctCount: 2, wrongCount: 0, unansweredCount: 0)
        let taken = item(.submitted, eligible: false, score: score)
        #expect(taken.status == .submitted)
        #expect(taken.subtitle == "View result")
        #expect(taken.scoreText == "100%")
        #expect(item(.submitted).scoreText == nil)
    }

    // MARK: - Save queue

    @Test func saveQueueRunsOneAtATimeInOrder() async {
        actor Log {
            var events: [String] = []
            func add(_ event: String) { events.append(event) }
        }
        let log = Log()
        let queue = QuizAnswerSaveQueue()
        for (index, delay) in [(1, 30), (2, 1), (3, 10)] {
            queue.enqueue {
                await log.add("start \(index)")
                try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000)
                await log.add("end \(index)")
            }
        }
        await queue.drain()
        #expect(await log.events == ["start 1", "end 1", "start 2", "end 2", "start 3", "end 3"])
    }

    @Test func drainingAnEmptyQueueReturns() async {
        await QuizAnswerSaveQueue().drain()
    }
}
