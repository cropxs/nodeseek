//
//  PostListHidePinnedSettings.swift
//  nodeseek
//

import Foundation

final class PostListHidePinnedSettings {
    static let didChangeNotification = Notification.Name("PostListHidePinnedSettings.didChange")
    static let shared = PostListHidePinnedSettings()

    private let userDefaults: UserDefaults
    private let storageKey: String

    init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = "postList.hidesPinnedPosts"
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
    }

    var hidesPinnedPosts: Bool {
        guard userDefaults.object(forKey: storageKey) != nil else {
            return false
        }
        return userDefaults.bool(forKey: storageKey)
    }

    func setHidesPinnedPosts(_ hidesPinnedPosts: Bool) {
        guard self.hidesPinnedPosts != hidesPinnedPosts else { return }
        userDefaults.set(hidesPinnedPosts, forKey: storageKey)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
