//
//  APIConst.swift
//  Create_Schedule_Kit
//
//  Created by Kashif Hussain on 17/06/26.
//

import Foundation

internal struct APIConst {

    static let courseBaseUrl = "/api"
    static let versionAPI = "v1"
    static let lxpPath = "/org-content"
    static nonisolated(unsafe) var baseURL = ""
    static nonisolated(unsafe) var lxpOPath = ""
    static nonisolated(unsafe) var lxpBlobPath = ""
    static nonisolated(unsafe) var lxpBlobPath1 = ""

    // MARK: - ILTSchedule
    /// POST create-schedule (with webinar/meeting). `ILTSchedule/PostWithMeeting`.
    static let iltSchedule = "ILTSchedule"
    static let postWithMeeting = "PostWithMeeting"
    static let getAcademyTypeAhead = "GetAcademyTypeAhead"
    static let internalSegment = "Internal"
    static let getAllTags = "GetAllTags"
    static let scheduleCode = "ScheduleCode"
    static let getScheduleData = "GetScheduleData"
    static let count = "count"
    static let getScheduleDetailsByID = "GetScheduleDetailsByID"
    static let getTeamsMeetingByScheduleCode = "GetTeamsMeetingByScheduleCode"
    // what the prod web posts edits to. "UpdateILTScheduleWithMeeting" isnt a route there,
    // falls into ILTSchedule/{Id} and 400s with "The value ... is not valid"
    static let updateScheduleWithMeeting = "UpdateScheduleWithMeeting"
    // google meet follow-up after an edit, same pair the web uses
    static let getGsuitDetailsBySchedule = "GetGsuitDetailsBySchedule"
    static let updateGsuitMeeting = "UpdateGsuitMeeting"
    static let cancellationSchedule = "CancellationSchedule1"
    static let getNominationCountDetails = "GetNominationCountDetails"

    // MARK: - TrainingPlace
    static let trainingPlace = "TrainingPlace"
    static let trainingPlaceTypeAhead = "TrainingPlaceTypeAhead"

    // MARK: - User
    static let userLower = "user"   // lowercase route — do not normalize
    static let user = "User"
    static let searchTrainer = "searchTrainerV2"
    static let searchActiveInActiveUser = "searchActiveInActiveUserV2"
    /// Existence check used before creating an external trainer. `User/ExistV2`.
    static let exist = "ExistV2"
    static let setting = "Setting"
    static let getColumnsForAccessibilty = "GetColumnsForAccessibilty"
    static let getTypeAhead = "GetTypeAheadV2"

    // MARK: - TrainingNomination
    static let trainingNomination = "TrainingNomination"
    static let getRoleCourseNameTypeAhead = "GetRoleCourseNameTypeAhead"
    static let getByModuleId = "GetByModuleId"
    static let getUsersCountForNomination = "GetUsersCountForNomination"
    static let getNominateUserCount = "GetNominateUserCount"
    static let getUsersForNominationV21 = "GetUsersForNominationV21"
    static let nominateUser = "NominateUser"
    static let deleteUserNomination = "DeleteUserNomination"

    // MARK: - Module
    static let module = "Module"
    static let moduleLower = "module"   // lowercase route — do not normalize
    static let getModulesILTByCourse = "GetModulesILTByCourse"
    static let getModuleData = "GetModuleData"

    // MARK: - ILTBatch
    static let iSegment = "i"
    static let iltBatch = "ILTBatch"
    static let isBatchwiseNominationEnabled = "IsBatchwiseNominationEnabled"

    // MARK: - ILTTrainingAttendance
    static let iltTrainingAttendance = "ILTTrainingAttendance"
    static let v2 = "V2"
    static let getUsersForAttendance = "GetUsersForAttendance"
    static let getUsersForWaiting = "GetUsersForWaiting"
    static let getUsersCountForAttendance = "GetUsersCountForAttendance"
    static let attendanceDelete = "AttendanceDelete"
    /// The route an end user's own device marks attendance on. Admin/trainer devices post to
    /// `ILTTrainingAttendance/V2` instead.
    static let updateILTTrainingAttendance = "UpdateILTTrainingAttendance"
    static let getDetailsForUserAttendance = "GetDetailsForUserAttendance"

    // MARK: - ConfigurableParameters
    static let configurableParameters = "ConfigurableParameters"
    static let getValue = "GetValue"

    // MARK: - ConfigurableValues / user parameters
    static let configurableValues = "ConfigurableValues"
    static let attdStatus = "ATTDSTATUS"

    // MARK: - ILTScheduleQuiz (manager authoring, Assessment API on the same host)
    static let iltScheduleQuiz = "ILTScheduleQuiz"
    static let scheduleSegment = "Schedule"
    static let publish = "Publish"
    static let getBankQuestions = "GetBankQuestions"
    static let inlineQuestion = "InlineQuestion"

    // MARK: - QuestionPackage
    static let questionPackage = "QuestionPackage"
    static let getPackages = "GetPackages"

    // MARK: - ILTScheduleQuizAttempt (learner)
    static let iltScheduleQuizAttempt = "ILTScheduleQuizAttempt"
    static let quizSegment = "Quiz"
    static let start = "Start"
    static let answer = "Answer"
    static let submit = "Submit"
    static let result = "Result"

    // MARK: - Static assets
    static let timezonesJsonPath = "/assets/json_data/timezones.json"
}
