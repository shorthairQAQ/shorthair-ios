import Foundation

/// Persists in-progress moment drafts locally (WeChat Moments "保留草稿" UX).
enum DraftStore {
    private static let key = "shorthair.moment.composer.draft.v1"

    static func load() -> MomentDraft? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        guard let draft = try? JSONDecoder().decode(MomentDraft.self, from: data), !draft.isEmpty else {
            return nil
        }
        return draft
    }

    static func save(_ draft: MomentDraft) {
        if draft.isEmpty {
            clear()
            return
        }
        if let data = try? JSONEncoder().encode(draft) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
