//
//  String+Extension.swift
//  Create_Schedule_Kit
//
//  Created by Kashif Hussain on 17/06/26.
//

import Foundation

extension String {

    /// Returns the localized string for this key from the package bundle.
    var localized: String {
        NSLocalizedString(self, bundle: .createScheduleKitBundle, comment: "")
    }
}
