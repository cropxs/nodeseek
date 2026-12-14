//
//  CommentTreeDisplaySettings.swift
//  nodeseek
//

import Foundation

final class CommentTreeDisplaySettings {
    static let didChangeNotification = Notification.Name("CommentTreeDisplaySettings.didChange")
    static let shared = CommentTreeDisplaySettings()

    private let userDefaults: UserDefaults
    private let storageKey: String

    init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = "postDetail.commentTreeEnabled"
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
    }

    var isEnabled: Bool {
        guard userDefaults.object(forKey: storageKey) != nil else {
            return true
        }
        return userDefaults.bool(forKey: storageKey)
    }

    func setEnabled(_ isEnabled: Bool) {
        guard self.isEnabled != isEnabled else { return }
        userDefaults.set(isEnabled, forKey: storageKey)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
